-- Round status bar, boss health bar and big announcements.
-- Built in code so it lives in Git; you can replace it with a ScreenGui
-- designed in Studio later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local HUD = {}

-- Caps the status bar's width; it's wider while it also shows the arena.
local statusLimit: UISizeConstraint

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextSize = 20
	for key, value in props do
		(l :: any)[key] = value
	end
	return l
end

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
	local bar = Instance.new("Frame")
	bar.Name = "LevelBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -72)
	bar.Size = UDim2.new(0, 240, 0, 15)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	bar.BackgroundTransparency = 0.2
	corner(bar, 6)
	bar.Parent = gui

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
	fill.BorderSizePixel = 0
	corner(fill, 6)
	fill.Parent = bar

	local text = label({ Size = UDim2.new(1, 0, 1, 0), TextSize = 12, ZIndex = 2, TextStrokeTransparency = 0.5 })
	text.Parent = bar

	local function update()
		if player:GetAttribute("Level") == nil then
			fill.Size = UDim2.new(0, 0, 1, 0)
			text.Text = "Loading..." -- the server hasn't sent your data yet
			return
		end
		local level = player:GetAttribute("Level") or 1
		local into = player:GetAttribute("LevelExp") or 0
		local needed = player:GetAttribute("LevelExpNeeded") or 0
		if needed > 0 then
			fill.Size = UDim2.new(math.clamp(into / needed, 0, 1), 0, 1, 0)
			text.Text = `Level {level}  ·  {into} / {needed} EXP`
		else
			fill.Size = UDim2.new(1, 0, 1, 0)
			text.Text = `Level {level}  ·  MAX`
		end
	end
	for _, name in { "Level", "LevelExp", "LevelExpNeeded" } do
		player:GetAttributeChangedSignal(name):Connect(update)
	end
	update()
end

function HUD.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RoundHUD"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local status = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		-- Capped by statusLimit: the same size as before on computers. On
		-- small phones it gets narrower, keeping 70 points free on each side
		-- so it doesn't reach the round buttons on the left edge.
		Size = UDim2.new(1, -140, 0, 36),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Text = "",
		TextScaled = true, -- shrinks long text on narrow screens
	})
	corner(status, 8)
	status.Parent = gui

	statusLimit = Instance.new("UISizeConstraint")
	statusLimit.MaxSize = Vector2.new(460, 36)
	statusLimit.Parent = status

	local statusTextLimit = Instance.new("UITextSizeConstraint")
	statusTextLimit.MaxTextSize = 20
	statusTextLimit.MinTextSize = 12
	statusTextLimit.Parent = status

	local bossBar = Instance.new("Frame")
	bossBar.AnchorPoint = Vector2.new(0.5, 0)
	bossBar.Position = UDim2.new(0.5, 0, 0, 52)
	bossBar.Size = UDim2.new(0.5, 0, 0, 26)
	bossBar.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	bossBar.Visible = false
	corner(bossBar, 6)
	bossBar.Parent = gui

	local bossFill = Instance.new("Frame")
	bossFill.Size = UDim2.new(1, 0, 1, 0)
	bossFill.BackgroundColor3 = Color3.fromRGB(200, 40, 40)
	bossFill.BorderSizePixel = 0
	corner(bossFill, 6)
	bossFill.Parent = bossBar

	local bossText = label({ Size = UDim2.new(1, 0, 1, 0), TextSize = 16, ZIndex = 2 })
	bossText.Parent = bossBar

	buildLevelBar(gui)

	local announcement = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 0),
		Size = UDim2.new(0.9, 0, 0, 60),
		TextScaled = true,
		TextStrokeTransparency = 0.4,
		TextWrapped = true,
		Visible = false,
	})
	announcement.Parent = gui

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
