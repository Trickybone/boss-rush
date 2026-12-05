-- The boss's ability bar: Q/E/R keys or tap/click the buttons. Each button
-- dims and counts down while its ability is on cooldown. Only shown to the
-- boss during an active round.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Bosses = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Bosses")
local UseAbility = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseAbility")
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local BossControls = {}

type Slot = { ability: any, overlay: TextLabel, button: TextButton }

local currentBossId: string? = nil
local slots: { Slot } = {}
local bar: Frame

-- Where the boss is aiming. With a mouse, that's the cursor. On a touch
-- screen the finger is on the ability button, so mouse.Hit would point at
-- whatever is behind the button; aim where the camera looks instead (the
-- server keeps every ability within its range).
local function aimPoint(): Vector3
	local camera = workspace.CurrentCamera
	if UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch or not camera then
		return mouse.Hit.Position
	end
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	return if result then result.Position else ray.Origin + ray.Direction * 500
end

local function use(ability)
	UseAbility:FireServer(ability.Name, aimPoint())
end

-- "Slam" above "[Q]" with a keyboard, just "Slam" on phones and tablets.
local function buttonText(ability): string
	return if Responsive.touchOnly() then ability.Name else `{ability.Name}\n[{ability.Key}]`
end

local function cooldownLeft(ability): number
	local readyAt = player:GetAttribute(`CD_{ability.Name}`) or 0
	return math.max(0, readyAt - workspace:GetServerTimeNow())
end

-- The boss definition if I'm the boss in an active round, else nil.
local function myBoss(): (string?, any)
	if ReplicatedStorage:GetAttribute("RoundState") ~= "Active" then
		return nil, nil
	end
	if not (player.Team and player.Team.Name == "Boss") then
		return nil, nil
	end
	local id = ReplicatedStorage:GetAttribute("BossId")
	local module = id and Bosses:FindFirstChild(id)
	if not (module and module:IsA("ModuleScript")) then
		return nil, nil
	end
	return id, require(module)
end

local function buildBar(def)
	for _, child in bar:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	table.clear(slots)

	for index, ability in def.Abilities or {} do
		local button = Instance.new("TextButton")
		button.LayoutOrder = index
		button.Size = UDim2.new(0, 96, 0, 76)
		button.BackgroundColor3 = def.Color
		button.AutoButtonColor = true
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextSize = 16
		button.TextWrapped = true
		button.Text = buttonText(ability)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = button

		-- Dark cover with the seconds left, shown while on cooldown.
		local overlay = Instance.new("TextLabel")
		overlay.Size = UDim2.new(1, 0, 1, 0)
		overlay.BackgroundColor3 = Color3.new(0, 0, 0)
		overlay.BackgroundTransparency = 0.35
		overlay.Font = Enum.Font.GothamBold
		overlay.TextColor3 = Color3.new(1, 1, 1)
		overlay.TextSize = 28
		overlay.Visible = false
		overlay.ZIndex = 2
		local overlayCorner = corner:Clone()
		overlayCorner.Parent = overlay
		overlay.Parent = button

		button.Activated:Connect(function()
			use(ability)
		end)
		-- Hovering shows what the ability does. Not on touch screens: a tap
		-- counts as hovering, and the description would stay stuck there.
		if not Responsive.touchOnly() then
			button.MouseEnter:Connect(function()
				button.Text = ability.Description or ability.Name
			end)
			button.MouseLeave:Connect(function()
				button.Text = buttonText(ability)
			end)
		end

		button.Parent = bar
		table.insert(slots, { ability = ability, overlay = overlay, button = button })
	end
end

local function refresh()
	local id, def = myBoss()
	if id ~= currentBossId then
		currentBossId = id
		if def then
			buildBar(def)
		end
	end
	bar.Visible = id ~= nil

	for _, slot in slots do
		local left = cooldownLeft(slot.ability)
		slot.overlay.Visible = left > 0
		slot.overlay.Text = tostring(math.ceil(left))
	end
end

function BossControls.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BossControls"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -90) -- above the tool hotbar
	bar.Size = UDim2.new(0, 330, 0, 76)
	bar.BackgroundTransparency = 1
	bar.Visible = false
	bar.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not bar.Visible then
			return -- typing in chat, or not the boss
		end
		for _, slot in slots do
			if input.KeyCode.Name == slot.ability.Key then
				use(slot.ability)
			end
		end
	end)

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return BossControls
