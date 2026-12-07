-- The arena vote screen, shown during Intermission when the map has two or
-- more arenas. One card per arena; click a card to vote (click another to
-- change your vote). The server checks every vote and keeps the counts
-- (see src/server/ArenaVote.luau); this only shows them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)
local VoteFolder = ReplicatedStorage:WaitForChild("ArenaVote")

local player = Players.LocalPlayer

local ArenaVote = {}

local CARD_WIDTH = 170
local CARD_HEIGHT = 130

-- The arenas' vote values, in the server's order.
local function arenaValues(): { IntValue }
	local values = {}
	for _, value in VoteFolder:GetChildren() do
		if value:IsA("IntValue") then
			table.insert(values, value)
		end
	end
	table.sort(values, function(a, b)
		return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
	end)
	return values
end

local function makeCard(value: IntValue, parent: Instance): TextButton
	local card = Instance.new("TextButton")
	card.Name = value.Name
	card.Size = UDim2.new(0, CARD_WIDTH, 0, CARD_HEIGHT)
	card.AutoButtonColor = false
	card.Text = ""
	Theme.register(card, "BackgroundColor3", "Raised")
	Components.corner(card, Theme.Radius.Button)
	Components.stroke(card) -- plain outline; the gold one below marks your pick
	card.Parent = parent

	local stroke = Components.stroke(card, "Gold", 3)
	stroke.Name = "Picked"
	stroke.Enabled = false

	local image = value:GetAttribute("Image")
	if typeof(image) == "string" and image ~= "" then
		local picture = Instance.new("ImageLabel")
		picture.Position = UDim2.new(0, 6, 0, 6)
		picture.Size = UDim2.new(1, -12, 1, -58)
		picture.BackgroundTransparency = 1
		picture.ScaleType = Enum.ScaleType.Crop
		picture.Image = image
		Components.corner(picture, 6)
		picture.Parent = card
	end

	local arenaName = Components.textAt(
		card,
		value:GetAttribute("DisplayName") or value.Name,
		"label",
		"Text",
		UDim2.new(0, 6, 1, -50),
		UDim2.new(1, -12, 0, 24)
	)
	arenaName.Name = "ArenaName"
	arenaName.TextXAlignment = Enum.TextXAlignment.Center
	arenaName.TextScaled = true -- long arena names shrink instead of being cut off
	local nameLimit = Instance.new("UITextSizeConstraint")
	nameLimit.MaxTextSize = Theme.TextSize.Label
	nameLimit.MinTextSize = 10
	nameLimit.Parent = arenaName
	local votes = Components.textAt(
		card,
		"",
		"body",
		"Muted",
		UDim2.new(0, 6, 1, -26),
		UDim2.new(1, -12, 0, 20)
	)
	votes.Name = "Votes"
	votes.TextXAlignment = Enum.TextXAlignment.Center

	-- A little pop on hover and press, like the lobby tiles.
	local scale = Instance.new("UIScale")
	scale.Parent = card
	local function grow(to: number)
		TweenService:Create(scale, TweenInfo.new(Theme.Motion.Press), { Scale = to }):Play()
	end
	card.MouseEnter:Connect(function()
		grow(1.04)
	end)
	card.MouseLeave:Connect(function()
		grow(1)
	end)
	card.MouseButton1Down:Connect(function()
		grow(0.96)
	end)
	card.MouseButton1Up:Connect(function()
		grow(1.04)
	end)

	card.Activated:Connect(function()
		Remotes.VoteArena:FireServer(value.Name)
	end)
	return card
end

function ArenaVote.start()
	local gui = Components.screenGui("ArenaVote", "Overlay")
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -90)
	panel.Size = UDim2.new(0, 0, 0, CARD_HEIGHT + 50)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundTransparency = 0.08
	panel.Active = true -- taps between the cards don't fire your weapon
	Theme.register(panel, "BackgroundColor3", "Panel")
	Components.corner(panel, Theme.Radius.Panel)
	Components.stroke(panel)
	panel.Parent = gui

	-- Shrinks the whole vote screen (never grows it) when it wouldn't fit:
	-- too many cards for a narrow screen, or a phone too short for it to
	-- fit between the status bar and the bottom margin.
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	local function updateScale()
		local screen = Responsive.viewport()
		local count = math.max(#arenaValues(), 1)
		local width = count * CARD_WIDTH + (count - 1) * 10 + 20
		local height = CARD_HEIGHT + 50
		local roomY = screen.Y - GuiService:GetGuiInset().Y - 90 - 60 -- bottom margin, status bar
		fit.Scale = math.clamp(math.min(screen.X * 0.94 / width, roomY / height), 0.5, 1)
	end
	Responsive.onResize(updateScale)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = panel

	local title = Components.textAt(panel, "", "label", "Gold", UDim2.new(0, 0, 0, 6), UDim2.new(1, 0, 0, 30))
	title.TextXAlignment = Enum.TextXAlignment.Center

	local row = Instance.new("Frame")
	row.Position = UDim2.new(0, 0, 0, 40)
	row.Size = UDim2.new(0, 0, 0, CARD_HEIGHT)
	row.AutomaticSize = Enum.AutomaticSize.X
	row.BackgroundTransparency = 1
	row.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	-- Cards are rebuilt when the arena list changes, and only their text
	-- when votes change.
	local cards: { [string]: TextButton } = {}

	local function updateCards()
		local mine = player:GetAttribute("VotedArena")
		for _, value in arenaValues() do
			local card = cards[value.Name]
			if card then
				local votes = card:FindFirstChild("Votes") :: TextLabel
				votes.Text = if value.Value == 1 then "1 vote" else `{value.Value} votes`
				local stroke = card:FindFirstChild("Picked") :: UIStroke
				stroke.Enabled = value.Name == mine
			end
		end
	end

	local function rebuild()
		for _, card in cards do
			card:Destroy()
		end
		table.clear(cards)
		for index, value in arenaValues() do
			local card = makeCard(value, row)
			card.LayoutOrder = index
			cards[value.Name] = card
		end
		updateCards()
		updateScale()
	end

	local function updateVisibility()
		local voting = ReplicatedStorage:GetAttribute("ArenaVoting") == true
			and ReplicatedStorage:GetAttribute("RoundState") == "Intermission"
		-- One arena (or none): nothing to vote on, so no vote screen.
		gui.Enabled = voting and #arenaValues() >= 2
	end

	local function updateTitle()
		local timeLeft = ReplicatedStorage:GetAttribute("TimeLeft") or 0
		local forced = ReplicatedStorage:GetAttribute("ArenaName") or ""
		title.Text = if forced ~= ""
			then `Next arena: {forced}  ({timeLeft}s)`
			else `Vote for the arena!  ({timeLeft}s)`
	end

	local function watch(value: Instance)
		if value:IsA("IntValue") then
			value.Changed:Connect(updateCards)
		end
	end

	VoteFolder.ChildAdded:Connect(function(value)
		watch(value)
		rebuild()
		updateVisibility()
	end)
	VoteFolder.ChildRemoved:Connect(function()
		rebuild()
		updateVisibility()
	end)
	for _, value in VoteFolder:GetChildren() do
		watch(value)
	end
	player:GetAttributeChangedSignal("VotedArena"):Connect(updateCards)
	ReplicatedStorage:GetAttributeChangedSignal("ArenaVoting"):Connect(updateVisibility)
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(updateVisibility)
	ReplicatedStorage:GetAttributeChangedSignal("TimeLeft"):Connect(updateTitle)
	ReplicatedStorage:GetAttributeChangedSignal("ArenaName"):Connect(updateTitle)

	rebuild()
	updateVisibility()
	updateTitle()
end

return ArenaVote
