-- Boss abilities (Q/E/R). Each ability in a boss definition has a `Kind`
-- that picks one of the handlers below, plus its own numbers (damage,
-- radius, cooldown...). New bosses can mix and match kinds without new code.
--
-- A handler runs right away and returns true if the ability went off
-- (false = nothing happened, so no cooldown is spent). Anything that waits
-- (wind-ups, flight time) happens in a task.spawn inside the handler.
--
-- Cooldowns are shown to the boss through player attributes
-- "CD_<AbilityName>" = the server time the ability is ready again.
--
-- Sounds (names from Shared.Sounds): an ability can set CastSound (played
-- when it starts) and ImpactSound (played when it hits). Each Kind has a
-- default for both (Summon has no default ImpactSound).
--
-- Progression skills: the Reload skill shortens cooldowns, and the Melee
-- skill adds damage to Slam and Charge (close-range hits). Using an
-- ability levels them up (see Shared/Progression.luau).

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Combat = require(script.Parent.Combat)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)
local Rules = require(ReplicatedStorage.Shared.Rules)
local ProgressionRules = require(ReplicatedStorage.Shared.ProgressionRules)
local PlayerData = require(script.Parent.PlayerData)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BossAbilities = {}

type Context = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	target: Vector3, -- where the boss was aiming
	def: any, -- the boss definition
}

local lastUsed: { [string]: number } = {}
-- When each ability was last tried (rate limit in onUseAbility). Only
-- the boss gets that far, so one table keyed by ability name is enough.
local lastRequest: { [string]: number } = {}
-- A failed ability (e.g. aimed over the void) spends no cooldown, so
-- without this a cheater could ask thousands of times a second. Per
-- ability, so pressing Q then E quickly still works.
local REQUEST_COOLDOWN = 0.1

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Flat unit direction from the boss toward the aim point.
local function aimDirection(ctx: Context): Vector3
	local direction = flat(ctx.target - ctx.root.Position)
	if direction.Magnitude < 0.1 then
		direction = flat(ctx.root.CFrame.LookVector)
	end
	return direction.Unit
end

-- The floor point at the aim, no further than `range` (sideways) from the boss.
local function aimedGround(ctx: Context, range: number): Vector3?
	local offset = flat(ctx.target - ctx.root.Position)
	if offset.Magnitude > range then
		offset = offset.Unit * range
	end
	local point = ctx.root.Position + offset
	return Effects.groundAt(Vector3.new(point.X, ctx.target.Y, point.Z)) or Effects.groundAt(point)
end

-- Height of the boss's root part above the floor when standing.
local function standHeight(ctx: Context): number
	return ctx.humanoid.HipHeight + ctx.root.Size.Y / 2
end

-- Is the boss still alive and the round still on? Checked after every wait.
local function stillGoing(ctx: Context): boolean
	return Combat.enabled and Combat.bossPlayer == ctx.player and Combat.aliveCharacter(ctx.player) == ctx.character
end

local handlers: { [string]: (Context, any) -> boolean } = {}

-- Slam: a shockwave around the boss after a short warning.
-- Uses: WindUp, Radius, Damage, Knockback, Lift
function handlers.Slam(ctx, a)
	local center = Effects.groundAt(ctx.root.Position) or ctx.root.Position
	Effects.circle(center, a.Radius, a.WindUp, ctx.def.Color)
	Effects.sound(a.CastSound or "Warning", center)
	task.spawn(function()
		task.wait(a.WindUp)
		if not stillGoing(ctx) then
			return
		end
		Effects.burst(center, a.Radius, ctx.def.Color)
		Effects.sound(a.ImpactSound or "Slam", center)
		Combat.blast(ctx.player, center, a.Radius, Combat.meleeDamage(ctx.player, a.Damage), a.Knockback, a.Lift)
	end)
	return true
end

-- Charge: shows a strip, then dashes along it hitting everyone in the way.
-- Uses: WindUp, Speed, Duration, Width, Damage, Knockback, Lift
function handlers.Charge(ctx, a)
	local direction = aimDirection(ctx)
	local start = Effects.groundAt(ctx.root.Position) or ctx.root.Position
	Effects.strip(start, direction, a.Speed * a.Duration, a.Width, a.WindUp, ctx.def.Color)
	Effects.sound(a.CastSound or "ChargeUp", ctx.root.Position)
	task.spawn(function()
		task.wait(a.WindUp)
		if not stillGoing(ctx) then
			return
		end
		Combat.launchBoss(ctx.player, direction * a.Speed, a.Duration)
		Combat.excuseMovement(ctx.player, a.Duration, a.Speed * a.Duration + 10)
		Effects.sound(a.ImpactSound or "Charge", ctx.root.Position)

		local alreadyHit: { [Humanoid]: boolean } = {}
		local stopAt = os.clock() + a.Duration
		while os.clock() < stopAt and stillGoing(ctx) do
			for _, humanoid in Combat.humanoidsInRadius(ctx.root.Position, a.Width / 2 + 2, ctx.character) do
				if not alreadyHit[humanoid] then
					alreadyHit[humanoid] = true
					if Combat.damage(ctx.player, humanoid, Combat.meleeDamage(ctx.player, a.Damage)) then
						Combat.push(humanoid, direction * a.Knockback + Vector3.new(0, a.Lift, 0))
					end
				end
			end
			task.wait()
		end
	end)
	return true
end

-- Leap: jumps in an arc to the aimed spot and slams down where it lands.
-- Uses: Range, AirTime, Radius, Damage, Knockback, Lift
function handlers.Leap(ctx, a)
	local landing = aimedGround(ctx, a.Range)
	if not landing then
		return false
	end
	local start = ctx.root.Position
	local airTime = a.AirTime
	local rise = (landing.Y + standHeight(ctx)) - start.Y
	-- Speed needed to land exactly there after `airTime` seconds of gravity.
	local sideways = flat(landing - start) / airTime
	local upward = (rise + 0.5 * workspace.Gravity * airTime * airTime) / airTime

	Effects.circle(landing, a.Radius, airTime, ctx.def.Color)
	Effects.sound(a.CastSound or "Leap", start)
	Combat.launchBoss(ctx.player, sideways + Vector3.new(0, upward, 0), airTime)
	Combat.excuseMovement(ctx.player, airTime, sideways.Magnitude * airTime + 10)
	task.spawn(function()
		task.wait(airTime)
		if not stillGoing(ctx) then
			return
		end
		local center = Effects.groundAt(ctx.root.Position) or ctx.root.Position
		Effects.burst(center, a.Radius, ctx.def.Color)
		Effects.sound(a.ImpactSound or "Slam", center) -- same crash as Slam
		Combat.blast(ctx.player, center, a.Radius, a.Damage, a.Knockback, a.Lift)
	end)
	return true
end

-- Blink: instant teleport to the aimed spot.
-- Uses: Range
function handlers.Blink(ctx, a)
	local spot = aimedGround(ctx, a.Range)
	if not spot then
		return false
	end
	Effects.burst(ctx.root.Position, 6, ctx.def.Color)
	local position = spot + Vector3.new(0, standHeight(ctx), 0)
	local facing = aimDirection(ctx)
	-- A teleport the server made: excuse just this distance.
	Combat.excuseMovement(ctx.player, 0, flat(position - ctx.root.Position).Magnitude + 5)
	ctx.character:PivotTo(CFrame.lookAt(position, position + facing))
	Effects.burst(position, 6, ctx.def.Color)
	Effects.sound(a.CastSound or "Blink", position)
	return true
end

-- Meteor: a rock falls on the aimed spot after a warning.
-- Uses: Range, Delay, Radius, Damage, Knockback, Lift
function handlers.Meteor(ctx, a)
	local spot = aimedGround(ctx, a.Range)
	if not spot then
		return false
	end
	Effects.circle(spot, a.Radius, a.Delay, ctx.def.Color)
	Effects.sound("Warning", spot)

	local rock = Effects.part(ctx.def.Color, a.Delay)
	rock.Shape = Enum.PartType.Ball
	rock.Size = Vector3.one * 6
	rock.Position = spot + Vector3.new(0, 80, 0)
	rock.Parent = workspace
	TweenService:Create(rock, TweenInfo.new(a.Delay, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = spot,
	}):Play()

	task.spawn(function()
		task.wait(a.Delay)
		if not Combat.enabled then
			return
		end
		Effects.burst(spot, a.Radius, ctx.def.Color)
		Effects.sound("Explosion", spot)
		Combat.blast(ctx.player, spot, a.Radius, a.Damage, a.Knockback, a.Lift)
	end)
	return true
end

-- Summon: minions ----------------------------------------------------------
--
-- Minions are NPCs on the Boss team: fighters can shoot them, the boss
-- can't (Combat.damage reads their DummyTeam attribute). Their hits count
-- as the boss's, so kills go to the boss. They all live in
-- workspace.BossMinions, which the round manager empties when a round ends.

local function minionFolder(): Folder
	local folder = workspace:FindFirstChild("BossMinions")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BossMinions"
		folder.Parent = workspace
	end
	return folder :: Folder
end

local function aliveMinionCount(): number
	local count = 0
	for _, minion in minionFolder():GetChildren() do
		local humanoid = minion:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			count += 1
		end
	end
	return count
end

-- The closest living enemy of the boss: a fighter, a fighter's decoy, or
-- (in dev solo mode) a training dummy that isn't on the Boss team.
local function nearestEnemy(from: Vector3): (Humanoid?, BasePart?)
	local bestHumanoid, bestRoot, bestDistance = nil, nil, math.huge
	local function consider(model: Instance?)
		if not model then
			return
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			local distance = (root.Position - from).Magnitude
			if distance < bestDistance then
				bestHumanoid, bestRoot, bestDistance = humanoid, root, distance
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Team and player.Team.Name == "Players" then
			consider(player.Character)
		end
	end
	-- Dev training dummies, and fighters' Decoy gadgets (which fool minions too).
	for _, folderName in { "DevDummies", "GadgetDecoys" } do
		local dummies = workspace:FindFirstChild(folderName)
		if dummies then
			for _, dummy in dummies:GetChildren() do
				if dummy:GetAttribute("DummyTeam") ~= "Boss" then
					consider(dummy)
				end
			end
		end
	end
	return bestHumanoid, bestRoot
end

-- How minions find their way around walls, crates and pillars.
local REPATH_TIME = 1 -- seconds between path recomputes (pathfinding costs server time)
local REPATH_DISTANCE = 8 -- recompute sooner if the target moved this far
local STUCK_DISTANCE = 1 -- moved less than this in a second = stuck
local WAYPOINT_REACHED = 3 -- this close (sideways) to a waypoint = go to the next one

-- Path settings sized for a minion (a character scaled to 0.8).
local MINION_PATH = {
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	AgentCanClimb = false,
}

-- The minion's brain: follow a path to the nearest enemy and hit it when
-- close. Stops when the minion dies, the round ends or the boss changes.
local function runMinion(boss: Player, humanoid: Humanoid, root: BasePart, a)
	local path = PathfindingService:CreatePath(MINION_PATH)
	local waypoints: { PathWaypoint } = {}
	local waypointIndex = 1
	local jumpedAt = 0 -- index of the last waypoint we jumped for
	local pathTarget: Vector3? = nil -- where the target was when the path was made
	local nextRepath = 0
	local lastPosition = root.Position
	local nextStuckCheck = os.clock() + 1
	local nextHit = 0

	while humanoid.Health > 0 and humanoid.Parent and Combat.enabled and Combat.bossPlayer == boss do
		local targetHumanoid, targetRoot = nearestEnemy(root.Position)
		if targetHumanoid and targetRoot then
			local now = os.clock()
			local targetPosition = targetRoot.Position
			local distance = (targetPosition - root.Position).Magnitude

			-- Hit when in melee range.
			if distance <= a.AttackRange and now >= nextHit then
				nextHit = now + a.AttackCooldown
				Combat.damage(boss, targetHumanoid, a.Damage)
			end

			-- Stuck check: barely moved in the last second while still far away?
			-- Jump (gets over small ledges) and find a new path right away.
			if now >= nextStuckCheck then
				if (root.Position - lastPosition).Magnitude < STUCK_DISTANCE and distance > a.AttackRange then
					humanoid.Jump = true
					nextRepath = 0
				end
				lastPosition = root.Position
				nextStuckCheck = now + 1
			end

			-- New path every REPATH_TIME, or sooner if the target moved a lot.
			if pathTarget == nil or now >= nextRepath or (targetPosition - pathTarget).Magnitude > REPATH_DISTANCE then
				nextRepath = now + REPATH_TIME
				pathTarget = targetPosition
				local ok = pcall(function()
					path:ComputeAsync(root.Position, targetPosition) -- waits a moment
				end)
				if ok and path.Status == Enum.PathStatus.Success then
					waypoints = path:GetWaypoints()
					waypointIndex = 2 -- waypoint 1 is where the minion already stands
					jumpedAt = 0
				else
					waypoints = {} -- no path: walk straight at the target instead
				end
			end

			-- Skip waypoints we've already reached.
			while waypointIndex <= #waypoints and flat(waypoints[waypointIndex].Position - root.Position).Magnitude < WAYPOINT_REACHED do
				waypointIndex += 1
			end
			if distance <= a.AttackRange + 3 or waypointIndex > #waypoints then
				humanoid:MoveTo(targetPosition) -- nearly there, or no path: straight line
			else
				local waypoint = waypoints[waypointIndex]
				if waypoint.Action == Enum.PathWaypointAction.Jump and jumpedAt ~= waypointIndex then
					jumpedAt = waypointIndex
					humanoid.Jump = true
				end
				humanoid:MoveTo(waypoint.Position)
			end
		else
			humanoid:MoveTo(root.Position) -- nobody to chase: stand still
			waypoints = {}
			pathTarget = nil
		end
		task.wait(0.2)
	end
end

local function spawnMinion(ctx: Context, a, spot: Vector3)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok then
		warn("Couldn't create a minion:", model)
		return
	end
	model.Name = "Minion"
	model:SetAttribute("Minion", true)
	model:SetAttribute("DummyTeam", "Boss") -- who it fights for (see Combat.damage)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.Color = ctx.def.Color
		end
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayName = "Minion"
	humanoid.MaxHealth = a.Health
	humanoid.Health = a.Health
	humanoid.WalkSpeed = a.WalkSpeed
	model:ScaleTo(0.8) -- a bit smaller than a fighter
	model:PivotTo(CFrame.new(spot + Vector3.new(0, 4, 0)))
	model.Parent = minionFolder()
	-- The server moves minions itself, so no player's device controls them.
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	humanoid.Died:Connect(function()
		task.wait(2)
		model:Destroy()
	end)
	task.spawn(runMinion, ctx.player, humanoid, root, a)
end

-- Summon: minions rise from warning circles around the boss.
-- Uses: WindUp, Count, MaxAlive, Spread, Health, WalkSpeed, Damage,
-- AttackCooldown, AttackRange
function handlers.Summon(ctx, a)
	local count = math.min(a.Count, a.MaxAlive - aliveMinionCount())
	if count <= 0 then
		return false -- already at the cap: no cooldown spent
	end
	local spots = {}
	for i = 1, count do
		local angle = (i / count) * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * a.Spread
		local spot = Effects.groundAt(ctx.root.Position + offset)
		if spot then
			table.insert(spots, spot)
			Effects.circle(spot, 3, a.WindUp, ctx.def.Color)
		end
	end
	if #spots == 0 then
		return false -- over the void
	end
	Effects.sound(a.CastSound or "Warning", ctx.root.Position)
	task.spawn(function()
		task.wait(a.WindUp)
		if not stillGoing(ctx) then
			return
		end
		for _, spot in spots do
			if aliveMinionCount() >= a.MaxAlive then
				break -- checked again in case of overlapping casts (no-cooldown dev mode)
			end
			Effects.burst(spot, 3, ctx.def.Color)
			if a.ImpactSound then
				Effects.sound(a.ImpactSound, spot)
			end
			spawnMinion(ctx, a, spot)
		end
	end)
	return true
end

-- How many minions are alive (the dev NPC boss summons when it has none).
function BossAbilities.minionCount(): number
	return aliveMinionCount()
end

-- Removes every minion. Called by the round manager when a round ends.
function BossAbilities.clearMinions()
	minionFolder():ClearAllChildren()
end

local function findAbility(def, name: string)
	for _, ability in def.Abilities or {} do
		if ability.Name == name then
			return ability
		end
	end
	return nil
end

local function onUseAbility(player: any, name: unknown, target: unknown)
	if not Combat.enabled or player ~= Combat.bossPlayer then
		return
	end
	if typeof(name) ~= "string" or not Combat.isPosition(target) then
		return
	end
	local def = Combat.bossDef
	local ability = def and findAbility(def, name)
	if not ability then
		return
	end
	if not Rules.throttle(lastRequest, name, os.clock(), REQUEST_COOLDOWN) then
		return -- asking too fast
	end
	local handler = handlers[ability.Kind]
	if not handler then
		warn(`Boss ability {name} has unknown Kind "{ability.Kind}"`)
		return
	end
	local character, humanoid, root = Combat.aliveCharacter(player)
	if not character then
		return
	end

	local now = os.clock()
	local noCooldowns = DevMode.flags.NoCooldowns
	if not noCooldowns and now < Combat.bossBusyUntil then
		return
	end
	-- The Reload skill shortens every cooldown a little.
	local abilityCooldown = ProgressionRules.abilityCooldown(ability.Cooldown, Combat.skillUses(player, "Reload"))
	if not noCooldowns and now - (lastUsed[name] or -math.huge) < abilityCooldown then
		return
	end

	local ctx: Context = {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		target = target :: Vector3,
		def = def,
	}
	if handler(ctx, ability) then
		lastUsed[name] = now
		Combat.bossBusyUntil = now + (ability.BusyTime or ability.WindUp or 0)
		local cooldown = if noCooldowns then 0 else abilityCooldown
		player:SetAttribute(`CD_{name}`, workspace:GetServerTimeNow() + cooldown)
		if Combat.isRealPlayer(player) then -- a dev NPC boss has no skills
			PlayerData.addSkillUses(player, "Reload", 1)
			if ability.Kind == "Slam" or ability.Kind == "Charge" then
				PlayerData.addSkillUses(player, "Melee", 1)
			end
		end
	end
end

-- The dev NPC boss (DevNpc.luau) uses its abilities through the exact same
-- checks, cooldowns and handlers as a real boss's key press.
BossAbilities.use = onUseAbility

-- Is this ability off cooldown and the boss free to use it? (The dev NPC
-- asks before choosing, so a waiting ability doesn't use up its turn.)
function BossAbilities.isReady(player: any, ability): boolean
	if DevMode.flags.NoCooldowns then
		return true
	end
	local now = os.clock()
	if now < Combat.bossBusyUntil then
		return false
	end
	local cooldown = ProgressionRules.abilityCooldown(ability.Cooldown, Combat.skillUses(player, "Reload"))
	return now - (lastUsed[ability.Name] or -math.huge) >= cooldown
end

-- Called when a new boss is set up: clears all cooldowns.
function BossAbilities.reset(player: Player, def)
	table.clear(lastUsed)
	table.clear(lastRequest)
	Combat.bossBusyUntil = 0
	for _, ability in def.Abilities or {} do
		player:SetAttribute(`CD_{ability.Name}`, 0)
	end
end

function BossAbilities.start()
	Remotes.UseAbility.OnServerEvent:Connect(onUseAbility)
end

return BossAbilities
