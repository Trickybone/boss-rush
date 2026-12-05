-- Small helpers so the UI works on phones and tablets as well as computers.
-- Phone screens in landscape can be as small as about 667×375 points, and
-- Roblox puts its own jump button (bottom-right) and thumbstick
-- (bottom-left) on top of the game there.

local UserInputService = game:GetService("UserInputService")

local Responsive = {}

-- The smallest button height that's comfortable to tap with a finger.
Responsive.TAP = 44

-- Below this height (in points) the screen is a phone in landscape.
Responsive.SMALL_HEIGHT = 500

-- True on phones and tablets, where hints like "[Q]" mean nothing.
-- Roblox's PreferredInput says what the player is mainly using (Studio's
-- device emulator and some phones also report a keyboard and mouse, so
-- KeyboardEnabled alone isn't enough). pcall: if a Roblox version doesn't
-- have PreferredInput, fall back to the older checks.
function Responsive.touchOnly(): boolean
	local ok, isTouch = pcall(function()
		return UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end)
	if ok then
		return isTouch
	end
	if not UserInputService.TouchEnabled then
		return false
	end
	return not UserInputService.KeyboardEnabled
		or UserInputService:GetLastInputType() == Enum.UserInputType.Touch
end

-- Calls `callback(touchOnly)` now, and again whenever the player switches
-- between touch and keyboard/mouse, so layouts and key hints follow.
function Responsive.onInputChanged(callback: (boolean) -> ())
	local ok, signal = pcall(function()
		return UserInputService:GetPropertyChangedSignal("PreferredInput")
	end)
	local function update()
		callback(Responsive.touchOnly())
	end
	if ok then
		signal:Connect(update)
	else
		UserInputService.LastInputTypeChanged:Connect(update)
	end
	update()
end

-- A button height: unchanged on computers (touchscreen laptops included),
-- at least TAP on phones and tablets.
function Responsive.tapSize(height: number): number
	return if Responsive.touchOnly() then math.max(height, Responsive.TAP) else height
end

-- On phones and tablets the round buttons on the left (gear, ?, Shop,
-- DEV) go in rows from the top, clear of Roblox's thumbstick in the lower
-- left: row 0 is gear, 1 is ?, 2 is Shop with DEV beside it. Returns the
-- AnchorPoint and Position for a button in that row, `x` points from the
-- left edge.
function Responsive.leftRow(row: number, x: number): (Vector2, UDim2)
	return Vector2.new(0, 0), UDim2.new(0, x, 0, 8 + row * 54)
end

function Responsive.viewport(): Vector2
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1920, 1080)
end

-- Calls `callback(screenSize)` now, and again whenever the screen size
-- changes (a phone is rotated, a window is resized).
function Responsive.onResize(callback: (Vector2) -> ())
	local connection: RBXScriptConnection? = nil
	local function hook()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		local camera = workspace.CurrentCamera
		if camera then
			connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				callback(camera.ViewportSize)
			end)
		end
		callback(Responsive.viewport())
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hook)
	hook()
end

return Responsive
