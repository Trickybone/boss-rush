-- Arenas and the arena vote.
--
-- The map can hold several arenas: Models in a Folder ServerStorage.Arenas
-- (or, the old layout, Workspace.Arenas), each with a DisplayName
-- attribute (and optionally Image) and a child Folder "Spawns" with parts
-- "Boss" and "Players". The vote reads them where they're stored; only the
-- winner is put into the world (cloned in by Arenas.load) when the round
-- starts. See Arenas.luau.
--
-- During Intermission players vote with the VoteArena remote (the UI is
-- src/client/ArenaVote.luau). When the round starts the arena with the
-- most votes wins (ties and no votes: random among the leaders).
--
-- Config.ArenaVoteEvery spaces the votes out: between votes the last
-- arena is used again (no vote screen), as long as it still exists.
--
-- With no arenas (no valid arena in either folder), there's no vote and
-- the round manager falls back to Workspace.Spawns, as before arenas
-- existed. With one arena, it's always used and there's no vote.
--
-- Shared state, for the HUD and vote UI:
--   ReplicatedStorage attributes:
--     ArenaVoting  true while the vote is open (Intermission, 2+ arenas)
--     ArenaId      Model name of the next/current arena ("" = undecided
--                  or no arenas)
--     ArenaName    its DisplayName ("" likewise)
--   ReplicatedStorage.ArenaVote (Folder): one IntValue per arena, named
--     after the arena Model, Value = votes. Attributes: DisplayName,
--     Image ("" if none), Order (position on the vote screen).
--   Player attribute VotedArena: the arena id this player voted for.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared.Rules)
local Config = require(Shared.Config)
local DevMode = require(script.Parent.DevMode)
local Arenas = require(script.Parent.Arenas)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local VoteFolder = ReplicatedStorage:WaitForChild("ArenaVote")

local ArenaVote = {}

type Arena = Arenas.Arena

local arenas: { Arena } = {} -- valid arenas, refreshed each intermission
local arenaIds: { string } = {}
local votes: { [Player]: string } = {}
local lastVoteAt: { [Player]: number } = {}
local votingOpen = false
-- The arena of the last round, and how many rounds were fought on it since
-- it was picked: used again until a vote is due (Config.ArenaVoteEvery).
local lastArenaId: string? = nil
local roundsOnArena = 0
local reused: Arena? = nil -- set while this intermission reuses lastArenaId

-- Ignore vote changes faster than this, so a spamming client can't flood
-- everyone with vote-count updates.
local VOTE_COOLDOWN = 0.25

local function arenaById(id: string): Arena?
	for _, arena in arenas do
		if arena.id == id then
			return arena
		end
	end
	return nil
end

-- The arena dev mode forced (DevMode.arenaId), if it exists.
local function forcedArena(): Arena?
	return if DevMode.arenaId ~= "" then arenaById(DevMode.arenaId) else nil
end

local function setNext(arena: Arena?)
	ReplicatedStorage:SetAttribute("ArenaId", if arena then arena.id else "")
	ReplicatedStorage:SetAttribute("ArenaName", if arena then arena.name else "")
end

-- Shows who's going where: before the vote ends the HUD shows the arena
-- only if it's already certain (a single arena, or forced by dev mode).
local function publishNext()
	if #arenas == 1 then
		setNext(arenas[1])
	else
		setNext(forcedArena() or reused)
	end
end

local function publishCounts()
	local counts = Rules.countVotes(votes, arenaIds)
	for _, value in VoteFolder:GetChildren() do
		if value:IsA("IntValue") then
			value.Value = counts[value.Name] or 0
		end
	end
end

local function clearVotes()
	table.clear(votes)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("VotedArena", nil)
	end
end

-- Called at the start of every Intermission.
function ArenaVote.open()
	arenas = Arenas.find(true)
	arenaIds = {}
	for _, arena in arenas do
		table.insert(arenaIds, arena.id)
	end
	clearVotes()

	-- Rebuild the cards' data for the vote UI.
	VoteFolder:ClearAllChildren()
	for index, arena in arenas do
		local value = Instance.new("IntValue")
		value.Name = arena.id
		value.Value = 0
		value:SetAttribute("DisplayName", arena.name)
		value:SetAttribute("Image", arena.image)
		value:SetAttribute("Order", index)
		value.Parent = VoteFolder
	end

	-- Between votes, keep the last arena (if it's still in the map).
	local last = if lastArenaId then arenaById(lastArenaId) else nil
	reused = if last and not Rules.isVoteDue(roundsOnArena, Config.ArenaVoteEvery) then last else nil

	-- With one arena (or none) there's nothing to vote on.
	votingOpen = #arenas >= 2 and reused == nil
	ReplicatedStorage:SetAttribute("ArenaVoting", votingOpen)
	publishNext()
end

-- Called when Intermission ends without a round (too few players).
function ArenaVote.cancel()
	votingOpen = false
	reused = nil
	ReplicatedStorage:SetAttribute("ArenaVoting", false)
end

-- Called when the round starts: closes the vote, puts the winning arena
-- into the world and returns it (the clone, for a stored arena), or nil if
-- the map has no arenas (use Workspace.Spawns).
function ArenaVote.close(announce: (string) -> ()): Model?
	local wasVoting = votingOpen
	local keep = reused
	reused = nil -- the intermission is over (stops dev-mode updates to "Next arena")
	ArenaVote.cancel()
	if #arenas == 0 then
		setNext(nil)
		return nil
	end

	local forced = forcedArena()
	local arena = forced or keep or arenaById(Rules.pickArena(votes, arenaIds, math.random) or "") or arenas[1]

	-- Load returns nil if the arena was deleted since Intermission started
	-- (Studio edits while testing). Fall back to Workspace.Spawns if so.
	local live = Arenas.load(arena)
	if not live then
		setNext(nil)
		return nil
	end
	if wasVoting then
		announce(if forced then `Dev mode picked the arena: {arena.name}!` else `{arena.name} wins the vote!`)
	end
	-- Count rounds on this arena, for Config.ArenaVoteEvery. A new pick
	-- (a vote, or a different arena) starts the count again. (A round that
	-- stops during setup still counts; rare, and only matters if
	-- ArenaVoteEvery is above 1.)
	if wasVoting or arena.id ~= lastArenaId then
		roundsOnArena = 0
	end
	lastArenaId = arena.id
	roundsOnArena += 1
	setNext(arena)
	return live
end

-- The remote: the client says which arena it wants. Everything is checked
-- here; a changed vote replaces the old one.
local function onVote(player: Player, choice: unknown)
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Intermission" then
		return
	end
	if not Rules.isValidVote(choice, arenaIds, votingOpen) then
		return
	end
	if votes[player] == choice then
		return -- same vote again: nothing changes
	end
	local now = os.clock()
	if now - (lastVoteAt[player] or 0) < VOTE_COOLDOWN then
		return
	end
	lastVoteAt[player] = now
	votes[player] = choice :: string
	player:SetAttribute("VotedArena", choice)
	publishCounts()
end

function ArenaVote.start()
	ReplicatedStorage:SetAttribute("ArenaVoting", false)
	setNext(nil)
	Remotes.VoteArena.OnServerEvent:Connect(onVote)
	Players.PlayerRemoving:Connect(function(player)
		lastVoteAt[player] = nil
		if votes[player] then
			votes[player] = nil
			publishCounts()
		end
	end)
	-- A dev forcing an arena mid-intermission updates "Next arena" at once.
	ReplicatedStorage:GetAttributeChangedSignal("DevArena"):Connect(function()
		if votingOpen or reused then
			publishNext()
		end
	end)
end

return ArenaVote
