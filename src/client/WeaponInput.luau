-- Sends "I used this tool, aiming here" to the server when a tool is
-- activated (mouse click, screen tap or controller trigger). Holding fires
-- repeatedly for weapons listed in Shared.Weapons. Melee weapons (Kind
-- "MeleeCombo") swing once per click instead; a click shortly before the
-- next swing is allowed is remembered and sent when it is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared:WaitForChild("Weapons"))
local ProgressionRules = require(Shared:WaitForChild("ProgressionRules"))
local MeleeRules = require(Shared:WaitForChild("MeleeRules"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local FireWeapon = Remotes:WaitForChild("FireWeapon")
local SwingWeapon = Remotes:WaitForChild("SwingWeapon")

-- A click up to this many seconds before the next swing is allowed is
-- kept and sent then (so mashing feels responsive). Earlier clicks are ignored.
local MELEE_BUFFER = 0.3

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local WeaponInput = {}

local hooked: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function fire(tool: Tool)
	FireWeapon:FireServer(tool.Name, mouse.Hit.Position)
end

-- The weapon with its bonus stat and the Fire Rate skill applied, worked
-- out the same way as on the server (which still checks every shot).
local function withBonus(name: string, def)
	local ok, bonuses = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("WeaponBonuses") or "{}")
	local bonus = if ok and type(bonuses) == "table" then bonuses[name] else nil
	local fireRateUses = player:GetAttribute("Skill_FireRate") or 0
	return ProgressionRules.applyWeaponBonus(def, bonus, fireRateUses)
end

-- Seconds between shots.
local function cooldownFor(name: string, def): number
	return withBonus(name, def).Cooldown
end

-- Melee: the client guesses the combo with the same rules as the server,
-- only to know when it may swing again. The server decides the real step.
local function hookMelee(tool: Tool, def)
	local combo: MeleeRules.State? = nil
	local waiting = false -- a buffered click is waiting to be sent

	local function swing()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart") and tool.Parent == character) then
			return
		end
		-- Swing toward the mouse, flat. Turn the character to face it.
		local aim = mouse.Hit.Position - root.Position
		local direction = Vector3.new(aim.X, 0, aim.Z)
		direction = if direction.Magnitude > 0.1 then direction.Unit else root.CFrame.LookVector
		root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)

		local now = os.clock()
		local speed = withBonus(tool.Name, { Damage = 1, Range = 1, Cooldown = 1 })
		local step = MeleeRules.nextStep(combo, #def.Combo, now)
		local cooldown = def.Combo[step].Cooldown * speed.Cooldown
		-- No jitter slack here: the client waits the full cooldown, so the
		-- server (which allows a little slack) never refuses an honest swing.
		combo = {
			step = step,
			nextAllowed = now + cooldown,
			comboExpires = now + cooldown + def.ComboReset,
		}
		SwingWeapon:FireServer(tool.Name, direction)
	end

	tool.Activated:Connect(function()
		if waiting then
			return
		end
		local wait = if combo then combo.nextAllowed - os.clock() else 0
		if wait <= 0 then
			swing()
		elseif wait <= MELEE_BUFFER then
			waiting = true
			task.delay(wait, function()
				waiting = false
				swing()
			end)
		end
	end)
	tool.Unequipped:Connect(function()
		combo = nil -- the server restarts the combo too when you swap weapons
	end)
end

local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	hooked[tool] = true

	local meleeDef = Weapons[tool.Name]
	if meleeDef and meleeDef.Kind == "MeleeCombo" then
		hookMelee(tool, meleeDef)
		return
	end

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
		local cooldown = cooldownFor(tool.Name, def)
		while holding and tool.Parent == player.Character do
			fire(tool)
			task.wait(cooldown)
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
