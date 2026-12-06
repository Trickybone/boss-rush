-- The Utility slot on screen: a gadget button (with the G key) for
-- fighters during a round, showing the cooldown, fuel and Fake Death.
-- Also whites out the boss's screen when a Flash Camera blinds it.
--
-- This only sends "pressed / released, aiming here, moving this way"
-- (UseGadget). The server decides whether the gadget works (Gadgets.luau)
-- and reports back through player attributes: ActiveGadget,
-- GadgetReadyAt, GadgetFuel, FakeDeathReady and BlindedUntil.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GadgetDefs = require(Shared:WaitForChild("Gadgets"))
local UseGadget = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseGadget")
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local GadgetInput = {}

local KEY = Config.Gadgets.Key

-- The gadget def if I'm a fighter with a gadget in an active round.
local function myGadget(): any
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return nil
	end
	if not (player.Team and player.Team.Name == "Players") then
		return nil
	end
	local id = player:GetAttribute("ActiveGadget")
	return if typeof(id) == "string" then GadgetDefs[id] else nil
end

-- Where I'm aiming: the mouse, or the middle of the screen on touch
-- (the finger is on the button). Same idea as the boss's ability buttons.
local function aimPoint(): Vector3
	local camera = workspace.CurrentCamera
	if not Responsive.touchOnly() or not camera then
		return mouse.Hit.Position
	end
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	return if result then result.Position else ray.Origin + ray.Direction * 500
end

-- The way I'm walking (the Blink Device dashes that way).
local function moveDirection(): Vector3
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.MoveDirection else Vector3.zero
end

local pressed = false

local function press()
	local def = myGadget()
	if not def or def.Kind == "FakeDeath" then
		return -- no gadget, or a passive one
	end
	pressed = true
	UseGadget:FireServer("Start", aimPoint(), moveDirection())
end

local function release()
	if pressed then
		pressed = false
		UseGadget:FireServer("Stop")
	end
end

function GadgetInput.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Gadget"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The gadget button.
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 15
	button.TextWrapped = true
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(110, 200, 255)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button

	-- Dark cover with the seconds left while on cooldown.
	local overlay = Instance.new("TextLabel")
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.35
	overlay.Font = Enum.Font.GothamBold
	overlay.TextColor3 = Color3.new(1, 1, 1)
	overlay.TextSize = 24
	overlay.Visible = false
	overlay.ZIndex = 2
	corner:Clone().Parent = overlay
	overlay.Parent = button

	-- Fuel meter along the bottom (Medkit, Jet Boots).
	local fuelBack = Instance.new("Frame")
	fuelBack.AnchorPoint = Vector2.new(0.5, 1)
	fuelBack.Position = UDim2.new(0.5, 0, 1, -4)
	fuelBack.Size = UDim2.new(1, -12, 0, 5)
	fuelBack.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
	fuelBack.BorderSizePixel = 0
	fuelBack.ZIndex = 3
	fuelBack.Parent = button
	local fuelFill = Instance.new("Frame")
	fuelFill.Size = UDim2.new(1, 0, 1, 0)
	fuelFill.BackgroundColor3 = Color3.fromRGB(110, 200, 255)
	fuelFill.BorderSizePixel = 0
	fuelFill.ZIndex = 3
	fuelFill.Parent = fuelBack

	-- Computers: bottom-right corner. Phones and tablets: just above
	-- Roblox's jump button, where the right thumb is.
	Responsive.onInputChanged(function(touch)
		if touch then
			local screen = Responsive.viewport()
			local phone = math.min(screen.X, screen.Y) <= 500
			-- Roblox's jump button: its size, its left edge's distance from
			-- the right of the screen, its top's distance from the bottom
			-- (the same numbers BossControls uses). Ours sits on top of it,
			-- the same width.
			local jumpSize = if phone then 70 else 120
			local jumpRight = if phone then 95 else 170
			local jumpTop = if phone then 90 else 210
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, -(jumpRight - jumpSize), 1, -(jumpTop + 10))
			button.Size = UDim2.new(0, jumpSize, 0, if phone then 52 else 64)
			button.TextScaled = true
		else
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, -16, 1, -16)
			button.Size = UDim2.new(0, 130, 0, 58)
			button.TextScaled = false
		end
	end)

	-- Pressing and holding: works for mouse, touch and the G key. The Medkit
	-- heals while held, so releasing matters as much as pressing.
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			press()
		end
	end)
	button.InputEnded:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			release()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode.Name == KEY then
			press()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode.Name == KEY then
			release()
		end
	end)

	-- White screen while blinded (only ever set on the boss).
	local flash = Instance.new("Frame")
	flash.Size = UDim2.new(1, 0, 1, 0)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 10
	flash.Parent = gui
	gui.IgnoreGuiInset = true -- the flash covers the top bar too
	gui.DisplayOrder = 50 -- and every other screen
	local flashTween: Tween? = nil
	player:GetAttributeChangedSignal("BlindedUntil"):Connect(function()
		local untilTime = player:GetAttribute("BlindedUntil")
		if typeof(untilTime) ~= "number" then
			return
		end
		local seconds = untilTime - workspace:GetServerTimeNow()
		if seconds <= 0 then
			return
		end
		if flashTween then
			flashTween:Cancel()
		end
		-- Fully white, then fades away over the last part of the blind.
		flash.BackgroundTransparency = 0
		flashTween = TweenService:Create(
			flash,
			TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{ BackgroundTransparency = 1 }
		)
		flashTween:Play()
	end)

	-- Keeps the button up to date.
	task.spawn(function()
		while true do
			local def = myGadget()
			button.Visible = def ~= nil
			if def then
				local hint = if Responsive.touchOnly() then "" else ` [{KEY}]`
				if def.Kind == "FakeDeath" then
					local ready = player:GetAttribute("FakeDeathReady") == true
					button.Text = `{def.DisplayName}\n{if ready then "Ready" else "Used"}`
					button.AutoButtonColor = false
				else
					button.Text = `{def.DisplayName}{hint}`
					button.AutoButtonColor = true
				end
				local readyAt = player:GetAttribute("GadgetReadyAt") or 0
				local left = math.max(0, readyAt - workspace:GetServerTimeNow())
				overlay.Visible = left > 0
				overlay.Text = tostring(math.ceil(left))
				local fuel = player:GetAttribute("GadgetFuel")
				fuelBack.Visible = typeof(fuel) == "number"
				if typeof(fuel) == "number" then
					fuelFill.Size = UDim2.new(math.clamp(fuel, 0, 1), 0, 1, 0)
				end
			elseif pressed then
				release() -- the round ended while holding
			end
			task.wait(0.1)
		end
	end)
end

return GadgetInput
