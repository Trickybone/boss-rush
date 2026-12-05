-- Checks the data files in src/shared: every weapon, rarity, boss and
-- sound has the fields the scripts expect. Catches typos (a misspelled
-- Rarity or ability Kind) before a playtest does.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Config = game.load("Shared/Config")
local Weapons = game.load("Shared/Weapons")
local Rarities = game.load("Shared/Rarities")
local Sounds = game.load("Shared/Sounds")
local Rules = game.load("Shared/Rules")
local Bosses = game.loadFolder("Shared/Bosses")

-- Ability Kinds the server knows: every `function handlers.X` in
-- BossAbilities.luau. Read from the source, so a new Kind is picked up
-- without changing this test.
local abilityKinds = {}
for kind in string.gmatch(game.readSource("server/BossAbilities.luau"), "function handlers%.([%w_]+)") do
	abilityKinds[kind] = true
end

-- Weapon Kinds that Combat.luau handles.
local WEAPON_KINDS = { Hitscan = true, Heal = true, Projectile = true }
-- Boss main attack Kinds that Combat.luau handles.
local ATTACK_KINDS = { Melee = true, Hitscan = true, Projectile = true }

testkit.group("Config")

test("the starter weapon exists", function()
	expect.truthy(Weapons[Config.StarterWeapon], `Weapons["{Config.StarterWeapon}"]`)
end)

test("point rules are numbers, none negative", function()
	for _, key in { "PerDamage", "PerHeal", "BossKillBonus", "FighterKillBonus", "Participation", "WinBonus" } do
		local value = Config.Points[key]
		expect.type(value, "number", `Config.Points.{key}`)
		expect.truthy(value >= 0, `Config.Points.{key} >= 0`)
	end
end)

test("there's room for a boss and a fighter", function()
	expect.truthy(Config.MinPlayers >= 2, "Config.MinPlayers >= 2")
end)

testkit.group("Rarities")

test("Order lists every tier, each with a price and color", function()
	local listed = {}
	for _, tier in Rarities.Order do
		listed[tier] = true
		expect.type(Rarities[tier], "table", `Rarities.{tier}`)
		expect.type(Rarities[tier].Price, "number", `Rarities.{tier}.Price`)
		expect.type(Rarities[tier].Color, "Color3", `Rarities.{tier}.Color`)
	end
	for tier in Rarities do
		if tier ~= "Order" then
			expect.truthy(listed[tier], `"{tier}" is in Rarities.Order`)
		end
	end
end)

test("higher tiers cost more", function()
	for i = 2, #Rarities.Order do
		local lower, higher = Rarities.Order[i - 1], Rarities.Order[i]
		expect.truthy(Rarities[higher].Price > Rarities[lower].Price, `{higher} costs more than {lower}`)
	end
end)

testkit.group("Weapons")

for name, weapon in Weapons do
	test(name, function()
		expect.truthy(Rarities[weapon.Rarity], `{name}.Rarity "{weapon.Rarity}" is a tier in Rarities.luau`)
		expect.truthy(WEAPON_KINDS[weapon.Kind], `{name}.Kind "{weapon.Kind}" is Hitscan, Heal or Projectile`)
		expect.type(weapon.Order, "number", `{name}.Order`)
		expect.type(weapon.Description, "string", `{name}.Description`)
		expect.positive(weapon.Damage, `{name}.Damage`)
		expect.positive(weapon.Cooldown, `{name}.Cooldown`)
		expect.positive(weapon.Range, `{name}.Range`)
		if weapon.Kind == "Heal" then
			expect.positive(weapon.Heal, `{name}.Heal`)
		end
		if weapon.Kind == "Projectile" then
			expect.positive(weapon.Radius, `{name}.Radius`)
			expect.positive(weapon.Speed, `{name}.Speed`)
			expect.positive(weapon.Size, `{name}.Size`)
		end
		if weapon.Pellets ~= nil then
			expect.positive(weapon.Pellets, `{name}.Pellets`)
		end
		if name ~= Config.StarterWeapon then
			expect.positive(Rules.priceOf(weapon), `{name} price`)
		end
	end)
end

test("no two weapons share a shop Order", function()
	local seen = {}
	for name, weapon in Weapons do
		expect.falsy(seen[weapon.Order], `{name} and {seen[weapon.Order]} both have Order {weapon.Order}`)
		seen[weapon.Order] = name
	end
end)

testkit.group("Bosses")

test("there is at least one boss", function()
	expect.truthy(next(Bosses), "a module in src/shared/Bosses")
end)

-- A sound name an ability refers to must exist in Sounds.luau.
local function checkSound(name: any, what: string)
	if name ~= nil then
		expect.type(name, "string", what)
		expect.truthy(Sounds[name], `{what} "{name}" is in Sounds.luau`)
	end
end

for file, boss in Bosses do
	test(file, function()
		expect.type(boss.DisplayName, "string", `{file}.DisplayName`)
		-- One short line shown in the boss intro banner (client BossIntro.luau).
		expect.type(boss.Description, "string", `{file}.Description`)
		expect.truthy(string.match(boss.Description, "%S"), `{file}.Description is not empty`)
		expect.positive(boss.Scale, `{file}.Scale`)
		expect.positive(boss.BaseHealth, `{file}.BaseHealth`)
		expect.type(boss.HealthPerPlayer, "number", `{file}.HealthPerPlayer`)
		expect.positive(boss.WalkSpeed, `{file}.WalkSpeed`)
		expect.type(boss.Color, "Color3", `{file}.Color`)

		local attack = boss.Attack
		expect.type(attack, "table", `{file}.Attack`)
		expect.type(attack.Name, "string", `{file}.Attack.Name`)
		expect.type(attack.Tip, "string", `{file}.Attack.Tip`)
		expect.truthy(ATTACK_KINDS[attack.Kind], `{file}.Attack.Kind "{attack.Kind}" is Melee, Hitscan or Projectile`)
		expect.positive(attack.Damage, `{file}.Attack.Damage`)
		expect.positive(attack.Cooldown, `{file}.Attack.Cooldown`)
		if attack.Kind == "Melee" then
			expect.type(attack.Reach, "number", `{file}.Attack.Reach`)
			expect.positive(attack.Radius, `{file}.Attack.Radius`)
		end
		expect.falsy(Weapons[attack.Name], `{file}.Attack.Name "{attack.Name}" clashes with a fighter weapon`)

		expect.type(boss.Abilities, "table", `{file}.Abilities`)
		local names, keys = {}, {}
		for i, ability in boss.Abilities do
			local where = `{file}.Abilities[{i}]`
			expect.type(ability.Name, "string", `{where}.Name`)
			where = `{file} ability "{ability.Name}"`
			-- The cooldown is stored as the attribute "CD_<Name>", and attribute
			-- names may only use letters, digits and underscores (no spaces).
			expect.truthy(
				string.match(ability.Name, "^[%w_]+$") and #ability.Name <= 97,
				`{where}.Name only uses letters, digits and _ (it becomes the attribute "CD_{ability.Name}")`
			)
			expect.falsy(names[ability.Name], `{where}: Name used twice`)
			names[ability.Name] = true
			expect.type(ability.Key, "string", `{where}.Key`)
			expect.falsy(keys[ability.Key], `{where}: Key {ability.Key} used twice`)
			keys[ability.Key] = true
			expect.type(ability.Description, "string", `{where}.Description`)
			expect.truthy(abilityKinds[ability.Kind], `{where}.Kind "{ability.Kind}" is handled in BossAbilities.luau`)
			expect.type(ability.Cooldown, "number", `{where}.Cooldown`)
			checkSound(ability.CastSound, `{where}.CastSound`)
			checkSound(ability.ImpactSound, `{where}.ImpactSound`)
		end
	end)
end

testkit.group("Sounds")

for name, sound in Sounds do
	test(name, function()
		expect.type(sound.Id, "string", `{name}.Id`)
		expect.truthy(
			sound.Id == ""
				or string.match(sound.Id, "^rbxassetid://%d+$")
				or string.match(sound.Id, "^rbxasset://.+"), -- Roblox's built-in sounds
			`{name}.Id "{sound.Id}" is empty, rbxassetid://<number> or rbxasset://<path>`
		)
		if sound.Volume ~= nil then
			expect.type(sound.Volume, "number", `{name}.Volume`)
			expect.truthy(sound.Volume >= 0, `{name}.Volume >= 0`)
		end
	end)
end
