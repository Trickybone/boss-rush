-- Tests for the Queue Box rules (src/shared/QueueRules.luau) and its Config.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Q = game.load("Shared/QueueRules")
local Config = game.load("Shared/Config")

testkit.group("inside the box")

test("centre and edges are inside", function()
	expect.truthy(Q.insideLocal(0, 0, 0, 10, 6, 10), "centre")
	expect.truthy(Q.insideLocal(5, 3, -5, 10, 6, 10), "corner")
end)

test("just past an edge is outside", function()
	expect.falsy(Q.insideLocal(5.1, 0, 0, 10, 6, 10), "x")
	expect.falsy(Q.insideLocal(0, -3.1, 0, 10, 6, 10), "y")
	expect.falsy(Q.insideLocal(0, 0, 5.1, 10, 6, 10), "z")
end)

test("NaN and infinity are never inside", function()
	expect.falsy(Q.insideLocal(0 / 0, 0, 0, 10, 6, 10), "nan")
	expect.falsy(Q.insideLocal(math.huge, 0, 0, 10, 6, 10), "inf")
	expect.falsy(Q.insideLocal(0, 0, 0, math.huge, 6, 10), "inf size")
end)

testkit.group("who plays")

local function entry(name: string, since: number, order: number)
	return { name = name, since = since, order = order }
end

test("earliest first, capped at the max", function()
	local chosen = Q.choose({ entry("c", 3, 3), entry("a", 1, 1), entry("b", 2, 2) }, 2)
	expect.equal(#chosen, 2)
	expect.equal(chosen[1].name, "a")
	expect.equal(chosen[2].name, "b")
end)

test("ties go by join order, and a max of 0 picks nobody", function()
	local chosen = Q.choose({ entry("y", 5, 2), entry("x", 5, 1) }, 8)
	expect.equal(chosen[1].name, "x")
	expect.equal(#Q.choose({ entry("x", 1, 1) }, 0), 0)
end)

test("choose doesn't change the list it was given", function()
	local list = { entry("b", 2, 2), entry("a", 1, 1) }
	Q.choose(list, 1)
	expect.equal(list[1].name, "b")
end)

testkit.group("minimum players and messages")

test("Studio needs only 1; the game uses the config", function()
	expect.equal(Q.minPlayers(2, true), 1)
	expect.equal(Q.minPlayers(2, false), 2)
	expect.equal(Q.minPlayers(0, false), 1)
end)

test("Config.Queue is sane", function()
	expect.truthy(Config.Queue.MinPlayers >= 1, "min")
	expect.truthy(Config.Queue.MaxPlayers >= Config.Queue.MinPlayers, "max >= min")
	expect.truthy(Config.Queue.LockSeconds >= 0, "lock seconds")
	expect.falsy(Config.BossQueue, "the boss queue stays off")
end)

test("messages", function()
	expect.equal(Q.message(true, true, 3, 4), "You are in the queue")
	expect.equal(Q.message(false, false, 3, 4), "Step into the Queue Box to play")
	expect.truthy(string.find(Q.message(false, true, 4, 4), "full"), "full queue")
	expect.truthy(string.find(Q.statusLine("Intermission", 8, 3, 2), "8s"), "countdown")
	expect.truthy(string.find(Q.statusLine("Waiting", 0, 1, 2), "1 more"), "waiting")
end)
