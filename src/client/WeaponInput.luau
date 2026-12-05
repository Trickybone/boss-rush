-- Sends "I used this tool, aiming here" to the server when a tool is
-- activated (mouse click, screen tap or controller trigger). Holding fires
-- repeatedly for weapons listed in Shared.Weapons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weapons = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Weapons"))
local FireWeapon = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("FireWeapon")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local WeaponInput = {}

local hooked: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function fire(tool: Tool)
	FireWeapon:FireServer(tool.Name, mouse.Hit.Position)
end

local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	hooked[tool] = true

	local holding = false
	tool.Activated:Connect(function()
		local def = Weapons[tool.Name]
		if not def then
			fire(tool) -- single-use, e.g. the boss's attack
			return
		end
		if holding then
			return
		end
		holding = true
		while holding and tool.Parent == player.Character do
			fire(tool)
			task.wait(def.Cooldown)
		end
		holding = false
	end)
	tool.Deactivated:Connect(function()
		holding = false
	end)
	tool.Unequipped:Connect(function()
		holding = false
	end)
end

local function onCharacter(character: Model)
	character.ChildAdded:Connect(hookTool)
	for _, child in character:GetChildren() do
		hookTool(child)
	end
end

function WeaponInput.start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

return WeaponInput
