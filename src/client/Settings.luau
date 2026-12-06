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

local UserInputService = game:GetService("UserInputService")

local SoundPlayer = require(script.Parent.SoundPlayer)
local HowToPlay = require(script.Parent.HowToPlay)
local Animations = require(script.Parent.Animations)
local Responsive = require(script.Parent.Responsive)
local MenuActions = require(script.Parent.MenuActions)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local Settings = {}

local STEP = 10

type Slider = {
	label: string,
	group: SoundGroup,
	percent: number,
}

-- One row: the name, then [-] [bar with the %] [+]. Tapping or dragging
-- along the bar also sets the value.
local function buildRow(content: Frame, slider: Slider, order: number)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.Parent = content
	Components.list(row, Theme.Spacing.xs)

	Components.label(row, slider.label, "label")

	-- The control line: the buttons sit at the edges, the bar fills between.
	local controls = Instance.new("Frame")
	controls.LayoutOrder = 2
	controls.Size = UDim2.new(1, 0, 0, Responsive.TAP) -- big enough to tap on a phone
	controls.BackgroundTransparency = 1
	controls.Parent = row

	local buttonSize = UDim2.new(0, 46, 1, 0)
	local minus = Components.button(controls, "-", { size = buttonSize, style = "heading" })
	local plus = Components.button(controls, "+", { size = buttonSize, style = "heading" })
	plus.AnchorPoint = Vector2.new(1, 0)
	plus.Position = UDim2.new(1, 0, 0, 0)

	-- The bar is a progress bar with the % written on it.
	local barView = Components.progressBar(controls, Responsive.TAP)
	local bar = barView.frame
	bar.Position = UDim2.new(0, 54, 0, 0)
	bar.Size = UDim2.new(1, -108, 1, 0)
	bar.Active = true -- so taps on it register

	local function set(percent: number)
		-- Round to the nearest step and keep it between 0 and 100.
		percent = math.clamp(math.floor(percent / STEP + 0.5) * STEP, 0, 100)
		slider.percent = percent
		slider.group.Volume = percent / 100
		barView.set(percent / 100, if percent == 0 then "Off" else `{percent}%`, true)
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

-- An On/Off row: the name, a short hint, then one button that flips and
-- shows the state (green = on).
local function buildToggleRow(
	content: Frame,
	label: string,
	hint: string,
	get: () -> boolean,
	set: (boolean) -> (),
	order: number
)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.Parent = content
	Components.list(row, Theme.Spacing.xs)

	Components.label(row, label, "label")
	local hintLabel = Components.label(row, hint, "small", "Muted")
	hintLabel.LayoutOrder = 2

	local button = Components.button(row, "", { height = 40 })
	button.LayoutOrder = 3
	local function refresh()
		local on = get()
		button.Text = if on then "On" else "Off"
		-- BgToken makes the button's hover colour follow the new colour.
		local token = if on then "Good" else "Raised"
		button:SetAttribute("BgToken", token)
		Theme.register(button, "BackgroundColor3", token)
	end
	button.Activated:Connect(function()
		set(not get())
		refresh()
	end)
	refresh()
end

function Settings.start()
	-- One above the How to play screen (same layer) so Settings is in front
	-- if both are open.
	local gui = Components.screenGui("Settings", "Menu", 1)

	-- Gear symbol; sits above the "?" button.
	local openButton = HowToPlay.sideButton(gui, "⚙", -126, 0)
	openButton.Visible = false -- the Settings tile (MenuTiles) opens this screen now

	local panel = Components.panel(gui, {
		name = "SettingsPanel",
		title = "Settings",
		size = UDim2.new(0, 320, 0, 320), -- fits even a small phone (667×375)
	})

	buildRow(panel.content, { label = "Music", group = SoundPlayer.musicGroup, percent = 100 }, 1)
	buildRow(panel.content, { label = "Sound effects", group = SoundPlayer.effectsGroup, percent = 100 }, 2)

	buildToggleRow(
		panel.content,
		"Combat stance",
		"Face your aim and strafe with a weapon.",
		Animations.isStanceEnabled,
		Animations.setStanceEnabled,
		3
	)

	openButton.Activated:Connect(function()
		panel.frame.Visible = not panel.frame.Visible
	end)
	MenuActions.register("Settings", function()
		panel.frame.Visible = true
	end)
end

return Settings
