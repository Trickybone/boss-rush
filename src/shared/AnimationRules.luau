-- Pure maths for the client animation layer (src/client/Animations.luau):
-- smoothing, angles, strafe direction and "should the combat stance be on".
-- Kept here so the automated tests in tests/ can run it without Studio.
--
-- Nothing in this file may use game services, Instances or task.*: just
-- numbers in, numbers out. Angles are in radians; 0 = straight ahead and
-- positive = to the right.

local AnimationRules = {}

-- Wraps any angle into (-pi, pi].
function AnimationRules.wrapAngle(angle: number): number
	local wrapped = (angle + math.pi) % (2 * math.pi) - math.pi
	-- The modulo gives [-pi, pi); flip the exact -pi so the range is (-pi, pi].
	if wrapped <= -math.pi then
		wrapped += 2 * math.pi
	end
	return wrapped
end

-- Frame-rate independent smoothing: moves `current` toward `target`. A bigger
-- `rate` is snappier. Returns the new value.
function AnimationRules.smooth(current: number, target: number, rate: number, dt: number): number
	local alpha = 1 - math.exp(-math.max(rate, 0) * math.max(dt, 0))
	return current + (target - current) * alpha
end

-- Same, for angles: always turns the short way round (170 deg -> -170 deg
-- is a 20 degree turn, not 340).
function AnimationRules.smoothAngle(current: number, target: number, rate: number, dt: number): number
	local difference = AnimationRules.wrapAngle(target - current)
	return AnimationRules.wrapAngle(current + difference * (1 - math.exp(-math.max(rate, 0) * math.max(dt, 0))))
end

-- The angle from where the body looks (lookX, lookZ) to the way it is moving
-- (moveX, moveZ), on the ground plane. 0 = forward, +pi/2 = to the right,
-- pi = backward. Returns nil if either direction is (almost) zero.
function AnimationRules.relativeAngle(lookX: number, lookZ: number, moveX: number, moveZ: number): number?
	if lookX * lookX + lookZ * lookZ < 1e-6 or moveX * moveX + moveZ * moveZ < 1e-6 then
		return nil
	end
	-- In Roblox, "right" of a look direction (lx, lz) is (-lz, lx).
	local forward = moveX * lookX + moveZ * lookZ
	local right = -moveX * lookZ + moveZ * lookX
	return math.atan2(right, forward)
end

-- Four-way strafing. The torso always faces the camera; this says whether to
-- walk backward (play the animation in reverse) and how far to turn the legs
-- (radians) so they point the way the body travels. It returns two values
-- (not a table) because it runs every frame and must not allocate.
--   forward / forward-diagonals: legs follow half of the angle
--   backward / backward-diagonals: reversed playback, legs follow half of the
--   angle measured from straight back
--   pure sideways: legs turned 45 degrees (a mix, so it reads as a side-step)
-- `wasBackward` makes the switch between forward and backward sticky
-- (hysteresis) so a path along the boundary doesn't flicker.
function AnimationRules.strafe(angle: number, wasBackward: boolean, legFollow: number?): (boolean, number)
	local follow = legFollow or 0.5
	local sideways = math.rad(90)
	local sticky = math.rad(12)
	local backward
	if wasBackward then
		backward = math.abs(angle) > sideways - sticky
	else
		backward = math.abs(angle) > sideways + sticky
	end
	local legYaw
	if backward then
		-- Measure from straight back, and keep the sign (right stays right).
		local fromBack = AnimationRules.wrapAngle(angle - math.pi)
		legYaw = fromBack * follow
	else
		legYaw = angle * follow
	end
	return backward, legYaw
end

export type StanceInput = {
	enabled: boolean, -- the Settings switch
	roundActive: boolean, -- RoundState == "Active"
	alive: boolean,
	hasTool: boolean, -- a weapon / ability tool is equipped
	downed: boolean,
	sprinting: boolean,
	launched: boolean, -- the server just pushed the character (knockback, charge, leap)
	freeState: boolean, -- seated, climbing, swimming, ragdoll ...
}

-- Should the character face the camera (combat stance) right now?
function AnimationRules.stanceActive(input: StanceInput): boolean
	return input.enabled
		and input.roundActive
		and input.alive
		and input.hasTool
		and not input.downed
		and not input.sprinting
		and not input.launched
		and not input.freeState
end

-- Landing recovery size, 0..1, from how fast the character was falling
-- (studs per second, positive = down). Nothing below `minSpeed`; full at
-- `fullSpeed`.
function AnimationRules.landingImpact(fallSpeed: number, minSpeed: number, fullSpeed: number): number
	if fallSpeed <= minSpeed then
		return 0
	end
	return math.clamp((fallSpeed - minSpeed) / math.max(fullSpeed - minSpeed, 1e-3), 0, 1)
end

-- How much of the run animation to show (0 = walk, 1 = run): a ramp between
-- two speeds, or full run while sprinting.
function AnimationRules.runBlend(speed: number, fromSpeed: number, toSpeed: number, sprinting: boolean): number
	if sprinting then
		return 1
	end
	return math.clamp((speed - fromSpeed) / math.max(toSpeed - fromSpeed, 1e-3), 0, 1)
end

return AnimationRules
