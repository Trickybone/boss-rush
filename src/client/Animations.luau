-- The animation layer: smooth movement animations plus the "combat stance".
-- It is visual only. It changes nothing the server decides (speed, damage,
-- aiming), only how your own character looks and which way it faces.
--
-- 1. Smooth blending. Roblox's own `Animate` script keeps running (so tool
--    holds, climbing and emotes still work). On top of it we play the same
--    default animations (ids are read from the Animate script, or from
--    Shared/Animations.luau if the owner put custom ones there) at a higher
--    priority, and blend their weights ourselves every frame: idle, walk,
--    run, jump, fall. Walk speed follows how fast you really move.
-- 2. Procedural body motion on the R15 joints: lean into movement, lean
--    forward when sprinting, and a short squash when landing.
-- 3. Combat stance: while you hold a weapon in a round, the character turns
--    to face where the camera looks (like shift-lock, but automatic, so it
--    works on phones and controllers) and moving becomes four-way strafing:
--    the walk animation plays backward when you back up, and the legs turn
--    toward the direction of travel while the torso keeps facing the camera.
--    Sprinting (character attribute `Sprinting`) switches the stance off.
--
-- The maths lives in Shared/AnimationRules.luau (tested); the numbers are in
-- Shared/Animations.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared:WaitForChild("Animations"))
local Rules = require(Shared:WaitForChild("AnimationRules"))
local ApplyVelocity = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ApplyVelocity")

local player = Players.LocalPlayer

local Animations = {}

local STEP_NAME = "BossRushAnimations"
-- Just after the camera has moved this frame, so we turn toward where it
-- really points.
local STEP_PRIORITY = Enum.RenderPriority.Camera.Value + 2

----------------------------------------------------------------------------
-- The Settings switch (this visit only)
----------------------------------------------------------------------------

local stanceEnabled = true

function Animations.isStanceEnabled(): boolean
	return stanceEnabled
end

function Animations.setStanceEnabled(on: boolean)
	stanceEnabled = on
end

----------------------------------------------------------------------------
-- Server pushes (knockback, boss Charge / Leap, Jet boots launches)
----------------------------------------------------------------------------
-- Movement.luau applies these. We listen to the same remote only to leave
-- the character alone (no forced turning) while it is being flung.

local launchedUntil = 0 -- os.clock() time
local launchAirborne = false -- an upward launch: stay off until we land
local launchStartedAt = 0

ApplyVelocity.OnClientEvent:Connect(function(velocity: Vector3, hold: number)
	local now = os.clock()
	local holdTime = if typeof(hold) == "number" then math.max(hold, 0) else 0
	launchedUntil = math.max(launchedUntil, now + holdTime + Data.LaunchSettle)
	launchStartedAt = now
	launchAirborne = typeof(velocity) == "Vector3" and velocity.Y > 5
end)

----------------------------------------------------------------------------
-- Finding the animations
----------------------------------------------------------------------------

-- The `Animation` for one slot: a custom id from the data file, else the
-- default one inside the character's Animate script (a folder per kind:
-- idle, walk, run, jump, fall, each holding Animation objects).
local function findAnimation(name: string, animate: Instance?): (Animation?, boolean)
	local id = Data.Tracks[name].Id
	if id ~= "" then
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		return animation, true -- true = we made it, so we destroy it later
	end
	local folder = animate and animate:FindFirstChild(name)
	local found = folder and folder:FindFirstChildWhichIsA("Animation")
	return found, false
end

----------------------------------------------------------------------------
-- One character
----------------------------------------------------------------------------

type Slot = {
	track: AnimationTrack,
	weight: number, -- current (smoothed)
	target: number,
	rate: number,
}

-- Free states: the Humanoid is doing something we shouldn't interfere with.
local FREE_STATES = {
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
}

local currentCleanup: (() -> ())? = nil
-- Counts characters, so a setup that was still waiting for its parts when the
-- character died gives up instead of running on a dead one.
local generation = 0

local function setupCharacter(character: Model, myGeneration: number)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local animator = humanoid:WaitForChild("Animator", 10) :: Animator?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local animate = character:WaitForChild("Animate", 5)
	if not (animator and root) or character.Parent == nil or myGeneration ~= generation then
		return
	end

	local connections: { RBXScriptConnection } = {}
	local madeAnimations: { Animation } = {}
	local slots: { [string]: Slot } = {}
	local cleaned = false

	-- Load the animation tracks.
	for name, spec in Data.Tracks do
		local animation, made = findAnimation(name, animate)
		if animation then
			if made then
				table.insert(madeAnimations, animation)
			end
			local track = animator:LoadAnimation(animation)
			-- Above Animate's own tracks, below tool holds (Action).
			track.Priority = Enum.AnimationPriority.Movement
			slots[name] = { track = track, weight = 0, target = 0, rate = spec.Rate }
		else
			warn(`[Animations] no '{name}' animation found, skipping it`)
		end
	end

	-- R15 joints for the procedural motion (R6 characters just skip it).
	local rootMotor: Motor6D? = nil
	local waistMotor: Motor6D? = nil
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		local lowerTorso = character:WaitForChild("LowerTorso", 5)
		local upperTorso = character:WaitForChild("UpperTorso", 5)
		rootMotor = lowerTorso and lowerTorso:FindFirstChild("Root")
		waistMotor = upperTorso and upperTorso:FindFirstChild("Waist")
	end
	if cleaned or character.Parent == nil or myGeneration ~= generation then
		for _, slot in slots do
			slot.track:Destroy()
		end
		for _, animation in madeAnimations do
			animation:Destroy()
		end
		return
	end
	-- We write the joints' Transform (not C0: Roblox treats C0 as read-only
	-- on these joints). The Animator rewrites Transform whenever an animation
	-- moves the joint; if the value differs from what we last wrote, that is
	-- the animation's new pose, and we build our offset on top of it.
	local rootBase = CFrame.identity
	local rootWritten = rootBase
	local waistBase = CFrame.identity
	local waistWritten = waistBase

	-- Count equipped tools without searching the character every frame.
	local toolCount = 0
	for _, child in character:GetChildren() do
		if child:IsA("Tool") then
			toolCount += 1
		end
	end
	table.insert(
		connections,
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				toolCount += 1
			end
		end)
	)
	table.insert(
		connections,
		character.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") then
				toolCount = math.max(0, toolCount - 1)
			end
		end)
	)

	-- State that changes every frame (plain numbers; the frame function
	-- creates no tables, only a few cheap CFrames).
	local airTime = 0
	local wasAirborne = false
	local maxFallSpeed = 0
	local wasJumpPose = false
	local inStance = false
	local savedAutoRotate = true
	local backward = false
	local directionSign = 1 -- smoothed +1 forward / -1 backward playback
	local legYaw = 0
	local pitch, roll = 0, 0
	-- Landing spring: x is 0 at rest, 1 at the deepest dip.
	local landX, landV = 0, 0
	local yawTarget = 0 -- facing, radians

	-- Reused every frame so no tables are created per frame.
	local stanceInput = {
		enabled = true,
		roundActive = false,
		alive = true,
		hasTool = false,
		downed = false,
		sprinting = false,
		launched = false,
		freeState = false,
	}

	local camera = workspace.CurrentCamera

	local function endStance()
		if inStance then
			inStance = false
			if humanoid.Parent then
				humanoid.AutoRotate = savedAutoRotate
			end
		end
	end

	local function step(dt: number)
		dt = math.min(dt, 0.1) -- a long hitch shouldn't make things jump
		local now = os.clock()
		local alive = humanoid.Health > 0
		local state = humanoid:GetState()
		local velocity = root.AssemblyLinearVelocity
		local vx, vy, vz = velocity.X, velocity.Y, velocity.Z
		local speed = math.sqrt(vx * vx + vz * vz)
		local sprinting = character:GetAttribute("Sprinting") == true
		local look = root.CFrame.LookVector
		local lookX, lookZ = look.X, look.Z

		-- Airborne and landing -------------------------------------------
		local airborne = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
		if airborne then
			airTime += dt
			maxFallSpeed = math.max(maxFallSpeed, -vy)
		else
			airTime = 0
		end
		if wasAirborne and not airborne and alive then
			local impact = Rules.landingImpact(maxFallSpeed, Data.LandingMinSpeed, Data.LandingFullSpeed)
			landV += impact * Data.Landing.Impulse
		end
		if not airborne then
			maxFallSpeed = 0
		end
		wasAirborne = airborne

		-- The landing spring (semi-implicit Euler: stable at this dt).
		landV += (-Data.Landing.Spring * landX - Data.Landing.Damping * landV) * dt
		landX = math.clamp(landX + landV * dt, -0.3, 1.3)

		-- Which pose? -----------------------------------------------------
		local free = FREE_STATES[state] == true
		local jumpPose = alive and not free and airborne and vy > 2
		local fallPose = alive and not free and airborne and not jumpPose and airTime > Data.FallDelay
		local grounded = alive and not free and not jumpPose and not fallPose
		if jumpPose and not wasJumpPose then
			-- Restart the jump clip each time (it doesn't loop).
			local jump = slots.jump
			if jump then
				jump.track:Stop(0)
				jump.track:Play(0, 0.01, 1)
			end
		end
		wasJumpPose = jumpPose

		-- Combat stance ----------------------------------------------------
		-- An upward launch keeps the stance off until we are back on the ground.
		if launchAirborne and not airborne and now - launchStartedAt > 0.15 then
			launchAirborne = false
			launchedUntil = math.max(launchedUntil, now + Data.LaunchSettle)
		end
		stanceInput.enabled = stanceEnabled
		stanceInput.roundActive = ReplicatedStorage:GetAttribute("RoundState") == "Active"
		stanceInput.alive = alive
		stanceInput.hasTool = toolCount > 0
		stanceInput.downed = player:GetAttribute("Downed") == true or character:GetAttribute("Downed") == true
		stanceInput.sprinting = sprinting
		stanceInput.launched = launchAirborne or now < launchedUntil
		stanceInput.freeState = free
		-- Roblox's own shift-lock already faces the camera and manages
		-- AutoRotate; stay out of its way.
		local wantStance = Rules.stanceActive(stanceInput)
			and UserGameSettings.RotationType ~= Enum.RotationType.CameraRelative

		if wantStance and not inStance then
			inStance = true
			savedAutoRotate = humanoid.AutoRotate
		elseif not wantStance then
			endStance()
		end
		if inStance then
			-- Turn toward where the camera looks, even when standing still.
			humanoid.AutoRotate = false
			if camera then
				local cameraLook = camera.CFrame.LookVector
				local flat = cameraLook.X * cameraLook.X + cameraLook.Z * cameraLook.Z
				if flat > 0.0025 then -- not when looking straight up or down
					yawTarget = math.atan2(-cameraLook.X, -cameraLook.Z)
					local yaw = math.atan2(-lookX, -lookZ)
					yaw = Rules.smoothAngle(yaw, yawTarget, Data.FacingRate, dt)
					root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
					look = root.CFrame.LookVector
					lookX, lookZ = look.X, look.Z
				end
			end
		end

		-- Strafing --------------------------------------------------------
		local legTarget = 0
		local signTarget = 1
		if inStance then
			local moveDirection = humanoid.MoveDirection
			local angle = Rules.relativeAngle(lookX, lookZ, moveDirection.X, moveDirection.Z)
			if angle then
				backward, legTarget = Rules.strafe(angle, backward)
			end
			signTarget = if backward then -1 else 1
		else
			backward = false
		end
		legYaw = Rules.smoothAngle(legYaw, legTarget, Data.LegRate, dt)
		directionSign = Rules.smooth(directionSign, signTarget, Data.LegRate, dt)

		-- Animation weights -----------------------------------------------
		local moving = grounded and speed > Data.MoveThreshold
		local runBlend = Rules.runBlend(speed, Data.RunFromSpeed, Data.RunToSpeed, sprinting)
		local idle, walk, run, jump, fall = slots.idle, slots.walk, slots.run, slots.jump, slots.fall
		if idle then
			idle.target = if grounded and not moving then 1 else 0
		end
		if walk then
			walk.target = if moving then 1 - runBlend else 0
		end
		if run then
			run.target = if moving then runBlend else 0
		end
		if jump then
			jump.target = if jumpPose then 1 else 0
		end
		if fall then
			fall.target = if fallPose then 1 else 0
		end

		local playSpeed = math.clamp(speed / Data.ReferenceSpeed, Data.MinPlaySpeed, Data.MaxPlaySpeed)
		for name, slot in slots do
			slot.weight = Rules.smooth(slot.weight, slot.target, slot.rate, dt)
			local track = slot.track
			if slot.weight > 0.01 or slot.target > 0 then
				-- The clip may have ended (or never started): keep it running.
				if not track.IsPlaying and name ~= "jump" then
					track:Play(0, math.max(slot.weight, 0.01), 1)
				end
				track:AdjustWeight(math.max(slot.weight, 0.001), 0)
			elseif track.IsPlaying then
				track:Stop(0.1)
			end
			if name == "walk" or name == "run" then
				track:AdjustSpeed(playSpeed * directionSign)
			end
		end

		-- Procedural body motion (R15) ------------------------------------
		if rootMotor and waistMotor then
			-- Lean: forward with speed (more when sprinting), sideways into a
			-- strafe. None in the air.
			local forwardSpeed = vx * lookX + vz * lookZ
			local sideSpeed = -vx * lookZ + vz * lookX
			local pitchTarget, rollTarget = 0, 0
			if grounded then
				local degrees = if sprinting then Data.Lean.Sprint else Data.Lean.Forward
				pitchTarget = -math.rad(degrees) * math.clamp(forwardSpeed / Data.ReferenceSpeed, -0.5, 1.2)
				rollTarget = -math.rad(Data.Lean.Side) * math.clamp(sideSpeed / Data.ReferenceSpeed, -1, 1)
			end
			pitch = Rules.smooth(pitch, pitchTarget, Data.LeanRate, dt)
			roll = Rules.smooth(roll, rollTarget, Data.LeanRate, dt)

			-- Take a changed base if something else moved the joints.
			if rootMotor.Transform ~= rootWritten then
				rootBase = rootMotor.Transform
			end
			if waistMotor.Transform ~= waistWritten then
				waistBase = waistMotor.Transform
			end

			local bow = -math.rad(Data.Landing.Bow) * landX
			rootWritten = CFrame.new(0, -Data.Landing.Dip * landX, 0) * rootBase * CFrame.Angles(0, legYaw, 0)
			-- The torso turns back by the same amount the legs turned, so the
			-- upper body keeps facing the camera.
			waistWritten = waistBase * CFrame.Angles(0, -legYaw, 0) * CFrame.Angles(pitch + bow, 0, roll)
			rootMotor.Transform = rootWritten
			waistMotor.Transform = waistWritten
		end
	end

	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		RunService:UnbindFromRenderStep(STEP_NAME)
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		endStance()
		for _, slot in slots do
			slot.track:Stop(0.1)
		end
		-- Put the joints back the way they were.
		if rootMotor and rootMotor.Parent and rootMotor.Transform == rootWritten then
			rootMotor.Transform = rootBase
		end
		if waistMotor and waistMotor.Parent and waistMotor.Transform == waistWritten then
			waistMotor.Transform = waistBase
		end
		for _, animation in madeAnimations do
			animation:Destroy()
		end
		table.clear(slots)
	end
	currentCleanup = cleanup

	-- Start every clip at (almost) no weight; the frame function blends them.
	for _, slot in slots do
		slot.track:Play(0, 0.01, 1)
	end

	RunService:BindToRenderStep(STEP_NAME, STEP_PRIORITY, step)
	table.insert(connections, humanoid.Died:Connect(endStance))
	table.insert(
		connections,
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				cleanup()
			end
		end)
	)
end

function Animations.start()
	local function onCharacter(character: Model)
		generation += 1
		if currentCleanup then
			currentCleanup()
			currentCleanup = nil
		end
		task.spawn(setupCharacter, character, generation)
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function()
		generation += 1
		if currentCleanup then
			currentCleanup()
			currentCleanup = nil
		end
	end)
	if player.Character then
		onCharacter(player.Character)
	end
end

return Animations
