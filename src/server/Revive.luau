-- Revives: a fighter who takes a lethal hit is "downed" instead of dying.
-- They drop to 1 health, can't move or shoot, and can't be hit again. A
-- teammate who holds E next to them (a ProximityPrompt, so it also works
-- on phones and controllers) brings them back. After
-- Config.Rounds.ReviveWindow seconds without help, they die for real.
--
-- Shared through attributes:
--   player.Downed       true while downed (also set on the character)
--   player.BleedOutAt   workspace:GetServerTimeNow() when they'll die
--
-- The downing hit counts as a takedown for the attacker (kill feed and
-- kill points), once per victim per round, so reviving someone over and
-- over can't farm kills.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local Buffs = require(script.Parent.Buffs)
local MovementCheck = require(script.Parent.MovementCheck)
local CosmeticEffects = require(script.Parent.CosmeticEffects)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Revive = {}

local PROMPT_NAME = "RevivePrompt"

-- `pin`: where they went down. Characters move on their own player's
-- device, so the server keeps a downed one in place itself.
type DownedInfo = { character: Model, prompt: ProximityPrompt, pin: Vector3 }

-- How far (sideways) a downed character may drift before being put back.
local PIN_SLACK = 3

local downed: { [Player]: DownedInfo } = {}
-- Victims someone already got a takedown on this round.
local creditedVictims: { [Player]: boolean } = {}

local function setDownedAttributes(player: Player, character: Model?, value: boolean, bleedOutAt: number?)
	player:SetAttribute("Downed", if value then true else nil)
	player:SetAttribute("BleedOutAt", bleedOutAt)
	if character then
		character:SetAttribute("Downed", if value then true else nil)
	end
end

-- Takes the player out of the downed state (revived, died or round over).
local function clearDowned(player: Player)
	local info = downed[player]
	downed[player] = nil
	if info then
		info.prompt:Destroy()
		setDownedAttributes(player, info.character, false)
	else
		setDownedAttributes(player, player.Character, false)
	end
end

-- Gives the attacker who downed `victim` their takedown.
local function creditTakedown(victim: Player, humanoid: Humanoid)
	local attacker = Combat.lastAttacker[victim]
	if not (attacker and attacker.Parent) or creditedVictims[victim] then
		return
	end
	creditedVictims[victim] = true
	local stats = Combat.stats[attacker]
	if not stats then
		stats = { Damage = 0, Healing = 0, Kills = 0 }
		Combat.stats[attacker] = stats
	end
	stats.Kills += 1
	stats.Damage += math.max(0, humanoid.Health - 1)
	attacker:SetAttribute("RoundDamage", math.floor(stats.Damage)) -- damage meter, spectators
	Remotes.KillFeed:FireAllClients(attacker.DisplayName, victim.DisplayName, attacker == Combat.bossPlayer)
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		-- The attacker's kill effect (looks only), same as a kill in Combat.
		if Combat.isRealPlayer(attacker) then -- a dev NPC boss has no client
			CosmeticEffects.killEffect(attacker, root.Position)
			Remotes.HitConfirm:FireClient(attacker, root.Position + Vector3.new(0, 3, 0), math.ceil(humanoid.Health), true, false)
		end
	end
end

local function revive(player: Player, info: DownedInfo, rescuer: Player)
	clearDowned(player)
	local _, humanoid = Combat.aliveCharacter(player)
	if humanoid then
		humanoid.Health = math.max(1, humanoid.MaxHealth * Config.Rounds.ReviveHealth)
		-- Their weapon was put away when they went down: take it out again.
		local tool = player.Backpack:FindFirstChildOfClass("Tool")
		if tool then
			humanoid:EquipTool(tool)
		end
		-- A moment of protection so they aren't downed again instantly.
		local shield = Instance.new("ForceField")
		shield.Visible = false
		shield.Parent = info.character
		task.delay(1.5, function()
			shield:Destroy()
		end)
	end
	Buffs.refresh(player)
	Remotes.Announce:FireClient(player, `{rescuer.DisplayName} revived you!`)
	Remotes.Announce:FireClient(rescuer, `You revived {player.DisplayName}!`)
end

-- Is `rescuer` allowed to revive `player` right now? Checked on the
-- server when the hold starts, all through it, and when it finishes
-- (never trust that the client should have been able to see it). The
-- rescuer's position is the last one the movement check approved, so
-- teleporting next to the downed player for a moment doesn't count.
-- `checkRange` false skips the distance check (used when the hold starts:
-- the approved position can lag half a second behind someone walking up).
local function canRevive(rescuer: Player, player: Player, info: DownedInfo, checkRange: boolean): boolean
	if rescuer == player or rescuer.Team ~= player.Team or not Combat.enabled then
		return false
	end
	if not (rescuer.Team and rescuer.Team.Name == "Players") or rescuer:GetAttribute("Downed") then
		return false
	end
	if not Combat.aliveCharacter(rescuer) then
		return false
	end
	if not checkRange then
		return true
	end
	local rescuerPosition = MovementCheck.trustedPosition(rescuer)
	if not rescuerPosition then
		return false
	end
	-- A little extra over the prompt's own distance, for lag.
	return (rescuerPosition - info.pin).Magnitude <= Config.Rounds.ReviveDistance + 4
end

-- The lethal-hit handler (see Combat.lethalHitHandlers): downs fighters
-- instead of killing them. Returns true when it did.
local function onLethalHit(victim: Player, humanoid: Humanoid, _amount: number): boolean
	local rules = Config.Rounds
	if not rules.Revives or not Combat.enabled or downed[victim] then
		return false
	end
	if not (victim.Team and victim.Team.Name == "Players") then
		return false -- only fighters can be downed; the boss just dies
	end
	local character = humanoid.Parent :: Model?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and root) then
		return false
	end

	creditTakedown(victim, humanoid)
	Buffs.baseSpeed(humanoid) -- remember the real speed before setting it to 0
	humanoid.Health = 1
	humanoid:UnequipTools()

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Revive"
	prompt.ObjectText = victim.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = rules.ReviveHoldTime
	prompt.MaxActivationDistance = rules.ReviveDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = root

	local info: DownedInfo = { character = character, prompt = prompt, pin = root.Position }
	downed[victim] = info
	local bleedOutAt = workspace:GetServerTimeNow() + rules.ReviveWindow
	setDownedAttributes(victim, character, true, bleedOutAt)
	Buffs.refresh(victim) -- WalkSpeed 0 while downed

	-- The hold is timed on the server too: an exploit can fire Triggered
	-- straight away, without holding. Walking away cancels the hold.
	local holdStarted: { [Player]: number } = {}
	prompt.PromptButtonHoldBegan:Connect(function(rescuer: Player)
		if downed[victim] ~= info or not canRevive(rescuer, victim, info, false) then
			return
		end
		local started = os.clock()
		holdStarted[rescuer] = started
		task.spawn(function()
			task.wait(0.6) -- let the approved position catch up first
			while holdStarted[rescuer] == started and downed[victim] == info do
				if not canRevive(rescuer, victim, info, true) then
					holdStarted[rescuer] = nil
				end
				task.wait(0.25)
			end
		end)
	end)
	prompt.PromptButtonHoldEnded:Connect(function(rescuer: Player)
		-- Triggered fires just before HoldEnded, so this can't cancel a
		-- finished hold; it stops a let-go hold from counting later.
		holdStarted[rescuer] = nil
	end)
	prompt.Triggered:Connect(function(rescuer: Player)
		local started = holdStarted[rescuer]
		holdStarted[rescuer] = nil
		if not Rules.heldLongEnough(started, os.clock(), rules.ReviveHoldTime) then
			return -- didn't really hold E
		end
		if downed[victim] == info and canRevive(rescuer, victim, info, true) then
			revive(victim, info, rescuer)
		end
	end)

	-- Keep the downed character where it fell.
	task.spawn(function()
		while downed[victim] == info do
			task.wait(0.25)
			if downed[victim] == info and root.Parent then
				local drift = root.Position - info.pin
				if Vector3.new(drift.X, 0, drift.Z).Magnitude > PIN_SLACK then
					character:PivotTo(character:GetPivot() - Vector3.new(drift.X, 0, drift.Z))
				end
			end
		end
	end)

	-- Died some other way while down (fell off the map, round over).
	humanoid.Died:Once(function()
		if downed[victim] == info then
			clearDowned(victim)
		end
	end)

	-- Bleed out if nobody comes.
	task.delay(rules.ReviveWindow, function()
		-- Only during the fight: once the round is over nobody bleeds out.
		if downed[victim] == info and Combat.enabled then
			clearDowned(victim)
			humanoid.Health = 0
		end
	end)
	return true
end

-- True if the player is downed right now.
function Revive.isDowned(player: Player): boolean
	return downed[player] ~= nil
end

-- Round over: nobody stays downed (they keep 1 health until everyone is
-- respawned). Called by the round manager as soon as the fight ends.
function Revive.clear()
	for player in downed do
		clearDowned(player)
	end
	table.clear(creditedVictims)
	table.clear(Combat.lastAttacker)
end

function Revive.start()
	table.insert(Combat.lethalHitHandlers, onLethalHit)
	Players.PlayerRemoving:Connect(function(player)
		downed[player] = nil
		creditedVictims[player] = nil
	end)
end

return Revive
