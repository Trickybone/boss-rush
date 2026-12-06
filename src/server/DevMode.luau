-- Dev mode: testing tools for the game's developers, used from the DEV
-- panel (src/client/DevPanel.luau).
--
-- Who counts as a dev is decided here on the server (Config.Dev), never by
-- the client: anyone else's dev requests are refused. Devs get the player
-- attribute IsDev = true, which is what shows them the panel.
--
-- Shared state (ReplicatedStorage attributes, for the panel and the
-- "DEV MODE" label): DevNoCooldowns, DevSolo, DevShortTimers, DevBossType
-- ("" = random), DevBossUserId (0 = random), DevArena (arena Model name,
-- "" = players vote), DevSoloNpc ("" = solo means you're the boss vs
-- dummies, "Boss" or "Dummy" = you're a fighter against that NPC, see
-- DevNpc.luau). Per player: DevGod.
--
-- The round manager reads DevMode.flags / startNow / endRequest and adds
-- its own commands to DevMode.actions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local PlayerData = require(script.Parent.PlayerData)
local Arenas = require(script.Parent.Arenas)
local Rules = require(Shared.Rules)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local DevMode = {}

DevMode.flags = {
	NoCooldowns = false,
	Solo = false,
	ShortTimers = false,
}
DevMode.bossType = "" -- boss module name, "" = random
DevMode.bossUserId = 0 -- who plays the boss, 0 = random
DevMode.arenaId = "" -- arena Model name (ServerStorage.Arenas or Workspace.Arenas), "" = players vote
DevMode.soloNpc = "" -- solo opponent: "", "Boss" or "Dummy" (Rules.SOLO_NPC_KINDS)
DevMode.startNow = false -- skip the rest of the intermission
DevMode.endRequest = nil :: string? -- "PlayersWin" / "BossWins"
DevMode.keepDummies = false -- respawn dead solo dummies

-- Commands other modules add: name -> function(player, arg) -> message
DevMode.actions = {} :: { [string]: (Player, any) -> string? }

function DevMode.isDev(player: Player): boolean
	if Config.Dev.AllowInStudio and RunService:IsStudio() then
		return true
	end
	return table.find(Config.Dev.UserIds, player.UserId) ~= nil
end

local function publish()
	ReplicatedStorage:SetAttribute("DevNoCooldowns", DevMode.flags.NoCooldowns)
	ReplicatedStorage:SetAttribute("DevSolo", DevMode.flags.Solo)
	ReplicatedStorage:SetAttribute("DevShortTimers", DevMode.flags.ShortTimers)
	ReplicatedStorage:SetAttribute("DevBossType", DevMode.bossType)
	ReplicatedStorage:SetAttribute("DevBossUserId", DevMode.bossUserId)
	ReplicatedStorage:SetAttribute("DevArena", DevMode.arenaId)
	ReplicatedStorage:SetAttribute("DevSoloNpc", DevMode.soloNpc)
end

local function onOff(value: boolean): string
	return if value then "ON" else "OFF"
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Training dummies -------------------------------------------------------

local function dummyFolder(): Folder
	local folder = workspace:FindFirstChild("DevDummies")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DevDummies"
		folder.Parent = workspace
	end
	return folder :: Folder
end

-- Spawns a standing dummy that counts as being on team `teamName`, so
-- players on any other team can hurt it (see Combat.damage). With
-- `respawn`, it comes back after dying while keepDummies is on.
function DevMode.spawnDummy(position: Vector3, teamName: string, respawn: boolean?)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok then
		warn("Couldn't create a training dummy:", model)
		return
	end
	model.Name = "Training Dummy"
	model:SetAttribute("DevDummy", true)
	model:SetAttribute("DummyTeam", teamName)

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = Config.Dev.DummyHealth
	humanoid.Health = Config.Dev.DummyHealth
	humanoid.WalkSpeed = 0
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	model:PivotTo(CFrame.new(position + Vector3.new(0, 4, 0)))
	model.Parent = dummyFolder()

	humanoid.Died:Connect(function()
		task.wait(3)
		model:Destroy()
		if respawn and DevMode.keepDummies then
			DevMode.spawnDummy(position, teamName, true)
		end
	end)
end

function DevMode.clearDummies()
	DevMode.keepDummies = false
	dummyFolder():ClearAllChildren()
end

-- Commands ----------------------------------------------------------------

local commands: { [string]: (Player, any) -> string? } = {}

function commands.ToggleNoCooldowns()
	DevMode.flags.NoCooldowns = not DevMode.flags.NoCooldowns
	publish()
	return `No cooldowns: {onOff(DevMode.flags.NoCooldowns)}`
end

function commands.ToggleSolo()
	DevMode.flags.Solo = not DevMode.flags.Solo
	if not DevMode.flags.Solo then
		DevMode.soloNpc = ""
	end
	publish()
	local hint = ""
	if DevMode.flags.Solo then
		hint = if DevMode.soloNpc == "" then " (you'll be the boss vs training dummies)" else " (you'll be a fighter vs the NPC)"
	end
	return `Solo mode: {onOff(DevMode.flags.Solo)}{hint}`
end

-- Solo opponent: none (you're the boss vs dummies) -> NPC boss -> attacking
-- dummy. An NPC opponent turns solo mode on, since it needs only one player.
-- No argument: the server does the cycling, so there's nothing to forge.
function commands.CycleSoloNpc()
	DevMode.soloNpc = Rules.nextSoloNpc(DevMode.soloNpc)
	if DevMode.soloNpc ~= "" then
		DevMode.flags.Solo = true
	end
	publish()
	if DevMode.soloNpc == "Boss" then
		return "Solo opponent: NPC boss (you're a fighter; the boss comes from Next boss)."
	elseif DevMode.soloNpc == "Dummy" then
		return "Solo opponent: attacking dummy (you're a fighter)."
	end
	return "Solo opponent: none (solo = you're the boss vs training dummies)."
end

function commands.ToggleShortTimers()
	DevMode.flags.ShortTimers = not DevMode.flags.ShortTimers
	publish()
	return `Short timers: {onOff(DevMode.flags.ShortTimers)}`
end

function commands.ToggleGod(player)
	local on = not player:GetAttribute("DevGod")
	player:SetAttribute("DevGod", on)
	return `God mode: {onOff(on)}`
end

function commands.Heal(player)
	local humanoid = humanoidOf(player)
	if not humanoid or humanoid.Health <= 0 then
		return "You need to be alive to heal."
	end
	if player:GetAttribute("Downed") then
		return "You're downed: a teammate has to revive you."
	end
	humanoid.Health = humanoid.MaxHealth
	return "Healed to full."
end

function commands.GivePoints(player)
	PlayerData.addPoints(player, 1000)
	return "+1000 points."
end

-- Progression testing.
function commands.GiveExp(player)
	return PlayerData.devAddExp(player, 500)
end

function commands.NextDay(player)
	return PlayerData.devNextDay(player)
end

-- A boss win for the boss picked in "Next boss" (or a random one).
function commands.AddBossWin(player)
	local folder = Shared.Bosses
	local bossId = DevMode.bossType
	if bossId == "" then
		local modules = folder:GetChildren()
		bossId = modules[math.random(1, #modules)].Name
	end
	return PlayerData.devAddBossWin(player, bossId)
end

function commands.StartNow()
	local state = ReplicatedStorage:GetAttribute("RoundState")
	if state ~= "Waiting" and state ~= "Intermission" then
		return "A round is already running."
	end
	local needed = if DevMode.flags.Solo then 1 else Config.MinPlayers
	if #Players:GetPlayers() < needed then
		return `Need {needed} players. Turn on Solo mode to play alone.`
	end
	DevMode.startNow = true
	return "Starting the match..."
end

function commands.CycleBossType()
	local ids = { "" }
	for _, module in Shared.Bosses:GetChildren() do
		if module:IsA("ModuleScript") then
			table.insert(ids, module.Name)
		end
	end
	local index = table.find(ids, DevMode.bossType) or 1
	DevMode.bossType = ids[index % #ids + 1]
	publish()
	return `Next boss: {if DevMode.bossType == "" then "Random" else DevMode.bossType}`
end

function commands.CycleBossPlayer()
	local ids = { 0 }
	for _, p in Players:GetPlayers() do
		table.insert(ids, p.UserId)
	end
	local index = table.find(ids, DevMode.bossUserId) or 1
	DevMode.bossUserId = ids[index % #ids + 1]
	publish()
	local chosen = Players:GetPlayerByUserId(DevMode.bossUserId)
	return `Boss player: {if chosen then chosen.DisplayName else "Random"}`
end

function commands.CycleArena()
	-- "" (players vote) first, then the arenas in vote-screen order.
	local ids = { "" }
	for _, arena in Arenas.find() do
		table.insert(ids, arena.id)
	end
	local index = table.find(ids, DevMode.arenaId) or 1
	DevMode.arenaId = ids[index % #ids + 1]
	publish()
	if #ids == 1 then
		return "No valid arenas in ServerStorage.Arenas or Workspace.Arenas: rounds use Workspace.Spawns."
	end
	return `Next arena: {if DevMode.arenaId == "" then "Vote" else DevMode.arenaId}`
end

function commands.EndRound(_player, winner)
	if winner ~= "PlayersWin" and winner ~= "BossWins" then
		return "Bad winner."
	end
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return "No round is running."
	end
	DevMode.endRequest = winner
	return "Ending the round..."
end

function commands.SpawnDummy(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return "You need to be alive to spawn a dummy."
	end
	-- An enemy of whatever team you're on.
	local teamName = if player.Team and player.Team.Name == "Boss" then "Players" else "Boss"
	DevMode.spawnDummy(root.Position + root.CFrame.LookVector * 12, teamName)
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return "Dummy spawned. (Nothing takes damage until a round starts.)"
	end
	return "Dummy spawned."
end

-- When each dev last sent a command (rate limit: the panel sends one at a time).
local lastCommandAt: { [Player]: number } = {}
local COMMAND_INTERVAL = 0.15

local function onDevCommand(player: Player, command: unknown, arg: unknown): string
	if not DevMode.isDev(player) then
		return "Dev mode isn't allowed for you."
	end
	if not Rules.throttle(lastCommandAt, player, os.clock(), COMMAND_INTERVAL) then
		return "Slow down."
	end
	if typeof(command) ~= "string" then
		return "Bad command."
	end
	local handler = commands[command] or DevMode.actions[command]
	if not handler then
		return `Unknown command {command}.`
	end
	local ok, result = pcall(handler, player, arg)
	if not ok then
		warn("Dev command failed:", command, result)
		return `Error: {result}`
	end
	return result or "Done."
end

function DevMode.start()
	publish()
	local function markDev(player: Player)
		player:SetAttribute("IsDev", DevMode.isDev(player))
	end
	Players.PlayerAdded:Connect(markDev)
	for _, player in Players:GetPlayers() do
		markDev(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastCommandAt[player] = nil
	end)
	Remotes.DevCommand.OnServerInvoke = onDevCommand
end

return DevMode
