-- Boss enrage, on the client: when the boss drops low (the BossLow
-- attribute, set by the server's RoundManager) the screen shakes for a
-- moment. The server makes the boss faster; Music.luau speeds up the
-- fight music.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Enrage = {}

local SHAKE_TIME = 1.2 -- seconds
local SHAKE_STRENGTH = 0.6 -- studs at the start, fading to 0

local function shake()
	local started = os.clock()
	local name = "EnrageShake"
	RunService:UnbindFromRenderStep(name) -- in case a shake is still running
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local t = os.clock() - started
		if t >= SHAKE_TIME then
			RunService:UnbindFromRenderStep(name)
			return
		end
		local strength = SHAKE_STRENGTH * (1 - t / SHAKE_TIME)
		local camera = workspace.CurrentCamera
		if camera then
			local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * strength
			camera.CFrame *= CFrame.new(offset)
		end
	end)
end

function Enrage.start()
	ReplicatedStorage:GetAttributeChangedSignal("BossLow"):Connect(function()
		if ReplicatedStorage:GetAttribute("BossLow") and ReplicatedStorage:GetAttribute("RoundState") == "Active" then
			shake()
		end
	end)
end

return Enrage
