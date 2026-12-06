-- Tests for the sprint rules in src/shared/Rules.luau: stamina, when a
-- sprint is allowed, sprint speed, client speed easing, and that sprint
-- fits the anti-cheat movement check and stays catchable by the bosses.

local roblox = require("@lune/roblox")
local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Vector3 = roblox.Vector3

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")
local M = Config.Movement

local function near(actual: number, expected: number, what: string)
	expect.truthy(math.abs(actual - expected) < 1e-6, `{what}: got {actual}, wanted {expected}`)
end

testkit.group("sprint stamina")

test("sprinting drains 1 per second, never below 0", function()
	near(Rules.sprintStamina(M.SprintMax, 1, true), M.SprintMax - 1, "one second")
	near(Rules.sprintStamina(0.5, 2, true), 0, "floor")
end)

test("resting recharges, never above the max", function()
	near(Rules.sprintStamina(0, 1, false), math.min(M.SprintRecharge, M.SprintMax), "one second")
	near(Rules.sprintStamina(M.SprintMax - 0.1, 5, false), M.SprintMax, "cap")
end)

testkit.group("sprint allowed")

test("needs stamina", function()
	expect.truthy(Rules.sprintAllowed(1, false, 10, 0), "some stamina")
	expect.falsy(Rules.sprintAllowed(0, false, 10, 0), "none")
end)

test("after running out a short rest is needed", function()
	expect.falsy(Rules.sprintAllowed(M.SprintRestart, true, 10, 0), "exactly the rest")
	expect.truthy(Rules.sprintAllowed(M.SprintRestart + 0.1, true, 10, 0), "rested")
end)

test("firing locks sprint until the lock ends", function()
	expect.falsy(Rules.sprintAllowed(4, false, 10, 10.2), "locked")
	expect.truthy(Rules.sprintAllowed(4, false, 10.2, 10.2), "unlocked")
end)

testkit.group("sprint speed")

test("sprint multiplies the walk speed", function()
	near(Rules.sprintSpeed(20, true), 20 * M.SprintMultiplier, "sprinting")
	near(Rules.sprintSpeed(20, false), 20, "walking")
end)

test("zero speed (frozen, downed) stays zero even while sprinting", function()
	expect.equal(Rules.sprintSpeed(0, true), 0)
end)

test("sprint is slower than the Brute, and a sprinter can only gain a bounded lead on slower bosses", function()
	local sprint = Config.FighterWalkSpeed * M.SprintMultiplier
	expect.truthy(sprint < game.load("Shared/Bosses/Brute").WalkSpeed, "Brute catches sprinters")
	-- Summoner and Warlock (23) are a little slower than a sprint (24), but
	-- stamina limits the lead to a few studs per sprint.
	for _, name in { "Summoner", "Warlock" } do
		local boss = game.load(`Shared/Bosses/{name}`)
		expect.truthy((sprint - boss.WalkSpeed) * M.SprintMax <= 6, `{name}: lead per full stamina bar`)
	end
end)

testkit.group("speed easing")

test("speeding up takes about SprintAccel seconds", function()
	local speed, time = 20, 0
	while speed < 24 and time < 2 do
		speed = Rules.easeSpeed(speed, 24, 1 / 60)
		time += 1 / 60
	end
	expect.truthy(math.abs(time - M.SprintAccel) < 0.05, `took {time}`)
	near(speed, 24, "arrives exactly")
end)

test("slowing down takes about SprintDecel seconds", function()
	local speed, time = 24, 0
	while speed > 20 and time < 2 do
		speed = Rules.easeSpeed(speed, 20, 1 / 60)
		time += 1 / 60
	end
	expect.truthy(math.abs(time - M.SprintDecel) < 0.05, `took {time}`)
end)

test("a target of 0 applies instantly", function()
	expect.equal(Rules.easeSpeed(24, 0, 1 / 60), 0)
end)

test("leaving a standstill (unfrozen, revived) applies instantly", function()
	expect.equal(Rules.easeSpeed(0, 20, 1 / 60), 20)
end)

test("never overshoots, even with a long frame", function()
	expect.equal(Rules.easeSpeed(20, 24, 5), 24)
	expect.equal(Rules.easeSpeed(24, 20, 5), 20)
end)

testkit.group("sprint and the movement check")

test("full sprint over a check interval passes the teleport check", function()
	local dt = Config.AntiCheat.CheckInterval
	local sprintSpeed = Config.FighterWalkSpeed * M.SprintMultiplier
	local from = Vector3.new(0, 0, 0)
	-- The server's WalkSpeed is the sprint speed while sprinting.
	expect.falsy(Rules.movedTooFar(from, Vector3.new(sprintSpeed * dt, 0, 0), sprintSpeed, dt), "honest sprint")
end)

test("a client that never sprints gains nothing: the server speed stays 20", function()
	local dt = Config.AntiCheat.CheckInterval
	local walk = Config.FighterWalkSpeed
	local tooFar = walk * Config.AntiCheat.SpeedTolerance * dt + Config.AntiCheat.SpeedSlack + 1
	expect.truthy(Rules.movedTooFar(Vector3.new(0, 0, 0), Vector3.new(tooFar, 0, 0), walk, dt), "speed hack caught")
end)
