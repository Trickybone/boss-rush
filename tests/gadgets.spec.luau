-- Tests for the gadget (Utility slot) rules in src/shared/Rules.luau and
-- the gadget data in src/shared/Gadgets.luau.

local roblox = require("@lune/roblox")
local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Vector3 = roblox.Vector3

local Rules = game.load("Shared/Rules")
local Gadgets = game.load("Shared/Gadgets")
local Rarities = game.load("Shared/Rarities")
local Sounds = game.load("Shared/Sounds")

-- Kinds the server handles: every `function handlers.X` in
-- server/Gadgets.luau, so a new Kind is picked up without changing this.
local gadgetKinds = {}
for kind in string.gmatch(game.readSource("server/Gadgets.luau"), "function handlers%.([%w_]+)") do
	gadgetKinds[kind] = true
end

testkit.group("Gadgets data")

test("the server handles at least one Kind", function()
	expect.truthy(next(gadgetKinds), "function handlers.X in server/Gadgets.luau")
end)

for id, gadget in Gadgets do
	test(id, function()
		expect.truthy(string.match(id, "^[%w_]+$"), `{id}: ids are one word (letters, digits, _)`)
		expect.type(gadget.DisplayName, "string", `{id}.DisplayName`)
		expect.type(gadget.Description, "string", `{id}.Description`)
		expect.type(gadget.Order, "number", `{id}.Order`)
		expect.truthy(Rarities[gadget.Rarity], `{id}.Rarity "{gadget.Rarity}" is a tier in Rarities.luau`)
		expect.truthy(gadgetKinds[gadget.Kind], `{id}.Kind "{gadget.Kind}" is handled in server/Gadgets.luau`)
		expect.positive(Rules.priceOf(gadget), `{id} price`)
		expect.type(gadget.Cooldown, "number", `{id}.Cooldown`)
		expect.truthy(gadget.Cooldown >= 0, `{id}.Cooldown >= 0`)
		if gadget.Sound ~= nil then
			expect.truthy(Sounds[gadget.Sound], `{id}.Sound "{tostring(gadget.Sound)}" is in Sounds.luau`)
		end
		if gadget.MaxFuel ~= nil then
			expect.positive(gadget.MaxFuel, `{id}.MaxFuel`)
			expect.positive(gadget.FuelRegen, `{id}.FuelRegen`)
		end
		local kind = gadget.Kind
		if kind == "Heal" then
			expect.positive(gadget.Range, `{id}.Range`)
			expect.positive(gadget.HealPerSecond, `{id}.HealPerSecond`)
			expect.positive(gadget.SelfHealPerSecond, `{id}.SelfHealPerSecond`)
			expect.positive(gadget.MaxFuel, `{id}.MaxFuel (Heal is paid from fuel)`)
		elseif kind == "Dash" then
			expect.positive(gadget.Speed, `{id}.Speed`)
			expect.positive(gadget.Duration, `{id}.Duration`)
			expect.positive(gadget.Cooldown, `{id}.Cooldown`)
		elseif kind == "Jump" then
			expect.positive(gadget.Boost, `{id}.Boost`)
			expect.positive(gadget.MaxFuel, `{id}.MaxFuel`)
			expect.positive(gadget.FuelCost, `{id}.FuelCost`)
			expect.truthy(gadget.FuelCost <= gadget.MaxFuel, `{id}: a full tank pays for at least one use`)
		elseif kind == "Flash" then
			expect.positive(gadget.Range, `{id}.Range`)
			expect.positive(gadget.BlindTime, `{id}.BlindTime`)
			expect.positive(gadget.Cooldown, `{id}.Cooldown`)
		elseif kind == "Decoy" then
			expect.positive(gadget.Health, `{id}.Health`)
			expect.positive(gadget.Lifetime, `{id}.Lifetime`)
			expect.type(gadget.WalkSpeed, "number", `{id}.WalkSpeed`)
			expect.positive(gadget.Cooldown, `{id}.Cooldown`)
		elseif kind == "FakeDeath" then
			expect.positive(gadget.Health, `{id}.Health`)
			expect.positive(gadget.HideTime, `{id}.HideTime`)
		elseif kind == "Wall" then
			expect.positive(gadget.Width, `{id}.Width`)
			expect.positive(gadget.Height, `{id}.Height`)
			expect.positive(gadget.Lifetime, `{id}.Lifetime`)
			expect.type(gadget.Color, "Color3", `{id}.Color`)
			expect.positive(gadget.Cooldown, `{id}.Cooldown`)
		end
	end)
end

test("no two gadgets share a shop Order", function()
	local seen = {}
	for id, gadget in Gadgets do
		expect.falsy(seen[gadget.Order], `{id} and {seen[gadget.Order]} both have Order {gadget.Order}`)
		seen[gadget.Order] = id
	end
end)

-- Any gadget id, for the save and shop tests.
local function someGadget(): (string, number)
	for id, gadget in Gadgets do
		return id, Rules.priceOf(gadget)
	end
	error("Gadgets.luau is empty")
end

testkit.group("gadget saving")

test("new players own no gadget and have none equipped", function()
	local data = Rules.defaultData()
	expect.equal(data.OwnedGadgets, {})
	expect.equal(data.EquippedGadget, "")
end)

test("keeps owned and equipped gadgets", function()
	local id = someGadget()
	local data = Rules.sanitize({ OwnedGadgets = { [id] = true }, EquippedGadget = id })
	expect.truthy(data.OwnedGadgets[id], `OwnedGadgets["{id}"]`)
	expect.equal(data.EquippedGadget, id)
end)

test("drops removed gadgets and values not exactly true", function()
	local id = someGadget()
	local data = Rules.sanitize({ OwnedGadgets = { ["Old Gadget"] = true, [id] = 1 } })
	expect.equal(data.OwnedGadgets, {})
end)

test("can't equip a gadget you don't own", function()
	local id = someGadget()
	expect.equal(Rules.sanitize({ OwnedGadgets = {}, EquippedGadget = id }).EquippedGadget, "")
	expect.equal(Rules.sanitize({ EquippedGadget = 5 }).EquippedGadget, "")
end)

test("old saves without gadget fields still load", function()
	local data = Rules.sanitize({ Points = 10, Owned = {}, Equipped = "Blaster", Wins = 1 })
	expect.equal(data.OwnedGadgets, {})
	expect.equal(data.EquippedGadget, "")
	expect.equal(data.Points, 10)
end)

testkit.group("checkGadgetPurchase")

test("rejects ids that aren't gadgets", function()
	local data = Rules.defaultData()
	data.Points = 1e6
	expect.falsy(Rules.checkGadgetPurchase(data, nil), "nil")
	for _, id in { 42, {}, "Nope", "", "Blaster" } do
		local ok, message = Rules.checkGadgetPurchase(data, id)
		expect.falsy(ok, tostring(id))
		expect.equal(message, "That gadget doesn't exist.")
	end
end)

test("can't buy one you own, or without enough points", function()
	local id, price = someGadget()
	local data = Rules.defaultData()
	data.Points = price - 1
	local ok, message = Rules.checkGadgetPurchase(data, id)
	expect.falsy(ok)
	expect.equal(message, "You need 1 more points.")
	data.Points = 1e6
	data.OwnedGadgets[id] = true
	ok, message = Rules.checkGadgetPurchase(data, id)
	expect.falsy(ok)
	expect.equal(message, "You already own that.")
end)

test("can buy with exactly enough points, and checking spends nothing", function()
	local id, price = someGadget()
	local data = Rules.defaultData()
	data.Points = price
	expect.truthy(Rules.checkGadgetPurchase(data, id))
	expect.equal(data.Points, price)
	expect.falsy(data.OwnedGadgets[id])
end)

testkit.group("fuel")

test("regenFuel recharges and stops at the max", function()
	expect.equal(Rules.regenFuel(10, 100, 5, 2), 20)
	expect.equal(Rules.regenFuel(90, 100, 5, 10), 100)
end)

test("regenFuel ignores bad time and keeps fuel in range", function()
	expect.equal(Rules.regenFuel(10, 100, 5, -3), 10, "negative time")
	expect.equal(Rules.regenFuel(10, 100, 5, 0 / 0), 10, "NaN time")
	expect.equal(Rules.regenFuel(150, 100, 5, 0), 100, "over the max")
end)

test("spendFuel only spends what's there", function()
	local ok, left = Rules.spendFuel(50, 34)
	expect.truthy(ok)
	expect.equal(left, 16)
	ok, left = Rules.spendFuel(16, 34)
	expect.falsy(ok)
	expect.equal(left, 16)
end)

testkit.group("flatDirection")

test("flattens and normalises a direction", function()
	local d = Rules.flatDirection(Vector3.new(3, 50, 4))
	expect.truthy(d, "a direction")
	expect.equal(d.Y, 0, "Y")
	expect.truthy(math.abs(d.Magnitude - 1) < 1e-6, "unit length")
end)

test("rejects junk and straight up/down", function()
	expect.equal(Rules.flatDirection(nil), nil, "nil")
	expect.equal(Rules.flatDirection("north"), nil, "string")
	expect.equal(Rules.flatDirection(Vector3.new(0 / 0, 0, 1)), nil, "NaN")
	expect.equal(Rules.flatDirection(Vector3.new(0, 1, 0)), nil, "straight up")
	expect.equal(Rules.flatDirection(Vector3.new(math.huge, 0, 0)), nil, "infinite")
end)

testkit.group("flash and fake death")

test("the boss can't be blinded again while blinded or immune", function()
	expect.truthy(Rules.canBlind(10, 0, 0), "fresh")
	expect.falsy(Rules.canBlind(10, 11, 0), "still blinded")
	expect.falsy(Rules.canBlind(10, 9, 15), "immune")
	expect.truthy(Rules.canBlind(16, 9, 15), "immunity over")
end)

test("fake death only saves a lethal hit, once", function()
	expect.truthy(Rules.fakeDeathSaves(30, 30, true), "exactly lethal")
	expect.truthy(Rules.fakeDeathSaves(30, 500, true), "overkill")
	expect.falsy(Rules.fakeDeathSaves(30, 29, true), "not lethal")
	expect.falsy(Rules.fakeDeathSaves(30, 500, false), "already used")
	expect.falsy(Rules.fakeDeathSaves(0, 10, true), "already dead")
end)
