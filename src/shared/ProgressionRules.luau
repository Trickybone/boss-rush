-- Pure progression maths: EXP and levels, skill levels, weapon bonus
-- rolls, boss mastery titles, daily streaks and cleaning saved progress.
-- The numbers are in Progression.luau. Like Rules.luau, nothing here may
-- use game services, Instances or task.*, so tests/progression.spec.luau
-- can run it from the command line. The server and the client both use it,
-- so they always agree (e.g. on a weapon's fire rate).

local Progression = require(script.Parent.Progression)
local Weapons = require(script.Parent.Weapons)
local Rarities = require(script.Parent.Rarities)

local ProgressionRules = {}

export type Bonus = { Stat: string, Amount: number }

-- The progression part of a player's saved data (Data.Progress).
export type Progress = {
	Exp: number, -- total EXP ever earned (the level is worked out from it)
	Skills: { [string]: number }, -- skill id -> uses so far
	Bonuses: { [string]: Bonus }, -- weapon name -> its rolled bonus stat
	Mastery: { [string]: number }, -- boss id (file name) -> wins as that boss
	Title: string, -- chosen title, "" = none
	DailyDay: number, -- UTC day number of the last daily reward (0 = never)
	DailyStreak: number, -- days in a row, ending on DailyDay
}

-- Saved values bigger than these are treated as broken and capped.
local MAX_EXP = 1e9
local MAX_MASTERY_ENTRIES = 100
local MAX_TITLE_LENGTH = 60

-- A whole number from 0 to `max`, or nil if `value` isn't a usable number
-- (wrong type, NaN or infinite).
local function wholeNumber(value: unknown, max: number): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return math.clamp(math.floor(value :: number), 0, max)
end

-- Levels ---------------------------------------------------------------

-- EXP needed to go from `level` to the next one.
function ProgressionRules.expToNext(level: number): number
	return Progression.ExpBase + Progression.ExpGrowth * (level - 1)
end

-- Total EXP needed to reach `level` from level 1.
function ProgressionRules.totalExpFor(level: number): number
	local total = 0
	for n = 1, level - 1 do
		total += ProgressionRules.expToNext(n)
	end
	return total
end

-- The level for this much total EXP, plus EXP into that level and EXP
-- needed for the next one (0 at the max level).
function ProgressionRules.levelFromExp(totalExp: number): (number, number, number)
	local level = 1
	local left = math.max(0, totalExp)
	while level < Progression.MaxLevel do
		local need = ProgressionRules.expToNext(level)
		if left < need then
			return level, left, need
		end
		left -= need
		level += 1
	end
	return Progression.MaxLevel, 0, 0
end

-- EXP for a round's points.
function ProgressionRules.expForPoints(points: number): number
	return math.max(0, math.floor(points * Progression.ExpPerPoint))
end

-- Points and titles earned going from `oldLevel` up to `newLevel`.
function ProgressionRules.levelRewards(oldLevel: number, newLevel: number): (number, { string })
	local points = 0
	local titles = {}
	for level = oldLevel + 1, newLevel do
		local reward = Progression.LevelRewards[level]
		if reward then
			points += reward.Points or 0
			if reward.Title then
				table.insert(titles, reward.Title)
			end
		end
	end
	return points, titles
end

-- Skills -----------------------------------------------------------------

-- Total uses needed to reach `level` in a skill.
function ProgressionRules.usesForLevel(skillId: string, level: number): number
	local skill = Progression.Skills[skillId]
	if not skill then
		return math.huge
	end
	return skill.UsesPerLevel * level * (level + 1) / 2
end

function ProgressionRules.skillLevel(skillId: string, uses: number?): number
	local skill = Progression.Skills[skillId]
	if not skill or not uses then
		return 0
	end
	local level = 0
	while level < skill.MaxLevel and uses >= ProgressionRules.usesForLevel(skillId, level + 1) do
		level += 1
	end
	return level
end

-- The skill's bonus as a fraction (0.12 = +12%).
function ProgressionRules.skillBonus(skillId: string, uses: number?): number
	local skill = Progression.Skills[skillId]
	if not skill then
		return 0
	end
	return ProgressionRules.skillLevel(skillId, uses) * skill.Step
end

-- How many of `amount` new uses still fit under this round's cap, given
-- `alreadyThisRound` uses earned earlier in the round.
function ProgressionRules.allowedUses(skillId: string, alreadyThisRound: number, amount: number): number
	local cap = Progression.MaxSkillUsesPerRound[skillId] or 0
	if not (amount > 0) then
		return 0
	end
	return math.max(0, math.min(amount, cap - alreadyThisRound))
end

function ProgressionRules.moveSpeed(baseSpeed: number, moveUses: number?): number
	return baseSpeed * (1 + ProgressionRules.skillBonus("MoveSpeed", moveUses))
end

-- Health healed per second by the Regen skill.
function ProgressionRules.regenPerSecond(maxHealth: number, regenUses: number?, isBoss: boolean): number
	local skill = Progression.Skills.Regen
	local rate = ProgressionRules.skillBonus("Regen", regenUses)
	if isBoss then
		rate *= skill.BossFactor
	end
	return maxHealth * rate
end

-- A boss ability's cooldown after the Reload skill.
function ProgressionRules.abilityCooldown(baseCooldown: number, reloadUses: number?): number
	return baseCooldown * (1 - ProgressionRules.skillBonus("Reload", reloadUses))
end

-- Damage multiplier for the boss's close-range hits.
function ProgressionRules.meleeMultiplier(meleeUses: number?): number
	return 1 + ProgressionRules.skillBonus("Melee", meleeUses)
end

-- Weapon bonus stats -----------------------------------------------------------

-- The bonus stats this weapon can roll, in a fixed (sorted) order.
function ProgressionRules.bonusStatsFor(weapon: any): { string }
	local list = {}
	for id, stat in Progression.BonusStats do
		if stat.OnlyFor == nil or stat.OnlyFor == weapon.Kind then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

-- Smallest and biggest bonus for this weapon's rarity.
function ProgressionRules.bonusRange(weapon: any): (number, number)
	local rarity = Rarities[weapon.Rarity]
	if not rarity then
		return 0, 0
	end
	return rarity.BonusMin or 0, rarity.BonusMax or 0
end

local function roundToHundredths(x: number): number
	return math.floor(x * 100 + 0.5) / 100
end

-- Rolls a bonus for a weapon. `roll()` returns a number from 0 up to (not
-- including) 1: the game passes math.random, tests pass fixed numbers.
function ProgressionRules.rollBonus(weapon: any, roll: () -> number): Bonus
	local stats = ProgressionRules.bonusStatsFor(weapon)
	local index = math.clamp(math.floor(roll() * #stats) + 1, 1, #stats)
	local low, high = ProgressionRules.bonusRange(weapon)
	local amount = math.clamp(roundToHundredths(low + (high - low) * roll()), low, high)
	return { Stat = stats[index], Amount = amount }
end

-- A saved bonus, checked against the weapon: nil if the stat isn't one
-- this weapon can have; the amount is kept inside the rarity's range.
function ProgressionRules.sanitizeBonus(raw: unknown, weapon: any): Bonus?
	if type(raw) ~= "table" then
		return nil
	end
	local stat = (raw :: any).Stat
	local amount = (raw :: any).Amount
	if type(stat) ~= "string" or not table.find(ProgressionRules.bonusStatsFor(weapon), stat) then
		return nil
	end
	if type(amount) ~= "number" or amount ~= amount then
		return nil
	end
	local low, high = ProgressionRules.bonusRange(weapon)
	return { Stat = stat, Amount = math.clamp(roundToHundredths(amount), low, high) }
end

-- Gives every owned weapon that has no bonus yet a fresh roll.
function ProgressionRules.fillMissingBonuses(progress: Progress, owned: { [string]: boolean }, roll: () -> number)
	local names = {}
	for name in owned do
		if Weapons[name] and progress.Bonuses[name] == nil then
			table.insert(names, name)
		end
	end
	table.sort(names) -- same order every time, so tests can predict rolls
	for _, name in names do
		progress.Bonuses[name] = ProgressionRules.rollBonus(Weapons[name], roll)
	end
end

-- A copy of a weapon (or the boss's attack) with the bonus stat and the
-- Fire Rate skill applied. `bonus` may be nil.
function ProgressionRules.applyWeaponBonus(def: any, bonus: Bonus?, fireRateUses: number?): any
	local copy = table.clone(def)
	local fireRate = 1 + ProgressionRules.skillBonus("FireRate", fireRateUses)
	if bonus then
		local extra = 1 + bonus.Amount
		if bonus.Stat == "Damage" and copy.Damage then
			copy.Damage = copy.Damage * extra
		elseif bonus.Stat == "Heal" and copy.Heal then
			copy.Heal = copy.Heal * extra
		elseif bonus.Stat == "Range" and copy.Range then
			copy.Range = copy.Range * extra
		elseif bonus.Stat == "FireRate" then
			fireRate *= extra
		end
	end
	if copy.Cooldown then
		copy.Cooldown = copy.Cooldown / fireRate
	end
	return copy
end

-- "+12% Damage"
function ProgressionRules.describeBonus(bonus: Bonus): string
	local stat = Progression.BonusStats[bonus.Stat]
	return `+{math.floor(bonus.Amount * 100 + 0.5)}% {if stat then stat.Name else bonus.Stat}`
end

-- Boss mastery and titles --------------------------------------------------------

-- The mastery steps for a boss definition: its own Mastery list, or
-- Progression.DefaultMastery with its name filled in. Sorted by Wins.
function ProgressionRules.masterySteps(bossDef: any): { { Wins: number, Title: string } }
	local steps = {}
	if type(bossDef.Mastery) == "table" then
		for _, step in bossDef.Mastery do
			table.insert(steps, { Wins = step.Wins, Title = step.Title })
		end
	else
		local name = string.gsub(bossDef.DisplayName or "Boss", "^The ", "")
		name = string.gsub(name, "%%", "%%%%") -- a "%" in a name would break gsub below
		for _, step in Progression.DefaultMastery do
			local title = string.gsub(step.Title, "{boss}", name)
			table.insert(steps, { Wins = step.Wins, Title = title })
		end
	end
	table.sort(steps, function(a, b)
		return a.Wins < b.Wins
	end)
	return steps
end

export type TitleInfo = { Title: string, Earned: boolean, Need: string }

-- Every title in the game, in display order (level titles, then each
-- boss's), each marked earned or not with what it takes. `bossDefs` maps
-- boss id (file name) -> boss definition.
function ProgressionRules.allTitles(progress: Progress, bossDefs: { [string]: any }): { TitleInfo }
	local list = {}
	local level = ProgressionRules.levelFromExp(progress.Exp)

	local levels = {}
	for rewardLevel, reward in Progression.LevelRewards do
		if reward.Title then
			table.insert(levels, rewardLevel)
		end
	end
	table.sort(levels)
	for _, rewardLevel in levels do
		table.insert(list, {
			Title = Progression.LevelRewards[rewardLevel].Title,
			Earned = level >= rewardLevel,
			Need = `Reach level {rewardLevel}`,
		})
	end

	local ids = {}
	for id in bossDefs do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local wins = progress.Mastery[id] or 0
		local bossName = bossDefs[id].DisplayName or id
		for _, step in ProgressionRules.masterySteps(bossDefs[id]) do
			table.insert(list, {
				Title = step.Title,
				Earned = wins >= step.Wins,
				Need = `Win {step.Wins} as {bossName}`,
			})
		end
	end
	return list
end

function ProgressionRules.isTitleEarned(progress: Progress, bossDefs: { [string]: any }, title: unknown): boolean
	if type(title) ~= "string" then
		return false
	end
	for _, info in ProgressionRules.allTitles(progress, bossDefs) do
		if info.Title == title and info.Earned then
			return true
		end
	end
	return false
end

-- Daily login reward -----------------------------------------------------------

-- The UTC day number for a Unix time (os.time()): days since 1 Jan 1970.
function ProgressionRules.dayNumber(unixTime: number): number
	return math.floor(unixTime / 86400)
end

-- Gives today's reward if it hasn't been claimed yet. Updates DailyDay and
-- DailyStreak in `progress` and returns the points to add (0 = already
-- claimed today).
function ProgressionRules.claimDaily(progress: Progress, today: number): number
	if today <= progress.DailyDay then
		return 0 -- already claimed (or the clock went backwards)
	end
	if progress.DailyDay > 0 and today == progress.DailyDay + 1 then
		progress.DailyStreak += 1
	else
		progress.DailyStreak = 1
	end
	progress.DailyDay = today
	local rewards = Progression.DailyRewards
	return rewards[math.min(progress.DailyStreak, #rewards)]
end

-- Saved data ---------------------------------------------------------------------

function ProgressionRules.defaultProgress(): Progress
	return {
		Exp = 0,
		Skills = {},
		Bonuses = {},
		Mastery = {},
		Title = "",
		DailyDay = 0,
		DailyStreak = 0,
	}
end

-- Turns whatever was stored into valid progress. `owned` is the already
-- cleaned set of owned weapons: bonuses are only kept for those.
function ProgressionRules.sanitize(raw: unknown, owned: { [string]: boolean }): Progress
	local progress = ProgressionRules.defaultProgress()
	if type(raw) ~= "table" then
		return progress
	end
	local r = raw :: any

	progress.Exp = wholeNumber(r.Exp, MAX_EXP) or 0

	if type(r.Skills) == "table" then
		for id, skill in Progression.Skills do
			local uses = wholeNumber(r.Skills[id], ProgressionRules.usesForLevel(id, skill.MaxLevel))
			if uses and uses > 0 then
				progress.Skills[id] = uses
			end
		end
	end

	if type(r.Bonuses) == "table" then
		for name in owned do
			local weapon = Weapons[name]
			if weapon then
				progress.Bonuses[name] = ProgressionRules.sanitizeBonus(r.Bonuses[name], weapon)
			end
		end
	end

	if type(r.Mastery) == "table" then
		local entries = 0
		for id, wins in r.Mastery do
			local count = wholeNumber(wins, MAX_EXP)
			if type(id) == "string" and #id > 0 and #id <= 50 and count and count > 0 then
				entries += 1
				if entries > MAX_MASTERY_ENTRIES then
					break
				end
				progress.Mastery[id] = count
			end
		end
	end

	if type(r.Title) == "string" and #r.Title <= MAX_TITLE_LENGTH then
		progress.Title = r.Title
	end
	progress.DailyDay = wholeNumber(r.DailyDay, 1e7) or 0
	progress.DailyStreak = wholeNumber(r.DailyStreak, 1e7) or 0
	return progress
end

return ProgressionRules
