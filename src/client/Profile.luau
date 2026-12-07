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
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local Profile = {}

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
		local note = Instance.new("Frame")
		note.LayoutOrder = count
		note.Size = UDim2.new(1, 0, 0, 0)
		note.AutomaticSize = Enum.AutomaticSize.Y
		note.BackgroundTransparency = 0.05
		Theme.register(note, "BackgroundColor3", "Panel")
		Components.corner(note, Theme.Radius.Button)
		Components.stroke(note, "Gold")
		Components.padding(note, Theme.Spacing.sm, Theme.Spacing.md)
		local text = Components.label(note, message, "label", "Gold")
		text.TextXAlignment = Enum.TextXAlignment.Right
		note.Parent = holder
		task.delay(5, function()
			note:Destroy()
		end)
	end)
end

function Profile.start()
	local gui = Components.screenGui("Profile", "Menu")

	buildNotes(gui)

	-- Above the gear button on computers; the row below Shop on phones.
	local openButton = HowToPlay.sideButton(gui, "★", -188, 3)
	openButton.Visible = false -- the Profile tile (MenuTiles) opens this screen now

	local profilePanel = Components.panel(gui, {
		name = "ProfilePanel",
		title = "Profile",
		size = UDim2.new(0.9, 0, 0.9, 0),
		maxSize = Vector2.new(540, 520),
	})
	local panel = profilePanel.frame
	local list = Components.scrollList(profilePanel.content, Theme.Spacing.sm)

	local order = 0
	local function add(instance: GuiObject)
		order += 1
		instance.LayoutOrder = order
		instance.Parent = list
	end

	-- A text line. `style` is a Components text style, `token` a colour token.
	local function line(message: string, style: string?, token: string?): TextLabel
		local label = Components.label(list, message, style or "body", token)
		add(label)
		return label
	end

	local function heading(title: string)
		line(title, "label", "Gold")
	end

	-- A row with text on the left and a button on the right.
	local function buttonRow(left: string, buttonText: string, enabled: boolean, onClick: () -> ())
		local row = Components.card(list, Responsive.tapSize(36))
		local label = Components.textAt(
			row,
			left,
			"body",
			if enabled then "Text" else "Muted",
			UDim2.new(0, 10, 0, 0),
			UDim2.new(1, -124, 1, 0)
		)
		label.TextYAlignment = Enum.TextYAlignment.Center
		local button = Components.button(row, buttonText, {
			size = UDim2.new(0, 100, 1, -8),
			style = "body",
		})
		button.Font = Theme.Font.Label
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		Components.setButtonState(button, if enabled then "equip" else "locked")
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
		line(`Level {level}`, "heading", "Gold")
		local bar = Components.progressBar(list, 26, "Info")
		add(bar.frame)
		bar.set(
			if needed > 0 then into / needed else 1,
			if needed > 0 then `{into} / {needed} EXP to level {level + 1}` else "Max level",
			true
		)
		line(if title ~= "" then `Title: {title}` else "Title: none (pick one below)", "body", "Muted")
		local streak = progress.DailyStreak
		line(
			if streak > 0
				then `Daily login streak: {streak} day{if streak == 1 then "" else "s"}. Come back tomorrow for more points!`
				else "Daily login reward: play once a day for bonus points.",
			"small",
			"Muted"
		)

		-- (Skills still grow and apply on the server; the Profile just
		-- doesn't list them, to keep the screen short.)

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
