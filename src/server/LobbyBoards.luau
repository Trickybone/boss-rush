-- Lobby landmark boards, drawn on parts inside the Lobby model:
--   TimerBoard      live round countdown (state, arena, boss)
--   Board_Wins      top 10 players in this server by Wins
--   Board_Points    top 10 by Points
--   Board_BossWins  top 10 by wins as the boss (from BossMastery)
-- Every part is optional: the owner can place their own in Studio with
-- these names and the code only adds SurfaceGuis to it. Missing ones are
-- created by `furnish`. Only players in this server are listed (no
-- DataStore needed).
--
-- The numbers come from ReplicatedStorage attributes (RoundManager and
-- ArenaVote set them) and the players' leaderstats / BossMastery.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BoardRules = require(Shared.BoardRules)

local LobbyBoards = {}

local ROWS = 10
local REFRESH_SECONDS = 5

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

type BoardDef = { Name: string, Title: string, Color: Color3, Stat: (Player) -> number }

local function leaderstat(player: Player, name: string): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local value = leaderstats and leaderstats:FindFirstChild(name)
	return if value and value:IsA("IntValue") then value.Value else 0
end

local BOARDS: { BoardDef } = {
	{
		Name = "Board_Wins",
		Title = "MOST WINS",
		Color = Color3.fromRGB(70, 160, 255),
		Stat = function(player)
			return leaderstat(player, "Wins")
		end,
	},
	{
		Name = "Board_Points",
		Title = "MOST POINTS",
		Color = Color3.fromRGB(255, 170, 40),
		Stat = function(player)
			return leaderstat(player, "Points")
		end,
	},
	{
		Name = "Board_BossWins",
		Title = "BEST BOSSES",
		Color = Color3.fromRGB(255, 92, 112),
		Stat = function(player)
			local raw = player:GetAttribute("BossMastery")
			if type(raw) ~= "string" then
				return 0
			end
			local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
			return if ok then BoardRules.totalBossWins(decoded) else 0
		end,
	},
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

-- Adds any missing board parts to `folder`. `center` is the floor's middle
-- (at floor height); halfX/halfZ its half size. Boards stand on a ring
-- between the spawn ring, the shop (-Z), the leaderboard (+Z) and the
-- practice range (-X).
function LobbyBoards.furnish(model: Instance, folder: Instance, center: Vector3, halfX: number, halfZ: number)
	local function facingCenter(position: Vector3): CFrame
		return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
	end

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

	local ring = math.min(halfX, halfZ) * 0.7
	local spots = {
		Vector3.new(ring * 0.7, 0, ring * 0.7), -- +X +Z
		Vector3.new(-ring * 0.7, 0, ring * 0.7), -- -X +Z
		Vector3.new(ring * 0.7, 0, -ring * 0.7), -- +X -Z
	}
	for i, def in BOARDS do
		if not model:FindFirstChild(def.Name, true) then
			local base = center + spots[i]
			newPart({
				Name = def.Name,
				Size = Vector3.new(14, 11, 0.8),
				CFrame = facingCenter(base + Vector3.new(0, 9, 0)),
				Material = Enum.Material.SmoothPlastic,
				Color = Color3.fromRGB(40, 30, 90),
				Parent = folder,
			})
			newPart({
				Name = `{def.Name}Post`,
				Size = Vector3.new(1.4, 4, 1.4),
				Position = base + Vector3.new(0, 2, 0),
				Material = Enum.Material.Metal,
				Color = Color3.fromRGB(70, 60, 130),
				Parent = folder,
			})
		end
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

-- One top-10 board on the part's front face. Returns a function that
-- fills it from the players who are here now (`leaving` is skipped).
local function setupLeaderboard(board: BasePart, def: BoardDef): (Player?) -> ()
	local frame = panel(board, Enum.NormalId.Front, def.Color)
	label(frame, UDim2.new(0.94, 0, 0.12, 0), UDim2.new(0.03, 0, 0.02, 0), def.Title)
	local rows = {}
	for i = 1, ROWS do
		rows[i] = label(
			frame,
			UDim2.new(0.9, 0, 0.078, 0),
			UDim2.new(0.05, 0, 0.15 + (i - 1) * 0.083, 0),
			"",
			Enum.TextXAlignment.Left
		)
	end
	return function(leaving)
		local entries = {}
		for _, player in Players:GetPlayers() do
			if player ~= leaving then
				table.insert(entries, { name = player.DisplayName, value = def.Stat(player) })
			end
		end
		local top = BoardRules.topN(entries, ROWS)
		for i, row in rows do
			local entry = top[i]
			row.Text = if entry then `{i}. {entry.name}  {entry.value}` else ""
		end
	end
end

-- Hooks everything up. Call after the lobby is furnished.
function LobbyBoards.start(model: Instance)
	local timer = model:FindFirstChild("TimerBoard", true)
	if timer and timer:IsA("BasePart") then
		setupTimer(timer)
	end

	local updaters: { (Player?) -> () } = {}
	for _, def in BOARDS do
		local board = model:FindFirstChild(def.Name, true)
		if board and board:IsA("BasePart") then
			table.insert(updaters, setupLeaderboard(board, def))
		end
	end
	if #updaters == 0 then
		return
	end
	local function updateAll(leaving: Player?)
		for _, update in updaters do
			update(leaving)
		end
	end
	Players.PlayerAdded:Connect(function()
		task.defer(updateAll) -- after the player's stats are made
	end)
	Players.PlayerRemoving:Connect(updateAll)
	task.spawn(function()
		while true do
			updateAll(nil)
			task.wait(REFRESH_SECONDS)
		end
	end)
end

return LobbyBoards
