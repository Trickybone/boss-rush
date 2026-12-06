-- Tests for the anti-cheat rules in src/shared/Rules.luau: who can hurt
-- whom, rate limits, short-round points and the movement checks.

local roblox = require("@lune/roblox")
local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")

testkit.group("teams")

test("only Players and Boss are round teams", function()
	expect.truthy(Rules.isRoundTeam("Players"), "Players")
	expect.truthy(Rules.isRoundTeam("Boss"), "Boss")
	expect.falsy(Rules.isRoundTeam("Lobby"), "Lobby")
	expect.falsy(Rules.isRoundTeam(nil), "no team")
end)

test("the boss and fighters can hurt each other", function()
	expect.truthy(Rules.isEnemy("Players", "Boss"), "fighter -> boss")
	expect.truthy(Rules.isEnemy("Boss", "Players"), "boss -> fighter")
end)

test("no friendly fire", function()
	expect.falsy(Rules.isEnemy("Players", "Players"), "fighter -> fighter")
	expect.falsy(Rules.isEnemy("Boss", "Boss"), "boss -> own minion")
end)

test("lobby players can't hurt or be hurt", function()
	expect.falsy(Rules.isEnemy("Players", "Lobby"), "fighter -> lobby")
	expect.falsy(Rules.isEnemy("Boss", "Lobby"), "boss -> lobby")
	expect.falsy(Rules.isEnemy("Lobby", "Boss"), "lobby -> boss")
	expect.falsy(Rules.isEnemy("Boss", nil), "boss -> no team")
	expect.falsy(Rules.isEnemy(nil, "Players"), "no team -> fighter")
end)

testkit.group("throttle")

test("the first action goes through, a fast repeat doesn't", function()
	local last = {}
	expect.truthy(Rules.throttle(last, "a", 10, 0.25), "first")
	expect.falsy(Rules.throttle(last, "a", 10.1, 0.25), "0.1s later")
	expect.truthy(Rules.throttle(last, "a", 10.25, 0.25), "0.25s later")
end)

test("a blocked try doesn't restart the wait", function()
	local last = {}
	Rules.throttle(last, "a", 0, 1)
	Rules.throttle(last, "a", 0.9, 1) -- blocked
	expect.truthy(Rules.throttle(last, "a", 1, 1), "1s after the first")
end)

test("each key has its own timer", function()
	local last = {}
	expect.truthy(Rules.throttle(last, "a", 5, 1), "a")
	expect.truthy(Rules.throttle(last, "b", 5, 1), "b")
end)

testkit.group("short rounds")

local P = Config.Points

test("a long enough round pays participation and the win", function()
	local total = Rules.roundPoints(nil, false, true, P.MinRoundTime)
	expect.equal(total, P.Participation + P.WinBonus)
end)

test("a round shorter than MinRoundTime pays no participation or win", function()
	local total, breakdown = Rules.roundPoints(nil, true, true, P.MinRoundTime - 1)
	expect.equal(total, 0)
	expect.equal(breakdown, "")
end)

test("a short round still pays damage and kills", function()
	local stats = { Damage = 100, Healing = 0, Kills = 1 }
	local total = Rules.roundPoints(stats, false, true, 1)
	expect.equal(total, math.floor(100 * P.PerDamage) + P.BossKillBonus)
end)

testkit.group("movedTooFar")

local A = Config.AntiCheat

test("walking at full speed is fine", function()
	local from = Vector3.new(0, 0, 0)
	expect.falsy(Rules.movedTooFar(from, Vector3.new(8, 0, 0), 16, 0.5), "8 studs in 0.5s at speed 16")
end)

test("lag slack lets a small jump through", function()
	local from = Vector3.new(0, 0, 0)
	local allowed = 16 * A.SpeedTolerance * 0.5 + A.SpeedSlack
	expect.falsy(Rules.movedTooFar(from, Vector3.new(allowed - 0.1, 0, 0), 16, 0.5), "just under")
	expect.truthy(Rules.movedTooFar(from, Vector3.new(allowed + 0.1, 0, 0), 16, 0.5), "just over")
end)

test("a teleport across the arena is too far", function()
	expect.truthy(Rules.movedTooFar(Vector3.new(0, 0, 0), Vector3.new(0, 0, 150), 20, 0.5))
end)

test("falling straight down is never too far", function()
	expect.falsy(Rules.movedTooFar(Vector3.new(0, 100, 0), Vector3.new(0, -50, 0), 16, 0.5))
end)

test("a broken (NaN) position counts as too far", function()
	expect.truthy(Rules.movedTooFar(Vector3.new(0, 0, 0), Vector3.new(0 / 0, 0, 0), 16, 0.5))
end)

testkit.group("isInBounds")

-- A 200 x 300 x 200 arena centred at x=450 (tall like Frozen Ruins, whose
-- invisible walls reach y=300), with its spawns' tops at y=1.
local BOX = CFrame.new(450, 150, 0)
local SIZE = Vector3.new(200, 300, 200)
local FLOOR = 1

local function inBounds(position)
	return Rules.isInBounds(BOX, SIZE, FLOOR, position)
end

test("inside the arena is in bounds", function()
	expect.truthy(inBounds(Vector3.new(450, 5, 0)), "centre")
	expect.truthy(inBounds(Vector3.new(550 + A.BoundsMargin - 1, 5, 0)), "just inside the margin")
end)

test("jumping or being launched up a bit is in bounds", function()
	expect.truthy(inBounds(Vector3.new(450, FLOOR + A.BoundsHeight - 1, 0)))
end)

test("far to the side, high in the sky or below the floor is out", function()
	expect.falsy(inBounds(Vector3.new(0, 5, 0)), "back at the other arena")
	expect.falsy(inBounds(Vector3.new(450, FLOOR + A.BoundsHeight + 1, 0)), "sky, though inside the tall walls")
	expect.falsy(inBounds(Vector3.new(450, -A.BoundsMargin - 1, 0)), "under the floor")
end)

test("a NaN position is out of bounds", function()
	expect.falsy(inBounds(Vector3.new(0 / 0, 0, 0)))
end)

testkit.group("countsAsWin")

test("a short fight doesn't count as a win", function()
	local minimum = Config.Points.MinRoundTime or 0
	expect.truthy(Rules.countsAsWin(minimum), "exactly the minimum")
	expect.truthy(Rules.countsAsWin(minimum + 100), "a long fight")
	if minimum > 0 then
		expect.falsy(Rules.countsAsWin(minimum - 0.5), "too short")
	end
end)
