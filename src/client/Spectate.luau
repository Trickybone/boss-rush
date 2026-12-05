-- When you're dead (or joined mid-round) during an active round, the camera
-- follows the boss. Respawning gives the camera back to your own character
-- automatically.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local Spectate = {}

local function bossHumanoid(): Humanoid?
	local bossId = ReplicatedStorage:GetAttribute("BossUserId")
	if not bossId or bossId == 0 then
		return nil
	end
	local boss = Players:GetPlayerByUserId(bossId)
	local character = boss and boss.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function update()
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return
	end
	local character = player.Character
	local myHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	if myHumanoid and myHumanoid.Health > 0 then
		return -- still playing
	end
	local target = bossHumanoid()
	if target then
		workspace.CurrentCamera.CameraSubject = target
	end
end

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		task.wait(2) -- let the player see what killed them first
		update()
	end)
end

function Spectate.start()
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(update)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	update()
end

return Spectate
