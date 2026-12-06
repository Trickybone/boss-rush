-- The lobby's round timer board: a part named TimerBoard inside the Lobby
-- model that shows the round state, countdown, arena and boss, live.
-- It's optional: the owner can place their own part with that name in
-- Studio and the code only adds SurfaceGuis to it. If the map has none,
-- `furnish` makes one above the fountain.
--
-- The numbers come from ReplicatedStorage attributes (RoundManager and
-- ArenaVote set them). (The extra top-10 boards were removed; the
-- original Leaderboard part is still filled by Lobby.luau.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BoardRules = require(Shared.BoardRules)

local LobbyBoards = {}

local DARK = Color3.fromRGB(30, 20, 70) -- text outline
local WHITE = Color3.new(1, 1, 1)

-- Panel colour for each timer mode (Bright look).
local MODE_COLORS: { [string]: Color3 } = {
	wait = Color3.fromRGB(110, 100, 190),
	vote = Color3.fromRGB(255, 160, 40),
	countdown = Color3.fromRGB(70, 160, 255),
	fight = Color3.fromRGB(255, 92, 112),
	over = Color3.fromRGB(64, 200, 140),
}

----------------------------------------------------------------------------
-- Making the parts (only the ones the map doesn't have)
----------------------------------------------------------------------------

local function newPart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

-- Adds the timer board to `folder` if the map has none. `center` is the
-- floor's middle (at floor height).
function LobbyBoards.furnish(model: Instance, folder: Instance, center: Vector3)
	-- The timer floats over the fountain if the map has one, else the middle.
	if not model:FindFirstChild("TimerBoard", true) then
		local anchor = center
		local fountain = model:FindFirstChild("Fountain", true)
		if fountain and fountain:IsA("PVInstance") then
			local pivot = fountain:GetPivot().Position
			anchor = Vector3.new(pivot.X, center.Y, pivot.Z)
		end
		local height = 26
		newPart({
			Name = "TimerBoard",
			Size = Vector3.new(26, 14, 1),
			-- Both faces get the same gui, so it reads from any side.
			CFrame = CFrame.new(anchor + Vector3.new(0, height, 0)),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(40, 30, 90),
			CanCollide = false,
			Parent = folder,
		})
		newPart({
			Name = "TimerPost",
			Size = Vector3.new(2, height - 7, 2),
			Position = anchor + Vector3.new(0, (height - 7) / 2, 0),
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(70, 60, 130),
			CanCollide = false, -- may sit inside the fountain; players walk through it
			Parent = folder,
		})
	end
end

----------------------------------------------------------------------------
-- Drawing on the parts
----------------------------------------------------------------------------

local function label(parent: Instance, size: UDim2, position: UDim2, text: string, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = position
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = WHITE
	l.TextStrokeColor3 = DARK
	l.TextStrokeTransparency = 0
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Text = text
	l.Parent = parent
	return l
end

-- A rounded coloured panel filling a SurfaceGui, white text with a dark outline.
local function panel(target: BasePart, face: Enum.NormalId, color: Color3): Frame
	local name = `LobbyBoard_{face.Name}`
	local old = target:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0 -- readable at night, from far away
	gui.Parent = target

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -24, 1, -24)
	frame.Position = UDim2.new(0, 12, 0, 12)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 36)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = DARK
	stroke.Thickness = 6
	stroke.Parent = frame
	return frame
end

-- The timer board: the same text on its front and back.
local function setupTimer(board: BasePart)
	local views = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local frame = panel(board, face, MODE_COLORS.wait)
		views[face] = {
			frame = frame,
			headline = label(frame, UDim2.new(0.94, 0, 0.5, 0), UDim2.new(0.03, 0, 0.06, 0), ""),
			arena = label(frame, UDim2.new(0.8, 0, 0.17, 0), UDim2.new(0.1, 0, 0.58, 0), ""),
			boss = label(frame, UDim2.new(0.8, 0, 0.17, 0), UDim2.new(0.1, 0, 0.77, 0), ""),
		}
	end

	local function refresh()
		local text = BoardRules.timerText({
			state = ReplicatedStorage:GetAttribute("RoundState"),
			timeLeft = ReplicatedStorage:GetAttribute("TimeLeft"),
			voting = ReplicatedStorage:GetAttribute("ArenaVoting"),
			arenaName = ReplicatedStorage:GetAttribute("ArenaName"),
			bossName = ReplicatedStorage:GetAttribute("BossName"),
		})
		for _, view in views do
			view.frame.BackgroundColor3 = MODE_COLORS[text.Mode] or MODE_COLORS.wait
			view.headline.Text = text.Headline
			view.arena.Text = text.Arena
			view.boss.Text = text.Boss
		end
	end
	for _, name in { "RoundState", "TimeLeft", "ArenaVoting", "ArenaName", "BossName" } do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

-- Hooks everything up. Call after the lobby is furnished.
function LobbyBoards.start(model: Instance)
	local timer = model:FindFirstChild("TimerBoard", true)
	if timer and timer:IsA("BasePart") then
		setupTimer(timer)
	end
		end
	end)
end

return LobbyBoards
