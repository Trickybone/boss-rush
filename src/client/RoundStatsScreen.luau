-- End-of-round stats screen: everyone's damage dealt, damage taken,
-- healing, kills and points, with the MVP marked. The server sends the
-- table (Remotes.RoundStats, from RoundStats.luau); this only shows it.
-- It sits below the points summary and hides after a few seconds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local RoundStatsScreen = {}

local SHOW_TIME = 9 -- seconds

-- Columns: header text, row field, share of the width.
local COLUMNS = {
	{ "Player", "Name", 0.32 },
	{ "Damage", "Damage", 0.14 },
	{ "Taken", "Taken", 0.14 },
	{ "Healing", "Healing", 0.14 },
	{ "Kills", "Kills", 0.1 },
	{ "Points", "Points", 0.16 },
}

local function cell(parent: Instance, text: string, x: number, width: number, colorToken: string, font: Enum.Font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(x, 4, 0, 0)
	l.Size = UDim2.new(width, -8, 1, 0)
	l.Font = font
	l.TextScaled = true
	Theme.register(l, "TextColor3", colorToken)
	l.Text = text
	l.TextXAlignment = if x == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 16
	limit.MinTextSize = 9
	limit.Parent = l
	l.Parent = parent
end

local function row(parent: Instance, order: number, height: number, values: { string }, colorToken: string, font: Enum.Font, background: number?)
	local frame = Instance.new("Frame")
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, 0, 0, height)
	Theme.register(frame, "BackgroundColor3", "Line") -- the highlight behind your own row
	frame.BackgroundTransparency = background or 1
	Components.corner(frame, 6)
	frame.BorderSizePixel = 0
	local x = 0
	for i, column in COLUMNS do
		cell(frame, values[i], x, column[3], colorToken, font)
		x += column[3]
	end
	frame.Parent = parent
	return frame
end

function RoundStatsScreen.start()
	local gui = Components.screenGui("RoundStats", "Overlay")

	local panel = Instance.new("Frame")
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	Theme.register(panel, "BackgroundColor3", "Panel")
	Components.corner(panel, Theme.Radius.Panel)
	Components.stroke(panel, "Gold", 2)
	panel.Parent = gui

	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.new(0, 8, 0, 6)
	list.Size = UDim2.new(1, -16, 1, -12)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 4
	Theme.register(list, "ScrollBarImageColor3", "Line")
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	-- Below the points summary (Loadout.luau puts it at 42% down, 100 tall;
	-- 64% on phones in landscape, so there the table goes above it).
	local rowHeight = 22
	Responsive.onResize(function(screen)
		if screen.Y < Responsive.SMALL_HEIGHT then
			rowHeight = 18
			panel.AnchorPoint = Vector2.new(0.5, 0)
			panel.Position = UDim2.new(0.5, 0, 0, 146)
			panel.Size = UDim2.new(0, math.min(520, screen.X * 0.7), 0, math.max(60, screen.Y * 0.64 - 154))
		else
			rowHeight = 22
			panel.AnchorPoint = Vector2.new(0.5, 0)
			panel.Position = UDim2.new(0.5, 0, 0.42, 110)
			panel.Size = UDim2.new(0, math.min(560, screen.X - 40), 0, math.max(80, screen.Y * 0.58 - 130))
		end
	end)

	local shownToken = 0
	Remotes:WaitForChild("RoundStats").OnClientEvent:Connect(function(rows: { any })
		if typeof(rows) ~= "table" then
			return
		end
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local headers = {}
		for i, column in COLUMNS do
			headers[i] = column[1]
		end
		row(list, 0, rowHeight, headers, "Gold", Theme.Font.Heading)
		for i, data in rows do
			local name = tostring(data.Name)
			if data.MVP then
				name = `★ {name} (MVP)`
			elseif data.IsBoss then
				name = `{name} (boss)`
			end
			local color = if data.MVP then "Gold" elseif data.IsBoss then "Danger" else "Text"
			local isMe = data.UserId == player.UserId
			row(list, i, rowHeight, {
				name,
				tostring(data.Damage),
				tostring(data.Taken),
				tostring(data.Healing),
				tostring(data.Kills),
				`+{data.Points}`,
			}, color, if isMe then Theme.Font.Heading else Theme.Font.Label, if isMe then 0.6 else 1)
		end
		panel.Visible = true
		-- Stays up a little into the intermission, so there's time to read it.
		shownToken += 1
		local myToken = shownToken
		task.delay(SHOW_TIME, function()
			if shownToken == myToken then
				panel.Visible = false
			end
		end)
	end)

	-- Hide it as soon as the next round's countdown begins.
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(function()
		local state = ReplicatedStorage:GetAttribute("RoundState")
		if state == "Starting" or state == "Active" then
			panel.Visible = false
		end
	end)
end

return RoundStatsScreen
