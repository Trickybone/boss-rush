-- The DEV panel: testing tools, shown only to devs (the server sets the
-- IsDev attribute and re-checks every command, so this UI is just buttons).
-- Open it with the DEV button on the left or F2.
--
-- Also shows a "DEV MODE" label to everyone while a dev setting that
-- changes gameplay is on, so nobody judges balance with cheats active.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local DevPanel = {}

type Entry = {
	command: string,
	arg: any,
	label: () -> string,
	button: TextButton?,
}

local function onOff(value: any): string
	return if value then "ON" else "OFF"
end

local function attr(name: string): any
	return ReplicatedStorage:GetAttribute(name)
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- The panel's buttons, top to bottom. Headers have no command.
local entries: { Entry } = {
	{ command = "", label = function()
		return "MATCH"
	end },
	{ command = "StartNow", label = function()
		return "Start match now"
	end },
	{ command = "ToggleSolo", label = function()
		return `Solo mode (play alone): {onOff(attr("DevSolo"))}`
	end },
	{ command = "CycleSoloNpc", label = function()
		local kind = attr("DevSoloNpc")
		local text = if kind == "Boss" then "NPC boss (you fight)" elseif kind == "Dummy" then "Attacking dummy (you fight)" else "None (you're the boss)"
		return `Solo opponent: {text}`
	end },
	{ command = "ToggleShortTimers", label = function()
		return `Short timers: {onOff(attr("DevShortTimers"))}`
	end },
	{ command = "CycleBossType", label = function()
		local bossType = attr("DevBossType")
		return `Next boss: {if bossType == nil or bossType == "" then "Random" else bossType}`
	end },
	{ command = "CycleArena", label = function()
		local arena = attr("DevArena")
		return `Next arena: {if arena == nil or arena == "" then "Vote" else arena}`
	end },
	{ command = "CycleBossPlayer", label = function()
		local chosen = Players:GetPlayerByUserId(attr("DevBossUserId") or 0)
		return `Boss player: {if chosen then chosen.DisplayName else "Random"}`
	end },
	{ command = "EndRound", arg = "PlayersWin", label = function()
		return "End round: players win"
	end },
	{ command = "EndRound", arg = "BossWins", label = function()
		return "End round: boss wins"
	end },
	{ command = "", label = function()
		return "CHEATS"
	end },
	{ command = "ToggleNoCooldowns", label = function()
		return `No cooldowns: {onOff(attr("DevNoCooldowns"))}`
	end },
	{ command = "ToggleGod", label = function()
		return `God mode (me): {onOff(player:GetAttribute("DevGod"))}`
	end },
	{ command = "Heal", label = function()
		return "Heal me"
	end },
	{ command = "BossLow", label = function()
		return "Boss to 10% health"
	end },
	{ command = "SpawnDummy", label = function()
		return "Spawn dummy in front of me"
	end },
	{ command = "GivePoints", label = function()
		return "+1000 points"
	end },
	{ command = "DropSupply", label = function()
		return "Drop a supply crate"
	end },
	{ command = "DropMythic", label = function()
		return "Drop a Mythic crate (random)"
	end },
	{ command = "ToggleHazards", label = function()
		return `All hazards in every arena: {onOff(attr("DevAllHazards"))}`
	end },
	{ command = "", label = function()
		return "PROGRESSION"
	end },
	{ command = "GiveExp", label = function()
		return "+500 EXP"
	end },
	{ command = "AddBossWin", label = function()
		return "+1 boss win (Next boss, or random)"
	end },
	{ command = "NextDay", label = function()
		return "Daily reward: pretend a day passed"
	end },
}

local function buildPanel(gui: ScreenGui)
	local openButton = Instance.new("TextButton")
	openButton.BackgroundColor3 = Color3.fromRGB(150, 30, 30)
	openButton.Font = Enum.Font.GothamBlack
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.TextSize = 16
	openButton.Text = "DEV"
	corner(openButton, 8)
	openButton.Parent = gui

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0, 0.5)
	-- Placed now and whenever the player switches between touch and
	-- keyboard/mouse; the panel always sits right of the DEV button.
	Responsive.onInputChanged(function(touch)
		if touch then
			-- Beside the Shop button, clear of the thumbstick (see Responsive.leftRow).
			openButton.AnchorPoint, openButton.Position = Responsive.leftRow(2, 86)
			openButton.Size = UDim2.new(0, 60, 0, Responsive.TAP)
		else
			openButton.AnchorPoint = Vector2.new(0, 0.5)
			openButton.Position = UDim2.new(0, 12, 0.5, 0)
			openButton.Size = UDim2.new(0, 60, 0, 34)
		end
		panel.Position = UDim2.new(0, if touch then 156 else 82, 0.5, 0)
	end)
	panel.Size = UDim2.new(0, 270, 0.75, 0)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	panel.BackgroundTransparency = 0.05
	panel.Active = true -- taps on the panel don't fire your weapon
	panel.Visible = false
	corner(panel, 10)
	panel.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(150, 30, 30)
	stroke.Thickness = 2
	stroke.Parent = panel

	-- Reply from the server after each button press.
	local status = Instance.new("TextLabel")
	status.AnchorPoint = Vector2.new(0, 1)
	status.Position = UDim2.new(0, 10, 1, -6)
	status.Size = UDim2.new(1, -20, 0, 40)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Gotham
	status.TextSize = 13
	status.TextWrapped = true
	status.TextColor3 = Color3.fromRGB(200, 200, 210)
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = "Dev tools. Only devs see this."
	status.Parent = panel

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.new(0, 8, 0, 8)
	list.Size = UDim2.new(1, -16, 1, -56)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 5
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local function refresh()
		for _, entry in entries do
			if entry.button then
				local text = entry.label()
				entry.button.Text = text
				if string.find(text, ": ON", 1, true) then
					entry.button.BackgroundColor3 = Color3.fromRGB(40, 130, 70)
				elseif string.find(text, ": OFF", 1, true) then
					entry.button.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
				end
			end
		end
	end

	-- Switch between the two UI looks (Navy / Bright). Only for this visit;
	-- it isn't saved. It is a client-only change, so no server check needed.
	local lookButton = Components.button(list, `Look: {Theme.current()}`, {
		size = UDim2.new(1, -8, 0, Responsive.tapSize(32)),
		style = "body",
	})
	lookButton.LayoutOrder = 0
	lookButton.Activated:Connect(function()
		Theme.set(if Theme.current() == "Navy" then "Bright" else "Navy")
		lookButton.Text = `Look: {Theme.current()}`
	end)

	local busy = false
	for index, entry in entries do
		if entry.command == "" then
			local header = Instance.new("TextLabel")
			header.LayoutOrder = index
			header.Size = UDim2.new(1, -8, 0, 22)
			header.BackgroundTransparency = 1
			header.Font = Enum.Font.GothamBlack
			header.TextSize = 13
			header.TextColor3 = Color3.fromRGB(255, 120, 120)
			header.TextXAlignment = Enum.TextXAlignment.Left
			header.Text = entry.label()
			header.Parent = list
		else
			local button = Instance.new("TextButton")
			button.LayoutOrder = index
			button.Size = UDim2.new(1, -8, 0, Responsive.tapSize(32))
			button.BackgroundColor3 = Color3.fromRGB(60, 80, 140)
			button.Font = Enum.Font.GothamBold
			button.TextSize = 14
			button.TextColor3 = Color3.new(1, 1, 1)
			corner(button, 6)
			button.Parent = list
			entry.button = button

			button.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, reply = pcall(function()
					return Remotes.DevCommand:InvokeServer(entry.command, entry.arg)
				end)
				busy = false
				status.Text = if ok then tostring(reply) else "Couldn't reach the server."
				refresh()
			end)
		end
	end

	local function toggle()
		panel.Visible = not panel.Visible
		refresh()
	end
	openButton.Activated:Connect(toggle)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.F2 then
			toggle()
		end
	end)

	for _, name in { "DevSolo", "DevShortTimers", "DevNoCooldowns", "DevBossType", "DevBossUserId", "DevArena", "DevSoloNpc" } do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(refresh)
	end
	player:GetAttributeChangedSignal("DevGod"):Connect(refresh)
	refresh()
end

-- "DEV MODE: ..." label, seen by everyone while a gameplay cheat is on.
local function buildIndicator(gui: ScreenGui)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 84)
	-- A little more room under the boss bar on phones.
	Responsive.onResize(function(screen)
		label.Position = UDim2.new(0.5, 0, 0, if screen.Y < Responsive.SMALL_HEIGHT then 88 else 84)
	end)
	-- Up to 420 wide, narrower on small phones (it sits under the boss bar).
	label.Size = UDim2.new(1, -24, 0, 22)
	label.BackgroundColor3 = Color3.fromRGB(150, 30, 30)
	label.BackgroundTransparency = 0.2
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Visible = false
	corner(label, 6)
	label.Parent = gui
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(420, 22)
	sizeLimit.Parent = label
	label.TextScaled = true
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 13
	textLimit.MinTextSize = 9
	textLimit.Parent = label

	local function update()
		local active = {}
		if attr("DevNoCooldowns") then
			table.insert(active, "no cooldowns")
		end
		if attr("DevSolo") then
			local npc = attr("DevSoloNpc")
			table.insert(active, if npc == "Boss" then "solo vs NPC boss" elseif npc == "Dummy" then "solo vs attacking dummy" else "solo")
		end
		if attr("DevShortTimers") then
			table.insert(active, "short timers")
		end
		if player:GetAttribute("DevGod") then
			table.insert(active, "god mode")
		end
		label.Visible = #active > 0
		label.Text = `DEV MODE: {table.concat(active, ", ")}`
	end
	for _, name in { "DevSolo", "DevShortTimers", "DevNoCooldowns", "DevSoloNpc" } do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(update)
	end
	player:GetAttributeChangedSignal("DevGod"):Connect(update)
	update()
end

function DevPanel.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = Theme.Layer.Dev
	gui.Parent = player:WaitForChild("PlayerGui")

	buildIndicator(gui)

	-- The panel itself only for devs. IsDev is set by the server shortly
	-- after joining, so wait for it.
	local built = false
	local function check()
		if not built and player:GetAttribute("IsDev") then
			built = true
			buildPanel(gui)
		end
	end
	player:GetAttributeChangedSignal("IsDev"):Connect(check)
	check()
end

return DevPanel
