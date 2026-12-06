-- Revives, on the client: the "DOWNED" screen with a bleed-out countdown
-- when you're downed, and hiding revive prompts from people who can't use
-- them (the boss, lobby players, and the downed player themself).
-- The server (Revive.luau) makes the prompts and checks every revive, so
-- hiding them here is only to keep the screen tidy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local ReviveUI = {}

local PROMPT_NAME = "RevivePrompt"

local prompts: { [ProximityPrompt]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Should the local player see this revive prompt?
local function canUse(prompt: ProximityPrompt): boolean
	if not (player.Team and player.Team.Name == "Players") or player:GetAttribute("Downed") then
		return false
	end
	local character = prompt.Parent and prompt.Parent.Parent
	return character ~= player.Character
end

local function updatePrompts()
	for prompt in prompts do
		if prompt.Parent then
			prompt.Enabled = canUse(prompt)
		end
	end
end

local function onDescendant(descendant: Instance)
	if descendant:IsA("ProximityPrompt") and descendant.Name == PROMPT_NAME then
		prompts[descendant] = true
		descendant.Enabled = canUse(descendant)
	end
end

function ReviveUI.start()
	workspace.DescendantAdded:Connect(onDescendant)
	for _, descendant in workspace:GetDescendants() do
		onDescendant(descendant)
	end
	player:GetPropertyChangedSignal("Team"):Connect(updatePrompts)
	player:GetAttributeChangedSignal("Downed"):Connect(updatePrompts)
	player.CharacterAdded:Connect(updatePrompts)

	-- The downed screen.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Downed"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local tint = Instance.new("Frame")
	tint.Size = UDim2.new(1, 0, 1, 0)
	tint.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	tint.BackgroundTransparency = 0.75
	tint.BorderSizePixel = 0
	tint.Parent = gui

	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.new(0.5, 0, 0.62, 0)
	text.Size = UDim2.new(0.8, 0, 0, 70)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.3
	text.Parent = gui
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 30
	limit.Parent = text

	task.spawn(function()
		while true do
			local bleedOutAt = player:GetAttribute("BleedOutAt")
			local isDowned = player:GetAttribute("Downed") == true and typeof(bleedOutAt) == "number"
			gui.Enabled = isDowned
			if isDowned then
				local left = math.max(0, math.ceil(bleedOutAt - workspace:GetServerTimeNow()))
				text.Text = `DOWNED! A teammate can revive you (hold E)\n{left}s`
			end
			task.wait(0.2)
		end
	end)

	-- Starting a new round clears everything.
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(updatePrompts)
end

return ReviveUI
