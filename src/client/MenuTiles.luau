-- The lobby tile menu: a column of big, colourful, rounded tiles down the
-- left edge (a compact row along the top on phones). Each tile opens one of
-- the existing screens through MenuActions. A points counter with a coin
-- sits at the bottom-left.
--
-- Tiles only show in the lobby (see MenuRules.tilesVisible), so the combat
-- HUD stays clean during a fight. This is only buttons: every screen still
-- has its own button and key, and the server decides everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local MenuRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MenuRules"))
local Responsive = require(script.Parent.Responsive)
local MenuActions = require(script.Parent.MenuActions)
local MenuIcons = require(script.Parent.UI.MenuIcons)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local MenuTiles = {}

-- One bright colour per tile (the same in both looks, like game-menu icons).
local TILE_COLORS: { [string]: Color3 } = {
	Weapons = Color3.fromRGB(255, 96, 84),
	Gadgets = Color3.fromRGB(46, 204, 130),
	Cosmetics = Color3.fromRGB(255, 110, 196),
	Profile = Color3.fromRGB(64, 156, 255),
	Daily = Color3.fromRGB(255, 176, 32),
	Settings = Color3.fromRGB(150, 120, 255),
}

-- The player's team name, or nil.
local function teamName(): string?
	return if player.Team then player.Team.Name else nil
end

type Tile = { button: TextButton, label: TextLabel }

local function buildTile(parent: Instance, info): Tile
	local color = TILE_COLORS[info.id] or Color3.new(0.5, 0.5, 0.5)

	local button = Instance.new("TextButton")
	button.Name = `Tile_{info.id}`
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	Components.corner(button, 16)

	-- A thick darker rim and a soft top shine make it look chunky.
	local rim = Instance.new("UIStroke")
	rim.Color = color:Lerp(Color3.new(0, 0, 0), 0.45)
	rim.Thickness = 3
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = button

	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 205))
	shine.Rotation = 90
	shine.Parent = button

	-- The icon fills the top part; the label sits along the bottom.
	local iconArea = Instance.new("Frame")
	iconArea.Name = "IconArea"
	iconArea.BackgroundTransparency = 1
	iconArea.Position = UDim2.fromScale(0.1, 0.06)
	iconArea.Size = UDim2.fromScale(0.8, 0.62)
	iconArea.Parent = button
	local icon = MenuIcons.build(iconArea, info.id, color)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(1, 1)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0, 0.68)
	label.Size = UDim2.fromScale(1, 0.30)
	label.Font = Theme.Font.Heading
	label.TextScaled = true
	label.Text = info.label
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = button
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 10
	limit.MaxTextSize = 20
	limit.Parent = label
	local outline = Instance.new("UIStroke")
	outline.Color = color:Lerp(Color3.new(0, 0, 0), 0.6)
	outline.Thickness = 2
	outline.Parent = label

	-- A little pop on hover and press.
	local scale = Instance.new("UIScale")
	scale.Parent = button
	local function grow(to: number)
		TweenService:Create(scale, TweenInfo.new(Theme.Motion.Press), { Scale = to }):Play()
	end
	button.MouseEnter:Connect(function()
		grow(1.06)
	end)
	button.MouseLeave:Connect(function()
		grow(1)
	end)
	button.MouseButton1Down:Connect(function()
		grow(0.94)
	end)
	button.MouseButton1Up:Connect(function()
		grow(1.06)
	end)
	button.Activated:Connect(function()
		MenuActions.open(info.id)
	end)

	button.Parent = parent
	return { button = button, label = label }
end

-- The coin and the player's points, bottom-left.
local function buildCounter(parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = "PointsCounter"
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Size = UDim2.fromOffset(150, 44)
	frame.BorderSizePixel = 0
	Theme.register(frame, "BackgroundColor3", "Panel")
	Components.corner(frame, Theme.Radius.Pill)
	Components.stroke(frame, "Gold", 2)

	local coin = Instance.new("Frame")
	coin.BackgroundTransparency = 1
	coin.Position = UDim2.new(0, 6, 0.5, -16)
	coin.Size = UDim2.fromOffset(32, 32)
	coin.Parent = frame
	MenuIcons.build(coin, "Coin", Color3.fromRGB(190, 120, 0)).Size = UDim2.fromScale(1, 1)

	local amount = Components.label(frame, "0", "heading", "Gold")
	amount.AutomaticSize = Enum.AutomaticSize.None
	amount.Position = UDim2.new(0, 44, 0, 0)
	amount.Size = UDim2.new(1, -52, 1, 0)
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = Theme.TextSize.Heading
	limit.MinTextSize = 12
	limit.Parent = amount

	local function update()
		amount.Text = MenuRules.formatPoints(player:GetAttribute("Points"))
	end
	player:GetAttributeChangedSignal("Points"):Connect(update)
	update()

	frame.Parent = parent
	return frame
end

function MenuTiles.start()
	-- Under the shop and other menus (HUD layer), so they cover the tiles.
	local gui = Components.screenGui("MenuTiles", "HUD")

	local holder = Instance.new("Frame")
	holder.Name = "Tiles"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = gui

	local tiles: { Tile } = {}
	for _, info in MenuRules.Tiles do
		table.insert(tiles, buildTile(holder, info))
	end
	local counter = buildCounter(holder)

	local function layout()
		local screen = Responsive.viewport()
		local spec = MenuRules.layout(screen, Responsive.touchOnly(), #tiles)
		for index, tile in tiles do
			local at = MenuRules.tilePosition(spec, index)
			tile.button.Position = UDim2.fromOffset(at.X, at.Y)
			tile.button.Size = UDim2.fromOffset(spec.tile.X, spec.tile.Y)
			-- Phone tiles are small: the label gets more of the tile.
			tile.label.Visible = true
		end
		if Responsive.touchOnly() then
			-- Beside the tile row would clash with Roblox's thumbstick, so
			-- the counter goes at the top, after the row.
			counter.AnchorPoint = Vector2.new(0, 0)
			counter.Size = UDim2.fromOffset(110, 36)
			local last = MenuRules.tilePosition(spec, #tiles)
			counter.Position = UDim2.fromOffset(last.X + spec.tile.X + 8, spec.origin.Y + 6)
		else
			counter.AnchorPoint = Vector2.new(0, 1)
			counter.Size = UDim2.fromOffset(150, 44)
			-- Bottom-left corner; the tiles stop above it (MenuRules BOTTOM_RESERVE).
			counter.Position = UDim2.new(0, 8, 1, -12)
		end
	end
	Responsive.onResize(layout)
	Responsive.onInputChanged(layout)

	local function updateVisibility()
		holder.Visible = MenuRules.tilesVisible(ReplicatedStorage:GetAttribute("RoundState"), teamName(), false)
	end
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(updateVisibility)
	player:GetPropertyChangedSignal("Team"):Connect(updateVisibility)
	updateVisibility()
end

return MenuTiles
