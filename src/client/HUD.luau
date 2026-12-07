-- Round status bar, boss health bar and big announcements.
-- Built in code so it lives in Git; you can replace it with a ScreenGui
-- designed in Studio later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local HUD = {}

-- Caps the status bar's width; it's wider while it also shows the arena.
local statusLimit: UISizeConstraint

local function formatTime(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function bossHumanoid(): Humanoid?
	local bossId = ReplicatedStorage:GetAttribute("BossUserId")
	if not bossId or bossId == 0 then
		return nil
	end
	-- A dev solo NPC boss is a model in workspace.DevNpcBoss, not a player.
	if ReplicatedStorage:GetAttribute("BossIsNpc") then
		local folder = workspace:FindFirstChild("DevNpcBoss")
		local model = folder and folder:FindFirstChildOfClass("Model")
		return model and model:FindFirstChildOfClass("Humanoid")
	end
	local boss = Players:GetPlayerByUserId(bossId)
	local character = boss and boss.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- "  ·  <prefix>X" once the arena is known (see server ArenaVote.luau),
-- "  ·  Vote for the arena!" while it's still being voted on.
local function arenaText(prefix: string): string
	local name = ReplicatedStorage:GetAttribute("ArenaName") or ""
	if name ~= "" then
		return `  ·  {prefix}{name}`
	elseif ReplicatedStorage:GetAttribute("ArenaVoting") then
		return "  ·  Vote for the arena!"
	end
	return ""
end

local function aliveFighters(): number
	local team = game:GetService("Teams"):FindFirstChild("Players") :: Team?
	if not team then
		return 0
	end
	local alive = 0
	for _, p in team:GetPlayers() do
		local humanoid = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			alive += 1
		end
	end
	return alive
end

-- Your level and an EXP bar, bottom-centre just above the toolbar and
-- below the boss ability buttons and the arena vote (which end 90 points
-- from the bottom). The server sets the attributes (see PlayerData.luau).
local function buildLevelBar(gui: ScreenGui)
	local view = Components.progressBar(gui, 16, "Info")
	local bar = view.frame
	bar.Name = "LevelBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -72)
	bar.Size = UDim2.new(0, 240, 0, 16)
	view.label.TextSize = Theme.TextSize.Small
	view.label.Font = Theme.Font.Label

	local function update()
		if player:GetAttribute("Level") == nil then
			view.set(0, "Loading...", true) -- the server hasn't sent your data yet
			return
		end
		local level = player:GetAttribute("Level") or 1
		local into = player:GetAttribute("LevelExp") or 0
		local needed = player:GetAttribute("LevelExpNeeded") or 0
		if needed > 0 then
			view.set(into / needed, `Level {level}  ·  {into} / {needed} EXP`)
		else
			view.set(1, `Level {level}  ·  MAX`)
		end
	end
	for _, name in { "Level", "LevelExp", "LevelExpNeeded" } do
		player:GetAttributeChangedSignal(name):Connect(update)
	end
	update()
end

function HUD.start()
	local gui = Components.screenGui("RoundHUD", "HUD")

	-- The round status pill at the top.
	local status = Components.label(gui, "", "label", "Text")
	status.AutomaticSize = Enum.AutomaticSize.None
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.Position = UDim2.new(0.5, 0, 0, 8)
	-- Capped by statusLimit: the same size as before on computers. On
	-- small phones it gets narrower, keeping 70 points free on each side
	-- so it doesn't reach the round buttons on the left edge.
	status.Size = UDim2.new(1, -140, 0, 36)
	status.BackgroundTransparency = 0.1
	status.TextXAlignment = Enum.TextXAlignment.Center
	status.TextScaled = true -- shrinks long text on narrow screens
	Theme.register(status, "BackgroundColor3", "Panel")
	Components.corner(status, Theme.Radius.Button)
	Components.stroke(status)

	statusLimit = Instance.new("UISizeConstraint")
	statusLimit.MaxSize = Vector2.new(460, 36)
	statusLimit.Parent = status

	local statusTextLimit = Instance.new("UITextSizeConstraint")
	statusTextLimit.MaxTextSize = 20
	statusTextLimit.MinTextSize = 12
	statusTextLimit.Parent = status

	-- The boss health bar (red fill) under it.
	local bossBar = Instance.new("Frame")
	bossBar.AnchorPoint = Vector2.new(0.5, 0)
	bossBar.Position = UDim2.new(0.5, 0, 0, 52)
	bossBar.Size = UDim2.new(0.5, 0, 0, 26)
	bossBar.Visible = false
	Theme.register(bossBar, "BackgroundColor3", "Base")
	Components.corner(bossBar, Theme.Radius.Button)
	Components.stroke(bossBar, "Danger", 2)
	bossBar.Parent = gui

	local bossFill = Instance.new("Frame")
	bossFill.Size = UDim2.new(1, 0, 1, 0)
	bossFill.BorderSizePixel = 0
	Theme.register(bossFill, "BackgroundColor3", "Danger")
	Components.corner(bossFill, Theme.Radius.Button)
	bossFill.Parent = bossBar

	local bossText = Components.label(bossBar, "", "body", "Text")
	bossText.AutomaticSize = Enum.AutomaticSize.None
	bossText.Size = UDim2.new(1, 0, 1, 0)
	bossText.Font = Theme.Font.Label
	bossText.TextXAlignment = Enum.TextXAlignment.Center
	bossText.TextStrokeTransparency = 0.5
	bossText.ZIndex = 2

	buildLevelBar(gui)

	local announcement = Components.label(gui, "", "heading", "Text")
	announcement.AutomaticSize = Enum.AutomaticSize.None
	announcement.AnchorPoint = Vector2.new(0.5, 0.5)
	announcement.Position = UDim2.new(0.5, 0, 0.3, 0)
	announcement.Size = UDim2.new(0.9, 0, 0, 60)
	announcement.TextXAlignment = Enum.TextXAlignment.Center
	announcement.TextScaled = true
	announcement.TextStrokeTransparency = 0.2
	announcement.Visible = false
	Theme.register(announcement, "TextStrokeColor3", "Shadow")

	local announcementTextLimit = Instance.new("UITextSizeConstraint")
	announcementTextLimit.MaxTextSize = 36
	announcementTextLimit.MinTextSize = 16
	announcementTextLimit.Parent = announcement

	-- On a phone in landscape, 30% down the screen would cover the boss
	-- bar, so announcements go on one line just below the status bar, boss
	-- bar and DEV MODE label (they end 110 points from the top there). The kill
	-- feed goes below that line, and the boss intro and points summary
	-- below the feed, so none of them overlap.
	Responsive.onResize(function(screen)
		if screen.Y < Responsive.SMALL_HEIGHT then
			announcement.AnchorPoint = Vector2.new(0.5, 0)
			announcement.Position = UDim2.new(0.5, 0, 0, 114)
			announcement.Size = UDim2.new(0.7, 0, 0, 26)
			announcementTextLimit.MinTextSize = 10
		else
			announcementTextLimit.MinTextSize = 16
			announcement.AnchorPoint = Vector2.new(0.5, 0.5)
			announcement.Position = UDim2.new(0.5, 0, 0.3, 0)
			announcement.Size = UDim2.new(0.9, 0, 0, 60)
		end
	end)

	local announceToken = 0
	Remotes:WaitForChild("Announce").OnClientEvent:Connect(function(text: string)
		announceToken += 1
		local myToken = announceToken
		announcement.Text = text
		announcement.Visible = true
		task.delay(4, function()
			if announceToken == myToken then
				announcement.Visible = false
			end
		end)
	end)

	task.spawn(function()
		while true do
			HUD.refresh(status, bossBar, bossFill, bossText)
			task.wait(0.1)
		end
	end)
end

function HUD.refresh(status: TextLabel, bossBar: Frame, bossFill: Frame, bossText: TextLabel)
	do
		local state = ReplicatedStorage:GetAttribute("RoundState")
		local timeLeft = ReplicatedStorage:GetAttribute("TimeLeft") or 0

		if state == "Waiting" then
			local needed = ReplicatedStorage:GetAttribute("PlayersNeeded") or 2
			status.Text = `Waiting for players ({#Players:GetPlayers()}/{needed})`
		elseif state == "Intermission" then
			status.Text = `Round starts in {timeLeft}s{arenaText("Next arena: ")}`
		elseif state == "Starting" then
			status.Text = (if timeLeft > 0 then `Get ready... {timeLeft}` else "Get ready...") .. arenaText("")
		elseif state == "Active" then
			local role = if player.Team and player.Team.Name == "Boss" then "You are the BOSS" else `{aliveFighters()} fighters alive`
			status.Text = `{formatTime(timeLeft)}  ·  {role}`
		elseif state == "Ended" then
			status.Text = "Round over"
		else
			status.Text = ""
		end

		-- Wider only while it also shows the arena.
		local wide = (state == "Intermission" or state == "Starting") and arenaText("") ~= ""
		statusLimit.MaxSize = Vector2.new(if wide then 560 else 460, 36)

		local humanoid = if state == "Active" or state == "Ended" then bossHumanoid() else nil
		if humanoid then
			local fraction = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
			bossFill.Size = UDim2.new(fraction, 0, 1, 0)
			bossFill.Visible = fraction > 0
			local name = ReplicatedStorage:GetAttribute("BossName") or "Boss"
			bossText.Text = `{name}  {math.ceil(humanoid.Health)} / {humanoid.MaxHealth}`
			bossBar.Visible = true
		else
			bossBar.Visible = false
		end
	end
end

return HUD
