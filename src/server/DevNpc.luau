-- Dev solo NPC opponents. In dev mode "solo opponent" rounds the dev plays
-- a normal FIGHTER and one of these NPCs plays the boss:
--   "Boss"  a real boss from Shared/Bosses (health, Scale, WalkSpeed, main
--           attack and Q/E/R abilities), driven by the simple AI below
--   "Dummy" a plain melee chaser (numbers in Config.Dev.AttackDummy) for
--           testing weapons, healing, revive and downed behaviour
--
-- The NPC is a real R15 character model in workspace.DevNpcBoss, on the Boss
-- team through its DummyTeam attribute (so fighters' shots hurt it, like the
-- Summoner's minions). Everything the boss "does" goes through the normal
-- code: Combat.npcAttack (main attack) and BossAbilities.use (abilities), so
-- damage, cooldowns, stats and the kill feed match a real boss.
--
-- Because Combat and BossAbilities expect a Player as the boss, the NPC has
-- an "actor": a small table that looks enough like a Player (DisplayName,
-- UserId, Team, Character, Parent, Get/SetAttribute). Combat.isRealPlayer
-- tells the two apart wherever something must be sent to a client.
--
-- Dev only: RoundManager starts it, and only when DevMode (which checks who
-- may use dev commands) has a solo opponent chosen. Nothing here is reachable
-- from a client.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local BossAbilities = require(script.Parent.BossAbilities)
local BossCostume = require(script.Parent.BossCostume)

local DevNpc = {}

export type Actor = {
	IsNpc: boolean,
	Name: string,
	DisplayName: string,
	UserId: number,
	Team: { Name: string },
	Character: Model?,
	Parent: Instance?,
	def: any,
	active: boolean,
	GetAttribute: (self: any, name: string) -> any,
	SetAttribute: (self: any, name: string, value: any) -> (),
}

local activeActors: { Actor } = {}

local function folder(): Folder
	local found = workspace:FindFirstChild("DevNpcBoss")
	if not found then
		found = Instance.new("Folder")
		found.Name = "DevNpcBoss"
		found.Parent = workspace
	end
	return found :: Folder
end

-- The boss definition for the "Attacking dummy": same shape as a file in
-- Shared/Bosses, built from Config.Dev.AttackDummy.
function DevNpc.dummyDef()
	local cfg = Config.Dev.AttackDummy
	return {
		DisplayName = cfg.Name,
		Description = "",
		Scale = cfg.Scale,
		BaseHealth = cfg.Health,
		HealthPerPlayer = 0,
		WalkSpeed = cfg.WalkSpeed,
		Color = Color3.fromRGB(230, 170, 40),
		Attack = {
			Name = "Smash", -- also the sound it plays
			Kind = "Melee",
			Damage = cfg.Damage,
			Cooldown = cfg.Cooldown,
			Reach = cfg.Reach,
			Radius = cfg.Radius,
		},
		Abilities = {},
	}
end

local function makeActor(model: Model, displayName: string, def): Actor
	local attributes: { [string]: any } = {}
	local actor = {
		IsNpc = true,
		Name = displayName,
		DisplayName = displayName,
		UserId = Config.Dev.NpcBossUserId,
		Team = { Name = "Boss" },
		Character = model,
		Parent = workspace :: Instance?,
		def = def,
		active = true,
	}
	function actor:GetAttribute(name: string)
		return attributes[name]
	end
	function actor:SetAttribute(name: string, value: any)
		attributes[name] = value
	end
	return actor :: any
end

-- Builds the NPC at `spot` (a floor position).
-- Returns the actor, or nil if the model couldn't be made.
function DevNpc.spawn(def, fighterCount: number, spot: Vector3, bossId: string?): Actor?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok then
		warn("Couldn't create the NPC boss:", model)
		return nil
	end
	local displayName = `NPC {def.DisplayName}`
	model.Name = displayName
	model:SetAttribute("NpcBoss", true)
	model:SetAttribute("DummyTeam", "Boss") -- who it fights for (see Combat.damage)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.Color = def.Color
		end
	end

	-- After the plain colouring above, so the costume keeps its own look.
	BossCostume.dress(model, bossId)

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local maxHealth = def.BaseHealth + def.HealthPerPlayer * fighterCount
	humanoid.DisplayName = displayName
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.WalkSpeed = def.WalkSpeed
	model:ScaleTo(def.Scale)
	model:PivotTo(CFrame.new(spot + Vector3.new(0, 5 * def.Scale, 0)))

	local highlight = Instance.new("Highlight")
	highlight.FillColor = def.Color
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = def.Color
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model

	model.Parent = folder()
	-- The server moves the NPC itself, so no player's device controls it.
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local actor = makeActor(model, displayName, def)
	BossAbilities.reset(actor, def) -- clears cooldowns, sets CD_<ability>
	table.insert(activeActors, actor)
	return actor
end

-- The AI ---------------------------------------------------------------------

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The closest living fighter that can be hurt (not downed), or a fighter's
-- Decoy gadget (which fools the NPC, like it fools minions).
local function nearestTarget(from: Vector3): (Humanoid?, BasePart?)
	local bestHumanoid, bestRoot, bestDistance = nil, nil, math.huge
	local function consider(model: Instance?)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		local root = model and model:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			local distance = (root.Position - from).Magnitude
			if distance < bestDistance then
				bestHumanoid, bestRoot, bestDistance = humanoid, root, distance
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Team and player.Team.Name == "Players" and not player:GetAttribute("Downed") then
			consider(player.Character)
		end
	end
	local decoys = workspace:FindFirstChild("GadgetDecoys")
	if decoys then
		for _, decoy in decoys:GetChildren() do
			consider(decoy)
		end
	end
	return bestHumanoid, bestRoot
end

-- Is there nothing solid between the NPC and its target? (Ranged attacks
-- only fire with a clear view.)
local function clearShot(model: Model, from: Vector3, targetModel: Instance?, to: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { model }
	for _, name in { "GadgetWalls", "GadgetDecoys", "BossMinions", "DevNpcBoss" } do
		local found = workspace:FindFirstChild(name)
		if found then
			table.insert(exclude, found)
		end
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(from, to - from, params)
	return result == nil or (targetModel ~= nil and result.Instance:IsDescendantOf(targetModel))
end

-- Path following, the same idea as the Summoner's minions in BossAbilities.
local REPATH_TIME = 1
local REPATH_DISTANCE = 8
local STUCK_DISTANCE = 1
local WAYPOINT_REACHED = 3

local function run(actor: Actor)
	local model = actor.Character :: Model
	local def = actor.def
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local cfg = Config.Dev

	-- Sized for the character's Scale, like the minions' path settings.
	local path = PathfindingService:CreatePath({
		AgentRadius = 2 * def.Scale,
		AgentHeight = 5 * def.Scale,
		AgentCanJump = true,
		AgentCanClimb = false,
	})
	local waypoints: { PathWaypoint } = {}
	local waypointIndex = 1
	local jumpedAt = 0
	local pathTarget: Vector3? = nil
	local nextRepath = 0
	local lastPosition = root.Position
	local nextStuckCheck = os.clock() + 1
	local nextAttack = 0

	local function stillGoing(): boolean
		return actor.active
			and model.Parent ~= nil
			and humanoid.Health > 0
			and Combat.enabled
			and Combat.bossPlayer == actor
	end

	local function face(target: Vector3)
		local flatTarget = Vector3.new(target.X, root.Position.Y, target.Z)
		if (flatTarget - root.Position).Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, flatTarget)
		end
	end

	local function walkToward(targetPosition: Vector3, distance: number, nearEnough: number, now: number)
		-- Stuck check: barely moved in a second while still far away? Jump
		-- (gets over small ledges) and find a new path right away.
		if now >= nextStuckCheck then
			if (root.Position - lastPosition).Magnitude < STUCK_DISTANCE and distance > nearEnough then
				humanoid.Jump = true
				nextRepath = 0
			end
			lastPosition = root.Position
			nextStuckCheck = now + 1
		end
		if pathTarget == nil or now >= nextRepath or (targetPosition - pathTarget).Magnitude > REPATH_DISTANCE then
			nextRepath = now + REPATH_TIME
			pathTarget = targetPosition
			local ok = pcall(function()
				path:ComputeAsync(root.Position, targetPosition) -- waits a moment
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				waypoints = path:GetWaypoints()
				waypointIndex = 2
				jumpedAt = 0
			else
				waypoints = {} -- no path: walk straight at the target instead
			end
		end
		while waypointIndex <= #waypoints and flat(waypoints[waypointIndex].Position - root.Position).Magnitude < WAYPOINT_REACHED * def.Scale do
			waypointIndex += 1
		end
		if distance <= nearEnough + 3 or waypointIndex > #waypoints then
			humanoid:MoveTo(targetPosition)
		else
			local waypoint = waypoints[waypointIndex]
			if waypoint.Action == Enum.PathWaypointAction.Jump and jumpedAt ~= waypointIndex then
				jumpedAt = waypointIndex
				humanoid.Jump = true
			end
			humanoid:MoveTo(waypoint.Position)
		end
	end

	while stillGoing() do
		local now = os.clock()
		-- Enraged (below Config.BossLowThreshold health) = faster, like a real boss.
		local enraged = ReplicatedStorage:GetAttribute("BossLow") == true
		humanoid.WalkSpeed = def.WalkSpeed * (if enraged then Config.Rounds.EnrageSpeed else 1)

		local targetHumanoid, targetRoot = nearestTarget(root.Position)
		if now < Combat.bossBusyUntil then
			-- Mid-ability (wind-up, dash, leap): don't walk about.
			humanoid:MoveTo(root.Position)
		elseif targetHumanoid and targetRoot then
			local targetPosition = targetRoot.Position
			local distance = flat(targetPosition - root.Position).Magnitude
			local attack = def.Attack
			local ranged = attack.Kind ~= "Melee"
			local sees = not ranged
				or clearShot(model, root.Position + Vector3.new(0, 2 * def.Scale, 0), targetHumanoid.Parent, targetPosition)

			-- 1. An ability that suits the moment (the first one in the file wins).
			local usedAbility = false
			for _, ability in def.Abilities or {} do
				if
					BossAbilities.isReady(actor, ability)
					and Rules.npcShouldUseAbility(ability, distance, BossAbilities.minionCount())
				then
					local aim = targetPosition
					if ability.Kind == "Blink" then
						-- Land a little short of the target, not inside it.
						local back = flat(root.Position - targetPosition)
						if back.Magnitude > 1 then
							aim = targetPosition + back.Unit * 12
						end
					end
					face(targetPosition)
					BossAbilities.use(actor, ability.Name, aim)
					-- Only counts if it went off (a failed one spends no cooldown).
					usedAbility = not BossAbilities.isReady(actor, ability)
					if usedAbility then
						break
					end
				end
			end

			-- 2. The main attack, when in range (and in view, for ranged ones).
			if not usedAbility and sees and now >= nextAttack and Rules.npcInAttackRange(attack, distance) then
				nextAttack = now + attack.Cooldown
				face(targetPosition)
				Combat.npcAttack(actor, attack, targetPosition + Vector3.new(0, 1, 0))
			end

			-- 3. Walk: up to its stopping distance (ranged ones also keep walking
			-- if they have no clear view).
			local stopAt = Rules.npcStopDistance(attack, cfg.NpcRangedStop)
			if distance > stopAt or not sees then
				walkToward(targetPosition, distance, stopAt, now)
			else
				humanoid:MoveTo(root.Position)
				face(targetPosition)
			end
		else
			humanoid:MoveTo(root.Position) -- nobody to chase: stand still
			waypoints = {}
			pathTarget = nil
		end
		task.wait(cfg.NpcThink)
	end
	humanoid:MoveTo(root.Position)
end

-- Starts the AI (call when the fight begins, after the countdown).
function DevNpc.begin(actor: Actor)
	task.spawn(run, actor)
end

-- Removes every NPC. Called by the round manager when a round ends.
function DevNpc.clear()
	for _, actor in activeActors do
		actor.active = false
		actor.Parent = nil
		Combat.movementExcusedUntil[actor :: any] = nil
	end
	table.clear(activeActors)
	folder():ClearAllChildren()
end

return DevNpc
