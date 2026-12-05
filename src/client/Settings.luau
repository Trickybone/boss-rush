-- The settings menu (gear button on the left): Music and Sound effects
-- volume, 0 to 100%, in steps of 10.
--
-- It only changes what this player hears: it sets the Volume of the two
-- SoundGroups that SoundPlayer.luau makes on this computer. Music tracks are
-- in one group; every other sound (this player's own sounds and the sounds
-- the server plays in the world) is in the other.
--
-- The settings last for this visit only. Saving them for next time would
-- need a new remote and DataStore code on the server, which isn't worth it
-- for two numbers yet.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SoundPlayer = require(script.Parent.SoundPlayer)
local HowToPlay = require(script.Parent.HowToPlay)

local player = Players.LocalPlayer

local Settings = {}

local STEP = 10

type Slider = {
	label: string,
	group: SoundGroup,
	percent: number,
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stepButton(parent: Instance, text: string, anchorX: number, positionX: UDim): TextButton
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(anchorX, 0)
	button.Position = UDim2.new(positionX.Scale, positionX.Offset, 0, 26)
	button.Size = UDim2.new(0, 46, 0, 40) -- big enough to tap on a phone
	button.BackgroundColor3 = Color3.fromRGB(60, 80, 140)
	button.Font = Enum.Font.GothamBlack
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 22
	button.Text = text
	corner(button, 8)
	button.Parent = parent
	return button
end

-- One row: the name, then [-] [bar with the %] [+]. Tapping or dragging
-- along the bar also sets the value.
local function buildRow(panel: Frame, slider: Slider, order: number)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 68)
	row.BackgroundTransparency = 1
	row.Parent = panel

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0, 22)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = slider.label
	name.Parent = row

	local minus = stepButton(row, "-", 0, UDim.new(0, 0))
	local plus = stepButton(row, "+", 1, UDim.new(1, 0))

	local bar = Instance.new("TextButton") -- a button so taps on it register
	bar.AutoButtonColor = false
	bar.Text = ""
	bar.Position = UDim2.new(0, 54, 0, 26)
	bar.Size = UDim2.new(1, -108, 0, 40)
	bar.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
	corner(bar, 8)
	bar.Parent = row

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(255, 200, 60)
	fill.BorderSizePixel = 0
	corner(fill, 8)
	fill.Parent = bar

	local value = Instance.new("TextLabel")
	value.Size = UDim2.new(1, 0, 1, 0)
	value.BackgroundTransparency = 1
	value.Font = Enum.Font.GothamBold
	value.TextSize = 18
	value.TextColor3 = Color3.new(1, 1, 1)
	value.TextStrokeTransparency = 0.5
	value.ZIndex = 2
	value.Parent = bar

	local function set(percent: number)
		-- Round to the nearest step and keep it between 0 and 100.
		percent = math.clamp(math.floor(percent / STEP + 0.5) * STEP, 0, 100)
		slider.percent = percent
		slider.group.Volume = percent / 100
		fill.Size = UDim2.new(percent / 100, 0, 1, 0)
		fill.Visible = percent > 0
		value.Text = if percent == 0 then "Off" else `{percent}%`
	end

	minus.Activated:Connect(function()
		set(slider.percent - STEP)
	end)
	plus.Activated:Connect(function()
		set(slider.percent + STEP)
	end)

	-- Tap or drag on the bar: the value follows the finger / mouse.
	local function setFromX(x: number)
		local width = bar.AbsoluteSize.X
		if width > 0 then
			set((x - bar.AbsolutePosition.X) / width * 100)
		end
	end
	-- The press that started the drag (nil when not dragging). Remembering
	-- it means lifting another finger (e.g. the one on the thumbstick)
	-- doesn't end the drag.
	local dragInput: InputObject? = nil
	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
			setFromX(input.Position.X)
		end
	end)
	-- Follow the pointer anywhere on screen while dragging, so a fast drag
	-- past the end of the bar still reaches 0% or 100%.
	UserInputService.InputChanged:Connect(function(input)
		if not dragInput then
			return
		end
		local isTouchDrag = dragInput.UserInputType == Enum.UserInputType.Touch
		if
			(isTouchDrag and input == dragInput)
			or (not isTouchDrag and input.UserInputType == Enum.UserInputType.MouseMovement)
		then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragInput then
			dragInput = nil
		end
	end)

	set(slider.percent)
end

function Settings.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6 -- in front of the How to play screen if both are open
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Gear symbol; sits above the "?" button.
	local openButton = HowToPlay.sideButton(gui, "⚙", -126, 0)

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0, 320, 0, 226) -- fits even a small phone (667×375)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	panel.Active = true -- taps on the panel don't fire your weapon
	panel.Visible = false
	corner(panel, 12)
	panel.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 200, 60)
	stroke.Thickness = 2
	stroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.Position = UDim2.new(0, 18, 0, 12)
	title.Size = UDim2.new(1, -80, 0, 34)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 22
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Settings"
	title.Parent = panel

	local closeButton = Instance.new("TextButton")
	closeButton.Position = UDim2.new(1, -54, 0, 10)
	closeButton.Size = UDim2.new(0, 44, 0, 44)
	closeButton.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.TextSize = 20
	closeButton.Text = "X"
	corner(closeButton, 8)
	closeButton.Parent = panel

	local rows = Instance.new("Frame")
	rows.Position = UDim2.new(0, 18, 0, 60)
	rows.Size = UDim2.new(1, -36, 1, -70)
	rows.BackgroundTransparency = 1
	rows.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = rows

	buildRow(rows, { label = "Music", group = SoundPlayer.musicGroup, percent = 100 }, 1)
	buildRow(rows, { label = "Sound effects", group = SoundPlayer.effectsGroup, percent = 100 }, 2)

	openButton.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	closeButton.Activated:Connect(function()
		panel.Visible = false
	end)
end

return Settings
