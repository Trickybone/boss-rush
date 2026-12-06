-- Callout wheel: fighters hold Q to open a wheel of quick messages, point
-- the mouse at one and let go to send it (or click it). On phones and
-- tablets a "!" button opens the wheel; tap a message to send it.
-- The boss doesn't get the wheel: Q is one of its abilities.
--
-- The server (Callouts.luau) checks and rate-limits every message and
-- sends it to the sender's team, which shows it here as a line of text
-- and, for some messages, a marker where the sender stood.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CalloutList = require(Shared.Callouts)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local HowToPlay = require(script.Parent.HowToPlay)

local player = Players.LocalPlayer

local CalloutWheel = {}

local RADIUS = 110
local DEADZONE = 30 -- the mouse must be this far from the middle to pick

-- Can the local player use callouts right now?
local function canCallout(): boolean
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return false
	end
	if not (player.Team and player.Team.Name == "Players") then
		return false
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- A marker in the world where a teammate called out, for a few seconds.
local function ping(position: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + Vector3.new(0, 4, 0)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 140, 0, 46)
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextSize = 18
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.Text = `▼\n{text}`
	l.Parent = billboard

	anchor.Parent = workspace
	Debris:AddItem(anchor, 5)
end

function CalloutWheel.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Callouts"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true -- so the mouse position lines up with the wheel
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The wheel.
	local wheel = Instance.new("Frame")
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.Position = UDim2.new(0.5, 0, 0.5, 0)
	wheel.Size = UDim2.new(0, RADIUS * 2 + 140, 0, RADIUS * 2 + 60)
	wheel.BackgroundTransparency = 1
	wheel.Visible = false
	wheel.Parent = gui

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.Position = UDim2.new(0.5, 0, 0.5, 0)
	hint.Size = UDim2.new(0, 90, 0, 90)
	hint.BackgroundColor3 = Color3.new(0, 0, 0)
	hint.BackgroundTransparency = 0.4
	hint.Font = Enum.Font.GothamBold
	hint.TextSize = 13
	hint.TextWrapped = true
	hint.TextColor3 = Color3.new(1, 1, 1)
	hint.Text = "CALLOUT"
	local hintCorner = Instance.new("UICorner")
	hintCorner.CornerRadius = UDim.new(1, 0)
	hintCorner.Parent = hint
	hint.Parent = wheel

	local selected: number? = nil
	local options: { TextButton } = {}
	local count = #CalloutList

	local function close()
		wheel.Visible = false
		selected = nil
	end

	local function send(index: number)
		close()
		Remotes.Callout:FireServer(index)
	end

	local function highlight(index: number?)
		selected = index
		for i, button in options do
			button.BackgroundTransparency = if i == index then 0.05 else 0.35
			button.Size = if i == index then UDim2.new(0, 132, 0, 40) else UDim2.new(0, 120, 0, 36)
		end
	end

	for i, callout in CalloutList do
		-- Start at the top and go clockwise.
		local angle = (i - 1) / count * math.pi * 2 - math.pi / 2
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.new(0.5, math.cos(angle) * RADIUS, 0.5, math.sin(angle) * RADIUS)
		button.Size = UDim2.new(0, 120, 0, 36)
		button.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
		button.BackgroundTransparency = 0.35
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = callout.Color or Color3.new(1, 1, 1)
		button.Text = callout.Text
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = button
		button.Activated:Connect(function()
			send(i)
		end)
		button.Parent = wheel
		options[i] = button
	end

	local function open()
		if not canCallout() then
			return
		end
		highlight(nil)
		hint.Text = if Responsive.touchOnly() then "Tap a message" else "Point, then\nlet go of Q"
		wheel.Visible = true
	end

	-- Which option the mouse points at (by angle from the middle).
	local function optionUnderMouse(): number?
		local mouse = UserInputService:GetMouseLocation()
		local center = wheel.AbsolutePosition + wheel.AbsoluteSize / 2
		local offset = mouse - center
		if offset.Magnitude < DEADZONE then
			return nil
		end
		local angle = math.atan2(offset.Y, offset.X) + math.pi / 2
		local step = math.pi * 2 / count
		return math.floor((angle % (math.pi * 2)) / step + 0.5) % count + 1
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.Q then
			open()
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if wheel.Visible and input.UserInputType == Enum.UserInputType.MouseMovement then
			highlight(optionUnderMouse())
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Q and wheel.Visible then
			local choice = selected or optionUnderMouse()
			if choice then
				send(choice)
			else
				close()
			end
		end
	end)

	-- Phones and tablets: a "!" button on the left opens the wheel.
	local touchButton = HowToPlay.sideButton(gui, "!", 64, 3)
	touchButton.Visible = false
	touchButton.Activated:Connect(function()
		if wheel.Visible then
			close()
		else
			open()
		end
	end)

	-- Messages from teammates: a line on the left, above the bottom.
	local feed = Instance.new("Frame")
	feed.AnchorPoint = Vector2.new(0.5, 1)
	feed.Position = UDim2.new(0.5, 0, 1, -110)
	feed.Size = UDim2.new(0, 360, 0, 90)
	feed.BackgroundTransparency = 1
	feed.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 2)
	layout.Parent = feed

	local messageCount = 0
	Remotes.Callout.OnClientEvent:Connect(function(sender: string, index: number, position: Vector3?)
		local callout = CalloutList[index]
		if not callout then
			return
		end
		messageCount += 1
		local line = Instance.new("TextLabel")
		line.LayoutOrder = messageCount
		line.AutomaticSize = Enum.AutomaticSize.X
		line.Size = UDim2.new(0, 0, 0, 22)
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.45
		line.Font = Enum.Font.GothamBold
		line.TextSize = 15
		line.TextColor3 = callout.Color or Color3.new(1, 1, 1)
		line.Text = `  {sender}: {callout.Text}  `
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = line
		line.Parent = feed
		Debris:AddItem(line, 5)
		-- Keep the newest 3.
		local lines = {}
		for _, child in feed:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(lines, child)
			end
		end
		table.sort(lines, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 1, #lines - 3 do
			lines[i]:Destroy()
		end
		if typeof(position) == "Vector3" then
			ping(position, `{sender}: {callout.Text}`, callout.Color or Color3.new(1, 1, 1))
		end
	end)

	-- Show the "!" button only when it can be used; close the wheel when
	-- the round ends or you die.
	task.spawn(function()
		while true do
			local usable = canCallout()
			touchButton.Visible = usable and Responsive.touchOnly()
			if not usable and wheel.Visible then
				close()
			end
			task.wait(0.25)
		end
	end)
end

return CalloutWheel
