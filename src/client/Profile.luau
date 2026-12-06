-- The Profile panel (★ button on the left, or press P): your level and
-- EXP, daily streak, skills, boss mastery and titles. Picking a title asks
-- the server (SetTitle), which checks you've earned it.
--
-- Also shows progression notes from the server (ProgressNotice: level up,
-- skill level up, new title, daily reward) as small notes on the right
-- that stack, so several at once don't hide each other.
--
-- Everything shown comes from player attributes the server sets (see
-- PlayerData.luau); the maths is the shared ProgressionRules.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared:WaitForChild("Progression"))
local ProgressionRules = require(Shared:WaitForChild("ProgressionRules"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local HowToPlay = require(script.Parent.HowToPlay)
local MenuActions = require(script.Parent.MenuActions)

local player = Players.LocalPlayer

local Profile = {}

local GOLD = Color3.fromRGB(255, 200, 60)
local GREY = Color3.fromRGB(150, 150, 160)

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextSize = 14
	label.TextWrapped = true
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

local function decode(attribute: string): { [string]: any }
	local ok, value = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute(attribute) or "{}")
	return if ok and type(value) == "table" then value else {}
end

-- Every boss definition by id (file name), read from the boss files so a
-- new boss shows up here without editing this script.
local function bossDefs(): { [string]: any }
	local defs = {}
	local folder = Shared:FindFirstChild("Bosses")
	if folder then
		for _, module in folder:GetChildren() do
			if module:IsA("ModuleScript") then
				local ok, def = pcall(require, module)
				if ok and type(def) == "table" then
					defs[module.Name] = def
				end
			end
		end
	end
	return defs
end

-- The player's progress, rebuilt from attributes (enough for the shared
-- maths; bonuses aren't needed here).
local function currentProgress(): ProgressionRules.Progress
	local progress = ProgressionRules.defaultProgress()
	progress.Exp = player:GetAttribute("TotalExp") or 0
	progress.Title = player:GetAttribute("Title") or ""
	progress.DailyStreak = player:GetAttribute("DailyStreak") or 0
	for id in Progression.Skills do
		progress.Skills[id] = player:GetAttribute(`Skill_{id}`) or 0
	end
	for id, wins in decode("BossMastery") do
		if type(wins) == "number" then
			progress.Mastery[id] = wins
		end
	end
	return progress
end

local function percent(fraction: number): string
	return `{math.floor(fraction * 1000 + 0.5) / 10}%`
end

-- Small notes on the right for ProgressNotice messages.
local function buildNotes(gui: ScreenGui)
	local holder = Instance.new("Frame")
	holder.Name = "ProgressNotes"
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Position = UDim2.new(1, -12, 0.55, 0)
	holder.Size = UDim2.new(0, 300, 0, 260)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder

	local count = 0
	Remotes:WaitForChild("ProgressNotice").OnClientEvent:Connect(function(message: string)
		count += 1
		local note = text({
			LayoutOrder = count,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0.15,
			BackgroundColor3 = Color3.fromRGB(25, 25, 32),
			Font = Enum.Font.GothamBold,
			TextColor3 = GOLD,
			Text = message,
		})
		corner(note, 8)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 10)
		padding.PaddingRight = UDim.new(0, 10)
		padding.PaddingTop = UDim.new(0, 6)
		padding.PaddingBottom = UDim.new(0, 6)
		padding.Parent = note
		note.Parent = holder
		task.delay(5, function()
			note:Destroy()
		end)
	end)
end

function Profile.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Profile"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	buildNotes(gui)

	-- Above the gear button on computers; the row below Shop on phones.
	local openButton = HowToPlay.sideButton(gui, "★", -188, 3)

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0.9, 0, 0.9, 0)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	panel.Active = true -- taps on the panel don't fire your weapon
	panel.Visible = false
	corner(panel, 12)
	panel.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(540, 520)
	sizeLimit.Parent = panel

	text({
		Position = UDim2.new(0, 20, 0, 12),
		Size = UDim2.new(0.6, 0, 0, 30),
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		Text = "Profile",
	}).Parent = panel

	local closeButton = Instance.new("TextButton")
	local closeSize = Responsive.tapSize(34)
	closeButton.Position = UDim2.new(1, -14 - closeSize, 0, 12)
	closeButton.Size = UDim2.new(0, closeSize, 0, closeSize)
	closeButton.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.TextSize = 18
	closeButton.Text = "X"
	corner(closeButton, 8)
	closeButton.Parent = panel

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.new(0, 12, 0, 56)
	list.Size = UDim2.new(1, -24, 1, -68)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local order = 0
	local function add(instance: GuiObject)
		order += 1
		instance.LayoutOrder = order
		instance.Parent = list
	end

	local function line(message: string, props: { [string]: any }?)
		local label = text({
			Size = UDim2.new(1, -10, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = message,
		})
		for key, value in props or {} do
			(label :: any)[key] = value
		end
		add(label)
	end

	local function heading(title: string)
		line(title, { Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = GOLD })
	end

	-- A row with text on the left and a button on the right.
	local function buttonRow(left: string, buttonText: string, enabled: boolean, onClick: () -> ())
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -10, 0, Responsive.tapSize(32))
		row.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
		corner(row, 6)
		text({
			Position = UDim2.new(0, 10, 0, 0),
			Size = UDim2.new(1, -120, 1, 0),
			Text = left,
			TextSize = 13,
			TextColor3 = if enabled then Color3.new(1, 1, 1) else GREY,
		}).Parent = row
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		button.Size = UDim2.new(0, 100, 1, -6)
		button.BackgroundColor3 = if enabled then Color3.fromRGB(60, 90, 160) else Color3.fromRGB(55, 55, 62)
		button.AutoButtonColor = enabled
		button.Font = Enum.Font.GothamBold
		button.TextSize = 13
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Text = buttonText
		corner(button, 6)
		button.Parent = row
		if enabled then
			button.Activated:Connect(onClick)
		end
		add(row)
	end

	local function refresh()
		if not panel.Visible then
			return
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		order = 0

		local progress = currentProgress()
		local defs = bossDefs()
		local level, into, needed = ProgressionRules.levelFromExp(progress.Exp)

		-- Level and daily streak.
		local title = player:GetAttribute("Title") or ""
		line(
			`Level {level}` .. (if needed > 0 then `  ·  {into} / {needed} EXP to level {level + 1}` else "  ·  max level"),
			{ Font = Enum.Font.GothamBold, TextSize = 18 }
		)
		line(if title ~= "" then `Title: {title}` else "Title: none (pick one below)", { TextColor3 = GREY })
		local streak = progress.DailyStreak
		line(
			if streak > 0
				then `Daily login streak: {streak} day{if streak == 1 then "" else "s"}. Come back tomorrow for more points!`
				else "Daily login reward: play once a day for bonus points.",
			{ TextColor3 = GREY, TextSize = 13 }
		)

		-- Skills.
		heading("Skills (they grow as you play)")
		local skillIds = {}
		for id in Progression.Skills do
			table.insert(skillIds, id)
		end
		table.sort(skillIds, function(a, b)
			return (Progression.Skills[a].Order or 99) < (Progression.Skills[b].Order or 99)
		end)
		for _, id in skillIds do
			local skill = Progression.Skills[id]
			local uses = math.floor(progress.Skills[id] or 0)
			local skillLevel = ProgressionRules.skillLevel(id, uses)
			local bonus = ProgressionRules.skillBonus(id, uses)
			local bonusText = if id == "Regen" then `{percent(bonus)} health/s` else `+{percent(bonus)}`
			local progressText = if skillLevel < skill.MaxLevel
				then `  ·  next level: {uses} / {ProgressionRules.usesForLevel(id, skillLevel + 1)} {skill.Uses}`
				else "  ·  maxed!"
			line(`{skill.Name}  Lv {skillLevel}/{skill.MaxLevel}  ({bonusText})`, { Font = Enum.Font.GothamBold })
			line(`{skill.Description}{progressText}`, { TextColor3 = GREY, TextSize = 12 })
		end

		-- Boss mastery.
		heading("Boss mastery (wins as each boss)")
		local ids = {}
		for id in defs do
			table.insert(ids, id)
		end
		table.sort(ids)
		for _, id in ids do
			local wins = progress.Mastery[id] or 0
			local nextStep = nil
			for _, step in ProgressionRules.masterySteps(defs[id]) do
				if wins < step.Wins then
					nextStep = step
					break
				end
			end
			local nextText = if nextStep then `  ·  next title "{nextStep.Title}" at {nextStep.Wins} wins` else "  ·  all titles earned!"
			line(`{defs[id].DisplayName or id}: {wins} win{if wins == 1 then "" else "s"}{nextText}`)
		end

		-- Titles.
		heading("Titles")
		buttonRow("No title", if title == "" then "In use" else "Use", title ~= "", function()
			Remotes.SetTitle:FireServer("")
		end)
		for _, info in ProgressionRules.allTitles(progress, defs) do
			local inUse = info.Title == title
			local buttonText = if inUse then "In use" elseif info.Earned then "Use" else "Locked"
			buttonRow(`{info.Title}  ·  {info.Need}`, buttonText, info.Earned and not inUse, function()
				Remotes.SetTitle:FireServer(info.Title)
			end)
		end
	end

	local function toggle()
		panel.Visible = not panel.Visible
		refresh()
	end
	openButton.Activated:Connect(toggle)
	closeButton.Activated:Connect(toggle)
	-- The lobby tiles and pads open it (Daily too: the daily streak is
	-- shown in this screen; the reward itself is paid by the server).
	local function show()
		if not panel.Visible then
			toggle()
		end
	end
	MenuActions.register("Profile", show)
	MenuActions.register("Daily", show)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.P then
			toggle()
		end
	end)
	for _, name in { "TotalExp", "Title", "DailyStreak", "BossMastery" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	for id in Progression.Skills do
		player:GetAttributeChangedSignal(`Skill_{id}`):Connect(refresh)
	end
end

return Profile
