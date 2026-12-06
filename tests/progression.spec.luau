-- Tests for src/shared/ProgressionRules.luau (levels, skills, weapon
-- bonuses, mastery titles, daily streak, saved progress) and checks on the
-- data in src/shared/Progression.luau.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local P = game.load("Shared/ProgressionRules")
local Progression = game.load("Shared/Progression")
local Weapons = game.load("Shared/Weapons")
local Rarities = game.load("Shared/Rarities")
local Config = game.load("Shared/Config")
local Bosses = game.loadFolder("Shared/Bosses")

-- A roll function that returns these numbers in turn (then repeats the last).
local function rolls(...: number): () -> number
	local list = { ... }
	local i = 0
	return function()
		i = math.min(i + 1, #list)
		return list[i]
	end
end

testkit.group("progression levels")

test("level 1 at 0 EXP, needing ExpBase for level 2", function()
	local level, into, need = P.levelFromExp(0)
	expect.equal(level, 1, "level")
	expect.equal(into, 0, "EXP into level")
	expect.equal(need, Progression.ExpBase, "EXP needed")
end)

test("exactly enough EXP reaches the next level", function()
	expect.equal((P.levelFromExp(P.totalExpFor(2))), 2)
	expect.equal((P.levelFromExp(P.totalExpFor(2) - 1)), 1)
	expect.equal((P.levelFromExp(P.totalExpFor(10))), 10)
end)

test("each level costs more than the last", function()
	for level = 1, 20 do
		expect.truthy(P.expToNext(level + 1) > P.expToNext(level), `level {level}`)
	end
end)

test("stops at the max level", function()
	local level, into, need = P.levelFromExp(1e12)
	expect.equal(level, Progression.MaxLevel, "level")
	expect.equal(into, 0, "EXP into level")
	expect.equal(need, 0, "EXP needed")
end)

test("negative EXP counts as 0", function()
	expect.equal((P.levelFromExp(-50)), 1)
end)

test("round EXP follows points, never negative", function()
	expect.equal(P.expForPoints(120), math.floor(120 * Progression.ExpPerPoint))
	expect.equal(P.expForPoints(-5), 0)
end)

test("level rewards are paid for every level passed, once", function()
	local points, titles = P.levelRewards(1, 5)
	local expected = 0
	for level = 2, 5 do
		local reward = Progression.LevelRewards[level]
		expected += if reward then reward.Points or 0 else 0
	end
	expect.equal(points, expected, "points from 1 to 5")
	expect.equal(P.levelRewards(5, 5), 0, "no level change, no points")
	local reward5 = Progression.LevelRewards[5]
	if reward5 and reward5.Title then
		expect.truthy(table.find(titles, reward5.Title), "level 5 title")
	end
end)

testkit.group("progression skills")

test("skills start at level 0 with no bonus", function()
	for id in Progression.Skills do
		expect.equal(P.skillLevel(id, 0), 0, id)
		expect.equal(P.skillBonus(id, nil), 0, id)
	end
end)

test("each level needs more uses, and the level is capped", function()
	for id, skill in Progression.Skills do
		expect.equal(P.skillLevel(id, P.usesForLevel(id, 1)), 1, `{id} level 1`)
		expect.equal(P.skillLevel(id, P.usesForLevel(id, 2) - 1), 1, `{id} just under level 2`)
		expect.equal(P.skillLevel(id, 1e12), skill.MaxLevel, `{id} capped`)
		expect.truthy(
			P.usesForLevel(id, 3) - P.usesForLevel(id, 2) > P.usesForLevel(id, 2) - P.usesForLevel(id, 1),
			`{id} gets slower`
		)
	end
end)

test("skill steps are small (+3% to +10% a level, Regen excepted)", function()
	for id, skill in Progression.Skills do
		if id ~= "Regen" then
			expect.truthy(skill.Step >= 0.03 and skill.Step <= 0.1, `{id}.Step`)
		end
		expect.positive(skill.MaxLevel, `{id}.MaxLevel`)
		expect.positive(skill.UsesPerLevel, `{id}.UsesPerLevel`)
		expect.type(skill.Name, "string", `{id}.Name`)
		expect.type(Progression.MaxSkillUsesPerRound[id], "number", `MaxSkillUsesPerRound.{id}`)
	end
end)

test("unknown skill ids give nothing", function()
	expect.equal(P.skillLevel("Flying", 1e9), 0)
	expect.equal(P.skillBonus("Flying", 1e9), 0)
end)

test("per-round use cap", function()
	local cap = Progression.MaxSkillUsesPerRound.FireRate
	expect.equal(P.allowedUses("FireRate", 0, 1), 1, "first shot")
	expect.equal(P.allowedUses("FireRate", cap - 1, 5), 1, "only 1 left")
	expect.equal(P.allowedUses("FireRate", cap, 1), 0, "cap reached")
	expect.equal(P.allowedUses("FireRate", 0, 0 / 0), 0, "NaN")
	expect.equal(P.allowedUses("FireRate", 0, -3), 0, "negative")
end)

test("move speed, regen, reload and melee use their skill", function()
	local maxMove = P.usesForLevel("MoveSpeed", Progression.Skills.MoveSpeed.MaxLevel)
	expect.equal(P.moveSpeed(16, 0), 16, "no skill")
	expect.truthy(P.moveSpeed(16, maxMove) > 16, "faster with skill")
	expect.truthy(P.moveSpeed(16, maxMove) <= 16 * 1.5, "not too fast")

	local maxRegen = P.usesForLevel("Regen", Progression.Skills.Regen.MaxLevel)
	expect.equal(P.regenPerSecond(100, 0, false), 0, "no regen without the skill")
	expect.truthy(P.regenPerSecond(1000, maxRegen, true) < P.regenPerSecond(1000, maxRegen, false), "boss regen smaller")

	local maxReload = P.usesForLevel("Reload", Progression.Skills.Reload.MaxLevel)
	expect.truthy(P.abilityCooldown(10, maxReload) < 10, "shorter cooldown")
	expect.truthy(P.abilityCooldown(10, maxReload) > 0, "still a cooldown")

	expect.equal(P.meleeMultiplier(0), 1, "melee with no skill")
	expect.truthy(P.meleeMultiplier(1e9) > 1, "melee with skill")
end)

testkit.group("weapon bonus stats")

test("every rarity has a bonus range, growing with rarity", function()
	local previousMax = 0
	for _, tier in Rarities.Order do
		local low, high = Rarities[tier].BonusMin, Rarities[tier].BonusMax
		expect.type(low, "number", `{tier}.BonusMin`)
		expect.type(high, "number", `{tier}.BonusMax`)
		expect.truthy(low > 0 and low <= high, `{tier} range`)
		expect.truthy(high >= previousMax, `{tier} at least as big as the tier below`)
		previousMax = high
	end
	local top = Rarities[Rarities.Order[#Rarities.Order]]
	expect.truthy(top.BonusMin >= 0.4 and top.BonusMax <= 0.6, "top rarity about +40-60%")
end)

test("rolls stay inside the weapon's rarity range", function()
	for name, weapon in Weapons do
		local low, high = P.bonusRange(weapon)
		for _, r in { 0, 0.5, 0.999 } do
			local bonus = P.rollBonus(weapon, rolls(r, r))
			expect.truthy(bonus.Amount >= low and bonus.Amount <= high, `{name} roll {r}`)
			expect.truthy(table.find(P.bonusStatsFor(weapon), bonus.Stat), `{name} stat {bonus.Stat}`)
		end
	end
end)

test("only healing weapons roll Healing", function()
	for name, weapon in Weapons do
		local canHeal = table.find(P.bonusStatsFor(weapon), "Heal") ~= nil
		expect.equal(canHeal, weapon.Kind == "Heal", name)
	end
end)

test("saved bonuses are checked and clamped", function()
	local blaster = Weapons[Config.StarterWeapon]
	local low, high = P.bonusRange(blaster)
	expect.equal(P.sanitizeBonus({ Stat = "Damage", Amount = 99 }, blaster), { Stat = "Damage", Amount = high })
	expect.equal(P.sanitizeBonus({ Stat = "Damage", Amount = -1 }, blaster), { Stat = "Damage", Amount = low })
	expect.equal(P.sanitizeBonus({ Stat = "Damage", Amount = 0 / 0 }, blaster), nil, "NaN")
	expect.equal(P.sanitizeBonus({ Stat = "Laser", Amount = 0.1 }, blaster), nil, "unknown stat")
	expect.equal(P.sanitizeBonus("junk", blaster), nil, "junk")
	if blaster.Kind ~= "Heal" then
		expect.equal(P.sanitizeBonus({ Stat = "Heal", Amount = 0.1 }, blaster), nil, "Heal on a non-healer")
	end
end)

test("owned weapons without a bonus get one; others are left alone", function()
	local progress = P.defaultProgress()
	local kept = { Stat = "Range", Amount = 0.1 }
	progress.Bonuses.SMG = kept
	P.fillMissingBonuses(progress, { Blaster = true, SMG = true, ["Removed Gun"] = true }, rolls(0))
	expect.type(progress.Bonuses.Blaster, "table", "Blaster rolled")
	expect.equal(progress.Bonuses.SMG, kept, "SMG kept")
	expect.equal(progress.Bonuses["Removed Gun"], nil, "unknown weapon")
end)

test("applying a bonus changes a copy, not the weapon itself", function()
	local def = { Damage = 10, Range = 100, Cooldown = 1 }
	local damage = P.applyWeaponBonus(def, { Stat = "Damage", Amount = 0.5 }, 0)
	expect.equal(damage.Damage, 15, "damage +50%")
	expect.equal(def.Damage, 10, "original untouched")
	expect.equal(P.applyWeaponBonus(def, { Stat = "Range", Amount = 0.2 }, 0).Range, 120, "range +20%")
	expect.equal(P.applyWeaponBonus(def, { Stat = "FireRate", Amount = 1 }, 0).Cooldown, 0.5, "fire rate x2")
	expect.equal(P.applyWeaponBonus(def, nil, 0), def, "no bonus = same stats")
	local maxFire = P.usesForLevel("FireRate", Progression.Skills.FireRate.MaxLevel)
	expect.truthy(P.applyWeaponBonus(def, nil, maxFire).Cooldown < 1, "Fire Rate skill shortens cooldown")
end)

test("describes a bonus for the shop", function()
	expect.equal(P.describeBonus({ Stat = "Damage", Amount = 0.12 }), "+12% Damage")
end)

testkit.group("boss mastery")

test("every boss's mastery steps have wins and a title", function()
	for id, boss in Bosses do
		local steps = P.masterySteps(boss)
		expect.truthy(#steps > 0, `{id} has mastery steps`)
		for _, step in steps do
			expect.positive(step.Wins, `{id} step Wins`)
			expect.type(step.Title, "string", `{id} step Title`)
		end
	end
end)

test("a boss without Mastery uses the default titles with its name", function()
	local steps = P.masterySteps({ DisplayName = "The Tester" })
	expect.equal(#steps, #Progression.DefaultMastery)
	expect.truthy(string.find(steps[1].Title, "Tester", 1, true), steps[1].Title)
	expect.falsy(string.find(steps[1].Title, "{boss}", 1, true), "placeholder replaced")
end)

test("titles are earned by wins and levels", function()
	local bosses = { Tester = { DisplayName = "The Tester", Mastery = { { Wins = 2, Title = "Test Champ" } } } }
	local progress = P.defaultProgress()
	expect.falsy(P.isTitleEarned(progress, bosses, "Test Champ"), "0 wins")
	progress.Mastery.Tester = 2
	expect.truthy(P.isTitleEarned(progress, bosses, "Test Champ"), "2 wins")
	expect.falsy(P.isTitleEarned(progress, bosses, "Made Up"), "unknown title")
	expect.falsy(P.isTitleEarned(progress, bosses, 5), "not a string")

	local firstLevelTitle, titleLevel = nil, math.huge
	for level, reward in Progression.LevelRewards do
		if reward.Title and level < titleLevel then
			firstLevelTitle, titleLevel = reward.Title, level
		end
	end
	if firstLevelTitle then
		expect.falsy(P.isTitleEarned(progress, bosses, firstLevelTitle), "level 1")
		progress.Exp = P.totalExpFor(titleLevel)
		expect.truthy(P.isTitleEarned(progress, bosses, firstLevelTitle), `level {titleLevel}`)
	end
end)

testkit.group("daily reward")

test("first claim starts a streak of 1", function()
	local progress = P.defaultProgress()
	expect.equal(P.claimDaily(progress, 20000), Progression.DailyRewards[1])
	expect.equal(progress.DailyStreak, 1, "streak")
	expect.equal(progress.DailyDay, 20000, "day")
end)

test("only once per day", function()
	local progress = P.defaultProgress()
	P.claimDaily(progress, 20000)
	expect.equal(P.claimDaily(progress, 20000), 0, "same day")
	expect.equal(P.claimDaily(progress, 19999), 0, "clock went back")
	expect.equal(progress.DailyStreak, 1, "streak unchanged")
end)

test("next day grows the streak; a missed day resets it", function()
	local progress = P.defaultProgress()
	P.claimDaily(progress, 100)
	expect.equal(P.claimDaily(progress, 101), Progression.DailyRewards[2], "day 2")
	expect.equal(progress.DailyStreak, 2)
	expect.equal(P.claimDaily(progress, 103), Progression.DailyRewards[1], "missed a day")
	expect.equal(progress.DailyStreak, 1)
end)

test("long streaks keep paying the last reward", function()
	local progress = P.defaultProgress()
	local last = 0
	for day = 1, #Progression.DailyRewards + 5 do
		last = P.claimDaily(progress, 500 + day)
	end
	expect.equal(last, Progression.DailyRewards[#Progression.DailyRewards])
end)

test("day numbers are whole UTC days", function()
	expect.equal(P.dayNumber(0), 0)
	expect.equal(P.dayNumber(86399), 0)
	expect.equal(P.dayNumber(86400), 1)
end)

testkit.group("saved progress")

test("nothing saved gives default progress", function()
	expect.equal(P.sanitize(nil, {}), P.defaultProgress())
	expect.equal(P.sanitize("junk", {}), P.defaultProgress())
end)

test("keeps valid progress", function()
	local raw = {
		Exp = 1234,
		Skills = { FireRate = 300 },
		Bonuses = { Blaster = { Stat = "Damage", Amount = 0.1 } },
		Mastery = { Brute = 4 },
		Title = "Rookie",
		DailyDay = 20000,
		DailyStreak = 3,
	}
	expect.equal(P.sanitize(raw, { Blaster = true }), raw)
end)

test("cleans broken numbers", function()
	local progress = P.sanitize({
		Exp = 0 / 0,
		Skills = { FireRate = math.huge, MoveSpeed = -5, Flying = 100 },
		Mastery = { Brute = "lots", Warlock = 2.7, [5] = 3 },
		DailyDay = -1,
		DailyStreak = 1 / 0,
	}, {})
	expect.equal(progress.Exp, 0, "NaN EXP")
	expect.equal(progress.Skills.FireRate, nil, "infinite uses")
	expect.equal(progress.Skills.MoveSpeed, nil, "negative uses")
	expect.equal(progress.Skills.Flying, nil, "unknown skill")
	expect.equal(progress.Mastery, { Warlock = 2 }, "mastery")
	expect.equal(progress.DailyDay, 0, "DailyDay")
	expect.equal(progress.DailyStreak, 0, "DailyStreak")
end)

test("skill uses are capped at the max level", function()
	local cap = P.usesForLevel("FireRate", Progression.Skills.FireRate.MaxLevel)
	expect.equal(P.sanitize({ Skills = { FireRate = 1e12 } }, {}).Skills.FireRate, cap)
end)

test("bonuses only for weapons you own", function()
	local progress = P.sanitize({
		Bonuses = {
			Blaster = { Stat = "Damage", Amount = 0.1 },
			Sniper = { Stat = "Damage", Amount = 0.3 },
		},
	}, { Blaster = true })
	expect.type(progress.Bonuses.Blaster, "table", "owned")
	expect.equal(progress.Bonuses.Sniper, nil, "not owned")
end)

test("overlong titles are dropped", function()
	expect.equal(P.sanitize({ Title = string.rep("x", 500) }, {}).Title, "")
end)

test("doesn't change the table it was given", function()
	local raw = { Exp = -5, Skills = { FireRate = -1 } }
	P.sanitize(raw, {})
	expect.equal(raw, { Exp = -5, Skills = { FireRate = -1 } })
end)

testkit.group("progression data")

test("level rewards and daily rewards are sensible", function()
	for level, reward in Progression.LevelRewards do
		expect.truthy(level >= 2 and level <= Progression.MaxLevel, `LevelRewards[{level}] in range`)
		if reward.Points then
			expect.positive(reward.Points, `LevelRewards[{level}].Points`)
		end
	end
	expect.truthy(#Progression.DailyRewards > 0, "DailyRewards not empty")
	for i, points in Progression.DailyRewards do
		expect.positive(points, `DailyRewards[{i}]`)
	end
end)

test("every bonus stat has a name", function()
	for id, stat in Progression.BonusStats do
		expect.type(stat.Name, "string", `BonusStats.{id}.Name`)
	end
end)
