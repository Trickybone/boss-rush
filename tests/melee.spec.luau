-- Tests for src/shared/MeleeRules.luau: combo steps, swing timing and the
-- hit-zone maths used by melee weapons.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local MeleeRules = game.load("Shared/MeleeRules")
local Weapons = game.load("Shared/Weapons")

testkit.group("combo steps")

test("the first swing is step 1", function()
	expect.equal(MeleeRules.nextStep(nil, 3, 10), 1)
end)

test("swings inside the combo window advance the combo", function()
	local state = MeleeRules.afterSwing(1, 10, 0.5, 0.8)
	expect.equal(MeleeRules.nextStep(state, 3, 10.6), 2)
	state = MeleeRules.afterSwing(2, 10.6, 0.5, 0.8)
	expect.equal(MeleeRules.nextStep(state, 3, 11.2), 3)
end)

test("after the finisher the combo starts over", function()
	local state = MeleeRules.afterSwing(3, 10, 1, 0.8)
	expect.equal(MeleeRules.nextStep(state, 3, 11.1), 1)
end)

test("waiting past ComboReset restarts the combo", function()
	local state = MeleeRules.afterSwing(1, 10, 0.5, 0.8)
	-- the window ends at 10 + 0.5 + 0.8 = 11.3
	expect.equal(MeleeRules.nextStep(state, 3, 11.29), 2)
	expect.equal(MeleeRules.nextStep(state, 3, 11.31), 1)
end)

testkit.group("swing timing")

test("a swing before the cooldown is refused", function()
	local state = MeleeRules.afterSwing(1, 10, 1, 0.8)
	expect.falsy(MeleeRules.canSwing(state, 10.5), "half way through")
	expect.truthy(MeleeRules.canSwing(state, 11), "after the cooldown")
	expect.truthy(MeleeRules.canSwing(nil, 0), "first swing")
end)

test("a little slack for network jitter, but not much", function()
	local state = MeleeRules.afterSwing(1, 10, 1, 0.8)
	expect.truthy(MeleeRules.canSwing(state, 10 + 1 * MeleeRules.TIMING_SLACK), "at the slack edge")
	expect.falsy(MeleeRules.canSwing(state, 10 + 0.85), "too early")
end)

test("short cooldowns still get MIN_SLACK of jitter allowance", function()
	local state = MeleeRules.afterSwing(1, 10, 0.26, 0.6)
	expect.truthy(MeleeRules.canSwing(state, 10 + 0.26 - MeleeRules.MIN_SLACK + 1e-6), "a late packet's follow-up")
	expect.falsy(MeleeRules.canSwing(state, 10 + 0.26 - MeleeRules.MIN_SLACK - 0.02), "too early")
end)

test("scaleStep applies bonuses and speed", function()
	local step = { Damage = 20, Reach = 10, Arc = 90, WindUp = 0.2, Active = 0.1, Recovery = 0.2, Cooldown = 0.5 }
	local scaled = MeleeRules.scaleStep(step, 1.5, 1.2, 2)
	expect.equal(scaled.Damage, 30)
	expect.equal(scaled.Reach, 12)
	expect.equal(scaled.Cooldown, 0.25)
	expect.equal(scaled.WindUp, 0.1)
	expect.equal(scaled.Knockback, 0, "missing Knockback is 0")
	expect.equal(scaled.Lunge, 0, "missing Lunge is 0")
end)

testkit.group("hit zone")

-- Attacker at the origin facing +Z.
local function hits(tx: number, tz: number, reach: number, arc: number): boolean
	return MeleeRules.inSwing(0, 0, 0, 1, tx, tz, reach, arc)
end

test("a target straight ahead in reach is hit", function()
	expect.truthy(hits(0, 8, 9, 90))
end)

test("a target out of reach is missed (body radius counts)", function()
	expect.truthy(hits(0, 10.9, 9, 90), "within reach + body radius")
	expect.falsy(hits(0, 11.5, 9, 90), "beyond it")
end)

test("a target behind is missed unless the arc is all around", function()
	expect.falsy(hits(0, -6, 9, 180), "behind, 180 arc")
	expect.truthy(hits(0, -6, 9, 360), "behind, 360 arc")
end)

test("the arc limits sideways targets", function()
	-- 60 degrees off to the side, 8 studs away
	local x, z = 8 * math.sin(math.rad(60)), 8 * math.cos(math.rad(60))
	expect.falsy(hits(x, z, 9, 90), "outside a 90 arc")
	expect.truthy(hits(x, z, 9, 140), "inside a 140 arc")
end)

test("a target touching the attacker is always hit", function()
	expect.truthy(hits(0, -1, 9, 30), "right behind, very close")
end)

test("a wide target (a big boss) can be hit from further away", function()
	expect.falsy(hits(0, 14, 9, 90), "normal body")
	expect.truthy(MeleeRules.inSwing(0, 0, 0, 1, 0, 14, 9, 90, 6), "body radius 6")
end)

test("bodyRadius is clamped", function()
	expect.equal(MeleeRules.bodyRadius(1, 1), MeleeRules.BODY_RADIUS, "small dummy")
	expect.equal(MeleeRules.bodyRadius(12, 8), 6, "big boss")
	expect.equal(MeleeRules.bodyRadius(500, 500), MeleeRules.MAX_BODY_RADIUS, "huge model")
end)

testkit.group("melee weapons")

test("every MeleeCombo weapon's combo cycles through all its steps", function()
	for name, weapon in Weapons do
		if weapon.Kind == "MeleeCombo" then
			local state, now = nil, 0
			for expected = 1, #weapon.Combo do
				local step = MeleeRules.nextStep(state, #weapon.Combo, now)
				expect.equal(step, expected, `{name} step`)
				local def = weapon.Combo[step]
				state = MeleeRules.afterSwing(step, now, def.Cooldown, weapon.ComboReset)
				now += def.Cooldown -- click again as soon as allowed
				expect.truthy(MeleeRules.canSwing(state, now), `{name} can swing again after step {step}`)
			end
			expect.equal(MeleeRules.nextStep(state, #weapon.Combo, now), 1, `{name} restarts after the finisher`)
		end
	end
end)
