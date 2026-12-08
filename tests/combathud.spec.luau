-- Tests for src/shared/CombatHUDRules.luau: the Combat HUD's number and
-- time formatting, bar fractions, phase lines and screen scale.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/CombatHUDRules")

local NAN = 0 / 0

testkit.group("formatNumber")

test("adds thousands separators", function()
	expect.equal(Rules.formatNumber(1480), "1,480")
	expect.equal(Rules.formatNumber(3100), "3,100")
	expect.equal(Rules.formatNumber(1234567), "1,234,567")
	expect.equal(Rules.formatNumber(100), "100")
	expect.equal(Rules.formatNumber(0), "0")
end)

test("rounds and keeps the sign", function()
	expect.equal(Rules.formatNumber(999.6), "1,000")
	expect.equal(Rules.formatNumber(-2500), "-2,500")
end)

test("bad values show as 0", function()
	expect.equal(Rules.formatNumber(NAN), "0")
	expect.equal(Rules.formatNumber(nil), "0")
	expect.equal(Rules.formatNumber("12"), "0")
	expect.equal(Rules.formatNumber(math.huge), "0")
end)

testkit.group("formatTime")

test("minutes and two-digit seconds", function()
	expect.equal(Rules.formatTime(192), "3:12")
	expect.equal(Rules.formatTime(5), "0:05")
	expect.equal(Rules.formatTime(600), "10:00")
end)

test("rounds up and never goes negative", function()
	expect.equal(Rules.formatTime(0.2), "0:01")
	expect.equal(Rules.formatTime(-4), "0:00")
	expect.equal(Rules.formatTime(NAN), "0:00")
end)

testkit.group("fraction")

test("clamps between 0 and 1", function()
	expect.equal(Rules.fraction(1480, 3100), 1480 / 3100)
	expect.equal(Rules.fraction(150, 100), 1)
	expect.equal(Rules.fraction(-5, 100), 0)
end)

test("max of 0 or NaN gives 0", function()
	expect.equal(Rules.fraction(10, 0), 0)
	expect.equal(Rules.fraction(10, -3), 0)
	expect.equal(Rules.fraction(NAN, 100), 0)
	expect.equal(Rules.fraction(10, NAN), 0)
end)

testkit.group("cooldownText")

test("ready shows nothing, waiting rounds up", function()
	expect.equal(Rules.cooldownText(0), "")
	expect.equal(Rules.cooldownText(-1), "")
	expect.equal(Rules.cooldownText(NAN), "")
	expect.equal(Rules.cooldownText(5.2), "6")
	expect.equal(Rules.cooldownText(6), "6")
end)

testkit.group("phaseTicks")

test("one line between each phase", function()
	expect.equal(Rules.phaseTicks(2), { 0.5 })
	expect.equal(#Rules.phaseTicks(3), 2)
	expect.equal(Rules.phaseTicks(1), {})
	expect.equal(Rules.phaseTicks(0), {})
	expect.equal(Rules.phaseTicks(NAN), {})
	expect.equal(#Rules.phaseTicks(1000), 9)
end)

testkit.group("track and hudScale")

test("track puts a thin space between letters", function()
	expect.equal(Rules.track("AB"), "A\u{2009}B")
	expect.equal(Rules.track("A"), "A")
	expect.equal(Rules.track(""), "")
end)

test("scale is 1 at the reference size and clamped", function()
	expect.equal(Rules.hudScale(1600, 900), 1)
	expect.equal(Rules.hudScale(1920, 1080), 1.2)
	expect.equal(Rules.hudScale(844, 390), Rules.MinScale)
	expect.equal(Rules.hudScale(7680, 4320), Rules.MaxScale)
	expect.equal(Rules.hudScale(0, 0), 1)
	expect.equal(Rules.hudScale(NAN, 900), 1)
end)
