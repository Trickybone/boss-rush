-- The lobby: where players wait between rounds, away from the arena.
--
-- Uses the Model named "Lobby" in Workspace (built in Studio). When the
-- server starts, it's furnished with whatever it's missing (see furnish
-- below): a spawn point, a weapon shop (walk up and press E), a
-- leaderboard, plus lights and decorations. To place any of these yourself
-- in Studio, put them in the Lobby model with these names and they're used
-- instead:
--   Spawn        a part where players appear (can be invisible)
--   Leaderboard  a part; the board is added to its front face
--   ShopPrompt   a ProximityPrompt inside a part
--   TimerBoard, Board_Wins, Board_Points, Board_BossWins
--                parts that get live boards (see LobbyBoards.luau)
-- If there's no Lobby model at all, a plain walled floor is made at
-- Config.LobbyPosition.
--
-- Practice range: training dummies along the -X wall, so players can try
-- their equipped weapon between rounds (Lobby.giveWeapon hands it out).
-- The dummies have a PracticeTarget attribute; Combat.damage lets only
-- lobby players hit them, and those hits never earn points.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Weapons = require(Shared.Weapons)
local PlayerData = require(script.Parent.PlayerData)
local Combat = require(script.Parent.Combat)
local LobbyBoards = require(script.Parent.LobbyBoards)

local Lobby = {}

local BOARD_ROWS = 8

-- Practice range dummies.
local PRACTICE_RESPAWN = 3 -- seconds after a dummy dies
local PRACTICE_REGEN_DELAY = 4 -- a dummy left alone this long heals to full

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

-- Only used when the map has no Lobby model at all: a bare walled floor,
-- furnished below like any other lobby.
local function buildFallbackShell(): Model
	local center = Config.LobbyPosition
	local model = Instance.new("Model")
	model.Name = "Lobby"

	local size = 80
	local wallHeight = 14
	part({
		Name = "Floor",
		Size = Vector3.new(size, 2, size),
		Position = center - Vector3.new(0, 1, 0),
		Material = Enum.Material.DiamondPlate,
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
			Color = Color3.fromRGB(70, 72, 80),
			Parent = model,
		})
	end
	model.Parent = workspace
	return model
end

-- The biggest flat part in the lobby: its floor.
local function findFloor(model: Instance): BasePart?
	local best: BasePart? = nil
	local bestArea = 0
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") and child.Size.Y <= math.min(child.Size.X, child.Size.Z) then
			local area = child.Size.X * child.Size.Z
			if area > bestArea then
				best, bestArea = child, area
			end
		end
	end
	return best
end

-- One practice dummy: a plain R15 figure, anchored in place (or sliding
-- back and forth by `slide` studs), that comes back after it dies.
local function practiceDummy(folder: Instance, cframe: CFrame, name: string, health: number, scale: number, slide: Vector3?)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok then
		-- Try again later rather than losing this dummy for good.
		warn("Couldn't create a practice dummy (retrying in 30 s):", model)
		task.delay(30, function()
			if folder.Parent then
				practiceDummy(folder, cframe, name, health, scale, slide)
			end
		end)
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid?
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (humanoid and root) then
		model:Destroy()
		return
	end
	model.Name = name
	model:SetAttribute("PracticeTarget", true) -- see Combat.damage
	if scale ~= 1 then
		model:ScaleTo(scale)
	end
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	root.Anchored = true -- stands still (pushes and blasts can't move it)
	-- Feet on the floor: the root sits HipHeight + half its height up.
	local start = cframe + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	model:PivotTo(start)
	model.Parent = folder

	local tween: Tween? = nil
	if slide then
		-- Moving the anchored root carries the whole body with it.
		tween = TweenService:Create(
			root,
			TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ CFrame = start + slide }
		)
		tween:Play()
	end

	-- Heals to full after a few seconds without being hit, so every
	-- player trying a weapon sees fresh numbers.
	local lastHit = 0
	humanoid.HealthChanged:Connect(function(newHealth)
		if newHealth >= humanoid.MaxHealth or newHealth <= 0 then
			return
		end
		lastHit = os.clock()
		local hitAt = lastHit
		task.delay(PRACTICE_REGEN_DELAY, function()
			if lastHit == hitAt and humanoid.Health > 0 then
				humanoid.Health = humanoid.MaxHealth
			end
		end)
	end)

	humanoid.Died:Connect(function()
		if tween then
			tween:Cancel()
		end
		task.wait(PRACTICE_RESPAWN)
		model:Destroy()
		if folder.Parent then
			practiceDummy(folder, cframe, name, health, scale, slide)
		end
	end)
end

-- The practice range along the -X wall: three standing dummies, one that
-- slides sideways (moving-target practice) and a big, tough boss-sized one.
-- Skipped in lobbies too small to fit it.
local function buildPracticeRange(folder: Instance, center: Vector3, halfX: number, halfZ: number)
	-- Needs room for the dummies, the firing line and the sign without
	-- reaching the shop counter in the middle of the -Z side.
	if halfX < 30 or halfZ < 12 then
		return
	end
	local range = Instance.new("Folder")
	range.Name = "PracticeRange"
	range.Parent = folder

	local x = center.X - (halfX - 7) -- the dummies' line, near the wall
	local span = math.min(halfZ - 7, 18) -- how far they spread along Z
	local function spot(dx: number, z: number): CFrame
		local position = Vector3.new(x + dx, center.Y, center.Z + z)
		-- Facing into the lobby, toward the players.
		return CFrame.lookAt(position, position + Vector3.xAxis)
	end

	-- A glowing firing line to stand behind, and a sign by it.
	local lineX = x + 14
	part({
		Name = "FiringLine",
		Size = Vector3.new(0.5, 0.2, span * 2 + 4),
		Position = Vector3.new(lineX, center.Y + 0.1, center.Z),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 80, 80),
		CanCollide = false,
		CanQuery = false,
		Parent = range,
	})
	local board = part({
		Name = "PracticeSign",
		Size = Vector3.new(9, 2.5, 0.4),
		CFrame = CFrame.lookAt(
			Vector3.new(lineX + 1, center.Y + 1.5, center.Z - span - 3),
			Vector3.new(lineX + 10, center.Y + 1.5, center.Z - span - 3)
		),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(25, 25, 32),
		Parent = range,
	})
	sign(board, "PRACTICE RANGE", Color3.fromRGB(255, 120, 120))

	task.spawn(function() -- making dummies can yield; don't hold up the lobby
		practiceDummy(range, spot(0, -span), "Practice Dummy", 300, 1)
		practiceDummy(range, spot(0, -span * 0.55), "Practice Dummy", 300, 1)
		practiceDummy(range, spot(0, -span * 0.1), "Practice Dummy", 300, 1)
		practiceDummy(range, spot(3, span * 0.2), "Moving Target", 300, 1, Vector3.new(0, 0, span * 0.35))
		practiceDummy(range, spot(-1, span), "Boss Dummy", 3000, 2)
	end)
end

-- Adds what the lobby needs (spawn, shop, leaderboard) if the map's lobby
-- doesn't already have it, plus lights and decorations. Everything is
-- placed relative to the floor, so it fits whatever lobby you build.
-- Added parts go in a folder named "Furnishings" inside the lobby.
local function furnish(model: Instance)
	local floor = findFloor(model)
	if not floor then
		warn("The Lobby model has no floor part, so it wasn't furnished.")
		return
	end
	local top = floor.Position.Y + floor.Size.Y / 2
	local center = Vector3.new(floor.Position.X, top, floor.Position.Z)
	-- Half the floor's width and depth, minus room for the walls.
	local halfX = floor.Size.X / 2 - 3
	local halfZ = floor.Size.Z / 2 - 3
	-- Wall height: the highest point of the lobby above the floor.
	local highest = top
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") then
			highest = math.max(highest, child.Position.Y + child.Size.Y / 2)
		end
	end
	local wallHeight = math.max(highest - top, 8)

	local folder = Instance.new("Folder")
	folder.Name = "Furnishings"
	folder.Parent = model

	local accent = Color3.fromRGB(255, 170, 40)
	local cool = Color3.fromRGB(80, 170, 255)

	-- Faces a part's front toward the middle of the lobby.
	local function facingCenter(position: Vector3): CFrame
		return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
	end
	local function light(parent: BasePart, color: Color3, range: number, brightness: number)
		local l = Instance.new("PointLight")
		l.Color = color
		l.Range = range
		l.Brightness = brightness
		l.Parent = parent
	end

	-- Spawn: the middle of the floor, with a glowing ring around it.
	if not model:FindFirstChild("Spawn", true) then
		part({
			Name = "Spawn",
			Size = Vector3.new(4, 1, 4),
			Position = center + Vector3.new(0, 0.5, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
	end
	local ringRadius = math.min(halfX, halfZ) * 0.45
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		local spot = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * ringRadius
		part({
			Name = "SpawnRing",
			Size = Vector3.new(2 * math.pi * ringRadius / 16 + 0.2, 0.2, 0.6),
			-- Facing the middle, so each piece's width runs around the ring.
			CFrame = CFrame.lookAt(spot + Vector3.new(0, 0.1, 0), center + Vector3.new(0, 0.1, 0)),
			Material = Enum.Material.Neon,
			Color = cool,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
	end

	-- Glowing strip along the bottom of every wall.
	for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local alongX = side.Z ~= 0
		local length = if alongX then halfX * 2 else halfZ * 2
		local offset = if alongX then side * halfZ else side * halfX
		part({
			Name = "Trim",
			Size = if alongX then Vector3.new(length, 0.3, 0.5) else Vector3.new(0.5, 0.3, length),
			Position = center + offset + Vector3.new(0, 0.15, 0),
			Material = Enum.Material.Neon,
			Color = accent,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
	end

	-- A lit pillar in each corner.
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		local base = center + Vector3.new(corner.X * (halfX - 1.5), 0, corner.Z * (halfZ - 1.5))
		part({
			Name = "Pillar",
			Size = Vector3.new(3, wallHeight, 3),
			Position = base + Vector3.new(0, wallHeight / 2, 0),
			Material = Enum.Material.Concrete,
			Color = Color3.fromRGB(45, 47, 55),
			Parent = folder,
		})
		local cap = part({
			Name = "PillarLight",
			Size = Vector3.new(3.4, 1, 3.4),
			Position = base + Vector3.new(0, wallHeight + 0.5, 0),
			Material = Enum.Material.Neon,
			Color = accent,
			Parent = folder,
		})
		light(cap, accent, 30, 1.5)
	end

	-- Weapon shop on the -Z side: a counter, a sign and a glowing awning.
	if not model:FindFirstChild("ShopPrompt", true) then
		local spot = center + Vector3.new(0, 0, -(halfZ - 4))
		local counter = part({
			Name = "Shop",
			Size = Vector3.new(14, 4, 3),
			CFrame = facingCenter(spot + Vector3.new(0, 2, 0)),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(120, 80, 45),
			Parent = folder,
		})
		local board = part({
			Name = "ShopSign",
			Size = Vector3.new(14, 4, 0.5),
			CFrame = facingCenter(spot + Vector3.new(0, 8, -1.5)),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(25, 25, 32),
			Parent = folder,
		})
		sign(board, "WEAPON SHOP", accent)
		local awning = part({
			Name = "ShopAwning",
			Size = Vector3.new(15, 0.6, 4),
			CFrame = facingCenter(spot + Vector3.new(0, 10.3, 0)),
			Material = Enum.Material.Neon,
			Color = accent,
			Parent = folder,
		})
		light(awning, accent, 18, 2)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ShopPrompt"
		prompt.ActionText = "Open Shop"
		prompt.ObjectText = "Weapons"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = counter
	end

	-- Leaderboard on the +Z side, framed in neon.
	if not model:FindFirstChild("Leaderboard", true) then
		local spot = center + Vector3.new(0, 9, halfZ - 1)
		part({
			Name = "LeaderboardFrame",
			Size = Vector3.new(25, 15, 0.6),
			CFrame = facingCenter(spot) * CFrame.new(0, 0, 0.4),
			Material = Enum.Material.Neon,
			Color = cool,
			Parent = folder,
		})
		part({
			Name = "Leaderboard",
			Size = Vector3.new(24, 14, 1),
			CFrame = facingCenter(spot),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(25, 25, 32),
			Parent = folder,
		})
	end

	-- Benches on the +X side.
	for _, z in { -8, 8 } do
		part({
			Name = "Bench",
			Size = Vector3.new(3, 1.5, 10),
			Position = center + Vector3.new(halfX - 4, 0.75, z),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(120, 80, 45),
			Parent = folder,
		})
	end

	-- Message on the -X wall.
	local hint = part({
		Name = "Hint",
		Size = Vector3.new(math.min(halfZ * 2 - 8, 40), 4, 1),
		CFrame = facingCenter(center + Vector3.new(-(halfX - 0.5), math.max(wallHeight * 0.6, math.min(12, wallHeight - 2)), 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = folder,
	})
	sign(hint, "Waiting for the next round...", Color3.fromRGB(220, 220, 230))

	LobbyBoards.furnish(model, folder, center, halfX, halfZ)
	buildPracticeRange(folder, center, halfX, halfZ)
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

-- The lobby's box (CFrame, size) and the Y of its spawn, for the movement
-- check that keeps lobby players out of a running round's arena. nil if
-- the lobby can't be measured (then nothing is enforced).
function Lobby.bounds(): (CFrame?, Vector3?, number?)
	local model = activeLobby or workspace:FindFirstChild("Lobby")
	local spawn = Lobby.spawnPosition()
	if not (model and model:IsA("Model") and spawn) then
		return nil, nil, nil
	end
	local ok, cframe, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not ok then
		return nil, nil, nil
	end
	return cframe, size, spawn.Y
end

-- Gives a lobby player their equipped weapon, for the practice range,
-- replacing any weapon they already hold. (Fighters get a fresh one when
-- they spawn into a round, so this never carries into a fight.)
function Lobby.giveWeapon(player: Player)
	if not (player.Team and player.Team.Name == "Lobby") then
		return
	end
	local character = Combat.aliveCharacter(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not (character and backpack) then
		return
	end
	local name = PlayerData.getEquipped(player)
	local def = Weapons[name]
	if not def then
		return
	end
	for _, holder in { character, backpack } do
		for _, child in holder:GetChildren() do
			if child:IsA("Tool") and Weapons[child.Name] then
				child:Destroy()
			end
		end
	end
	local tool = Combat.makeWeaponTool(player, name, def.Description)
	tool.Parent = backpack
end

function Lobby.start()
	local model = workspace:FindFirstChild("Lobby")
	if not model then
		model = buildFallbackShell()
	end
	furnish(model)
	activeLobby = model

	-- Equipping a different weapon in the shop swaps the practice weapon.
	local function watch(player: Player)
		player:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
			Lobby.giveWeapon(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	LobbyBoards.start(model)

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
