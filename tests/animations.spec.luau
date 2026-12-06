-- Tests for src/shared/AnimationRules.luau (strafe direction, angle
-- smoothing, combat stance rule) and the Animations.luau data file.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/AnimationRules")
local Data = game.load("Shared/Animations")

local function near(actual: number, expected: number, what: string)
	if math.abs(actual - expected) > 1e-4 then
		error(`{what}: expected {expected}, got {actual}`, 0)
	end
end

testkit.group("angles")

test("wrapAngle keeps angles in (-pi, pi]", function()
	near(Rules.wrapAngle(3 * math.pi), math.pi, "3pi")
	near(Rules.wrapAngle(-math.pi), math.pi, "-pi")
	near(Rules.wrapAngle(0.5), 0.5, "0.5")
	near(Rules.wrapAngle(2 * math.pi + 0.25), 0.25, "2pi+0.25")
end)

test("smoothAngle turns the short way round", function()
	local result = Rules.smoothAngle(math.rad(170), math.rad(-170), 1000, 1)
	near(math.abs(Rules.wrapAngle(result - math.rad(-170))), 0, "arrives at the target")
	local half = Rules.smoothAngle(math.rad(170), math.rad(-170), 0.693147, 1) -- about half way
	near(math.abs(math.deg(half)), 180, "half way across the back")
end)

test("smooth moves toward the target and never overshoots", function()
	local value = 0
	for _ = 1, 100 do
		value = Rules.smooth(value, 1, 10, 1 / 60)
		expect.truthy(value <= 1, "no overshoot")
	end
	expect.truthy(value > 0.99, "arrives")
	expect.equal(Rules.smooth(0.3, 1, 10, 0), 0.3, "no time, no movement")
end)

testkit.group("relative direction")

test("forward, right, left and backward", function()
	-- Looking along -Z (Roblox's default forward).
	near(Rules.relativeAngle(0, -1, 0, -1) :: number, 0, "forward")
	near(Rules.relativeAngle(0, -1, 1, 0) :: number, math.pi / 2, "right (+X)")
	near(Rules.relativeAngle(0, -1, -1, 0) :: number, -math.pi / 2, "left (-X)")
	near(math.abs(Rules.relativeAngle(0, -1, 0, 1) :: number), math.pi, "backward")
end)

test("no direction gives nil", function()
	expect.equal(Rules.relativeAngle(0, -1, 0, 0), nil)
	expect.equal(Rules.relativeAngle(0, 0, 1, 0), nil)
end)

testkit.group("strafe")

test("walking forward: not backward, no leg turn", function()
	local backward, legYaw = Rules.strafe(0, false)
	expect.falsy(backward)
	near(legYaw, 0, "legYaw")
end)

test("walking straight back: reversed, legs straight", function()
	local backward, legYaw = Rules.strafe(math.pi, false)
	expect.truthy(backward)
	near(legYaw, 0, "legYaw")
end)

test("back-right diagonal keeps right on the right", function()
	local backward, legYaw = Rules.strafe(math.rad(135), false)
	expect.truthy(backward)
	-- 135 deg is 45 deg short of straight back: legs turn -22.5 deg
	near(legYaw, math.rad(-22.5), "legYaw")
end)

test("leg turn never exceeds 51 degrees (45 plus the sticky margin)", function()
	for deg = -180, 180, 5 do
		for _, was in { true, false } do
			local _, legYaw = Rules.strafe(math.rad(deg), was)
			expect.truthy(math.abs(legYaw) <= math.rad(51) + 1e-6, `deg {deg}`)
		end
	end
end)

test("the forward/backward switch is sticky", function()
	-- Just past 90 degrees: still forward if we were forward ...
	expect.falsy((Rules.strafe(math.rad(95), false)))
	-- ... and still backward if we were backward.
	expect.truthy((Rules.strafe(math.rad(85), true)))
	-- Far enough either way, it switches.
	expect.truthy((Rules.strafe(math.rad(110), false)))
	expect.falsy((Rules.strafe(math.rad(60), true)))
end)

testkit.group("combat stance")

local base = {
	enabled = true,
	roundActive = true,
	alive = true,
	hasTool = true,
	downed = false,
	sprinting = false,
	launched = false,
	freeState = false,
}

local function with(key: string, value: boolean)
	local copy = table.clone(base)
	copy[key] = value
	return copy
end

test("on when armed in a round", function()
	expect.truthy(Rules.stanceActive(base))
end)

test("each blocker turns it off", function()
	expect.falsy(Rules.stanceActive(with("enabled", false)), "setting off")
	expect.falsy(Rules.stanceActive(with("roundActive", false)), "lobby / no round")
	expect.falsy(Rules.stanceActive(with("alive", false)), "spectating")
	expect.falsy(Rules.stanceActive(with("hasTool", false)), "no tool")
	expect.falsy(Rules.stanceActive(with("downed", true)), "downed")
	expect.falsy(Rules.stanceActive(with("sprinting", true)), "sprinting")
	expect.falsy(Rules.stanceActive(with("launched", true)), "launched")
	expect.falsy(Rules.stanceActive(with("freeState", true)), "seated / climbing")
end)

testkit.group("landing and run blend")

test("landing impact scales with fall speed", function()
	expect.equal(Rules.landingImpact(10, 20, 80), 0)
	near(Rules.landingImpact(50, 20, 80), 0.5, "half")
	expect.equal(Rules.landingImpact(500, 20, 80), 1)
end)

test("run blend ramps and sprinting forces run", function()
	expect.equal(Rules.runBlend(10, 22, 26, false), 0)
	near(Rules.runBlend(24, 22, 26, false), 0.5, "middle")
	expect.equal(Rules.runBlend(40, 22, 26, false), 1)
	expect.equal(Rules.runBlend(5, 22, 26, true), 1)
end)

testkit.group("animation data")

test("every number the script needs is there", function()
	for _, key in { "FadeRate", "LeanRate", "FacingRate", "LegRate", "LandingMinSpeed", "LandingFullSpeed", "ReferenceSpeed" } do
		expect.type(Data[key], "number", key)
		expect.positive(Data[key], key)
	end
	for _, key in { "idle", "walk", "run", "jump", "fall" } do
		local entry = Data.Tracks[key]
		expect.truthy(entry, `track {key}`)
		expect.type(entry.Id, "string", `{key}.Id`)
		expect.type(entry.Rate, "number", `{key}.Rate`)
	end
end)
