-- Boss intro banner: at the start of each round, while everyone is frozen,
-- a big banner names the boss, who is playing it and what it does. The
-- boss player also sees their Q/E/R abilities so they know their kit.
--
-- Client only: it just reads the round attributes the server sets on
-- ReplicatedStorage (RoundState, BossUserId, BossId) and the boss data
-- files in Shared/Bosses (DisplayName, Color, Description, Abilities).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Bosses = Shared:WaitForChild("Bosses")
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local MIN_VISIBLE = 2 -- seconds the banner stays up at least
-- Safety limit if the countdown never comes. The banner appears before the
-- server spawns everyone (up to MaxSpawnWait), so leave room for that too.
local MAX_VISIBLE = Config.MaxSpawnWait + Config.CountdownTime + 5
local SHOW_TWEEN = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FADE_IN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_OUT = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local BossIntro = {}

-- The boss data file for this id, or nil if it doesn't exist.
local function loadBoss(id: string): any
	local module = Bosses:FindFirstChild(id)
	if not (module and module:IsA("ModuleScript")) then
		return nil
	end
	local ok, def = pcall(require, module)
	return if ok and type(def) == "table" then def else nil
end

-- A text line that shrinks its text to fit (phones) but never grows past
-- maxSize (big screens).
local function line(name: string, height: number, maxSize: number, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, height, 0)
	l.LayoutOrder = order
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.TextWrapped = true
	l.Text = ""
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.Parent = l
	return l
end

function BossIntro.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BossIntro"
	gui.ResetOnSpawn = false -- characters respawn while the banner is up
	gui.DisplayOrder = 7 -- above How to play (5) and Settings (6), below the DEV panel (10)
	gui.Parent = player:WaitForChild("PlayerGui")

	-- A CanvasGroup fades everything inside it with one GroupTransparency.
	-- It sits below the middle of the screen: the status bar ("Get ready... 3")
	-- is at the top and the HUD's announcement text is at 30% height, so all
	-- three stay readable. Plain GUI objects don't block clicks or the camera.
	local banner = Instance.new("CanvasGroup")
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0.42, 0)
	banner.Size = UDim2.new(0.9, 0, 0.3, 0)
	-- On a phone in landscape the announcement and kill feed sit lower
	-- (see HUD.luau, Feedback.luau), so the banner moves down to stay clear.
	Responsive.onResize(function(screen)
		local y = if screen.Y < Responsive.SMALL_HEIGHT then 0.64 else 0.42
		banner.Position = UDim2.new(0.5, 0, y, 0)
	end)
	banner.BackgroundColor3 = Color3.new(0, 0, 0)
	banner.BackgroundTransparency = 0.35
	banner.GroupTransparency = 1
	banner.Visible = false
	banner.Parent = gui

	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(640, 230) -- don't fill a big monitor
	maxSize.Parent = banner

	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 12)
	round.Parent = banner

	local scale = Instance.new("UIScale")
	scale.Parent = banner

	-- A strip of the boss's color along the top edge.
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BorderSizePixel = 0
	accent.Size = UDim2.new(1, 0, 0, 4)
	accent.Parent = banner

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	content.Position = UDim2.new(0.5, 0, 0.5, 0)
	content.Size = UDim2.new(0.94, 0, 0.86, 0)
	content.Parent = banner

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = content

	local title = line("Title", 0.42, 64, 1)
	title.Font = Enum.Font.GothamBlack
	title.TextStrokeTransparency = 0.3
	title.Parent = content

	local who = line("Who", 0.2, 28, 2)
	who.Parent = content

	local description = line("Description", 0.17, 22, 3)
	description.Font = Enum.Font.Gotham
	description.TextColor3 = Color3.fromRGB(220, 220, 220)
	description.Parent = content

	local kit = line("Kit", 0.17, 22, 4)
	kit.Parent = content

	-- Fills the banner in for this boss.
	local function fill(def: any, bossUserId: number)
		local color: Color3 = if typeof(def.Color) == "Color3" then def.Color else Color3.new(1, 1, 1)
		local bossName = def.DisplayName or "The Boss"
		title.Text = string.upper(bossName)
		title.TextColor3 = color
		accent.BackgroundColor3 = color
		kit.TextColor3 = color

		local isMe = bossUserId == player.UserId
		local bossPlayer = Players:GetPlayerByUserId(bossUserId)
		if ReplicatedStorage:GetAttribute("BossIsNpc") then
			who.Text = `NPC {bossName} attacks!` -- dev solo round: the boss is an NPC
		elseif isMe then
			who.Text = `You are {bossName}!`
		elseif bossPlayer then
			who.Text = `{bossPlayer.DisplayName} is {bossName}!`
		else
			who.Text = `Someone is {bossName}!`
		end

		description.Text = def.Description or ""
		description.Visible = description.Text ~= ""

		-- Only the boss sees their abilities: "Q Slam  ·  E Charge  ·  R Leap".
		-- Keys only with a keyboard; phones use the on-screen ability buttons.
		local showKeys = UserInputService.KeyboardEnabled
		local parts = {}
		if isMe and type(def.Abilities) == "table" then
			for _, ability in def.Abilities do
				table.insert(parts, if showKeys then `{ability.Key} {ability.Name}` else ability.Name)
			end
		end
		kit.Text = table.concat(parts, "  ·  ")
		kit.Visible = kit.Text ~= ""
	end

	-- Bumped on every show, so an old hide loop knows it's out of date.
	local showToken = 0
	local shownThisRound = false

	local function hide()
		local tween = TweenService:Create(banner, FADE_OUT, { GroupTransparency = 1 })
		local myToken = showToken
		tween.Completed:Connect(function()
			if showToken == myToken then
				banner.Visible = false
			end
		end)
		tween:Play()
	end

	local function show()
		showToken += 1
		local myToken = showToken
		banner.Visible = true
		banner.GroupTransparency = 1
		scale.Scale = 0.6
		TweenService:Create(banner, FADE_IN, { GroupTransparency = 0 }):Play()
		TweenService:Create(scale, SHOW_TWEEN, { Scale = 1 }):Play()

		-- Stay up through the frozen countdown, then fade during its last
		-- second so "FIGHT!" shows on a clear screen. Fades at once if the
		-- round is cancelled.
		task.spawn(function()
			local shownAt = os.clock()
			while showToken == myToken do
				task.wait(0.1)
				local elapsed = os.clock() - shownAt
				local state = ReplicatedStorage:GetAttribute("RoundState")
				local timeLeft = ReplicatedStorage:GetAttribute("TimeLeft")
				local countdownEnding = type(timeLeft) == "number" and timeLeft > 0 and timeLeft <= 1
				if
					state ~= "Starting"
					or elapsed >= MAX_VISIBLE
					or (countdownEnding and elapsed >= MIN_VISIBLE)
				then
					if showToken == myToken then
						hide()
					end
					return
				end
			end
		end)
	end

	-- Called whenever one of the round attributes changes. The server sets
	-- RoundState to "Starting" first and then BossUserId, BossName and BossId,
	-- so this waits until the state and the boss are both known.
	local function update()
		if ReplicatedStorage:GetAttribute("RoundState") ~= "Starting" then
			shownThisRound = false
			return
		end
		local bossUserId = ReplicatedStorage:GetAttribute("BossUserId")
		local bossId = ReplicatedStorage:GetAttribute("BossId")
		if type(bossUserId) ~= "number" or bossUserId == 0 or type(bossId) ~= "string" or bossId == "" then
			return
		end
		local def = loadBoss(bossId)
		if not def then
			return
		end
		-- Refill even if already showing, in case an attribute arrived late.
		fill(def, bossUserId)
		if not shownThisRound then
			shownThisRound = true
			show()
		end
	end

	for _, name in { "RoundState", "BossUserId", "BossName", "BossId" } do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(update)
	end
	update() -- in case we joined during a round's start
end

return BossIntro
