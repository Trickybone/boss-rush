-- Combat feedback: a hit marker at your cursor and a floating number when
-- your attack lands (green for heals, red for kills), hit sounds, and the
-- kill feed in the top-right corner.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")

local SoundPlayer = require(script.Parent.SoundPlayer)
local Responsive = require(script.Parent.Responsive)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local Feedback = {}

local DAMAGE_COLOR = Color3.fromRGB(255, 230, 90)
local KILL_COLOR = Color3.fromRGB(255, 70, 70)
local HEAL_COLOR = Color3.fromRGB(90, 255, 120)

local lastHitSound = 0

local function floatingNumber(position: Vector3, value: string, color: Color3)
	-- An invisible anchor part only this player has, with a label on it.
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 100, 0, 40)
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 24
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Text = value
	label.Parent = billboard

	anchor.Parent = workspace
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { Position = anchor.Position + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
end

function Feedback.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Feedback"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true -- so the marker lines up with the cursor
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Hit marker.
	local marker = Instance.new("TextLabel")
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.new(0, 30, 0, 30)
	marker.BackgroundTransparency = 1
	marker.Font = Enum.Font.GothamBlack
	marker.TextSize = 26
	marker.Text = "X"
	marker.TextTransparency = 1
	marker.TextStrokeTransparency = 1
	marker.Parent = gui

	local markerTween: Tween? = nil
	local function showMarker(color: Color3)
		local mouse = UserInputService:GetMouseLocation()
		marker.Position = UDim2.new(0, mouse.X, 0, mouse.Y)
		marker.TextColor3 = color
		marker.TextTransparency = 0
		marker.TextStrokeTransparency = 0.5
		if markerTween then
			markerTween:Cancel()
		end
		markerTween = TweenService:Create(marker, TweenInfo.new(0.25), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		markerTween:Play()
	end

	Remotes:WaitForChild("HitConfirm").OnClientEvent:Connect(
		function(position: Vector3, amount: number, killed: boolean, isHeal: boolean)
			if isHeal then
				floatingNumber(position, `+{amount}`, HEAL_COLOR)
			else
				floatingNumber(position, tostring(amount), if killed then KILL_COLOR else DAMAGE_COLOR)
				showMarker(if killed then KILL_COLOR else Color3.new(1, 1, 1))
			end

			-- Limit hit sounds so a shotgun blast is one sound, not eight.
			local now = os.clock()
			if killed then
				SoundPlayer.play("Kill")
			elseif now - lastHitSound > 0.06 then
				lastHitSound = now
				SoundPlayer.play(if isHeal then "Heal" else "Hit")
			end
		end
	)

	-- Kill feed.
	local feed = Instance.new("Frame")
	feed.AnchorPoint = Vector2.new(1, 0)
	feed.Position = UDim2.new(1, -12, 0, 60)
	feed.Size = UDim2.new(0, 300, 0, 200)
	feed.BackgroundTransparency = 1
	feed.Parent = gui

	-- On computers the feed sits top-right, beside the status bar. On
	-- narrower screens (tablets, phones) the status bar reaches that corner,
	-- so the feed moves below it and the boss bar, and keeps fewer entries
	-- on phones so it stays above the boss intro and points summary.
	local maxEntries = 5
	local entryHeight = 26
	local entryTextSize = 14
	Responsive.onResize(function(screen)
		local small = screen.Y < Responsive.SMALL_HEIGHT
		if screen.X < 1200 then
			-- Below the status bar, boss bar and DEV MODE label (they end at
			-- 106), and on phones also below the one-line announcement.
			local inset = GuiService:GetGuiInset()
			feed.Position = UDim2.new(1, -12, 0, inset.Y + (if small then 146 else 112))
		else
			feed.Position = UDim2.new(1, -12, 0, 60)
		end
		maxEntries = if small then 2 else 5
		entryHeight = if small then 22 else 26
		entryTextSize = if small then 12 else 14
	end)

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = feed

	local entryCount = 0
	Remotes:WaitForChild("KillFeed").OnClientEvent:Connect(function(killer: string, victim: string, killerIsBoss: boolean)
		entryCount += 1
		local entry = Instance.new("TextLabel")
		entry.LayoutOrder = entryCount
		entry.AutomaticSize = Enum.AutomaticSize.X
		entry.Size = UDim2.new(0, 0, 0, entryHeight)
		entry.BackgroundColor3 = if killerIsBoss then Color3.fromRGB(120, 20, 20) else Color3.fromRGB(20, 60, 130)
		entry.BackgroundTransparency = 0.25
		entry.Font = Enum.Font.GothamBold
		entry.TextSize = entryTextSize
		entry.TextColor3 = Color3.new(1, 1, 1)
		entry.Text = `  {killer} took down {victim}  `
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = entry
		entry.Parent = feed

		-- Keep at most maxEntries entries.
		local entries = {}
		for _, child in feed:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(entries, child)
			end
		end
		table.sort(entries, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 1, #entries - maxEntries do
			entries[i]:Destroy()
		end
		Debris:AddItem(entry, 6)
	end)
end

return Feedback
