-- The round loop: Waiting -> Intermission -> Starting -> Active -> Ended -> ...
--
-- Round state is published as attributes on ReplicatedStorage so every
-- client can read it:
--   RoundState    "Waiting" | "Intermission" | "Starting" | "Active" | "Ended"
--   TimeLeft      seconds left in the current countdown
--   PlayersNeeded Config.MinPlayers
--   BossUserId    UserId of this round's boss (0 when there is none)
--   BossName      the boss's DisplayName
--   BossId        name of the boss's module in Shared.Bosses
--   BossLow       true once the boss drops below Config.BossLowThreshold
--                 (the boss also enrages then: faster, see Config.Rounds)
--   ArenaVoting, ArenaId, ArenaName: see ArenaVote.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Combat = require(script.Parent.Combat)
local BossAbilities = require(script.Parent.BossAbilities)
local PlayerData = require(script.Parent.PlayerData)
local Skills = require(script.Parent.Skills)
local CosmeticEffects = require(script.Parent.CosmeticEffects)
local BossCostume = require(script.Parent.BossCostume)
local Lobby = require(script.Parent.Lobby)
local DevMode = require(script.Parent.DevMode)
local DevNpc = require(script.Parent.DevNpc)
local ArenaVote = require(script.Parent.ArenaVote)
local Arenas = require(script.Parent.Arenas)
local MovementCheck = require(script.Parent.MovementCheck)
local Gadgets = require(script.Parent.Gadgets)
local Queue = require(script.Parent.Queue)
-- Round features (each file explains itself).
local Buffs = require(script.Parent.Buffs)
local RoundStats = require(script.Parent.RoundStats)
local LastHuman = require(script.Parent.LastHuman)
local Revive = require(script.Parent.Revive)
local Hazards = require(script.Parent.Hazards)
local SupplyDrops = require(script.Parent.SupplyDrops)
local Rules = require(Shared.Rules)
local ProgressionRules = require(Shared.ProgressionRules)
local Weapons = require(Shared.Weapons)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local RoundManager = {}

-- Every ModuleScript in Shared/Bosses is a boss definition. Its name is
-- the boss's id (published as the BossId attribute for the client).
local bossDefs = {}
for _, module in Shared.Bosses:GetChildren() do
	if module:IsA("ModuleScript") then
		table.insert(bossDefs, { id = module.Name, def = require(module) })
	end
end
assert(#bossDefs > 0, "No boss definitions found in ReplicatedStorage.Shared.Bosses")

local function makeTeam(name: string, color: string): Team
	local team = Teams:FindFirstChild(name) or Instance.new("Team")
	team.Name = name
	team.TeamColor = BrickColor.new(color)
	team.AutoAssignable = false
	team.Parent = Teams
	return team :: Team
end

local LobbyTeam = makeTeam("Lobby", "Medium stone grey")
local FighterTeam = makeTeam("Players", "Bright blue")
local BossTeam = makeTeam("Boss", "Really red")

local function getState(): string
	return ReplicatedStorage:GetAttribute("RoundState")
end

local function setState(state: string)
	ReplicatedStorage:SetAttribute("RoundState", state)
end

local function setTimeLeft(seconds: number)
	ReplicatedStorage:SetAttribute("TimeLeft", math.max(0, math.ceil(seconds)))
end

local function announce(text: string)
	Remotes.Announce:FireAllClients(text)
end

-- The arena this round is fought in (from the vote): the live copy in
-- Workspace (see Arenas.luau), or nil when the map has no arenas: then the
-- Boss/Players parts in Workspace.Spawns are used, as before arenas existed.
local currentArena: Model? = nil

-- Where the server placed each round character (not read back from the
-- live character, which a client could have moved already). Restored just
-- before the fight starts.
local placedPivots: { [Player]: { character: Model, pivot: CFrame } } = {}

local function spawnPosition(kind: string): Vector3
	if kind == "Lobby" then
		local lobbySpawn = Lobby.spawnPosition()
		if lobbySpawn then
			return lobbySpawn
		end
	end
	local folder = if kind ~= "Lobby" and currentArena then currentArena:FindFirstChild("Spawns") else nil
	folder = folder or workspace:FindFirstChild("Spawns")
	local part = folder and folder:FindFirstChild(kind)
	if part and part:IsA("BasePart") then
		return part.Position
	end
	return Config.SpawnFallbacks[kind]
end

-- Respawns the player and moves them to a spawn. Yields. Returns the new
-- character, or nil if the player left while loading.
local function spawnAt(player: Player, kind: string, spread: number, height: number?): Model?
	player:LoadCharacter()
	local character = player.Character
	if not (player.Parent and character) then
		return nil
	end
	local offset = Vector3.new((math.random() - 0.5) * spread, height or 5, (math.random() - 0.5) * spread)
	local pivot = CFrame.new(spawnPosition(kind) + offset)
	character:PivotTo(pivot)
	if kind ~= "Lobby" then
		placedPivots[player] = { character = character, pivot = pivot }
	end
	return character
end

local function spawnInLobby(player: Player)
	player.Team = LobbyTeam
	if spawnAt(player, "Lobby", Config.PlayerSpawnSpread) then
		Lobby.giveWeapon(player) -- for the practice range
	end
end

local function setUpBoss(player: Player, def, fighterCount: number): boolean
	player.Team = BossTeam
	local character = spawnAt(player, "Boss", 0)
	if not character then
		return false
	end
	-- The costume (if the map has one) goes on at normal size, so it scales with the body.
	BossCostume.dress(character, ReplicatedStorage:GetAttribute("BossId"), player)
	if not character.Parent then
		return false -- the boss left while the costume loaded
	end
	character:ScaleTo(def.Scale)
	local bossPivot = CFrame.new(spawnPosition("Boss") + Vector3.new(0, 5 * def.Scale, 0))
	character:PivotTo(bossPivot)
	placedPivots[player] = { character = character, pivot = bossPivot }

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	local maxHealth = def.BaseHealth + def.HealthPerPlayer * fighterCount
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.WalkSpeed = def.WalkSpeed
	Skills.applyMoveSpeed(player, humanoid) -- Move Speed skill

	local highlight = Instance.new("Highlight")
	highlight.FillColor = def.Color
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = def.Color
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = character
	-- The player's boss skin for this boss, if they bought one (looks only).
	CosmeticEffects.applyBossSkin(player, character, ReplicatedStorage:GetAttribute("BossId"), highlight)

	BossAbilities.reset(player, def)
	local tool = Combat.makeTool(def.Attack.Name, def.Attack.Tip or "")
	tool.Parent = player.Backpack
	humanoid:EquipTool(tool)
	return true
end

local function setUpFighter(player: Player)
	player.Team = FighterTeam
	local character = spawnAt(player, "Players", Config.PlayerSpawnSpread)
	if not character then
		return
	end
	local weaponName = PlayerData.getEquipped(player)
	local tool = Combat.makeWeaponTool(player, weaponName, Weapons[weaponName].Description)
	tool.Parent = player.Backpack
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		Skills.applyMoveSpeed(player, humanoid) -- Move Speed skill
		humanoid:EquipTool(tool)
	end
	Gadgets.setUp(player) -- the Utility slot gadget, with full fuel
end

local lastBoss: Player? = nil

-- Boss queue points (only used when Config.BossQueue is on). Not saved:
-- they start at 0 each time a player joins a server.
local bossQueue: { [Player]: number } = {}

-- Fewest players needed to start (dev solo mode lowers it to 1).
local function minPlayers(): number
	if DevMode.flags.Solo then
		return 1
	end
	return if Queue.active() then Queue.minPlayers() else Config.MinPlayers
end

-- Who can play the next round: everyone, or (when the map has a Queue Box
-- and dev solo mode is off) only the players standing in it.
local function eligiblePlayers(): { Player }
	if Queue.active() and not DevMode.flags.Solo then
		Queue.refresh()
		return Queue.players()
	end
	return Players:GetPlayers()
end

local function intermissionTime(): number
	return if DevMode.flags.ShortTimers then Config.Dev.ShortIntermission else Config.IntermissionTime
end

local function endScreenTime(): number
	return if DevMode.flags.ShortTimers then Config.Dev.ShortEndScreen else Config.EndScreenTime
end

local function pickBoss(candidates: { Player }): Player
	-- Dev mode can choose who plays the boss.
	if DevMode.bossUserId ~= 0 then
		for _, player in candidates do
			if player.UserId == DevMode.bossUserId then
				return player
			end
		end
	end
	-- Random (or by queue points when Config.BossQueue is on), but never
	-- the same person twice in a row. The rule is in Shared/Rules.luau.
	local queue = if Config.BossQueue then bossQueue else nil
	return Rules.pickBoss(candidates, lastBoss, queue, math.random)
end

local function countAliveFighters(fighters: { Player }): number
	local alive = 0
	for _, player in fighters do
		-- Downed players (waiting for a revive) don't count as alive.
		if player.Parent and player.Team == FighterTeam and Combat.aliveCharacter(player) and not player:GetAttribute("Downed") then
			alive += 1
		end
	end
	return alive
end

-- Stops (or restores) everyone's movement for the pre-round countdown.
local function setFrozen(players: { Player }, frozen: boolean)
	for _, player in players do
		local character, humanoid = Combat.aliveCharacter(player)
		if character and humanoid then
			if frozen then
				humanoid:SetAttribute("NormalWalkSpeed", humanoid.WalkSpeed)
				humanoid:SetAttribute("NormalJumpHeight", humanoid.JumpHeight)
				humanoid:SetAttribute("NormalJumpPower", humanoid.JumpPower)
				humanoid.WalkSpeed = 0
				humanoid.JumpHeight = 0
				humanoid.JumpPower = 0
			else
				humanoid.WalkSpeed = humanoid:GetAttribute("NormalWalkSpeed") or Config.FighterWalkSpeed
				humanoid.JumpHeight = humanoid:GetAttribute("NormalJumpHeight") or 7.2
				humanoid.JumpPower = humanoid:GetAttribute("NormalJumpPower") or 50
			end
		end
	end
end

local function runRound()
	local participants = eligiblePlayers()
	if #participants < minPlayers() then
		return
	end
	DevMode.startNow = false
	DevMode.endRequest = nil

	-- Dev solo NPC round (DevMode.soloNpc): every player is a fighter and an
	-- NPC (DevNpc.luau) is the boss. `boss` is then the NPC's stand-in actor,
	-- made below, which Combat and BossAbilities treat like the boss player.
	local npcKind = if DevMode.flags.Solo then DevMode.soloNpc else ""
	local npcRound = npcKind ~= ""
	local boss: any = if npcRound then nil else pickBoss(participants)
	local chosen = bossDefs[math.random(1, #bossDefs)]
	for _, entry in bossDefs do
		if entry.id == DevMode.bossType then
			chosen = entry -- dev mode picked the boss type
		end
	end
	local def = if npcKind == "Dummy" then DevNpc.dummyDef() else chosen.def
	local bossId = if npcKind == "Dummy" then "" else chosen.id -- "" = no intro banner
	local fighters = {}
	for _, player in participants do
		if player ~= boss then
			table.insert(fighters, player)
		end
	end

	table.clear(placedPivots)
	setTimeLeft(0) -- before "Starting", so clients don't beep for it
	setState("Starting")
	ReplicatedStorage:SetAttribute("BossLow", false)
	Combat.resetStats()
	PlayerData.startRound() -- new per-round skill use caps
	if npcRound then
		boss = DevNpc.spawn(def, #fighters, spawnPosition("Boss"), bossId)
		if not boss then
			announce("Couldn't make the NPC boss.")
			return
		end
	end
	Combat.bossPlayer = boss
	Combat.bossDef = def
	PlayerData.skillsPaused = npcRound
	ReplicatedStorage:SetAttribute("BossIsNpc", npcRound) -- the client finds the NPC's model, not a player
	ReplicatedStorage:SetAttribute("BossUserId", boss.UserId)
	ReplicatedStorage:SetAttribute("BossName", if npcRound then boss.DisplayName else def.DisplayName)
	ReplicatedStorage:SetAttribute("BossId", bossId)

	if not npcRound and not setUpBoss(boss, def, #fighters) then
		announce("The boss left. Restarting...")
		return
	end

	-- Spawn fighters in parallel and wait until they've all loaded.
	local pending = #fighters
	for _, player in fighters do
		task.spawn(function()
			setUpFighter(player)
			pending -= 1
		end)
	end
	local waitUntil = os.clock() + Config.MaxSpawnWait
	while pending > 0 and os.clock() < waitUntil do
		task.wait(0.1)
	end

	-- Dev solo mode: no fighters, so the boss gets training dummies instead.
	if #fighters == 0 then
		DevMode.keepDummies = true
		for i = 1, Config.Dev.SoloDummies do
			local angle = (i / Config.Dev.SoloDummies) * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 12
			DevMode.spawnDummy(spawnPosition("Players") + offset, "Players", true)
		end
	end

	-- Countdown: everyone frozen in place.
	if npcRound then
		announce(`{boss.DisplayName} is coming! Get ready...`)
	else
		announce(`{boss.DisplayName} is {def.DisplayName}! Get ready...`)
	end
	setFrozen(participants, true)
	for secondsLeft = Config.CountdownTime, 1, -1 do
		setTimeLeft(secondsLeft)
		task.wait(1)
	end
	setFrozen(participants, false)
	for player, saved in placedPivots do
		local character = Combat.aliveCharacter(player)
		if character == saved.character then -- skip anyone who respawned meanwhile
			character:PivotTo(saved.pivot)
		end
	end

	-- Short spawn protection for fighters (damage skips anyone with a ForceField).
	for _, player in fighters do
		local character = Combat.aliveCharacter(player)
		if character then
			local shield = Instance.new("ForceField")
			shield.Parent = character
			task.delay(Config.SpawnProtection, function()
				shield:Destroy()
			end)
		end
	end

	announce("FIGHT!")
	setState("Active")
	Combat.enabled = true
	RoundStats.begin(participants) -- damage meter and the end-of-round stats
	Hazards.begin(currentArena, participants) -- only if the arena has any
	SupplyDrops.begin(participants)
	if npcRound then
		DevNpc.begin(boss)
	end
	local fightStartedAt = os.clock() -- short rounds pay fewer points
	local bossLowAnnounced = false

	local deadline = os.clock() + Config.RoundTime
	local result
	while true do
		task.wait(0.2)
		setTimeLeft(deadline - os.clock())
		local bossCharacter, bossHumanoid = Combat.aliveCharacter(boss)
		local bossAlive = boss.Parent ~= nil and bossCharacter ~= nil
		if bossAlive and not bossLowAnnounced and bossHumanoid.Health / bossHumanoid.MaxHealth < Config.BossLowThreshold then
			bossLowAnnounced = true
			ReplicatedStorage:SetAttribute("BossLow", true)
			announce(`{def.DisplayName} is ENRAGED! Finish it!`)
			-- Enrage: the boss gets faster (clients shake the screen and
			-- change the music when BossLow turns on).
			if not npcRound then -- (the NPC's AI speeds itself up)
				Buffs.set(boss, "Enrage", { Speed = Config.Rounds.EnrageSpeed })
			end
		end
		LastHuman.update(fighters)
		if DevMode.endRequest then
			result = DevMode.endRequest
			DevMode.endRequest = nil
			break
		elseif not bossAlive then
			result = "PlayersWin"
			break
		elseif #fighters > 0 and countAliveFighters(fighters) == 0 then
			result = "BossWins"
			break
		elseif os.clock() >= deadline then
			result = "TimeUp"
			break
		end
	end

	Combat.enabled = false
	Revive.clear() -- nobody stays downed (or bleeds out) after the fight
	local fightSeconds = os.clock() - fightStartedAt
	setState("Ended")
	if result == "PlayersWin" then
		announce(`Players win! {def.DisplayName} has fallen.`)
	elseif result == "BossWins" then
		announce(`{def.DisplayName} wins!`)
	else
		announce(`Time's up! {def.DisplayName} wins!`)
	end
	if not npcRound then
		lastBoss = boss
	end

	-- Boss queue: fighters move up, the boss goes back to the end.
	if Config.BossQueue and not npcRound then
		local stillHere = {}
		for _, player in fighters do
			if player.Parent then
				table.insert(stillHere, player)
			end
		end
		Rules.updateQueue(bossQueue, stillHere, boss, Config.BossQueuePerRound)
		for _, player in participants do
			if player.Parent then
				player:SetAttribute("BossQueuePoints", bossQueue[player] or 0)
			end
		end
	end

	-- Wins, points and the stats screen, a moment after the result is announced.
	task.wait(1.5)
	RoundStats.finish(participants, boss, bossId, result, fightSeconds, npcRound)
	task.wait(math.max(0, endScreenTime() - 1.5))
end

local function cleanUpRound()
	Combat.enabled = false
	Combat.bossPlayer = nil
	Combat.bossDef = nil
	ReplicatedStorage:SetAttribute("BossUserId", 0)
	ReplicatedStorage:SetAttribute("BossName", "")
	ReplicatedStorage:SetAttribute("BossId", "")
	ReplicatedStorage:SetAttribute("BossIsNpc", false)
	ReplicatedStorage:SetAttribute("BossLow", false)
	DevMode.clearDummies()
	BossAbilities.clearMinions() -- the Summoner's minions
	DevNpc.clear() -- the dev solo NPC boss
	PlayerData.skillsPaused = false
	Gadgets.clear() -- fighters' gadgets, decoys and shield walls
	-- Round features: nothing they made or changed outlives the round.
	-- Each in a pcall: a problem in one must never stop the round loop.
	for name, clear in { Revive = Revive.clear, LastHuman = LastHuman.clear, Buffs = Buffs.clearAll, Hazards = Hazards.clear, SupplyDrops = SupplyDrops.clear, RoundStats = RoundStats.clear } do
		local ok, err = pcall(clear)
		if not ok then
			warn(`{name} clean-up failed:`, err)
		end
	end
	for _, player in Players:GetPlayers() do
		-- People already waiting in the lobby can stay where they are.
		if player.Team ~= LobbyTeam or not Combat.aliveCharacter(player) then
			task.spawn(spawnInLobby, player)
		end
	end
end

local function onPlayerAdded(player: Player)
	player.Team = LobbyTeam

	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			-- Fighters and the boss who die during a round stay dead (and
			-- spectate). Anyone else respawns in the lobby.
			local function inRound(): boolean
				local state = getState()
				return player.Team ~= LobbyTeam and (state == "Active" or state == "Starting")
			end
			if inRound() then
				return
			end
			task.wait(Config.LobbyRespawnTime)
			if player.Parent and player.Character == character and not inRound() then
				spawnInLobby(player)
			end
		end)
	end)

	-- New players wait in the lobby, even if a round is running.
	spawnInLobby(player)
end

local function loop()
	while true do
		if #eligiblePlayers() < minPlayers() then
			setState("Waiting")
			repeat
				ReplicatedStorage:SetAttribute("PlayersNeeded", minPlayers())
				task.wait(1)
			until #eligiblePlayers() >= minPlayers()
		end

		setState("Intermission")
		ArenaVote.open()
		local enoughPlayers = true
		for secondsLeft = intermissionTime(), 1, -1 do
			setTimeLeft(secondsLeft)
			if secondsLeft <= Config.Queue.LockSeconds then
				Queue.lock() -- late walk-outs can no longer cancel the round
			end
() < minPlayers() then
				enoughPlayers = false
				break
			end
			if DevMode.startNow then
				break -- dev mode: skip the rest of the intermission
			end
		end

		if enoughPlayers then
			-- The vote ends: pick the arena (nil = no arenas, use Workspace.Spawns).
			local voteOk, arena = pcall(ArenaVote.close, announce)
			if not voteOk then
				warn("Arena vote failed:", arena)
				arena = nil
				Arenas.unload() -- in case it failed after loading the arena
			end
			currentArena = arena
			MovementCheck.setArena(arena) -- the anti-cheat's arena bounds
			local ok, err = pcall(runRound)
			if not ok then
				warn("Round crashed:", err)
			end
			cleanUpRound()
			currentArena = nil
			MovementCheck.setArena(nil)
			Queue.unlock()
			-- Remove the round's arena once everyone has had time to respawn
			-- in the lobby, so nobody falls through the floor first. Only
			-- this round's copy: Arenas.load also clears any leftover.
			if arena then
				task.delay(Config.LobbyRespawnTime, Arenas.unload, arena)
			end
		else
			ArenaVote.cancel()
			Queue.unlock()
		end
	end
end

function RoundManager.start()
	Players.CharacterAutoLoads = false -- the round manager decides who spawns
	ReplicatedStorage:SetAttribute("RoundState", "Waiting")
	ReplicatedStorage:SetAttribute("PlayersNeeded", Config.MinPlayers)
	ReplicatedStorage:SetAttribute("BossUserId", 0)
	ReplicatedStorage:SetAttribute("BossName", "")
	ReplicatedStorage:SetAttribute("BossId", "")

	ReplicatedStorage:SetAttribute("BossLow", false)
	ArenaVote.start()
	-- A problem building the lobby must never stop rounds from running.
	local lobbyOk, lobbyError = pcall(Lobby.start)
	if not lobbyOk then
		warn("Lobby setup failed:", lobbyError)
	end

	-- Dev command: drop the boss to 10% health (tests the low alert and wins).
	DevMode.actions.BossLow = function()
		local boss = Combat.bossPlayer
		local humanoid
		if boss then
			local _, bossHumanoid = Combat.aliveCharacter(boss)
			humanoid = bossHumanoid
		end
		if not (humanoid and getState() == "Active") then
			return "No boss alive right now."
		end
		humanoid.Health = humanoid.MaxHealth * 0.1
		return "Boss set to 10% health."
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		bossQueue[player] = nil
		if lastBoss == player then
			lastBoss = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(loop)
end

return RoundManager
