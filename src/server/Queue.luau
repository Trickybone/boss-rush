-- The Queue Box. If the map has a part named `QueueZone` (anywhere inside
-- Workspace.Lobby), only players standing in it when the countdown ends
-- play the next round. No QueueZone = everyone plays, as before.
--
-- The server decides who is inside (the client sends nothing). Attributes:
--   player  Queued      true while standing in the box (and within the limit)
--   player  InQueueBox  true while standing in the box, even if the queue is full
--   ReplicatedStorage  QueueCount, QueueMax, QueueNeeded (players needed to start)
--   ReplicatedStorage  QueueActive  true when the map has a QueueZone

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local QueueRules = require(Shared.QueueRules)

local Queue = {}

local CHECK_INTERVAL = 0.25

local zone: BasePart? = nil
-- When each player stepped into the box (first come, first served).
local since: { [Player]: number } = {}
local joinOrder: { [Player]: number } = {}
local orderCounter = 0
local queuedList: { Player } = {}

-- The zone part, or nil. Looked up again if it was removed.
local function findZone(): BasePart?
	if zone and zone.Parent and zone:IsDescendantOf(workspace) then
		return zone
	end
	zone = nil
	local lobby = workspace:FindFirstChild("Lobby")
	local found = lobby and lobby:FindFirstChild("QueueZone", true)
	if found and found:IsA("BasePart") then
		zone = found
	end
	return zone
end

function Queue.active(): boolean
	return findZone() ~= nil
end

-- Players needed to start a round when the box is in use.
function Queue.minPlayers(): number
	return QueueRules.minPlayers(Config.Queue.MinPlayers, RunService:IsStudio())
end

-- The players who will play: in the box, earliest first, at most MaxPlayers.
-- Frozen copy of the queue, set in the last seconds of the Intermission.
local locked: { Player }? = nil

function Queue.players(): { Player }
	if locked then
		-- Locked: stepping out of the box no longer drops anyone, only leaving
		-- the server or being sent away from the lobby does.
		local still = {}
		for _, player in locked do
			if player.Parent and player.Team ~= nil and player.Team.Name == "Lobby" then
				table.insert(still, player)
			end
		end
		return still
	end
	return table.clone(queuedList)
end

-- Freezes the queue as it is right now (no-op if already frozen).
function Queue.lock()
	if not locked then
		locked = table.clone(queuedList)
	end
end

function Queue.unlock()
	locked = nil
end

local function isInside(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return false
	end
	local localPos = part.CFrame:PointToObjectSpace(root.Position)
	return QueueRules.insideLocal(localPos.X, localPos.Y, localPos.Z, part.Size.X, part.Size.Y, part.Size.Z)
end

local function setAttr(player: Player, name: string, value: boolean)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

local function step()
	local part = findZone()
	ReplicatedStorage:SetAttribute("QueueActive", part ~= nil)
	local max = Config.Queue.MaxPlayers
	ReplicatedStorage:SetAttribute("QueueMax", max)
	ReplicatedStorage:SetAttribute("QueueNeeded", Queue.minPlayers())

	-- Only people in the lobby can queue; once a round has started the
	-- queue is closed and empties (the fighters are in the arena).
	local state = ReplicatedStorage:GetAttribute("RoundState")
	local open = part ~= nil and state ~= "Starting" and state ~= "Active"

	local entries = {}
	for _, player in Players:GetPlayers() do
		local inside = open and player.Team ~= nil and player.Team.Name == "Lobby" and isInside(player, part :: BasePart)
		if inside then
			if not since[player] then
				since[player] = os.clock()
				orderCounter += 1
				joinOrder[player] = orderCounter
			end
			table.insert(entries, { player = player, since = since[player], order = joinOrder[player] })
		else
			since[player] = nil
			joinOrder[player] = nil
		end
		setAttr(player, "InQueueBox", inside)
	end

	local chosen = QueueRules.choose(entries, max)
	local isChosen = {}
	queuedList = {}
	for _, entry in chosen do
		isChosen[entry.player] = true
		table.insert(queuedList, entry.player)
	end
	for _, player in Players:GetPlayers() do
		setAttr(player, "Queued", isChosen[player] == true)
	end
	ReplicatedStorage:SetAttribute("QueueCount", #queuedList)
end

-- Re-checks the box right now (the round manager calls this just before
-- choosing who plays, so the list is never up to 0.25 s old).
function Queue.refresh()
	step()
end

function Queue.start()
	ReplicatedStorage:SetAttribute("QueueActive", false)
	ReplicatedStorage:SetAttribute("QueueCount", 0)
	ReplicatedStorage:SetAttribute("QueueMax", Config.Queue.MaxPlayers)
	ReplicatedStorage:SetAttribute("QueueNeeded", Queue.minPlayers())
	Players.PlayerRemoving:Connect(function(player)
		since[player] = nil
		joinOrder[player] = nil
		local index = table.find(queuedList, player)
		if index then
			table.remove(queuedList, index)
		end
	end)
	task.spawn(function()
		while true do
			-- A problem here must never stop the loop (or the round manager).
			local ok, err = pcall(step)
			if not ok then
				warn("Queue check failed:", err)
			end
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return Queue
