-- Applies launches sent by the server (knockback, the boss's charge and
-- leap). Your character's physics run on your own device, so the server
-- can't push it directly; it sends the velocity here instead.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ApplyVelocity = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ApplyVelocity")

local player = Players.LocalPlayer

local Movement = {}

local holdConnection: RBXScriptConnection? = nil

local function onApplyVelocity(velocity: Vector3, hold: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid) or humanoid.Health <= 0 then
		return
	end

	if holdConnection then
		holdConnection:Disconnect()
		holdConnection = nil
	end

	if velocity.Y > 5 then
		-- Leave the ground so floor friction doesn't cancel the push.
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	root.AssemblyLinearVelocity = velocity

	-- Keep the sideways speed for `hold` seconds; gravity handles up/down.
	if hold > 0 then
		local stopAt = os.clock() + hold
		holdConnection = RunService.Heartbeat:Connect(function()
			if os.clock() > stopAt or not root.Parent then
				if holdConnection then
					holdConnection:Disconnect()
					holdConnection = nil
				end
				return
			end
			local current = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(velocity.X, current.Y, velocity.Z)
		end)
	end
end

function Movement.start()
	ApplyVelocity.OnClientEvent:Connect(onApplyVelocity)
end

return Movement
