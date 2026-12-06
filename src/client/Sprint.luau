-- Sprint on the player's device: input, smooth speed changes and the
-- stamina bar. This only asks the server "I want to sprint / stop"
-- (SetSprint); the server decides and tracks stamina (server/Sprint.luau).
--   Shift (hold) on a computer, L3 (press to toggle) on a controller, a
--   Sprint button (toggle) on phones, and phones also sprint by pushing
--   the thumbstick to the edge for a moment.
-- Your own character moves on your device, so the speed is eased here:
-- the server sets the real speed at once (and publishes it as the
-- humanoid's TargetSpeed); we move our own speed toward it over a
-- fraction of a second. Zero (frozen, downed) always applies instantly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Rules"))
local SetSprint = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSprint")
local Components = require(script.Parent.UI.Components)
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local Sprint = {}

local move = Config.Movement

-- What the player is asking for.
local keyHeld = false
local toggled = false -- controller L3 or the phone button
local autoHeld = false -- phone thumbstick pushed to the edge
local lastSent = false
local lastSentAt = 0

local function wantsSprint(): boolean
	return keyHeld or toggled or autoHeld
end

local function humanoidOf(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function isFighterInRound(): boolean
	return ReplicatedStorage:GetAttribute("RoundState") == "Active" and player.Team ~= nil and player.Team.Name == "Players"
end

-- Tells the server when the wish changes, and again every half second
-- while sprinting (the server forgets it between rounds and after death).
local function sync()
	local wants = wantsSprint() and isFighterInRound()
	local now = os.clock()
	if wants ~= lastSent or (wants and now - lastSentAt > 0.5) then
		lastSent = wants
		lastSentAt = now
		SetSprint:FireServer(wants)
	end
end

local function buildHud()
	local gui = Components.screenGui("SprintHud", "HUD")

	-- Stamina bar: bottom-centre, just above the level bar (HUD.luau); only
	-- fighters in a round see it, and only while it isn't full.
	local holder = Instance.new("Frame")
	holder.Name = "StaminaBar"
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -92)
	holder.Size = UDim2.new(0, 160, 0, 8)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = gui
	local bar = Components.progressBar(holder, 8, "Info")

	local function updateBar()
		local stamina = player:GetAttribute("SprintStamina")
		local fraction = if typeof(stamina) == "number" then stamina else 1
		holder.Visible = fraction < 1 and isFighterInRound()
		bar.set(fraction, nil, true)
	end
	player:GetAttributeChangedSignal("SprintStamina"):Connect(updateBar)
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(updateBar)
	player:GetPropertyChangedSignal("Team"):Connect(updateBar)

	-- Phone button: left of Roblox's jump button, so it stays clear of the
	-- gadget button (above the jump button) and the thumbstick (left side).
	local button = Components.button(gui, "SPRINT", { kind = "secondary", size = UDim2.new(0, 64, 0, 44), style = "small" })
	button.Name = "SprintButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Visible = false
	button.TextScaled = true
	button.Activated:Connect(function()
		toggled = not toggled
		sync()
	end)


	local function layout()
		local touch = Responsive.touchOnly()
		local screen = Responsive.viewport()
		local phone = math.min(screen.X, screen.Y) <= Responsive.SMALL_HEIGHT
		-- Same jump button numbers as GadgetInput / BossControls.
		local jumpRight = if phone then 95 else 170
		local bottom = if phone then 24 else 40
		button.Position = UDim2.new(1, -(jumpRight + 12), 1, -bottom)
		button.Size = UDim2.new(0, if phone then 60 else 80, 0, if phone then 44 else 56)
		button.Visible = touch and isFighterInRound()
	end
	Responsive.onInputChanged(layout)
	Responsive.onResize(layout)
	ReplicatedStorage:GetAttributeChangedSignal("RoundState"):Connect(layout)
	player:GetPropertyChangedSignal("Team"):Connect(layout)

	-- Shows the button lit while the server says we are sprinting.
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local sprinting = character ~= nil and character:GetAttribute("Sprinting") == true
		button.Text = if toggled then "SPRINT ON" else "SPRINT"
		button.TextTransparency = if sprinting then 0 else 0.25
	end)
end

function Sprint.start()
	buildHud()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			keyHeld = true
			sync()
		elseif input.KeyCode == Enum.KeyCode.ButtonL3 then
			toggled = not toggled
			sync()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			keyHeld = false
			sync()
		end
	end)

	-- Toggles (L3, phone button) turn off when you stop moving; phones
	-- auto-sprint when the thumbstick is held near full for a moment.
	local fullSince: number? = nil
	local stillSince: number? = nil
	-- Our own eased speed (see the top of the file).
	local localSpeed: number? = nil
	local lastHumanoid: Humanoid? = nil

	RunService.PreSimulation:Connect(function(dt)
		local humanoid = humanoidOf()
		if humanoid ~= lastHumanoid then
			lastHumanoid = humanoid
			localSpeed = nil
			toggled = false
		end
		if humanoid then
			-- Speed easing (feel only; the server's value is what counts).
			local target = humanoid:GetAttribute("TargetSpeed")
			if typeof(target) == "number" then
				localSpeed = Rules.easeSpeed(localSpeed or target, target, dt)
				if humanoid.WalkSpeed ~= localSpeed then
					humanoid.WalkSpeed = localSpeed
				end
			end

			local now = os.clock()
			local magnitude = humanoid.MoveDirection.Magnitude
			if toggled then
				if magnitude < 0.1 then
					stillSince = stillSince or now
					if now - stillSince > 0.25 then
						toggled = false
					end
				else
					stillSince = nil
				end
			else
				stillSince = nil
			end

			if Responsive.touchOnly() then
				if magnitude > move.AutoSprintAbove then
					fullSince = fullSince or now
					if now - fullSince >= move.AutoSprintTime then
						autoHeld = true
					end
				else
					fullSince = nil
					if magnitude < move.AutoSprintAbove * 0.7 then
						autoHeld = false
					end
				end
			else
				autoHeld = false
				fullSince = nil
			end
		end
		sync()
	end)
end

return Sprint
