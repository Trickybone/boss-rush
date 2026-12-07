-- The boss's ability bar: Q/E/R keys or tap/click the buttons. Each button
-- dims and counts down while its ability is on cooldown. Only shown to the
-- boss during an active round.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Bosses = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Bosses")
local UseAbility = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseAbility")
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local BossControls = {}

type Slot = { ability: any, overlay: TextLabel, button: TextButton }

local currentBossId: string? = nil
local slots: { Slot } = {}
local bar: Frame
local layout: UIListLayout
-- Which layout the buttons have now ("" = not set yet), so it's only
-- changed when the device or screen size changes.
local layoutKey = ""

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
		button.BackgroundColor3 = def.Color -- the boss's own colour (data), same in every look
		button.AutoButtonColor = false -- we do our own hover pop below
		button.Font = Theme.Font.Label
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextSize = 16 -- fits a description on a 96-wide button
		button.TextWrapped = true
		button.TextStrokeTransparency = 0.5
		button.Text = buttonText(ability)
		-- Only used on touch screens, where the buttons are smaller and the
		-- text shrinks to fit (TextScaled is switched on by applyLayout).
		local textLimit = Instance.new("UITextSizeConstraint")
		textLimit.MaxTextSize = 16
		textLimit.MinTextSize = 8
		textLimit.Parent = button
		Components.corner(button, Theme.Radius.Panel)
		-- A darker rim and a light outline make it look chunky, like the tiles.
		local rim = Instance.new("UIStroke")
		rim.Color = (def.Color :: Color3):Lerp(Color3.new(0, 0, 0), 0.45)
		rim.Thickness = 3
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = button

		-- A little pop on hover and press.
		local scale = Instance.new("UIScale")
		scale.Parent = button
		local function grow(to: number)
			TweenService:Create(scale, TweenInfo.new(Theme.Motion.Press), { Scale = to }):Play()
		end
		local hovering = false
		button.MouseEnter:Connect(function()
			hovering = true
			grow(1.06)
		end)
		button.MouseButton1Down:Connect(function()
			grow(0.94)
		end)
		button.MouseButton1Up:Connect(function()
			grow(if hovering then 1.06 else 1) -- a touch release never "leaves"
		end)

		-- Dark cover with the seconds left, shown while on cooldown.
		local overlay = Instance.new("TextLabel")
		overlay.Size = UDim2.new(1, 0, 1, 0)
		overlay.BackgroundTransparency = 0.3
		overlay.Font = Theme.Font.Heading
		overlay.TextColor3 = Color3.new(1, 1, 1)
		overlay.TextSize = 28
		overlay.Visible = false
		overlay.ZIndex = 2
		Theme.register(overlay, "BackgroundColor3", "Base")
		Components.corner(overlay, Theme.Radius.Panel)
		overlay.Parent = button

		button.Activated:Connect(function()
			use(ability)
		end)
		-- Hovering shows what the ability does. Not on touch screens: a tap
		-- counts as hovering, and the description would stay stuck there.
		button.MouseEnter:Connect(function()
			if not Responsive.touchOnly() then
				button.Text = ability.Description or ability.Name
			end
		end)
		button.MouseLeave:Connect(function()
			hovering = false
			grow(1)
			button.Text = buttonText(ability)
		end)

		button.Parent = bar
		table.insert(slots, { ability = ability, overlay = overlay, button = button })
	end
	layoutKey = "" -- new buttons: size them in the next applyLayout
end

-- Computers: a centred row above the tool hotbar. Phones and tablets: a
-- row just left of Roblox's jump button, where the right thumb is, so the
-- buttons don't cover the boss and the view in the middle of the screen.
local function applyLayout()
	local touch = Responsive.touchOnly()
	local screen = Responsive.viewport()
	-- Roblox's jump button is smaller on phones (shortest side 500 or less).
	local phone = math.min(screen.X, screen.Y) <= 500
	local key = `{touch} {phone}`
	if key == layoutKey then
		return
	end
	layoutKey = key

	local buttonSize: Vector2
	if not touch then
		buttonSize = Vector2.new(96, 76)
		bar.AnchorPoint = Vector2.new(0.5, 1)
		bar.Position = UDim2.new(0.5, 0, 1, -90) -- above the tool hotbar
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.Padding = UDim.new(0, 12)
	else
		-- The jump button's size, its distance from the right edge and its
		-- top's distance from the bottom edge (Roblox's TouchGui values).
		-- Our row ends 10 points left of it, bottoms lined up.
		local jumpSize = if phone then 70 else 120
		local jumpRight = if phone then 95 else 170
		local jumpTop = if phone then 90 else 210
		buttonSize = if phone then Vector2.new(60, 52) else Vector2.new(80, 64)
		bar.AnchorPoint = Vector2.new(1, 1)
		bar.Position = UDim2.new(1, -(jumpRight + 10), 1, -(jumpTop - jumpSize))
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		layout.Padding = UDim.new(0, 8)
	end
	bar.Size = UDim2.new(0, 330, 0, buttonSize.Y)
	for _, slot in slots do
		slot.button.Size = UDim2.new(0, buttonSize.X, 0, buttonSize.Y)
		slot.button.TextScaled = touch
		slot.button.Text = buttonText(slot.ability)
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
	applyLayout()

	for _, slot in slots do
		local left = cooldownLeft(slot.ability)
		slot.overlay.Visible = left > 0
		slot.overlay.Text = tostring(math.ceil(left))
	end
end

function BossControls.start()
	local gui = Components.screenGui("BossControls", "HUD")

	bar = Instance.new("Frame") -- placed and sized by applyLayout
	bar.BackgroundTransparency = 1
	bar.Visible = false
	bar.Parent = gui

	layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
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
