-- Arenas and the arena vote.
--
-- The map can hold several arenas: Models in a Folder Workspace.Arenas,
-- each with a DisplayName attribute (and optionally Image) and a child
-- Folder "Spawns" with parts "Boss" and "Players". They sit far apart in
-- the world, so nothing is cloned or moved: a round just spawns everyone
-- at the chosen arena's Spawns.
--
-- During Intermission players vote with the VoteArena remote (the UI is
-- src/client/ArenaVote.luau). When the round starts the arena with the
-- most votes wins (ties and no votes: random among the leaders).
--
-- With no Workspace.Arenas (or no valid arena in it), there's no vote and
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
local DevMode = require(script.Parent.DevMode)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local VoteFolder = ReplicatedStorage:WaitForChild("ArenaVote")

local ArenaVote = {}

type Arena = { id: string, name: string, image: string, model: Model }

local arenas: { Arena } = {} -- valid arenas, refreshed each intermission
local arenaIds: { string } = {}
local votes: { [Player]: string } = {}
local votingOpen = false

local function hasSpawn(spawns: Instance, name: string): boolean
	local part = spawns:FindFirstChild(name)
	return part ~= nil and part:IsA("BasePart")
end

-- Reads Workspace.Arenas. Anything that doesn't match the map contract is
-- skipped with a warning, so one broken arena can't stop rounds.
local function findArenas(): { Arena }
	local found = {}
	local folder = workspace:FindFirstChild("Arenas")
	if not folder then
		return found
	end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then
			continue
		end
		local spawns = model:FindFirstChild("Spawns")
		if not (spawns and hasSpawn(spawns, "Boss") and hasSpawn(spawns, "Players")) then
			warn(`Arena "{model.Name}" skipped: it needs a Spawns folder with parts Boss and Players.`)
			continue
		end
		local duplicate = false
		for _, other in found do
			duplicate = duplicate or other.id == model.Name
		end
		if duplicate then
			warn(`Arena "{model.Name}" skipped: another arena has the same name.`)
			continue
		end
		local displayName = model:GetAttribute("DisplayName")
		local image = model:GetAttribute("Image")
		if typeof(image) == "number" then
			image = `rbxassetid://{image}` -- a bare asset id number works too
		end
		table.insert(found, {
			id = model.Name,
			name = if typeof(displayName) == "string" and displayName ~= "" then displayName else model.Name,
			image = if typeof(image) == "string" then image else "",
			model = model,
		})
	end
	-- Same order for everyone, every round.
	table.sort(found, function(a, b)
		return a.id < b.id
	end)
	return found
end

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
		setNext(forcedArena())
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
	arenas = findArenas()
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

	votingOpen = #arenas >= 2 -- with one arena (or none) there's nothing to vote on
	ReplicatedStorage:SetAttribute("ArenaVoting", votingOpen)
	publishNext()
end

-- Called when Intermission ends without a round (too few players).
function ArenaVote.cancel()
	votingOpen = false
	ReplicatedStorage:SetAttribute("ArenaVoting", false)
end

-- Called when the round starts: closes the vote and returns the arena to
-- fight in, or nil if the map has no arenas (use Workspace.Spawns).
function ArenaVote.close(announce: (string) -> ()): Model?
	local wasVoting = votingOpen
	ArenaVote.cancel()
	if #arenas == 0 then
		setNext(nil)
		return nil
	end

	local forced = forcedArena()
	local arena = forced or arenaById(Rules.pickArena(votes, arenaIds, math.random) or "") or arenas[1]

	-- The arena may have been deleted since Intermission started (Studio
	-- edits while testing). Fall back to Workspace.Spawns if so.
	if not arena.model:IsDescendantOf(workspace) then
		setNext(nil)
		return nil
	end
	if wasVoting then
		announce(if forced then `Dev mode picked the arena: {arena.name}!` else `{arena.name} wins the vote!`)
	end
	setNext(arena)
	return arena.model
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
	votes[player] = choice :: string
	player:SetAttribute("VotedArena", choice)
	publishCounts()
end

function ArenaVote.start()
	ReplicatedStorage:SetAttribute("ArenaVoting", false)
	setNext(nil)
	Remotes.VoteArena.OnServerEvent:Connect(onVote)
	Players.PlayerRemoving:Connect(function(player)
		if votes[player] then
			votes[player] = nil
			publishCounts()
		end
	end)
	-- A dev forcing an arena mid-intermission updates "Next arena" at once.
	ReplicatedStorage:GetAttributeChangedSignal("DevArena"):Connect(function()
		if votingOpen then
			publishNext()
		end
	end)
end

return ArenaVote
