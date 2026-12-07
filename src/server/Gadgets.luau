-- Fighter gadgets (the Utility slot). The gadgets' numbers are in
-- Shared/Gadgets.luau; each `Kind` there picks a handler below.
--
-- The client only says "I pressed / released my gadget key, aiming here,
-- moving this way" (the UseGadget remote). Everything else is checked
-- here: that you're a living fighter in an active round, which gadget you
-- have, cooldowns, fuel, range and line of sight.
--
-- Player attributes (read by the client's GadgetInput):
--   ActiveGadget    id of the gadget you have this round ("" = none)
--   GadgetReadyAt   server time (workspace:GetServerTimeNow()) it's ready again
--   GadgetFuel      fuel left, 0 to 1 (fuel gadgets only)
--   FakeDeathReady  true until Fake Death has saved you this round
--   BlindedUntil    on the boss: server time its screen stays white until
--
-- Made in Workspace (and emptied when a round ends): GadgetDecoys,
-- GadgetWalls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GadgetDefs = require(Shared.Gadgets)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)
local PlayerData = require(script.Parent.PlayerData)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Gadgets = {}

-- One per fighter with a gadget, for the current round.
type State = {
	id: string,
	def: any,
	character: Model, -- the round's character: a respawn doesn't get the gadget
	readyAt: number, -- os.clock() time
	fuel: number,
	fuelAt: number, -- os.clock() time `fuel` was last brought up to date
	fakeDeathReady: boolean,
	healing: boolean, -- Medkit key held
	healToken: number, -- which heal loop is the current one
	busy: boolean, -- a handler that waits (Decoy) is still running
	decoy: Model?,
	wall: BasePart?,
}

local states: { [Player]: State } = {}
-- Rate limit for UseGadget presses (a failed use costs no cooldown).
local lastRequest: { [Player]: number } = {}
local REQUEST_COOLDOWN = 0.1
local HEAL_TICK = 0.25 -- seconds between Medkit heals

-- The boss's blind, in os.clock() time (reset each round).
local blindedUntil = 0
local blindImmuneUntil = 0

type Context = {
	player: Player,
	state: State,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	aim: Vector3?, -- where the player is aiming (nil if junk was sent)
	move: Vector3?, -- flat unit direction they're moving (nil if standing still)
}

local function folder(name: string): Folder
	local found = workspace:FindFirstChild(name)
	if not (found and found:IsA("Folder")) then
		found = Instance.new("Folder")
		found.Name = name
		found.Parent = workspace
	end
	return found :: Folder
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Flat direction the player wants: toward the aim point, else facing.
local function aimDirection(ctx: Context): Vector3
	if ctx.aim then
		local direction = flat(ctx.aim - ctx.root.Position)
		if direction.Magnitude > 0.1 then
			return direction.Unit
		end
	end
	local look = flat(ctx.root.CFrame.LookVector)
	return if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
end

-- Brings fuel up to date (it recharges over time) and returns it.
local function currentFuel(state: State, now: number): number
	local def = state.def
	if not def.MaxFuel then
		return 0
	end
	state.fuel = Rules.regenFuel(state.fuel, def.MaxFuel, def.FuelRegen or 0, now - state.fuelAt)
	state.fuelAt = now
	return state.fuel
end

local function publishFuel(player: Player, state: State, now: number)
	if state.def.MaxFuel then
		local fraction = currentFuel(state, now) / state.def.MaxFuel
		player:SetAttribute("GadgetFuel", math.floor(fraction * 100 + 0.5) / 100)
	end
end

-- Is this fighter still in the fight with the character they started with?
local function stillGoing(player: Player, state: State): (Model?, Humanoid?, BasePart?)
	if not Combat.enabled or states[player] ~= state then
		return nil
	end
	-- A downed fighter can't use gadgets; this also ends a running Medkit heal.
	if player:GetAttribute("Downed") then
		state.healing = false
		return nil
	end
	if not (player.Team and player.Team.Name == "Players") then
		return nil
	end
	local character, humanoid, root = Combat.aliveCharacter(player)
	if character ~= state.character then
		return nil
	end
	return character, humanoid, root
end

local handlers: { [string]: (Context, any) -> boolean } = {}

-- Heal (Medkit): while the key is held, every HEAL_TICK heal the closest
-- hurt teammate in range, or yourself (more slowly) if there's none.
-- Paid from fuel. Teammate healing earns points like the Medic Beam.
function handlers.Heal(ctx, def)
	local state = ctx.state
	if state.healing then
		return false -- already healing
	end
	state.healing = true
	-- Each press gets its own number, so a loop from an earlier press (still
	-- waiting out its tick after a quick release and re-press) stops instead
	-- of healing alongside the new one.
	state.healToken += 1
	local token = state.healToken
	task.spawn(function()
		while state.healing and state.healToken == token do
			local character, humanoid, root = stillGoing(ctx.player, state)
			if not (character and humanoid and root) then
				break
			end
			local now = os.clock()
			local fuel = currentFuel(state, now)
			if fuel >= 1 then
				-- The closest hurt teammate in range.
				local target: Humanoid? = nil
				local best = def.Range
				for _, other in Players:GetPlayers() do
					if other ~= ctx.player and other.Team == ctx.player.Team then
						local _, otherHumanoid, otherRoot = Combat.aliveCharacter(other)
						if otherHumanoid and otherRoot and otherHumanoid.Health < otherHumanoid.MaxHealth then
							local distance = (otherRoot.Position - root.Position).Magnitude
							if distance <= best then
								best = distance
								target = otherHumanoid
							end
						end
					end
				end

				local healed = 0
				if target then
					local amount = math.min(def.HealPerSecond * HEAL_TICK, fuel)
					local before = target.Health
					if Combat.heal(ctx.player, target, amount) then
						healed = target.Health - before
					end
				elseif humanoid.Health < humanoid.MaxHealth then
					-- Self-healing pays no points (nobody else was helped).
					local amount = math.min(def.SelfHealPerSecond * HEAL_TICK, fuel, humanoid.MaxHealth - humanoid.Health)
					humanoid.Health += amount
					healed = amount
				end
				if healed > 0 then
					state.fuel = math.max(0, state.fuel - healed)
					publishFuel(ctx.player, state, now)
				end
			end
			task.wait(HEAL_TICK)
		end
		if state.healToken == token then
			state.healing = false
		end
	end)
	return true
end

-- Launches the player's own character (their device runs its physics,
-- like Combat.push). `excuse` = extra studs the movement check lets them
-- cover (see Combat.excuseMovement); 0 for launches that stay within
-- normal walking distance.
local function launch(player: Player, velocity: Vector3, hold: number, excuse: number)
	Remotes.ApplyVelocity:FireClient(player, velocity, hold)
	if excuse > 0 then
		-- Kept short and limited in distance on purpose: while excused, a
		-- cheater could teleport. `excuse` is the studs the launch covers.
		Combat.excuseMovement(player, hold, excuse)
	end
end

-- Dash (Blink Device): a fast push along the ground. The movement check
-- excuses it only for the dash itself plus a little lag time.
function handlers.Dash(ctx, def)
	local direction = ctx.move or aimDirection(ctx)
	Effects.burst(ctx.root.Position, 3, Color3.fromRGB(120, 220, 255))
	launch(ctx.player, direction * def.Speed, def.Duration, def.Speed * def.Duration + 5)
	return true
end

-- Jump (Jet Boots): an upward boost that keeps your sideways speed (capped
-- at a bit over walking, so it can't be used to fling yourself).
function handlers.Jump(ctx, def)
	local state = ctx.state
	local now = os.clock()
	local ok, left = Rules.spendFuel(currentFuel(state, now), def.FuelCost)
	if not ok then
		return false
	end
	state.fuel = left
	publishFuel(ctx.player, state, now)
	local sideways = flat(ctx.root.AssemblyLinearVelocity)
	local maxSideways = math.max(ctx.humanoid.WalkSpeed, Config.FighterWalkSpeed) * 1.25
	if sideways.Magnitude > maxSideways then
		sideways = sideways.Unit * maxSideways
	end
	Effects.burst(ctx.root.Position - Vector3.new(0, 2.5, 0), 2.5, Color3.fromRGB(255, 160, 60))
	-- No movement-check excuse: the check only measures sideways movement,
	-- and the sideways speed is capped below what it allows.
	launch(ctx.player, sideways + Vector3.new(0, def.Boost, 0), 0, 0)
	return true
end

-- Flash (Flash Camera): blinds the boss if it's in range, roughly where
-- you're aiming, and nothing blocks the view.
function handlers.Flash(ctx, def)
	local boss = Combat.bossPlayer
	if not boss then
		return false
	end
	local bossCharacter, _, bossRoot = Combat.aliveCharacter(boss)
	local head = ctx.character:FindFirstChild("Head")
	if not (bossCharacter and bossRoot and head and head:IsA("BasePart")) then
		return false
	end
	local origin = head.Position
	local toBoss = bossRoot.Position - origin
	if toBoss.Magnitude > def.Range or toBoss.Magnitude < 0.1 then
		return false
	end
	-- Pointed at the boss? (within about 35 degrees of the aim)
	local toAim = if ctx.aim then ctx.aim - origin else Vector3.zero
	if toAim.Magnitude < 0.1 or toAim.Unit:Dot(toBoss.Unit) < 0.8 then
		return false
	end
	-- Line of sight: the first thing the ray hits must be part of the boss.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ctx.character, folder("GadgetWalls"), folder("GadgetDecoys") }
	local result = workspace:Raycast(origin, toBoss.Unit * (toBoss.Magnitude + 5), params)
	if not (result and result.Instance:IsDescendantOf(bossCharacter)) then
		return false
	end
	local now = os.clock()
	if not Rules.canBlind(now, blindedUntil, blindImmuneUntil) then
		return false -- already blinded, or just was
	end
	blindedUntil = now + def.BlindTime
	blindImmuneUntil = blindedUntil + Config.Gadgets.BlindImmunity
	boss:SetAttribute("BlindedUntil", workspace:GetServerTimeNow() + def.BlindTime)
	Effects.burst(origin + toBoss.Unit * 2, 2, Color3.new(1, 1, 1))
	return true
end

-- Decoy: a copy of the player that walks forward, takes hits and fools
-- the boss. It's on the Players side (DummyTeam), so the boss and its
-- minions can hit it, but it pays the boss nothing (see Combat.damage).
function handlers.Decoy(ctx, def)
	local state = ctx.state
	local ok, model = pcall(function()
		local description = ctx.humanoid:GetAppliedDescription()
		return Players:CreateHumanoidModelFromDescription(description, ctx.humanoid.RigType)
	end)
	if not ok then
		warn("Couldn't create a decoy:", model)
		return false
	end
	-- Creating the model waits a moment: is the player still in the fight?
	local character, _, root = stillGoing(ctx.player, state)
	if not (character and root) then
		model:Destroy()
		return false
	end
	if state.decoy then
		state.decoy:Destroy() -- one decoy each
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local decoyRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model.Name = "Decoy"
	model:SetAttribute("Decoy", true)
	model:SetAttribute("DummyTeam", "Players")
	humanoid.DisplayName = ctx.player.DisplayName -- same name tag as you
	humanoid.MaxHealth = def.Health
	humanoid.Health = def.Health
	humanoid.WalkSpeed = def.WalkSpeed
	local direction = aimDirection(ctx)
	local start = root.Position + direction * 3
	model:PivotTo(CFrame.lookAt(start, start + direction))
	model.Parent = folder("GadgetDecoys")
	pcall(function()
		decoyRoot:SetNetworkOwner(nil) -- the server walks it
	end)
	humanoid:MoveTo(start + direction * def.WalkSpeed * def.Lifetime)
	state.decoy = model
	-- Its Animate script can't run on a server-owned model, so play the
	-- walk animation from here; otherwise it glides and gives itself away.
	pcall(function()
		local animate = model:FindFirstChild("Animate")
		local walk = animate and animate:FindFirstChild("walk")
		local animation = walk and walk:FindFirstChildOfClass("Animation")
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animation and animator then
			local track = animator:LoadAnimation(animation)
			track.Looped = true
			track:Play()
			humanoid.MoveToFinished:Connect(function()
				track:Stop()
			end)
		end
	end)

	humanoid.Died:Connect(function()
		Effects.burst(decoyRoot.Position, 4, Color3.fromRGB(200, 200, 200))
		task.wait(1)
		model:Destroy()
	end)
	Debris:AddItem(model, def.Lifetime)
	return true
end

-- Wall (Shield Wall): a see-through panel in front of you. It's in
-- Workspace.GadgetWalls, which fighters' shots ignore (Combat) but the
-- boss's shots hit. Nobody bumps into it (CanCollide off).
function handlers.Wall(ctx, def)
	local state = ctx.state
	local direction = aimDirection(ctx)
	local spot = ctx.root.Position + direction * 6
	local ground = Effects.groundAt(spot)
	if not ground then
		return false -- over the void
	end
	if state.wall then
		state.wall:Destroy() -- one wall each
	end
	local center = ground + Vector3.new(0, def.Height / 2, 0)
	local wall = Instance.new("Part")
	wall.Name = "ShieldWall"
	wall.Anchored = true
	wall.CanCollide = false
	wall.CanTouch = false
	wall.CanQuery = true -- raycasts (shots) hit it
	wall.CastShadow = false
	wall.Material = Enum.Material.ForceField
	wall.Color = def.Color
	wall.Transparency = 0.3
	wall.Size = Vector3.new(def.Width, def.Height, 1)
	wall.CFrame = CFrame.lookAt(center, center + direction)
	wall.Parent = folder("GadgetWalls")
	state.wall = wall
	Debris:AddItem(wall, def.Lifetime)
	return true
end

-- FakeDeath has no handler that runs on a key press (it's passive), but it
-- needs one here so the Kind counts as handled.
function handlers.FakeDeath(_ctx, _def)
	return false
end

-- Called by Combat.damage when a hit would kill a player.
local function onLethalHit(victim: Player, humanoid: Humanoid, amount: number): boolean
	local state = states[victim]
	if not (state and state.def.Kind == "FakeDeath") then
		return false
	end
	local character = humanoid.Parent :: Model?
	if character ~= state.character then
		return false
	end
	if not Rules.fakeDeathSaves(humanoid.Health, amount, state.fakeDeathReady) then
		return false
	end
	local def = state.def
	state.fakeDeathReady = false
	victim:SetAttribute("FakeDeathReady", false)
	humanoid.Health = math.min(def.Health, humanoid.MaxHealth)

	-- Unhurtable for a moment (Combat.damage skips anyone with a ForceField).
	local shield = Instance.new("ForceField")
	shield.Name = "FakeDeathShield"
	shield.Visible = false
	shield.Parent = character
	Debris:AddItem(shield, def.HideTime)

	-- Fade out, then back in.
	local faded: { [Instance]: number } = {}
	for _, part in (character :: Model):GetDescendants() do
		if (part:IsA("BasePart") or part:IsA("Decal")) and part.Transparency < 1 then
			faded[part] = part.Transparency
			part.Transparency = 0.85
		end
	end
	task.delay(def.HideTime, function()
		for part, transparency in faded do
			-- Only parts still faded: something else may have changed them since.
			if part.Parent and math.abs((part :: any).Transparency - 0.85) < 0.01 then -- (stored as a float: not exactly 0.85)
				(part :: any).Transparency = transparency
			end
		end
	end)

	-- Fool the boss: the kill feed and its hit marker say it was a kill.
	local boss = Combat.bossPlayer
	local root = (character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
	if boss then
		Remotes.KillFeed:FireAllClients(boss.DisplayName, victim.DisplayName, true)
		if root and Combat.isRealPlayer(boss) then
			Remotes.HitConfirm:FireClient(boss, root.Position + Vector3.new(0, 3, 0), math.ceil(amount), true, false)
		end
	end
	return true
end

local function onUseGadget(player: Player, action: unknown, aim: unknown, move: unknown)
	local state = states[player]
	if not state then
		return
	end
	if action == "Stop" then
		state.healing = false -- releasing the key is always allowed (it only stops healing)
		return
	end
	if action ~= "Start" or state.busy then
		return
	end
	if not Rules.throttle(lastRequest, player, os.clock(), REQUEST_COOLDOWN) then
		return -- asking too fast
	end
	local character, humanoid, root = stillGoing(player, state)
	if not (character and humanoid and root) then
		return
	end
	local handler = handlers[state.def.Kind]
	if not handler then
		warn(`Gadget {state.id} has unknown Kind "{state.def.Kind}"`)
		return
	end
	local now = os.clock()
	local noCooldowns = DevMode.flags.NoCooldowns
	if not noCooldowns and now < state.readyAt then
		return
	end

	local ctx: Context = {
		player = player,
		state = state,
		character = character,
		humanoid = humanoid,
		root = root,
		aim = if Rules.isPosition(aim) then aim :: Vector3 else nil,
		move = Rules.flatDirection(move),
	}
	state.busy = true
	local ok, used = pcall(handler, ctx, state.def)
	state.busy = false
	if not ok then
		warn(`Gadget {state.id} failed:`, used)
		return
	end
	if used and states[player] == state then
		local cooldown = if noCooldowns then 0 else state.def.Cooldown
		state.readyAt = os.clock() + cooldown
		player:SetAttribute("GadgetReadyAt", workspace:GetServerTimeNow() + cooldown)
		if state.def.Sound then
			Effects.sound(state.def.Sound, root.Position)
		end
	end
end

local function clearAttributes(player: Player)
	player:SetAttribute("ActiveGadget", "")
	player:SetAttribute("GadgetReadyAt", 0)
	player:SetAttribute("GadgetFuel", nil)
	player:SetAttribute("FakeDeathReady", nil)
end

local function forget(player: Player)
	local state = states[player]
	if state then
		state.healing = false
		if state.decoy then
			state.decoy:Destroy()
		end
		if state.wall then
			state.wall:Destroy()
		end
	end
	states[player] = nil
	lastRequest[player] = nil
end

-- Puts gadget `id` in the fighter's slot with full fuel and a fresh Fake
-- Death. Shared by setUp (their saved choice) and devGive (dev panel).
local function install(player: Player, id: string): boolean
	forget(player)
	clearAttributes(player)
	local character = player.Character
	if not character then
		return false
	end
	local def = GadgetDefs[id]
	local now = os.clock()
	states[player] = {
		id = id,
		def = def,
		character = character,
		readyAt = 0,
		fuel = def.MaxFuel or 0,
		fuelAt = now,
		fakeDeathReady = def.Kind == "FakeDeath",
		healing = false,
		healToken = 0,
		busy = false,
	}
	player:SetAttribute("ActiveGadget", id)
	if def.MaxFuel then
		player:SetAttribute("GadgetFuel", 1)
	end
	if def.Kind == "FakeDeath" then
		player:SetAttribute("FakeDeathReady", true)
	end
	return true
end

-- Called by the round manager once a fighter has spawned for a round:
-- gives them their equipped gadget with full fuel and a fresh Fake Death.
function Gadgets.setUp(player: Player)
	forget(player)
	clearAttributes(player)
	local id = PlayerData.getGadget(player)
	if id then
		install(player, id)
	end
end

-- Dev panel only (DevLoadout.luau checks who may call these, and that `id`
-- is a real gadget). The gadget lasts for this character only: it never
-- touches ownership or the save, so the next round uses the saved choice.
function Gadgets.devGive(player: Player, id: string): boolean
	return install(player, id)
end

function Gadgets.devResetCooldown(player: Player): boolean
	local state = states[player]
	if not state then
		return false
	end
	state.readyAt = 0
	player:SetAttribute("GadgetReadyAt", 0)
	return true
end

function Gadgets.devRefillFuel(player: Player): boolean
	local state = states[player]
	if not state or not state.def.MaxFuel then
		return false
	end
	state.fuel = state.def.MaxFuel
	state.fuelAt = os.clock()
	player:SetAttribute("GadgetFuel", 1)
	return true
end

-- Called by the round manager when a round ends: removes every gadget,
-- decoy, wall and blind.
function Gadgets.clear()
	for _, player in Players:GetPlayers() do
		forget(player)
		clearAttributes(player)
		player:SetAttribute("BlindedUntil", nil)
	end
	table.clear(states)
	blindedUntil, blindImmuneUntil = 0, 0
	folder("GadgetDecoys"):ClearAllChildren()
	folder("GadgetWalls"):ClearAllChildren()
end

function Gadgets.start()
	table.insert(Combat.lethalHitHandlers, onLethalHit)
	Remotes.UseGadget.OnServerEvent:Connect(onUseGadget)
	Players.PlayerRemoving:Connect(forget)

	-- Recharging fuel shows on the client's gadget meter.
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			for player, state in states do
				publishFuel(player, state, now)
			end
		end
	end)
end

return Gadgets
