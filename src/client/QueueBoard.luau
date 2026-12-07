-- The sign above the Queue Box: "BOSS RUSH QUEUE", how many players are
-- queued, the countdown, and a small message for you. It reads only
-- attributes the server sets (see server/Queue.luau); nothing is sent back.
-- Does nothing when the map has no `QueueZone` part.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local QueueRules = require(Shared.QueueRules)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local QueueBoard = {}

local function findZone(): BasePart?
	local lobby = workspace:FindFirstChild("Lobby")
	local found = lobby and lobby:FindFirstChild("QueueZone", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

-- One line of text in the sign.
local function line(parent: Instance, order: number, height: number, text: string, style: string, token: string): TextLabel
	local l = Components.textAt(parent, text, style, token, UDim2.new(), UDim2.new(1, 0, 0, height))
	l.LayoutOrder = order
	l.TextXAlignment = Enum.TextXAlignment.Center
	return l
end

function QueueBoard.start()
	local gui: BillboardGui? = nil
	local frame: Frame? = nil
	local title, count, status, message
	local lastZone: BasePart? = nil
	local lastToken = ""

	local function build(zone: BasePart)
		if gui then
			gui:Destroy()
		end
		local board = Instance.new("BillboardGui")
		board.Name = "QueueBoard"
		board.Adornee = zone
		board.Size = UDim2.fromOffset(300, 150)
		-- Floats above the box (the zone's top edge plus a gap).
		board.StudsOffsetWorldSpace = Vector3.new(0, zone.Size.Y / 2 + 6, 0)
		board.MaxDistance = 150
		board.LightInfluence = 0
		board.ResetOnSpawn = false
		board.Parent = player:WaitForChild("PlayerGui")
		gui = board
		lastToken = "" -- the new label needs its colour set again

		local panel = Instance.new("Frame")
		panel.Size = UDim2.fromScale(1, 1)
		panel.BackgroundTransparency = 0.1
		Theme.register(panel, "BackgroundColor3", "Panel")
		Components.corner(panel, Theme.Radius.Panel)
		Components.stroke(panel, "Gold", 3)
		Components.padding(panel, 8, 10, 8)
		Components.list(panel, 2)
		panel.Parent = board
		frame = panel

		title = line(panel, 1, 28, "BOSS RUSH QUEUE", "heading", "Gold")
		count = line(panel, 2, 26, "Players: 0 / 0", "label", "Text")
		status = line(panel, 3, 22, "", "body", "Muted")
		message = line(panel, 4, 40, "", "label", "Info")
		message.TextWrapped = true
		message.TextTruncate = Enum.TextTruncate.None
	end

	local function update()
		local zone = findZone()
		if zone ~= lastZone or (zone and not (gui and gui.Parent)) then
			lastZone = zone
			if zone then
				build(zone)
			elseif gui then
				gui:Destroy()
				gui = nil
			end
		end
		if not (zone and gui and frame) then
			return
		end

		local state = ReplicatedStorage:GetAttribute("RoundState") or "Waiting"
		local queued = (ReplicatedStorage:GetAttribute("QueueCount") or 0) :: number
		local max = (ReplicatedStorage:GetAttribute("QueueMax") or 0) :: number
		local needed = (ReplicatedStorage:GetAttribute("QueueNeeded") or 1) :: number
		local timeLeft = (ReplicatedStorage:GetAttribute("TimeLeft") or 0) :: number
		count.Text = `Players: {queued} / {max}`
		status.Text = QueueRules.statusLine(state, timeLeft, queued, needed)
		message.Text = QueueRules.message(player:GetAttribute("Queued") == true, player:GetAttribute("InQueueBox") == true, queued, max)
		-- Green when you are in, blue when you still need to step in.
		local token = if player:GetAttribute("Queued") == true then "Good" else "Info"
		if token ~= lastToken then
			lastToken = token
			Theme.register(message, "TextColor3", token)
		end
	end

	task.spawn(function()
		while true do
			update()
			task.wait(0.25)
		end
	end)
end

return QueueBoard
