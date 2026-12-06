-- Tests for src/shared/LoadoutRules.luau (the dev panel's loadout list)
-- against the real Weapons and Gadgets data.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/LoadoutRules")
local Weapons = game.load("Shared/Weapons")
local Gadgets = game.load("Shared/Gadgets")
local Rarities = game.load("Shared/Rarities")

testkit.group("id validation")

test("accepts real weapon and gadget ids", function()
	expect.truthy(Rules.isValidId(Weapons, "Blaster"), "Blaster")
	expect.truthy(Rules.isValidId(Gadgets, "Medkit"), "Medkit")
end)

test("refuses junk", function()
	expect.truthy(not Rules.isValidId(Weapons, nil), "nil")
	expect.truthy(not Rules.isValidId(Weapons, 5), "number")
	expect.truthy(not Rules.isValidId(Weapons, {}), "table")
	expect.truthy(not Rules.isValidId(Weapons, ""), "empty")
	expect.truthy(not Rules.isValidId(Weapons, "NotAWeapon"), "unknown")
	expect.truthy(not Rules.isValidId(Weapons, "Medkit"), "gadget id is not a weapon")
end)

testkit.group("search")

test("empty or non-string query matches everything", function()
	expect.truthy(Rules.matches("", "Blaster", "Blaster"), "empty")
	expect.truthy(Rules.matches(nil, "Blaster", "Blaster"), "nil")
	expect.truthy(Rules.matches("   ", "Blaster", "Blaster"), "spaces")
end)

test("is case and space insensitive", function()
	expect.truthy(Rules.matches("void can", "Void Cannon", "Void Cannon"), "partial")
	expect.truthy(Rules.matches("BLAST", "Blaster", "Blaster"), "caps")
	expect.truthy(not Rules.matches("zzz", "Blaster", "Blaster"), "no match")
end)

test("matches the id as well as the label", function()
	expect.truthy(Rules.matches("blinkdev", "Blink Device", "BlinkDevice"), "id")
end)

testkit.group("groups")

test("every weapon and gadget appears exactly once", function()
	local groups = Rules.buildGroups(Weapons, Gadgets, Rarities.Order)
	local seen = { Weapon = {}, Gadget = {} }
	for _, group in groups do
		for _, item in group.items do
			expect.truthy(seen[group.kind][item.id] == nil, `{item.id} listed twice`)
			seen[group.kind][item.id] = true
		end
	end
	for id in Weapons do
		expect.truthy(seen.Weapon[id], `weapon {id} missing`)
	end
	for id in Gadgets do
		expect.truthy(seen.Gadget[id], `gadget {id} missing`)
	end
end)

test("includes the Mythic DropOnly weapons", function()
	local found = 0
	for _, group in Rules.buildGroups(Weapons, Gadgets, Rarities.Order) do
		if group.kind == "Weapon" and group.rarity == "Mythic" then
			found += #group.items
		end
	end
	local expected = 0
	for _, def in Weapons do
		if def.DropOnly then
			expected += 1
		end
	end
	expect.truthy(expected > 0, "data has Mythic weapons")
	expect.equal(found, expected)
end)

test("items sort by Order within a group", function()
	local groups = Rules.buildGroups({
		B = { Rarity = "Common", Order = 2 },
		A = { Rarity = "Common", Order = 1 },
	}, {}, { "Common" })
	expect.equal(groups[1].items[1].id, "A")
	expect.equal(groups[1].items[2].id, "B")
end)

testkit.group("give-to target")

test("accepts only Me and Everyone, and a missing target means Me", function()
	expect.equal(Rules.parseTarget({ id = "Blaster" }), "Me")
	expect.equal(Rules.parseTarget({ target = "Me" }), "Me")
	expect.equal(Rules.parseTarget({ target = "Everyone" }), "Everyone")
end)

test("refuses anything else", function()
	expect.equal(Rules.parseTarget({ target = "everyone" }), nil)
	expect.equal(Rules.parseTarget({ target = "All" }), nil)
	expect.equal(Rules.parseTarget({ target = 1 }), nil)
	expect.equal(Rules.parseTarget({ target = true }), nil)
	expect.equal(Rules.parseTarget({ target = {} }), nil)
	expect.equal(Rules.parseTarget("Everyone"), nil)
	expect.equal(Rules.parseTarget(nil), nil)
	expect.equal(Rules.parseTarget(5), nil)
end)

test("requestId reads the id only from a table", function()
	expect.equal(Rules.requestId({ id = "Blaster" }), "Blaster")
	expect.equal(Rules.requestId("Blaster"), nil)
	expect.equal(Rules.requestId(nil), nil)
end)
