-- Tests for src/shared/BoardRules.luau (lobby timer board and leaderboards).

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/BoardRules")

testkit.group("formatTime")

test("formats minutes and seconds", function()
	expect.equal(Rules.formatTime(30), "0:30")
	expect.equal(Rules.formatTime(125), "2:05")
	expect.equal(Rules.formatTime(0), "0:00")
	expect.equal(Rules.formatTime(59.9), "0:59")
end)

test("junk shows 0:00", function()
	expect.equal(Rules.formatTime(nil), "0:00")
	expect.equal(Rules.formatTime(-5), "0:00")
	expect.equal(Rules.formatTime(0 / 0), "0:00")
	expect.equal(Rules.formatTime("12"), "0:00")
end)

testkit.group("timerText")

test("intermission without a vote counts down", function()
	local t = Rules.timerText({ state = "Intermission", timeLeft = 30, voting = false, arenaName = "Stone Arena", bossName = "" })
	expect.equal(t.Headline, "Next round in 0:30")
	expect.equal(t.Arena, "Arena: Stone Arena")
end)

test("voting says Voting", function()
	local t = Rules.timerText({ state = "Intermission", timeLeft = 20, voting = true, arenaName = "", bossName = "" })
	expect.equal(t.Headline, "Voting")
	expect.equal(t.Mode, "vote")
end)

test("a round shows arena and boss", function()
	local t = Rules.timerText({ state = "Active", timeLeft = 50, voting = false, arenaName = "Frozen Ruins", bossName = "Brute" })
	expect.equal(t.Headline, "Round in progress")
	expect.equal(t.Arena, "Arena: Frozen Ruins")
	expect.equal(t.Boss, "Boss: Brute")
end)

test("waiting and unknown states", function()
	expect.equal(Rules.timerText({ state = "Waiting" }).Headline, "Waiting for players")
	expect.equal(Rules.timerText({}).Mode, "wait")
	expect.equal(Rules.timerText({ state = "Ended" }).Headline, "Round over")
end)

testkit.group("topN")

test("sorts high to low, ties by name, cuts to count", function()
	local list = {
		{ name = "b", value = 5 },
		{ name = "a", value = 5 },
		{ name = "c", value = 9 },
		{ name = "d", value = 1 },
	}
	local top = Rules.topN(list, 3)
	expect.equal(#top, 3)
	expect.equal(top[1].name, "c")
	expect.equal(top[2].name, "a")
	expect.equal(top[3].name, "b")
	expect.equal(list[1].name, "b", "input untouched")
end)

test("handles short and bad lists", function()
	expect.equal(#Rules.topN({}, 10), 0)
	local top = Rules.topN({ { name = "x", value = 0 / 0 } }, 10)
	expect.equal(top[1].value, 0)
end)

testkit.group("totalBossWins")

test("sums wins and ignores junk", function()
	expect.equal(Rules.totalBossWins({ Brute = 3, Warlock = 2 }), 5)
	expect.equal(Rules.totalBossWins({ Brute = -4, Warlock = "x" }), 0)
	expect.equal(Rules.totalBossWins(nil), 0)
end)
