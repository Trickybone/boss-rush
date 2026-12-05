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

-- True on phones and tablets without a keyboard, where hints like "[Q]"
-- mean nothing.
function Responsive.touchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- A button height: unchanged on computers (touchscreen laptops included),
-- at least TAP on phones and tablets.
function Responsive.tapSize(height: number): number
	return if Responsive.touchOnly() then math.max(height, Responsive.TAP) else height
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
