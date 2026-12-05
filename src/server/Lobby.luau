-- The lobby: where players wait between rounds, away from the arena.
--
-- If Workspace has no Model named "Lobby", a simple one is built at
-- Config.LobbyPosition: a walled floor, a shop stand (walk up and press E)
-- and a leaderboard. To use your own lobby, build a Model named "Lobby" in
-- Studio containing:
--   Spawn        a part where players appear (can be invisible)
--   Leaderboard  (optional) a part; the board is added to its front face
--   a ProximityPrompt named "ShopPrompt" anywhere inside (optional)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Lobby = {}

local BOARD_ROWS = 8

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function sign(target: BasePart, textValue: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = textValue
	label.Parent = gui
end

local function buildDefaultLobby(): Model
	local center = Config.LobbyPosition
	local model = Instance.new("Model")
	model.Name = "Lobby"

	local size = 80
	local wallHeight = 14
	part({
		Name = "Floor",
		Size = Vector3.new(size, 2, size),
		Position = center - Vector3.new(0, 1, 0),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(60, 62, 72),
		Parent = model,
	})
	for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local alongX = side.Z ~= 0
		part({
			Name = "Wall",
			Size = if alongX then Vector3.new(size, wallHeight, 2) else Vector3.new(2, wallHeight, size),
			Position = center + side * (size / 2) + Vector3.new(0, wallHeight / 2, 0),
			Material = Enum.Material.Concrete,
			Color = Color3.fromRGB(40, 42, 50),
			Parent = model,
		})
	end

	part({
		Name = "Spawn",
		Size = Vector3.new(4, 1, 4),
		Position = center + Vector3.new(0, 0.5, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})

	-- Shop stand on the -Z side, its sign facing the middle.
	local shop = part({
		Name = "Shop",
		Size = Vector3.new(12, 7, 3),
		CFrame = CFrame.new(center + Vector3.new(0, 3.5, -30)) * CFrame.Angles(0, math.pi, 0),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(190, 140, 20),
		Parent = model,
	})
	sign(shop, "WEAPON SHOP", Color3.new(1, 1, 1))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Open Shop"
	prompt.ObjectText = "Weapons"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = shop

	-- Leaderboard on the +Z side, facing the middle.
	part({
		Name = "Leaderboard",
		Size = Vector3.new(24, 14, 1),
		Position = center + Vector3.new(0, 9, 30),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(25, 25, 32),
		Parent = model,
	})

	-- A hint over the arena-facing wall.
	local hint = part({
		Name = "Hint",
		Size = Vector3.new(40, 4, 1),
		CFrame = CFrame.new(center + Vector3.new(-39, 9, 0)) * CFrame.Angles(0, -math.pi / 2, 0),
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	sign(hint, "Waiting for the next round...", Color3.fromRGB(200, 200, 210))

	model.Parent = workspace
	return model
end

-- Adds the board's rows to the leaderboard part's front face.
local function buildBoard(board: BasePart): { TextLabel }
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = board

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local title = Instance.new("TextLabel")
	title.LayoutOrder = 0
	title.Size = UDim2.new(1, 0, 1 / (BOARD_ROWS + 2), 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 200, 60)
	title.Text = "TOP PLAYERS (wins · points)"
	title.Parent = gui

	local rows = {}
	for i = 1, BOARD_ROWS do
		local row = Instance.new("TextLabel")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 1 / (BOARD_ROWS + 2), 0)
		row.BackgroundTransparency = 1
		row.Font = Enum.Font.GothamBold
		row.TextScaled = true
		row.TextColor3 = Color3.new(1, 1, 1)
		row.Text = ""
		row.Parent = gui
		table.insert(rows, row)
	end
	return rows
end

local function statOf(player: Player, name: string): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local value = leaderstats and leaderstats:FindFirstChild(name)
	return if value and value:IsA("IntValue") then value.Value else 0
end

local function updateBoard(rows: { TextLabel })
	local players = Players:GetPlayers()
	table.sort(players, function(a, b)
		local winsA, winsB = statOf(a, "Wins"), statOf(b, "Wins")
		if winsA ~= winsB then
			return winsA > winsB
		end
		return statOf(a, "Points") > statOf(b, "Points")
	end)
	for i, row in rows do
		local p = players[i]
		row.Text = if p then `{i}. {p.DisplayName}   {statOf(p, "Wins")} · {statOf(p, "Points")}` else ""
	end
end

-- Where players spawn in the lobby, or nil if the lobby has no Spawn part.
-- The lobby in use, set by Lobby.start().
local activeLobby: Instance? = nil

function Lobby.spawnPosition(): Vector3?
	local model = activeLobby or workspace:FindFirstChild("Lobby")
	local spawn = model and model:FindFirstChild("Spawn", true)
	if spawn and spawn:IsA("BasePart") then
		return spawn.Position
	end
	return nil
end

function Lobby.start()
	local model = workspace:FindFirstChild("Lobby")
	-- A lobby without a Spawn part can't be used: players would appear at
	-- the arena's spawn instead. Set it aside and build the default lobby.
	local spawn = model and model:FindFirstChild("Spawn", true)
	if model and not (spawn and spawn:IsA("BasePart")) then
		warn("Workspace.Lobby has no part named \"Spawn\", so it's ignored and the default lobby is built. Rename or delete it in Studio, or add a Spawn part to it.")
		model.Name = "OldLobby"
		model = nil
	end
	if not model then
		model = buildDefaultLobby()
	end
	activeLobby = model

	local board = model:FindFirstChild("Leaderboard", true)
	if board and board:IsA("BasePart") then
		local rows = buildBoard(board)
		task.spawn(function()
			while true do
				updateBoard(rows)
				task.wait(3)
			end
		end)
	end
end

return Lobby
