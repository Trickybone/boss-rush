-- The "How to play" screen: a few short pages explaining the game. It opens
-- by itself once when the player joins (this script runs once per visit, so
-- a local flag is enough), and the "?" button on the left reopens it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local HowToPlay = {}

local ACCENT = Color3.fromRGB(255, 200, 60)

-- Shared look for the small round buttons on the left (also used by
-- Settings.luau, so the two buttons match).
-- `offsetY` places it on computers; `touchRow` on phones and tablets (see
-- Responsive.leftRow).
function HowToPlay.sideButton(gui: ScreenGui, text: string, offsetY: number, touchRow: number): TextButton
	local button = Instance.new("TextButton")
	button.Name = `{text}Button`
	Responsive.onInputChanged(function(touch)
		if touch then
			button.AnchorPoint, button.Position = Responsive.leftRow(touchRow, 12)
		else
			button.AnchorPoint = Vector2.new(0, 0.5)
			-- Above the DEV button (which sits at the middle of the left edge).
			button.Position = UDim2.new(0, 12, 0.5, offsetY)
		end
	end)
	button.Size = UDim2.new(0, 46, 0, 46) -- big enough to tap on a phone
	button.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
	button.BackgroundTransparency = 0.1
	button.Font = Enum.Font.GothamBlack
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 22
	button.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0) -- round
	c.Parent = button
	button.Parent = gui
	return button
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- "The Brute, The Warlock and The Summoner", read from the boss files so
-- a new boss shows up here without editing this script.
local function bossNames(): string
	local names = {}
	local folder = ReplicatedStorage:WaitForChild("Shared"):FindFirstChild("Bosses")
	if folder then
		for _, module in folder:GetChildren() do
			if module:IsA("ModuleScript") then
				local ok, boss = pcall(require, module)
				local name = ok and type(boss) == "table" and boss.DisplayName
				table.insert(names, if type(name) == "string" then name else module.Name)
			end
		end
	end
	table.sort(names)
	if #names == 0 then
		return ""
	elseif #names == 1 then
		return names[1]
	end
	return `{table.concat(names, ", ", 1, #names - 1)} and {names[#names]}`
end

local function pages(): { { title: string, body: string } }
	local bosses = bossNames()
	local bossLine = if bosses ~= "" then `\n• Bosses you might get: {bosses}.` else ""
	return {
		{
			title = "The goal",
			body = "Each round, one random player becomes the BOSS.\n\n"
				.. "Everyone else teams up to beat the boss before time runs out. "
				.. "If time runs out or every fighter falls, the boss wins!",
		},
		{
			title = "As a fighter",
			body = "• Click or tap to shoot. Hold to keep firing.\n"
				.. "• Earn points for damage, healing teammates and winning.\n"
				.. "• Spend points on new weapons in the shop: the Shop button, the L key, or the shop stand in the lobby.",
		},
		{
			title = "As the boss",
			body = "• Click or tap to attack.\n"
				.. "• Use your special abilities with Q, E and R (or the ability buttons on screen). "
				.. "They need time to recharge."
				.. bossLine,
		},
		{
			title = "Between rounds",
			body = "• Vote for the next arena on the vote screen.\n"
				.. "• Visit the shop to get ready for the next fight.\n\n"
				.. "Tap the ? button on the left any time to see this again. Have fun!",
		},
	}
end

function HowToPlay.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HowToPlay"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5 -- above the HUD, below the DEV panel
	gui.Parent = player:WaitForChild("PlayerGui")

	local openButton = HowToPlay.sideButton(gui, "?", -64, 1)

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	-- 90% of the screen, so it fits a small phone; capped by sizeLimit, so
	-- computers see the same size as before.
	panel.Size = UDim2.new(0.9, 0, 0.9, 0)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	panel.Active = true -- taps on the panel don't fire your weapon
	panel.Visible = false
	corner(panel, 12)
	panel.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(520, 340)
	sizeLimit.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT
	stroke.Thickness = 2
	stroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.Position = UDim2.new(0, 20, 0, 12)
	title.Size = UDim2.new(1, -90, 0, 34)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 24
	title.TextColor3 = ACCENT
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = panel

	local closeButton = Instance.new("TextButton")
	closeButton.Position = UDim2.new(1, -56, 0, 10)
	closeButton.Size = UDim2.new(0, 44, 0, 44)
	closeButton.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.TextSize = 20
	closeButton.Text = "X"
	corner(closeButton, 8)
	closeButton.Parent = panel

	-- The page text scrolls when it doesn't fit (small phone screens), so
	-- it never has to shrink to an unreadable size.
	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Position = UDim2.new(0, 20, 0, 58)
	bodyScroll.Size = UDim2.new(1, -40, 1, -130)
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 6
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.CanvasSize = UDim2.new()
	bodyScroll.Parent = panel

	local body = Instance.new("TextLabel")
	body.Size = UDim2.new(1, -12, 0, 0) -- room for the scroll bar
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.Gotham
	body.TextColor3 = Color3.new(1, 1, 1)
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Parent = bodyScroll

	Responsive.onResize(function(screen)
		body.TextSize = if screen.Y < Responsive.SMALL_HEIGHT then 15 else 18
	end)

	local function navButton(text: string, anchorX: number, positionX: UDim): TextButton
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(anchorX, 1)
		button.Position = UDim2.new(positionX.Scale, positionX.Offset, 1, -14)
		button.Size = UDim2.new(0, 120, 0, 46)
		button.BackgroundColor3 = Color3.fromRGB(60, 80, 140)
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextSize = 18
		button.Text = text
		corner(button, 8)
		button.Parent = panel
		return button
	end

	local backButton = navButton("Back", 0, UDim.new(0, 20))
	local nextButton = navButton("Next", 1, UDim.new(1, -20))

	local pageLabel = Instance.new("TextLabel")
	pageLabel.AnchorPoint = Vector2.new(0.5, 1)
	pageLabel.Position = UDim2.new(0.5, 0, 1, -24)
	pageLabel.Size = UDim2.new(0, 80, 0, 26)
	pageLabel.BackgroundTransparency = 1
	pageLabel.Font = Enum.Font.GothamBold
	pageLabel.TextSize = 16
	pageLabel.TextColor3 = Color3.fromRGB(170, 170, 180)
	pageLabel.Parent = panel

	local content = pages()
	local index = 1

	local function show(newIndex: number)
		index = math.clamp(newIndex, 1, #content)
		title.Text = content[index].title
		body.Text = content[index].body
		bodyScroll.CanvasPosition = Vector2.zero -- start each page at the top
		pageLabel.Text = `{index} / {#content}`
		backButton.Visible = index > 1
		nextButton.Text = if index == #content then "Let's go!" else "Next"
	end

	local function open()
		show(1)
		panel.Visible = true
	end

	local function close()
		panel.Visible = false
	end

	backButton.Activated:Connect(function()
		show(index - 1)
	end)
	nextButton.Activated:Connect(function()
		if index == #content then
			close()
		else
			show(index + 1)
		end
	end)
	closeButton.Activated:Connect(close)
	openButton.Activated:Connect(function()
		if panel.Visible then
			close()
		else
			open()
		end
	end)

	-- Close it when a match starts, so it doesn't cover the boss intro and
	-- the countdown. The ? button still reopens it.
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(function()
		if ReplicatedStorage:GetAttribute("RoundState") == "Starting" then
			close()
		end
	end)

	-- First join: open it once, after a moment so the game has loaded.
	-- It won't open by itself again this visit.
	-- Not if a match is already starting (it would cover the boss intro).
	task.delay(2, function()
		if ReplicatedStorage:GetAttribute("RoundState") ~= "Starting" then
			open()
		end
	end)
end

return HowToPlay
