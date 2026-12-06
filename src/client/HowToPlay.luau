-- The "How to play" screen: a few short pages explaining the game. It opens
-- by itself once when the player joins (this script runs once per visit, so
-- a local flag is enough), and the "?" button on the left reopens it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local HowToPlay = {}

-- Shared look for the small round buttons on the left (also used by
-- Settings.luau, so the two buttons match).
-- `offsetY` places it on computers; `touchRow` on phones and tablets (see
-- Responsive.leftRow). With `rightCorner` both are ignored: the button goes
-- to the right side instead (see below).
function HowToPlay.sideButton(
	gui: ScreenGui,
	text: string,
	offsetY: number,
	touchRow: number,
	rightCorner: boolean?
): TextButton
	local button = Instance.new("TextButton")
	button.Name = `{text}Button`
	Responsive.onInputChanged(function(touch)
		if rightCorner then
			-- Right edge. Computers: bottom-right, above the gadget button.
			-- Phones: top-right, left of the DEV tab (clear of the kill feed and the
			-- jump, sprint and ability buttons at the bottom).
			button.AnchorPoint = Vector2.new(1, if touch then 0 else 1)
			button.Position = if touch then UDim2.new(1, -68, 0, 4) else UDim2.new(1, -16, 1, -90)
		elseif touch then
			button.AnchorPoint, button.Position = Responsive.leftRow(touchRow, 12)
		else
			button.AnchorPoint = Vector2.new(0, 0.5)
			-- Above the DEV button (which sits at the middle of the left edge).
			button.Position = UDim2.new(0, 12, 0.5, offsetY)
		end
	end)
	button.Size = UDim2.new(0, 46, 0, 46) -- big enough to tap on a phone
	button.AutoButtonColor = false
	button.BackgroundTransparency = 0.1
	button.Font = Theme.Font.Heading
	button.TextSize = Theme.TextSize.Heading
	button.Text = text
	Theme.register(button, "BackgroundColor3", "Panel")
	Theme.register(button, "TextColor3", "Gold")
	Components.corner(button, Theme.Radius.Pill) -- round
	Components.stroke(button)
	button.Parent = gui
	return button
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
	local gui = Components.screenGui("HowToPlay", "Menu")

	local openButton = HowToPlay.sideButton(gui, "?", -64, 1, true)

	-- 90% of the screen, so it fits a small phone; capped by maxSize, so
	-- computers see the same size as before.
	local panel = Components.panel(gui, {
		name = "HowToPlayPanel",
		title = "",
		size = UDim2.new(0.9, 0, 0.9, 0),
		maxSize = Vector2.new(520, 340),
		footer = true,
	})
	local title = panel.title

	-- The page text scrolls when it doesn't fit (small phone screens), so
	-- it never has to shrink to an unreadable size.
	local bodyScroll = Components.scrollList(panel.content)

	local body = Components.label(bodyScroll, "", "label")
	body.TextYAlignment = Enum.TextYAlignment.Top

	Responsive.onResize(function(screen)
		body.TextSize = if screen.Y < Responsive.SMALL_HEIGHT then Theme.TextSize.Body else Theme.TextSize.Label
	end)

	-- Back on the left, Next on the right, the page number between them.
	local footer = panel.footer :: Frame
	local function navButton(text: string, kind: string, anchorX: number): TextButton
		local button = Components.button(footer, text, {
			kind = kind,
			size = UDim2.new(0, 120, 1, 0),
		})
		button.AnchorPoint = Vector2.new(anchorX, 0)
		button.Position = UDim2.new(anchorX, 0, 0, 0)
		return button
	end

	local backButton = navButton("Back", "secondary", 0)
	local nextButton = navButton("Next", "primary", 1)

	local pageLabel = Components.label(footer, "", "label", "Muted")
	pageLabel.AutomaticSize = Enum.AutomaticSize.None
	pageLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	pageLabel.Position = UDim2.new(0.5, 0, 0.5, 0)
	pageLabel.Size = UDim2.new(0, 80, 1, 0)
	pageLabel.TextXAlignment = Enum.TextXAlignment.Center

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
		panel.frame.Visible = true
	end

	local function close()
		panel.frame.Visible = false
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
	-- (the panel's X button already hides it)
	openButton.Activated:Connect(function()
		if panel.frame.Visible then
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
