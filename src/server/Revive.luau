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
local Combat = require(script.Parent.Combat)
local Buffs = require(script.Parent.Buffs)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Revive = {}

local PROMPT_NAME = "RevivePrompt"

type DownedInfo = { character: Model, prompt: ProximityPrompt }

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
	Remotes.KillFeed:FireAllClients(attacker.DisplayName, victim.DisplayName, attacker == Combat.bossPlayer)
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Remotes.HitConfirm:FireClient(attacker, root.Position + Vector3.new(0, 3, 0), math.ceil(humanoid.Health), true, false)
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
-- server when the prompt finishes (never trust that the client should
-- have been able to see it).
local function canRevive(rescuer: Player, player: Player, info: DownedInfo): boolean
	if rescuer == player or rescuer.Team ~= player.Team or not Combat.enabled then
		return false
	end
	if not (rescuer.Team and rescuer.Team.Name == "Players") or rescuer:GetAttribute("Downed") then
		return false
	end
	local _, _, rescuerRoot = Combat.aliveCharacter(rescuer)
	local root = info.character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (rescuerRoot and root) then
		return false
	end
	-- A little extra over the prompt's own distance, for lag.
	return (rescuerRoot.Position - root.Position).Magnitude <= Config.Rounds.ReviveDistance + 4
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
	local root = character and character:FindFirstChild("HumanoidRootPart")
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

	local info: DownedInfo = { character = character, prompt = prompt }
	downed[victim] = info
	local bleedOutAt = workspace:GetServerTimeNow() + rules.ReviveWindow
	setDownedAttributes(victim, character, true, bleedOutAt)
	Buffs.refresh(victim) -- WalkSpeed 0 while downed

	prompt.Triggered:Connect(function(rescuer: Player)
		if downed[victim] == info and canRevive(rescuer, victim, info) then
			revive(victim, info, rescuer)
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
		if downed[victim] == info then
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

-- Round over: nobody stays downed. Called by the round manager.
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
