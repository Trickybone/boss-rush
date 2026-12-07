-- Tests for the audit fixes: the tighter movement check (sustained speed,
-- bounded excuse windows), the per-round points cap and the DataStore
-- session lock rules.

local roblox = require("@lune/roblox")
local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Vector3 = roblox.Vector3

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")
local A = Config.AntiCheat

testkit.group("sustained speed")

test("walking and sprinting at full speed never builds debt", function()
	local dt = A.CheckInterval
	local sprint = Config.FighterWalkSpeed * Config.Movement.SprintMultiplier
	local debt = 0
	for _ = 1, 100 do
		debt = Rules.speedDebt(debt, sprint * dt, sprint, dt)
	end
	expect.equal(debt, 0)
end)

test("a lag burst is forgiven, then paid back by normal walking", function()
	local dt = A.CheckInterval
	local walk = Config.FighterWalkSpeed
	local debt = Rules.speedDebt(0, walk * dt + 8, walk, dt) -- 8 studs of catching up
	expect.falsy(Rules.speedingTooLong(debt), "one burst is fine")
	for _ = 1, 10 do
		debt = Rules.speedDebt(debt, walk * dt * 0.5, walk, dt)
	end
	expect.equal(debt, 0)
end)

test("a 1.6x speed hack passes the one-step check but is caught over time", function()
	local dt = A.CheckInterval
	local walk = Config.FighterWalkSpeed
	local step = walk * 1.6 * dt -- under the teleport limit
	expect.falsy(Rules.movedTooFar(Vector3.new(0, 0, 0), Vector3.new(step, 0, 0), walk, dt), "one step looks fine")
	local debt, caught = 0, false
	for _ = 1, 20 do
		debt = Rules.speedDebt(debt, step, walk, dt)
		if Rules.speedingTooLong(debt) then
			caught = true
			break
		end
	end
	expect.truthy(caught, "caught within 20 checks")
end)

test("a NaN position is speeding", function()
	expect.truthy(Rules.speedingTooLong(Rules.speedDebt(0, 0 / 0, 20, 0.5)))
end)

testkit.group("excuse windows")

test("an excuse is short and limited in distance", function()
	local excuse = Rules.mergeExcuse(nil, 100, 0.2, 27)
	expect.equal(excuse.distance, 27)
	expect.truthy(excuse.untilTime <= 100 + 0.2 + A.ExcuseLag + 0.001, "ends soon")
	expect.equal(Rules.excuseDistance(excuse, 100.5), 27)
	expect.equal(Rules.excuseDistance(excuse, 102), 0)
end)

test("a long teleport during a Dash window is still caught", function()
	local excuse = Rules.mergeExcuse(nil, 0, 0.2, 27)
	local extra = Rules.excuseDistance(excuse, 0.3)
	local walk = Config.FighterWalkSpeed
	local from = Vector3.new(0, 0, 0)
	expect.falsy(Rules.movedTooFar(from, Vector3.new(25, 0, 0), walk, 0.5, extra), "the dash itself")
	expect.truthy(Rules.movedTooFar(from, Vector3.new(150, 0, 0), walk, 0.5, extra), "a 150 stud teleport")
end)

test("distance used up is gone, so a second jump in the window is caught", function()
	local excuse = Rules.mergeExcuse(nil, 0, 0.2, 27)
	local after = Rules.spendExcuse(excuse, 0.3, 25)
	expect.truthy(after ~= nil)
	expect.truthy((after :: any).distance <= 2, "almost nothing left")
	expect.equal(Rules.spendExcuse(excuse, 5, 25), nil, "an ended window is dropped")
end)

test("many small excuses can't add up past the caps", function()
	local excuse = nil
	for i = 1, 50 do
		excuse = Rules.mergeExcuse(excuse, i * 0.01, 5, 1000)
	end
	expect.truthy((excuse :: any).distance <= A.MaxExcuseDistance, "distance capped")
	expect.truthy((excuse :: any).untilTime <= 0.5 + A.MaxExcuseSeconds + A.ExcuseLag + 0.001, "time capped")
end)

test("an ended excuse doesn't carry into a new one", function()
	local old = Rules.mergeExcuse(nil, 0, 0.2, 100)
	local fresh = Rules.mergeExcuse(old, 50, 0.2, 10)
	expect.equal(fresh.distance, 10)
end)

test("junk excuse values are treated as zero", function()
	local excuse = Rules.mergeExcuse(nil, 0, 0 / 0, 0 / 0)
	expect.equal(excuse.distance, 0)
end)

test("charge, leap and blink fit inside their excuse caps", function()
	-- Brute: Charge 90 x 0.85, Leap Range 105; Warlock Blink Range 63.
	expect.truthy(90 * 0.85 + 10 <= A.MaxExcuseDistance, "charge")
	expect.truthy(105 + 10 <= A.MaxExcuseDistance, "leap")
	expect.truthy(0.9 <= A.MaxExcuseSeconds, "leap air time")
end)

testkit.group("per-round points cap")

test("a normal big round is not capped", function()
	local points = Rules.roundPoints({ Damage = 1500, Healing = 0, Kills = 1 }, false, true, 120, true)
	expect.truthy(points < Config.Points.MaxPerRound, "under the cap")
end)

test("absurd damage is capped for fighters and the boss", function()
	local fighter, breakdown = Rules.roundPoints({ Damage = 1e7, Healing = 0, Kills = 0 }, false, true, 120, true)
	expect.equal(fighter, Config.Points.MaxPerRound)
	expect.truthy(string.find(breakdown, "capped", 1, true), "breakdown says capped")
	local boss = Rules.roundPoints({ Damage = 1e7, Healing = 0, Kills = 50 }, true, true, 120, false)
	expect.equal(boss, Config.Points.BossMaxPerRound)
end)

test("cap helpers handle junk", function()
	expect.equal(Rules.capRoundPoints(0 / 0, false), 0)
	expect.equal(Rules.capRoundPoints(-5, false), 0)
	expect.equal(Rules.capRoundExp(1e9, false), Config.Points.MaxExpPerRound)
	expect.equal(Rules.capRoundExp(1e9, true), Config.Points.BossMaxExpPerRound)
	expect.equal(Rules.capRoundExp(12.7, false), 12)
end)

testkit.group("session lock")

local TIMEOUT = Config.LockTimeout

test("no lock, junk lock and own lock never block", function()
	expect.falsy(Rules.lockedByOther(nil, "A", 1000, TIMEOUT), "no lock")
	expect.falsy(Rules.lockedByOther("x", "A", 1000, TIMEOUT), "string")
	expect.falsy(Rules.lockedByOther({ Id = 5, At = 1000 }, "A", 1000, TIMEOUT), "bad id")
	expect.falsy(Rules.lockedByOther({ Id = "B", At = "now" }, "A", 1000, TIMEOUT), "bad time")
	expect.falsy(Rules.lockedByOther({ Id = "B", At = 0 / 0 }, "A", 1000, TIMEOUT), "NaN time")
	expect.falsy(Rules.lockedByOther({ Id = "A", At = 1000 }, "A", 1000, TIMEOUT), "own lock")
end)

test("another server's fresh lock blocks; a stale one doesn't", function()
	expect.truthy(Rules.lockedByOther({ Id = "B", At = 1000 }, "A", 1010, TIMEOUT), "fresh")
	expect.truthy(Rules.lockedByOther({ Id = "B", At = 1000 }, "A", 1000 + TIMEOUT - 1, TIMEOUT), "almost stale")
	expect.falsy(Rules.lockedByOther({ Id = "B", At = 1000 }, "A", 1000 + TIMEOUT, TIMEOUT), "stale")
end)

test("a lock stamped far in the future can't block for long", function()
	expect.falsy(Rules.lockedByOther({ Id = "B", At = 1000 + 100000 }, "A", 1000, TIMEOUT))
end)

test("the lock is longer than the autosave, so a live server never looks stale", function()
	expect.truthy(Config.LockTimeout > Config.AutosaveInterval * 1.2)
	expect.truthy(Config.LockWait >= Config.LockRetry)
end)

test("dataToSave adds the lock to a copy and can release it", function()
	local data = Rules.defaultData()
	local locked = Rules.dataToSave(data, "A", 50, true)
	expect.equal(locked.SessionLock.Id, "A")
	expect.equal(locked.SessionLock.At, 50)
	expect.equal((data :: any).SessionLock, nil, "live data untouched")
	expect.equal(Rules.dataToSave(data, "A", 50, false).SessionLock, nil, "released")
	expect.equal(locked.Points, data.Points)
end)

test("saved data with a lock field loads fine, and the lock isn't kept", function()
	local raw = Rules.dataToSave(Rules.defaultData(), "A", 50, true)
	expect.equal((Rules.sanitize(raw) :: any).SessionLock, nil)
	expect.equal((Rules.sanitize({ SessionLock = { Id = "A", At = 1 } }) :: any).SessionLock, nil, "first visit")
end)
