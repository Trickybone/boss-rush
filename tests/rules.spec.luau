-- Tests for src/shared/Rules.luau: prices, saved data, shop checks,
-- round points and position validation.

local roblox = require("@lune/roblox")
local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Vector3 = roblox.Vector3

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")
local Weapons = game.load("Shared/Weapons")
local Rarities = game.load("Shared/Rarities")
local ProgressionRules = game.load("Shared/ProgressionRules")

-- A weapon that costs points (any non-starter weapon), for shop tests.
local function pricyWeapon(): (string, number)
	for name, weapon in Weapons do
		if name ~= Config.StarterWeapon and not weapon.DropOnly then
			return name, Rules.priceOf(weapon)
		end
	end
	error("Weapons.luau has no weapon besides the starter")
end

testkit.group("priceOf")

test("uses the rarity's price", function()
	expect.equal(Rules.priceOf({ Rarity = "Rare" }), Rarities.Rare.Price)
	expect.equal(Rules.priceOf({ Rarity = "Legendary" }), Rarities.Legendary.Price)
end)

test("a weapon's own Price overrides its rarity", function()
	expect.equal(Rules.priceOf({ Rarity = "Legendary", Price = 5 }), 5)
end)

test("an unknown rarity costs 0", function()
	expect.equal(Rules.priceOf({ Rarity = "NoSuchTier" }), 0)
end)

testkit.group("defaultData")

test("new players own and equip the starter weapon with 0 points", function()
	expect.equal(Rules.defaultData(), {
		Points = 0,
		Owned = { [Config.StarterWeapon] = true },
		Equipped = Config.StarterWeapon,
		OwnedGadgets = {},
		EquippedGadget = "",
		Wins = 0,
		Progress = ProgressionRules.defaultProgress(),
		Cosmetics = {},
		EquippedCosmetics = {},
	})
end)

test("returns a fresh table each time", function()
	local a = Rules.defaultData()
	a.Owned.Sniper = true
	expect.falsy(Rules.defaultData().Owned.Sniper, "second copy's Owned.Sniper")
end)

testkit.group("sanitize")

test("nothing saved yet gives default data", function()
	expect.equal(Rules.sanitize(nil), Rules.defaultData())
end)

test("junk instead of a table gives default data", function()
	expect.equal(Rules.sanitize("hello"), Rules.defaultData())
	expect.equal(Rules.sanitize(42), Rules.defaultData())
end)

test("keeps valid saved data", function()
	local name = pricyWeapon()
	local data = Rules.sanitize({
		Points = 120,
		Owned = { [Config.StarterWeapon] = true, [name] = true },
		Equipped = name,
		Wins = 3,
	})
	expect.equal(data.Points, 120, "Points")
	expect.equal(data.Wins, 3, "Wins")
	expect.truthy(data.Owned[name], `Owned["{name}"]`)
	expect.equal(data.Equipped, name, "Equipped")
end)

test("drops weapons that no longer exist", function()
	local data = Rules.sanitize({ Owned = { ["Removed Gun"] = true } })
	expect.equal(data.Owned, { [Config.StarterWeapon] = true })
end)

test("ignores weapons not marked exactly true", function()
	local name = pricyWeapon()
	local data = Rules.sanitize({ Owned = { [name] = "yes" } })
	expect.falsy(data.Owned[name], `Owned["{name}"]`)
end)

test("always keeps the starter weapon", function()
	local data = Rules.sanitize({ Owned = {} })
	expect.truthy(data.Owned[Config.StarterWeapon], "starter owned")
end)

test("can't equip a weapon you don't own", function()
	local name = pricyWeapon()
	local data = Rules.sanitize({ Owned = {}, Equipped = name })
	expect.equal(data.Equipped, Config.StarterWeapon)
end)

test("rounds down points and wins and never goes below 0", function()
	local data = Rules.sanitize({ Points = 99.9, Wins = 2.5 })
	expect.equal(data.Points, 99, "Points")
	expect.equal(data.Wins, 2, "Wins")
	data = Rules.sanitize({ Points = -50, Wins = -1 })
	expect.equal(data.Points, 0, "negative Points")
	expect.equal(data.Wins, 0, "negative Wins")
end)

test("NaN points become 0", function()
	expect.equal(Rules.sanitize({ Points = 0 / 0 }).Points, 0)
end)

test("ignores wrongly typed fields", function()
	local data = Rules.sanitize({ Points = "1000", Wins = {}, Owned = "Sniper", Equipped = 7 })
	expect.equal(data, Rules.defaultData())
end)

test("doesn't change the table it was given", function()
	local raw = { Points = -5, Owned = { ["Removed Gun"] = true } }
	Rules.sanitize(raw)
	expect.equal(raw, { Points = -5, Owned = { ["Removed Gun"] = true } })
end)

testkit.group("checkPurchase")

test("rejects names that aren't weapons", function()
	local data = Rules.defaultData()
	-- (nil can't go in a list, so it gets its own check below)
	expect.falsy(Rules.checkPurchase(data, nil), "buying nil")
	for _, name in { 42, {}, "Not A Weapon", "" } do
		local ok, message = Rules.checkPurchase(data, name)
		expect.falsy(ok, `buying {tostring(name)}`)
		expect.equal(message, "That weapon doesn't exist.")
	end
end)

test("can't buy what you already own", function()
	local data = Rules.defaultData()
	data.Points = 1e6
	local ok, message = Rules.checkPurchase(data, Config.StarterWeapon)
	expect.falsy(ok)
	expect.equal(message, "You already own that.")
end)

test("can't buy with too few points, and says how many are missing", function()
	local name, price = pricyWeapon()
	local data = Rules.defaultData()
	data.Points = price - 1
	local ok, message = Rules.checkPurchase(data, name)
	expect.falsy(ok)
	expect.equal(message, "You need 1 more points.")
end)

test("can buy with exactly enough points", function()
	local name, price = pricyWeapon()
	local data = Rules.defaultData()
	data.Points = price
	local ok, message = Rules.checkPurchase(data, name)
	expect.truthy(ok)
	expect.equal(message, nil)
end)

test("checking doesn't spend anything", function()
	local name, price = pricyWeapon()
	local data = Rules.defaultData()
	data.Points = price
	Rules.checkPurchase(data, name)
	expect.equal(data.Points, price, "Points")
	expect.falsy(data.Owned[name], "owned after only checking")
end)

testkit.group("roundPoints")

local P = Config.Points

test("a loser who did nothing gets only participation points", function()
	local total, breakdown = Rules.roundPoints(nil, false, false)
	expect.equal(total, P.Participation)
	expect.equal(breakdown, `played {P.Participation}`)
end)

test("winners get the win bonus", function()
	local total = Rules.roundPoints({ Damage = 0, Healing = 0, Kills = 0 }, false, true)
	expect.equal(total, P.Participation + P.WinBonus)
end)

test("damage and healing points are rounded down", function()
	local stats = { Damage = 125, Healing = 47, Kills = 0 }
	local total, breakdown = Rules.roundPoints(stats, false, false)
	local damage = math.floor(125 * P.PerDamage)
	local healing = math.floor(47 * P.PerHeal)
	expect.equal(total, damage + healing + P.Participation)
	expect.equal(breakdown, `damage {damage}, healing {healing}, played {P.Participation}`)
end)

test("a fighter's kill is the boss kill bonus", function()
	local total = Rules.roundPoints({ Damage = 0, Healing = 0, Kills = 1 }, false, true)
	expect.equal(total, P.BossKillBonus + P.Participation + P.WinBonus)
end)

test("the boss gets the fighter kill bonus for each kill", function()
	local total, breakdown = Rules.roundPoints({ Damage = 0, Healing = 0, Kills = 3 }, true, true)
	expect.equal(total, 3 * P.FighterKillBonus + P.Participation + P.WinBonus)
	expect.equal(breakdown, `kills {3 * P.FighterKillBonus}, played {P.Participation}, win {P.WinBonus}`)
end)

testkit.group("isPosition")

test("accepts normal positions", function()
	expect.truthy(Rules.isPosition(Vector3.new(10, 5, -20)), "(10, 5, -20)")
	expect.truthy(Rules.isPosition(Vector3.new(0, 0, 0)), "origin")
end)

test("rejects NaN, infinite and far-away positions", function()
	expect.falsy(Rules.isPosition(Vector3.new(0 / 0, 0, 0)), "NaN")
	expect.falsy(Rules.isPosition(Vector3.new(math.huge, 0, 0)), "infinity")
	expect.falsy(Rules.isPosition(Vector3.new(1e6, 0, 0)), "1,000,000 studs away")
end)

test("rejects things that aren't a Vector3", function()
	expect.falsy(Rules.isPosition(nil), "nil")
	for _, value in { 5, "1,2,3", { X = 1, Y = 2, Z = 3 }, true } do
		expect.falsy(Rules.isPosition(value), tostring(value))
	end
end)

testkit.group("arena vote")

local ARENAS = { "Castle", "Volcano", "Ruins" }

-- A fake dice roll that always picks the given position, and records
-- how many options it was offered.
local function fixedRoll(pick: number)
	local offered = { n = 0 }
	return function(n: number): number
		offered.n = n
		return pick
	end, offered
end

test("isValidVote accepts an arena name while voting is open", function()
	expect.truthy(Rules.isValidVote("Volcano", ARENAS, true))
end)

test("isValidVote rejects votes outside the vote or for unknown arenas", function()
	expect.falsy(Rules.isValidVote("Volcano", ARENAS, false), "voting closed")
	expect.falsy(Rules.isValidVote(nil, ARENAS, true), "nil")
	for _, choice in { "Moon", "", 1, {}, true, "castle" } do
		expect.falsy(Rules.isValidVote(choice, ARENAS, true), tostring(choice))
	end
end)

test("countVotes lists every arena and ignores unknown ones", function()
	local votes = { a = "Castle", b = "Castle", c = "Ruins", d = "Moon" }
	expect.equal(Rules.countVotes(votes, ARENAS), { Castle = 2, Volcano = 0, Ruins = 1 })
end)

test("the arena with the most votes wins, without rolling", function()
	local roll, offered = fixedRoll(1)
	local votes = { a = "Ruins", b = "Ruins", c = "Castle" }
	expect.equal(Rules.pickArena(votes, ARENAS, roll), "Ruins")
	expect.equal(offered.n, 1, "options offered to the roll")
end)

test("a tie is random among the tied arenas only", function()
	local votes = { a = "Volcano", b = "Ruins", c = "Volcano", d = "Ruins" }
	local roll, offered = fixedRoll(1)
	expect.equal(Rules.pickArena(votes, ARENAS, roll), "Volcano")
	expect.equal(offered.n, 2, "options offered to the roll")
	expect.equal(Rules.pickArena(votes, ARENAS, (fixedRoll(2))), "Ruins")
end)

test("no votes is random among all arenas", function()
	local roll, offered = fixedRoll(3)
	expect.equal(Rules.pickArena({}, ARENAS, roll), "Ruins")
	expect.equal(offered.n, 3, "options offered to the roll")
end)

test("votes for removed arenas don't count", function()
	expect.equal(Rules.pickArena({ a = "Moon", b = "Moon", c = "Castle" }, ARENAS, (fixedRoll(1))), "Castle")
end)

test("one arena always wins; no arenas gives nil", function()
	expect.equal(Rules.pickArena({}, { "Castle" }, (fixedRoll(1))), "Castle")
	expect.equal(Rules.pickArena({ a = "Castle" }, {}, (fixedRoll(1))), nil)
end)

testkit.group("practice range")

test("only lobby players can hit practice dummies", function()
	expect.equal(Rules.canHitPracticeTarget("Lobby"), true)
	expect.equal(Rules.canHitPracticeTarget("Players"), false)
	expect.equal(Rules.canHitPracticeTarget("Boss"), false)
	expect.equal(Rules.canHitPracticeTarget(nil), false)
end)

test("lobby players still can't hurt anyone in or out of a round", function()
	expect.equal(Rules.isEnemy("Lobby", "Players"), false)
	expect.equal(Rules.isEnemy("Lobby", "Boss"), false)
	expect.equal(Rules.isEnemy("Lobby", "Lobby"), false)
	expect.equal(Rules.isEnemy("Players", "Lobby"), false)
end)

testkit.group("DropOnly (Mythic) weapons")

test("can't be bought, and aren't kept in saved data", function()
	local found = false
	for name, weapon in Weapons do
		if weapon.DropOnly then
			found = true
			local ok = Rules.checkPurchase(Rules.defaultData(), name)
			expect.falsy(ok, `{name} can't be bought`)
			local data = Rules.sanitize({ Owned = { [name] = true } })
			expect.falsy(data.Owned[name], `{name} isn't saved as owned`)
		end
	end
	expect.truthy(found, "there is at least one DropOnly weapon")
end)

testkit.group("boss costumes")

test("body parts have a colour group, the root and typos don't", function()
	expect.equal(Rules.costumeColorGroup("Head"), "Skin")
	expect.equal(Rules.costumeColorGroup("RightUpperArm"), "Shirt")
	expect.equal(Rules.costumeColorGroup("LeftFoot"), "Pants")
	expect.equal(Rules.costumeColorGroup("HumanoidRootPart"), nil)
	expect.equal(Rules.costumeColorGroup(nil), nil)
end)

test("limbs for welding: body parts and the root only", function()
	expect.equal(Rules.isCostumeLimb("UpperTorso"), true)
	expect.equal(Rules.isCostumeLimb("HumanoidRootPart"), true)
	expect.equal(Rules.isCostumeLimb("Torso"), false)
	expect.equal(Rules.isCostumeLimb(5), false)
end)
