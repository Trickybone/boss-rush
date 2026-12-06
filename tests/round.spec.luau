-- Tests for the round-feature rules in src/shared/Rules.luau: MVP and
-- performance points, the damage meter, Last Human, buffs, callouts,
-- supply drops, hazards and the boss queue.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")

local P = Config.Points

local function stats(damage: number, healing: number, kills: number)
	return { Damage = damage, Healing = healing, Kills = kills }
end

testkit.group("performance points")

test("the MVP gets the MVP bonus", function()
	local without = Rules.roundPoints(stats(0, 0, 0), false, false, 120, false)
	local with, breakdown = Rules.roundPoints(stats(0, 0, 0), false, false, 120, true)
	expect.equal(with - without, P.MVPBonus)
	expect.truthy(string.find(breakdown, `MVP {P.MVPBonus}`, 1, true), "breakdown mentions MVP")
end)

-- 5 damage: earns no damage points, but counts as having fought.
local FOUGHT = stats(5, 0, 0)

test("the boss earns points per minute fought, fighters don't", function()
	local bossTwo = Rules.roundPoints(FOUGHT, true, false, 120)
	local bossFour = Rules.roundPoints(FOUGHT, true, false, 240)
	expect.equal(bossFour - bossTwo, math.floor(4 * P.BossPerMinute) - math.floor(2 * P.BossPerMinute))
	local fighter = Rules.roundPoints(FOUGHT, false, false, 240)
	expect.equal(fighter, P.Participation)
end)

test("an idle boss (no damage) gets no boss time", function()
	expect.equal(Rules.roundPoints(nil, true, false, 240), P.Participation)
	expect.equal(Rules.roundPoints(stats(0, 0, 0), true, false, 240), P.Participation)
end)

test("boss time is capped at the round length", function()
	local capped = Rules.roundPoints(FOUGHT, true, false, Config.RoundTime * 10)
	local full = Rules.roundPoints(FOUGHT, true, false, Config.RoundTime)
	expect.equal(capped, full)
end)

test("a too-short round pays no MVP or boss time", function()
	local short = P.MinRoundTime - 1
	expect.equal(Rules.roundPoints(FOUGHT, true, true, short, true), 0)
	expect.equal(Rules.roundPoints(FOUGHT, false, true, short, true), 0)
end)

testkit.group("heldLongEnough")

test("a full hold counts, a short or missing one doesn't", function()
	expect.truthy(Rules.heldLongEnough(10, 12.5, 2.5), "held 2.5 of 2.5 s")
	expect.truthy(Rules.heldLongEnough(10, 12.1, 2.5), "held 2.1 of 2.5 s (lag slack)")
	expect.falsy(Rules.heldLongEnough(10, 10.3, 2.5), "held 0.3 s")
	expect.falsy(Rules.heldLongEnough(nil, 100, 2.5), "hold never began")
end)

testkit.group("pickMvp")

test("the best score wins", function()
	local mvp = Rules.pickMvp({
		{ key = "a", stats = stats(500, 0, 0) },
		{ key = "b", stats = stats(300, 100, 2) }, -- 300 + 100 + 200
		{ key = "c", stats = nil },
	})
	expect.equal(mvp, "b")
end)

test("the first one wins a tie", function()
	expect.equal(Rules.pickMvp({ { key = "a", stats = stats(10, 0, 0) }, { key = "b", stats = stats(10, 0, 0) } }), "a")
end)

test("nobody is MVP when nobody did anything", function()
	expect.equal(Rules.pickMvp({ { key = "a", stats = stats(0, 0, 0) }, { key = "b" } }), nil)
	expect.equal(Rules.pickMvp({}), nil)
end)

testkit.group("topDamage")

test("sorts by damage, cuts the list and skips zero", function()
	local top = Rules.topDamage({
		{ name = "Ann", damage = 50 },
		{ name = "Bob", damage = 0 },
		{ name = "Cat", damage = 200 },
		{ name = "Dan", damage = 120 },
	}, 2)
	expect.equal(top, { { name = "Cat", damage = 200 }, { name = "Dan", damage = 120 } })
end)

test("ties are sorted by name", function()
	local top = Rules.topDamage({ { name = "Zed", damage = 5 }, { name = "Amy", damage = 5 } }, 5)
	expect.equal(top[1].name, "Amy")
end)

testkit.group("lastHuman")

test("one fighter standing out of several is the Last Human", function()
	expect.equal(Rules.lastHuman({ "x" }, 3), "x")
end)

test("no Last Human in a one-fighter round, or with 0 or 2 standing", function()
	expect.equal(Rules.lastHuman({ "x" }, 1), nil)
	expect.equal(Rules.lastHuman({}, 3), nil)
	expect.equal(Rules.lastHuman({ "x", "y" }, 3), nil)
end)

testkit.group("combineBuffs")

test("multiplies every buff", function()
	local damage, speed = Rules.combineBuffs({
		LastHuman = { Damage = 1.5, Speed = 1.5 },
		Supply = { Damage = 2 },
	})
	expect.equal(damage, 3)
	expect.equal(speed, 1.5)
end)

test("no buffs = 1, junk is ignored, results are capped", function()
	expect.equal({ Rules.combineBuffs({}) }, { 1, 1 })
	expect.equal({ Rules.combineBuffs({ a = { Damage = 0 / 0, Speed = -2 } }) }, { 1, 1 })
	expect.equal({ Rules.combineBuffs({ a = { Damage = 100, Speed = 0.01 } }) }, { 4, 0.25 })
end)

testkit.group("isValidCallout")

test("accepts the number of a message", function()
	expect.truthy(Rules.isValidCallout(1, 3), "1 of 3")
	expect.truthy(Rules.isValidCallout(3, 3), "3 of 3")
end)

test("rejects anything else", function()
	for _, value in { 0, 4, 1.5, -1, 0 / 0, math.huge, "1", nil, {} } do
		expect.falsy(Rules.isValidCallout(value, 3), tostring(value))
	end
end)

testkit.group("pickWeighted")

test("rolls land on items by weight", function()
	local items = { { id = "a", Weight = 1 }, { id = "b", Weight = 3 } }
	expect.equal(Rules.pickWeighted(items, 0).id, "a")
	expect.equal(Rules.pickWeighted(items, 0.24).id, "a")
	expect.equal(Rules.pickWeighted(items, 0.26).id, "b")
	expect.equal(Rules.pickWeighted(items, 0.999).id, "b")
	expect.equal(Rules.pickWeighted(items, 1).id, "b")
end)

test("zero, missing and bad weights are never picked", function()
	local items = { { id = "a", Weight = 0 }, { id = "b" }, { id = "c", Weight = 0 / 0 }, { id = "d", Weight = 1 } }
	for _, roll in { 0, 0.5, 0.99 } do
		expect.equal(Rules.pickWeighted(items, roll).id, "d")
	end
	expect.equal(Rules.pickWeighted({ { Weight = 0 } }, 0.5), nil)
	expect.equal(Rules.pickWeighted({}, 0.5), nil)
end)

testkit.group("parseHazards")

local KNOWN = { LavaVent = {}, Icicles = {} }

test("reads a comma-separated list, trimming spaces", function()
	expect.equal(Rules.parseHazards("LavaVent", KNOWN), { "LavaVent" })
	expect.equal(Rules.parseHazards(" Icicles , LavaVent ", KNOWN), { "Icicles", "LavaVent" })
end)

test("skips unknown names and repeats", function()
	expect.equal(Rules.parseHazards("Lava,Icicles,Icicles,,", KNOWN), { "Icicles" })
end)

test("a missing or non-string attribute means no hazards", function()
	expect.equal(Rules.parseHazards(nil, KNOWN), {})
	expect.equal(Rules.parseHazards(5, KNOWN), {})
	expect.equal(Rules.parseHazards("", KNOWN), {})
end)

testkit.group("pickBoss")

local function first(_n: number): number
	return 1
end
local function last(n: number): number
	return n
end

test("random pick never repeats the last boss when there's a choice", function()
	expect.equal(Rules.pickBoss({ "a", "b" }, "a", nil, first), "b")
	expect.equal(Rules.pickBoss({ "a", "b", "c" }, "c", nil, last), "b")
end)

test("the last boss can play again if alone", function()
	expect.equal(Rules.pickBoss({ "a" }, "a", nil, first), "a")
end)

test("no candidates gives nil", function()
	expect.equal(Rules.pickBoss({}, nil, nil, first), nil)
end)

test("with a queue, the most queue points wins", function()
	local queue = { a = 5, b = 30, c = 10 }
	expect.equal(Rules.pickBoss({ "a", "b", "c" }, nil, queue, last), "b")
end)

test("with a queue, the last boss is still skipped and ties are random", function()
	local queue = { a = 50, b = 10, c = 10 }
	expect.equal(Rules.pickBoss({ "a", "b", "c" }, "a", queue, first), "b")
	expect.equal(Rules.pickBoss({ "a", "b", "c" }, "a", queue, last), "c")
end)

test("a roll out of range is clamped", function()
	expect.equal(Rules.pickBoss({ "a", "b" }, nil, nil, function()
		return 99
	end), "b")
end)

testkit.group("updateQueue")

test("fighters gain points, the boss resets", function()
	local queue = { a = 20, b = 5 }
	Rules.updateQueue(queue, { "b", "c" }, "a", 10)
	expect.equal(queue, { a = 0, b = 15, c = 10 })
end)
