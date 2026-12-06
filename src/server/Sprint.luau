-- Sprint for fighters. The client only asks "I want to sprint / stop"
-- (SetSprint); the server decides:
--   * only a living fighter, only in an active round (so never during the
--     countdown), never while downed, never the boss
--   * stamina lives here (Config.Movement), so it can't be cheated
--   * firing a weapon stops sprint for SprintFireLock seconds
--
-- Speed goes through Buffs.refresh (the one writer of WalkSpeed), so Last
-- Human, Move Speed and the freeze / downed rules stack with sprint.
-- Published for other scripts:
--   player attribute SprintStamina (0..1, HUD), character attribute
--   Sprinting (bool, animations), humanoid attribute TargetSpeed (the
--   server's WalkSpeed; the client eases its own speed toward it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local Buffs = require(script.Parent.Buffs)

local Sprint = {}

local REQUEST_COOLDOWN = 0.1 -- seconds between accepted requests per player
local TICK = 0.1
local MOVING_SPEED = 4 -- studs/second sideways that counts as moving

type State = {
	stamina: number,
	wants: boolean,
	exhausted: boolean,
	fireLockUntil: number,
	sprinting: boolean,
}

local states: { [Player]: State } = {}
local lastRequest: { [Player]: number } = {}

local function newState(): State
	return {
		stamina = Config.Movement.SprintMax,
		wants = false,
		exhausted = false,
		fireLockUntil = 0,
		sprinting = false,
	}
end

local function stateFor(player: Player): State
	local state = states[player]
	if not state then
		state = newState()
		states[player] = state
	end
	return state
end

-- Is this player allowed to sprint at all right now?
local function eligible(player: Player): boolean
	return ReplicatedStorage:GetAttribute("RoundState") == "Active"
		and Combat.enabled
		and player.Team ~= nil
		and player.Team.Name == "Players"
		and player ~= Combat.bossPlayer
		and not player:GetAttribute("Downed")
		and Combat.aliveCharacter(player) ~= nil
end

local function setSprinting(player: Player, state: State, sprinting: boolean)
	if state.sprinting == sprinting then
		return
	end
	state.sprinting = sprinting
	Buffs.sprinting[player] = if sprinting then true else nil
	Buffs.refresh(player) -- the one place WalkSpeed is written
	if player.Character then
		player.Character:SetAttribute("Sprinting", if sprinting then true else nil)
	end
end

local function tick(dt: number)
	local now = os.clock()
	for player, state in states do
		local ok = eligible(player)
		if not ok then
			state.wants = false
			state.exhausted = false
			state.stamina = Config.Movement.SprintMax
			setSprinting(player, state, false)
		else
			local _, _, root = Combat.aliveCharacter(player)
			local velocity = root.AssemblyLinearVelocity
			local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > MOVING_SPEED
			local allowed = Rules.sprintAllowed(state.stamina, state.exhausted, now, state.fireLockUntil)
			-- A sprint already going only needs stamina left, not a restart rest.
			if state.sprinting and state.stamina > 0 and now >= state.fireLockUntil then
				allowed = true
			end
			local sprinting = state.wants and allowed and moving
			state.stamina = Rules.sprintStamina(state.stamina, dt, sprinting)
			if state.stamina <= 0 then
				state.exhausted = true
				sprinting = false
			elseif state.exhausted and state.stamina > Config.Movement.SprintRestart then
				state.exhausted = false
			end
			setSprinting(player, state, sprinting)
		end
		-- Rounded so the attribute only changes when the bar visibly would.
		local fraction = math.floor(state.stamina / Config.Movement.SprintMax * 100 + 0.5) / 100
		if player:GetAttribute("SprintStamina") ~= fraction then
			player:SetAttribute("SprintStamina", fraction)
		end
	end
end

local function onSetSprint(player: Player, wants: unknown)
	if typeof(wants) ~= "boolean" then
		return
	end
	-- Stopping is never throttled, so a quick tap can't leave sprint stuck on.
	if wants and not Rules.throttle(lastRequest, player, os.clock(), REQUEST_COOLDOWN) then
		return
	end
	-- Stopping is always fine; starting is checked every tick too.
	stateFor(player).wants = wants and eligible(player)
end

-- Publishes the server's WalkSpeed so the client can ease toward it.
local function publishSpeed(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid:SetAttribute("TargetSpeed", humanoid.WalkSpeed)
	humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		humanoid:SetAttribute("TargetSpeed", humanoid.WalkSpeed)
	end)
end

function Sprint.start()
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSprint").OnServerEvent:Connect(onSetSprint)

	-- Firing cancels sprint briefly.
	table.insert(Combat.firedHandlers, function(player: Player)
		local state = states[player]
		if state then
			state.fireLockUntil = os.clock() + Config.Movement.SprintFireLock
			setSprinting(player, state, false)
		end
	end)

	local function onPlayer(player: Player)
		states[player] = newState()
		player:SetAttribute("SprintStamina", 1)
		player.CharacterAdded:Connect(function(character)
			local state = states[player]
			if state then
				state.wants = false
				state.sprinting = false
				state.stamina = Config.Movement.SprintMax
				state.exhausted = false
			end
			Buffs.sprinting[player] = nil
			task.spawn(publishSpeed, character)
		end)
		if player.Character then
			task.spawn(publishSpeed, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		lastRequest[player] = nil
		Buffs.sprinting[player] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= TICK then
			tick(elapsed)
			elapsed = 0
		end
	end)
end

return Sprint
