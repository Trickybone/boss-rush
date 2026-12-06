-- When you're dead during an active round you spectate. The camera follows
-- the boss, and a bar at the bottom of the screen lets you:
--   Boss [B]        follow the boss again
--   Top damage [T]  jump to the living fighter who has dealt the most
--                   damage this round (the server shares each player's
--                   damage in their RoundDamage attribute)
--   Free cam [F]    fly the camera around: WASD (or the thumbstick) to
--                   move, E/Q up and down, Shift to go faster; hold the
--                   right mouse button (or drag on a touch screen) to look
-- Respawning gives the camera back to your own character automatically.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local Spectate = {}

local FREE_CAM_SPEED = 40 -- studs per second (double with Shift)
local LOOK_SPEED = 0.25 -- degrees per pixel dragged
local STICK_LOOK_SPEED = 120 -- degrees per second, gamepad right stick
local FREE_CAM_STEP = "SpectateFreeCam"

local freeCam = false
local camPosition = Vector3.zero
local yaw, pitch = 0, 0
local lookHeld = false -- right mouse button down (free cam)
local stick = Vector2.zero -- gamepad right stick (free cam)
local watched: Humanoid? = nil
local watchedText = "Spectating" -- the label to show again after free cam
local watchedDied: RBXScriptConnection? = nil

-- UI, made in Spectate.start.
local bar: Frame
local watchingLabel: TextLabel
local freeCamButton: TextButton
local setKeyHints: (boolean) -> ()

-- The PlayerModule's controls give a move direction from the keyboard,
-- the touch thumbstick or a gamepad alike. pcall: if it's missing, free
-- cam falls back to reading the WASD keys itself.
local controls: any = nil
task.spawn(function()
	local ok, module = pcall(function()
		local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
		return playerModule and (require(playerModule) :: any):GetControls()
	end)
	if ok then
		controls = module
	end
end)

local function humanoidOf(target: Player?): Humanoid?
	local character = target and target.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function bossPlayer(): Player?
	local bossId = ReplicatedStorage:GetAttribute("BossUserId")
	if typeof(bossId) ~= "number" or bossId == 0 then
		return nil
	end
	return Players:GetPlayerByUserId(bossId)
end

-- Are we dead (or without a character) while a round is being fought?
local function isSpectating(): boolean
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return false
	end
	local myHumanoid = humanoidOf(player)
	return not (myHumanoid and myHumanoid.Health > 0)
end

-- The living fighter with the most damage this round, or nil.
local function topDamagePlayer(): Player?
	local best: Player? = nil
	local bestDamage = -1
	for _, other in Players:GetPlayers() do
		local humanoid = humanoidOf(other)
		local onFighters = other.Team ~= nil and other.Team.Name == "Players"
		if other ~= player and onFighters and humanoid and humanoid.Health > 0 then
			local damage = other:GetAttribute("RoundDamage")
			damage = if typeof(damage) == "number" then damage else 0
			if damage > bestDamage then
				best, bestDamage = other, damage
			end
		end
	end
	return best
end

local function setLabel(text: string, remember: boolean?)
	if remember then
		watchedText = text
	end
	if watchingLabel then
		watchingLabel.Text = text
	end
end

local watchBoss -- defined below; watching someone who dies falls back to it

-- Points the (normal) camera at `target`'s character.
-- Returns false (and changes nothing) if they aren't alive.
local function watch(target: Player?, what: string): boolean
	local humanoid = humanoidOf(target)
	if not (target and humanoid and humanoid.Health > 0) then
		return false
	end
	if watchedDied then
		watchedDied:Disconnect()
		watchedDied = nil
	end
	watched = humanoid
	if not freeCam then
		workspace.CurrentCamera.CameraSubject = humanoid
	end
	-- In free cam the label keeps saying so; this shows again when it ends.
	watchedText = `Watching {what}: {target.DisplayName}`
	if not freeCam then
		setLabel(watchedText)
	end
	-- If they die, go back to the boss (after a moment to see it happen).
	watchedDied = humanoid.Died:Connect(function()
		task.wait(1.5)
		if watched == humanoid and isSpectating() then
			watchBoss()
		end
	end)
	return true
end

function watchBoss()
	if not watch(bossPlayer(), "the boss") then
		setLabel("Spectating", true)
	end
end

local function watchTopDamage()
	if not watch(topDamagePlayer(), "top damage") then
		-- Keep watching whoever we were; just say why nothing changed.
		setLabel("No fighter left to watch")
		if watched and watched.Health > 0 then
			workspace.CurrentCamera.CameraSubject = watched
		else
			watchBoss()
		end
	end
end

-- Free cam -----------------------------------------------------------------

local function stopFreeCam()
	if not freeCam then
		return
	end
	freeCam = false
	lookHeld = false
	stick = Vector2.zero
	RunService:UnbindFromRenderStep(FREE_CAM_STEP)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	if watched and watched.Health > 0 then
		camera.CameraSubject = watched
	end
	if freeCamButton then
		freeCamButton.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
	end
	setKeyHints(Responsive.touchOnly())
end

local function moveInput(): Vector3
	-- x = right, y = up, z = backward (the camera looks along -z).
	local move = Vector3.zero
	if controls then
		local ok, vector = pcall(function()
			return controls:GetMoveVector()
		end)
		if ok and typeof(vector) == "Vector3" then
			move = vector
		end
	end
	if move.Magnitude < 0.01 and not UserInputService:GetFocusedTextBox() then
		local function key(code: Enum.KeyCode): number
			return if UserInputService:IsKeyDown(code) then 1 else 0
		end
		move = Vector3.new(key(Enum.KeyCode.D) - key(Enum.KeyCode.A), 0, key(Enum.KeyCode.S) - key(Enum.KeyCode.W))
	end
	if not UserInputService:GetFocusedTextBox() then
		local up = (if UserInputService:IsKeyDown(Enum.KeyCode.E) then 1 else 0)
			- (if UserInputService:IsKeyDown(Enum.KeyCode.Q) then 1 else 0)
		move = Vector3.new(move.X, up, move.Z)
	end
	return move
end

local function stepFreeCam(dt: number)
	local camera = workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	-- Look around with the gamepad's right stick.
	if stick.Magnitude > 0.15 then
		yaw -= math.rad(stick.X * STICK_LOOK_SPEED * dt)
		pitch += math.rad(stick.Y * STICK_LOOK_SPEED * dt)
	end
	pitch = math.clamp(pitch, math.rad(-80), math.rad(80))
	UserInputService.MouseBehavior = if lookHeld then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default

	local rotation = CFrame.fromOrientation(pitch, yaw, 0)
	local move = moveInput()
	if move.Magnitude > 1 then
		move = move.Unit
	end
	local speed = FREE_CAM_SPEED * (if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then 2 else 1)
	camPosition += rotation:VectorToWorldSpace(move) * speed * dt
	camera.CFrame = CFrame.new(camPosition) * rotation
end

local function startFreeCam()
	if freeCam or not isSpectating() then
		return
	end
	freeCam = true
	-- Start from where the camera is now, looking the same way.
	local current = workspace.CurrentCamera.CFrame
	camPosition = current.Position
	local look = current.LookVector
	pitch = math.asin(math.clamp(look.Y, -1, 1))
	yaw = math.atan2(-look.X, -look.Z)
	RunService:BindToRenderStep(FREE_CAM_STEP, Enum.RenderPriority.Camera.Value + 1, stepFreeCam)
	if freeCamButton then
		freeCamButton.BackgroundColor3 = Color3.fromRGB(60, 120, 200)
	end
	setLabel("Free cam")
	setKeyHints(Responsive.touchOnly())
end

local function toggleFreeCam()
	if freeCam then
		stopFreeCam() -- back to whoever we were watching
		if watched and watched.Health > 0 then
			setLabel(watchedText)
		else
			watchBoss()
		end
	else
		startFreeCam()
	end
end

-- Looking around (free cam only): mouse drag with the right button held,
-- a finger dragged on the screen, or the gamepad's right stick.
local function onInputBegan(input: InputObject, processed: boolean)
	if not isSpectating() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 and freeCam then
		lookHeld = true
		return
	end
	if processed then
		return
	end
	-- Keyboard keys, or gamepad buttons (X, Y, d-pad up).
	local key = input.KeyCode
	if key == Enum.KeyCode.F or key == Enum.KeyCode.ButtonX then
		toggleFreeCam()
	elseif key == Enum.KeyCode.T or key == Enum.KeyCode.ButtonY then
		stopFreeCam()
		watchTopDamage()
	elseif key == Enum.KeyCode.B or key == Enum.KeyCode.DPadUp then
		stopFreeCam()
		watchBoss()
	end
end

local function onInputChanged(input: InputObject, processed: boolean)
	if not freeCam then
		return
	end
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = Vector2.new(input.Position.X, input.Position.Y)
		return
	end
	local isMouseLook = input.UserInputType == Enum.UserInputType.MouseMovement and lookHeld
	-- Touches on buttons or the thumbstick are "processed": only bare-screen drags look.
	local isTouchLook = input.UserInputType == Enum.UserInputType.Touch and not processed
	if isMouseLook or isTouchLook then
		yaw -= math.rad(input.Delta.X * LOOK_SPEED)
		pitch -= math.rad(input.Delta.Y * LOOK_SPEED)
	end
end

local function onInputEnded(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		lookHeld = false
	end
end

-- UI -----------------------------------------------------------------------

local function button(text: string, order: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(0, 130, 1, 0)
	b.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
	b.BackgroundTransparency = 0.15
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b:SetAttribute("BaseText", text)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = bar
	return b
end

local function buildUI()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Spectate"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Above the tool bar, in the middle (clear of the phone thumbstick on
	-- the left and the jump button on the right).
	bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -84)
	bar.Size = UDim2.new(0, 410, 0, 40)
	bar.BackgroundTransparency = 1
	bar.Visible = false
	bar.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar

	watchingLabel = Instance.new("TextLabel")
	-- Its own element just above the buttons (a child of the bar would be
	-- lined up with the buttons by the bar's UIListLayout).
	watchingLabel.AnchorPoint = Vector2.new(0.5, 1)
	watchingLabel.Position = UDim2.new(0.5, 0, 1, -84 - 40 - 6)
	watchingLabel.Size = UDim2.new(0, 410, 0, 24)
	watchingLabel.Visible = false
	watchingLabel.BackgroundTransparency = 1
	watchingLabel.Font = Enum.Font.GothamBold
	watchingLabel.TextScaled = true
	watchingLabel.TextColor3 = Color3.new(1, 1, 1)
	watchingLabel.TextStrokeTransparency = 0.4
	watchingLabel.Text = "Spectating"
	watchingLabel.Parent = gui

	local bossButton = button("Boss", 1, function()
		stopFreeCam()
		watchBoss()
	end)
	local topButton = button("Top damage", 2, function()
		stopFreeCam()
		watchTopDamage()
	end)
	freeCamButton = button("Free cam", 3, toggleFreeCam)

	-- Key hints like "[F]" only on computers; on phones the buttons are
	-- taller so they're easy to tap.
	setKeyHints = function(touchOnly: boolean)
		local ok, gamepad = pcall(function()
			return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		end)
		gamepad = ok and gamepad
		local hints = {
			{ bossButton, "B", "Up" },
			{ topButton, "T", "Y" },
			{ freeCamButton, "F", "X" },
		}
		for _, hint in hints do
			local b = hint[1] :: TextButton
			local base = b:GetAttribute("BaseText")
			b.Text = if touchOnly then base elseif gamepad then `{base} [{hint[3]}]` else `{base} [{hint[2]}]`
		end
		local height = Responsive.tapSize(40)
		bar.Size = UDim2.new(0, 410, 0, height)
		watchingLabel.Position = UDim2.new(0.5, 0, 1, -84 - height - 6)
	end
	Responsive.onInputChanged(setKeyHints)
end

-- Main ---------------------------------------------------------------------

local function update()
	local spectating = isSpectating()
	if bar then
		bar.Visible = spectating
		watchingLabel.Visible = spectating
	end
	if not spectating then
		stopFreeCam()
		return
	end
	if not freeCam and not (watched and watched.Health > 0) then
		watchBoss()
	end
end

local function onCharacter(character: Model)
	-- A new character takes the camera back (Roblox points it at the new
	-- humanoid), so forget who we were watching first.
	watched = nil
	stopFreeCam()
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	update() -- after the Humanoid exists, or a living player looks dead
	humanoid.Died:Connect(function()
		task.wait(2) -- let the player see what killed them first
		update()
	end)
end

function Spectate.start()
	setKeyHints = function() end -- replaced by buildUI
	buildUI()
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(update)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	update()
end

return Spectate
