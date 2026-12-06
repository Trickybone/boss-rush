-- Tests for the cosmetics shop: the data in src/shared/Cosmetics.luau and
-- the cosmetic rules in src/shared/Rules.luau (saving, buying, equipping).

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/Rules")
local Cosmetics = game.load("Shared/Cosmetics")
local Sounds = game.load("Shared/Sounds")
local Bosses = game.loadFolder("Shared/Bosses")

local CATEGORIES = { WeaponSkin = true, Trail = true, BossSkin = true, KillEffect = true }

-- Fields that would change the fight. A cosmetic must never have them.
local STAT_FIELDS = {
	"Damage", "Cooldown", "Range", "Heal", "Health", "MaxHealth", "WalkSpeed",
	"Speed", "Radius", "Knockback", "Scale", "Pellets", "Spread", "JumpPower",
}

-- Weapon skin materials that stay easy to see (no Glass or ForceField:
-- faint shots would be harder for the boss to dodge).
local SOLID_MATERIALS = { Neon = true, SmoothPlastic = true, Foil = true, Metal = true }

-- Any cosmetic id of a category, for the rule tests.
local function anyOf(category: string): string
	for id, item in Cosmetics do
		if item.Category == category then
			return id
		end
	end
	error(`Cosmetics.luau has no {category}`)
end

testkit.group("Cosmetics data")

for id, item in Cosmetics do
	test(id, function()
		expect.truthy(CATEGORIES[item.Category], `{id}.Category "{item.Category}" is WeaponSkin, Trail, BossSkin or KillEffect`)
		expect.type(item.DisplayName, "string", `{id}.DisplayName`)
		expect.type(item.Description, "string", `{id}.Description`)
		expect.positive(item.Price, `{id}.Price`)
		expect.type(item.Order, "number", `{id}.Order`)
		expect.type(item.Color, "Color3", `{id}.Color`)
		-- Ids are saved and sent in comma-separated attributes.
		expect.truthy(string.match(id, "^[%w_]+$"), `{id} only uses letters, digits and _`)
		for _, field in STAT_FIELDS do
			expect.falsy(item[field] ~= nil, `{id} has no {field} (cosmetics never change stats)`)
		end
		if item.Category == "WeaponSkin" then
			expect.type(item.Material, "EnumItem", `{id}.Material`)
			expect.truthy(SOLID_MATERIALS[item.Material.Name], `{id}.Material is Neon, SmoothPlastic, Foil or Metal`)
		elseif item.Category == "Trail" then
			expect.type(item.Color2, "Color3", `{id}.Color2`)
			expect.positive(item.Width, `{id}.Width`)
			expect.positive(item.Lifetime, `{id}.Lifetime`)
		elseif item.Category == "BossSkin" then
			expect.truthy(Bosses[item.Boss], `{id}.Boss "{item.Boss}" is a file in src/shared/Bosses`)
			expect.type(item.BodyColor, "Color3", `{id}.BodyColor`)
		elseif item.Category == "KillEffect" then
			expect.positive(item.Size, `{id}.Size`)
			expect.type(item.Sound, "string", `{id}.Sound`)
			expect.truthy(Sounds[item.Sound], `{id}.Sound "{item.Sound}" is in Sounds.luau`)
		end
	end)
end

test("no two cosmetics share a shop Order", function()
	local seen = {}
	for id, item in Cosmetics do
		expect.falsy(seen[item.Order], `{id} and {seen[item.Order]} both have Order {item.Order}`)
		seen[item.Order] = id
	end
end)

testkit.group("cosmeticSlot")

test("one slot per category, one per boss for boss skins", function()
	expect.equal(Rules.cosmeticSlot({ Category = "Trail" }), "Trail")
	expect.equal(Rules.cosmeticSlot({ Category = "BossSkin", Boss = "Brute" }), "BossSkin:Brute")
end)

testkit.group("sanitize (cosmetics)")

test("keeps owned and equipped cosmetics", function()
	local trail = anyOf("Trail")
	local data = Rules.sanitize({ Cosmetics = { [trail] = true }, EquippedCosmetics = { Trail = trail } })
	expect.equal(data.Cosmetics, { [trail] = true })
	expect.equal(data.EquippedCosmetics, { Trail = trail })
end)

test("drops unknown ids and non-true values", function()
	local trail = anyOf("Trail")
	local data = Rules.sanitize({ Cosmetics = { RemovedThing = true, [trail] = "yes", [5] = true } })
	expect.equal(data.Cosmetics, {})
end)

test("drops equipped items that aren't owned", function()
	local trail = anyOf("Trail")
	local data = Rules.sanitize({ Cosmetics = {}, EquippedCosmetics = { Trail = trail } })
	expect.equal(data.EquippedCosmetics, {})
end)

test("drops equipped items in the wrong slot", function()
	local trail = anyOf("Trail")
	local data = Rules.sanitize({ Cosmetics = { [trail] = true }, EquippedCosmetics = { WeaponSkin = trail } })
	expect.equal(data.EquippedCosmetics, {})
end)

test("junk cosmetics fields are ignored", function()
	local data = Rules.sanitize({ Cosmetics = "lots", EquippedCosmetics = 7 })
	expect.equal(data.Cosmetics, {})
	expect.equal(data.EquippedCosmetics, {})
end)

testkit.group("checkCosmeticPurchase")

test("rejects junk and unknown ids", function()
	local data = Rules.defaultData()
	data.Points = 1e9
	expect.falsy((Rules.checkCosmeticPurchase(data, nil)))
	expect.falsy((Rules.checkCosmeticPurchase(data, 12)))
	expect.falsy((Rules.checkCosmeticPurchase(data, { "x" })))
	expect.falsy((Rules.checkCosmeticPurchase(data, "NotAThing")))
end)

test("rejects buying twice", function()
	local id = anyOf("KillEffect")
	local data = Rules.defaultData()
	data.Points = 1e9
	data.Cosmetics[id] = true
	local ok, message = Rules.checkCosmeticPurchase(data, id)
	expect.falsy(ok)
	expect.equal(message, "You already own that.")
end)

test("rejects when short of points", function()
	local id = anyOf("KillEffect")
	local data = Rules.defaultData()
	data.Points = Cosmetics[id].Price - 1
	local ok, message = Rules.checkCosmeticPurchase(data, id)
	expect.falsy(ok)
	expect.equal(message, "You need 1 more points.")
end)

test("allows with exactly enough points", function()
	local id = anyOf("KillEffect")
	local data = Rules.defaultData()
	data.Points = Cosmetics[id].Price
	expect.truthy((Rules.checkCosmeticPurchase(data, id)))
end)

testkit.group("toggleCosmetic")

test("equips, then takes off on a second toggle", function()
	local id = anyOf("WeaponSkin")
	local data = Rules.defaultData()
	expect.truthy(Rules.toggleCosmetic(data, id, true))
	expect.equal(data.EquippedCosmetics.WeaponSkin, id)
	expect.truthy(Rules.toggleCosmetic(data, id, true))
	expect.equal(data.EquippedCosmetics.WeaponSkin, nil)
end)

test("boss skins for different bosses can both be equipped", function()
	-- One skin of each boss, equipped together.
	local data = Rules.defaultData()
	local bosses = {}
	for id, item in Cosmetics do
		if item.Category == "BossSkin" and not bosses[item.Boss] then
			bosses[item.Boss] = id
			Rules.toggleCosmetic(data, id, true)
		end
	end
	for boss, id in bosses do
		expect.equal(data.EquippedCosmetics[`BossSkin:{boss}`], id, `{boss}'s skin`)
	end
end)

test("refuses items you can't use, and junk ids", function()
	local id = anyOf("Trail")
	local data = Rules.defaultData()
	expect.falsy(Rules.toggleCosmetic(data, id, false))
	expect.falsy(Rules.toggleCosmetic(data, "NotAThing", true))
	expect.falsy(Rules.toggleCosmetic(data, 42, true))
	expect.equal(data.EquippedCosmetics, {})
end)
