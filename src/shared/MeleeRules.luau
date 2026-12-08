-- Pure maths and checks for fighter melee weapons (Kind "MeleeCombo" in
-- Weapons.luau). No services or Instances, so tests/melee.spec.luau can
-- test it. Combat.luau (server) calls these; the client uses a few to
-- guess when it may swing again.

local MeleeRules = {}

-- A step's times are checked with a little slack so network jitter doesn't
-- throw away an honest swing (same idea as the 0.9 on ranged cooldowns).
-- The server lets a swing in this much early: 10% of the cooldown, but at
-- least MIN_SLACK seconds, so one late packet doesn't drop the next swing.
MeleeRules.TIMING_SLACK = 0.9
MeleeRules.MIN_SLACK = 0.05
-- A target's body is about this wide (studs from its centre): its edge
-- counts as in reach.
MeleeRules.BODY_RADIUS = 2
-- Most studs one swing's lunge may move you (Lunge speed * Active time).
-- Small enough for MovementCheck's normal slack, so lunges need no excuse.
MeleeRules.MAX_LUNGE_DISTANCE = 4

export type State = {
	step: number, -- the combo step used by the last swing
	nextAllowed: number, -- earliest time (os.clock) the next swing may start
	comboExpires: number, -- after this time the combo restarts at step 1
}

-- Which combo step the next swing is: one more than last time if the
-- combo is still alive, otherwise 1. `steps` = how many steps the weapon has.
function MeleeRules.nextStep(state: State?, steps: number, now: number): number
	if state == nil or now > state.comboExpires or state.step >= steps then
		return 1
	end
	return state.step + 1
end

-- May a swing start now? (Too-early swings are simply ignored.)
function MeleeRules.canSwing(state: State?, now: number): boolean
	return state == nil or now >= state.nextAllowed
end

-- The state after a swing of `step` starting at `now`. `cooldown` and
-- `comboReset` are in seconds (already speed-adjusted by the caller).
function MeleeRules.afterSwing(step: number, now: number, cooldown: number, comboReset: number): State
	local early = math.max(cooldown * (1 - MeleeRules.TIMING_SLACK), MeleeRules.MIN_SLACK)
	local nextAllowed = now + math.max(cooldown - early, 0)
	return { step = step, nextAllowed = nextAllowed, comboExpires = now + cooldown + comboReset }
end

-- One step of a weapon's combo with bonuses applied. Multipliers: damage
-- and reach scale with the weapon's Damage / Range bonus, `speed` (1 =
-- normal, 1.2 = 20% faster) shortens all the times.
export type Step = {
	Damage: number, Reach: number, Arc: number, WindUp: number, Active: number,
	Recovery: number, Cooldown: number, Knockback: number, Lunge: number,
}
function MeleeRules.scaleStep(step: any, damageMult: number, reachMult: number, speed: number): Step
	return {
		Damage = step.Damage * damageMult,
		Reach = step.Reach * reachMult,
		Arc = step.Arc,
		WindUp = step.WindUp / speed,
		Active = step.Active / speed,
		Recovery = step.Recovery / speed,
		Cooldown = step.Cooldown / speed,
		Knockback = step.Knockback or 0,
		Lunge = step.Lunge or 0,
	}
end

-- Is a target inside the swing? Everything is flat (X/Z), in studs.
-- (ox, oz) = attacker position, (fx, fz) = unit direction of the swing,
-- (tx, tz) = target position, `arc` = full width in degrees (360 = all
-- around). `bodyRadius` = how wide the target is (default BODY_RADIUS;
-- a big boss is wider): it is added to the reach, and anything touching
-- the attacker always counts.
function MeleeRules.inSwing(ox: number, oz: number, fx: number, fz: number, tx: number, tz: number, reach: number, arc: number, bodyRadius: number?): boolean
	local body = math.max(bodyRadius or MeleeRules.BODY_RADIUS, MeleeRules.BODY_RADIUS)
	local dx, dz = tx - ox, tz - oz
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > reach + body then
		return false
	end
	if distance <= body or arc >= 360 then
		return true
	end
	local cosAngle = (dx * fx + dz * fz) / distance
	-- Widen the arc a little for close targets (their body is wide).
	local widen = math.deg(math.asin(math.min(1, body / distance)))
	local limit = math.cos(math.rad(math.min(180, arc / 2 + widen)))
	return cosAngle >= limit
end

-- How wide a target is for inSwing, from its bounding box size (studs),
-- capped so a huge model can't be hit from across the arena.
MeleeRules.MAX_BODY_RADIUS = 10
function MeleeRules.bodyRadius(sizeX: number, sizeZ: number): number
	return math.clamp(math.max(sizeX, sizeZ) / 2, MeleeRules.BODY_RADIUS, MeleeRules.MAX_BODY_RADIUS)
end

-- Total seconds a step's animation lasts.
function MeleeRules.duration(step: { WindUp: number, Active: number, Recovery: number }): number
	return step.WindUp + step.Active + step.Recovery
end

return MeleeRules
