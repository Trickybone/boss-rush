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
local MeleeAnimations = game.load("Shared/MeleeAnimations")
local MeleeRules = game.load("Shared/MeleeRules")

-- Ability Kinds the server knows: every `function handlers.X` in
-- BossAbilities.luau. Read from the source, so a new Kind is picked up
-- without changing this test.
local abilityKinds = {}
for kind in string.gmatch(game.readSource("server/BossAbilities.luau"), "function handlers%.([%w_]+)") do
	abilityKinds[kind] = true
end

-- Weapon Kinds that Combat.luau handles.
local WEAPON_KINDS = { Hitscan = true, Heal = true, Projectile = true, MeleeCombo = true }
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

-- A melee weapon's combo: every step has sensible numbers, and the last
-- (the finisher) hits harder than the first.
local function checkMelee(name: string, weapon: any)
	expect.falsy(weapon.DropOnly, `{name} (melee) is bought in the shop`)
	expect.type(weapon.Combo, "table", `{name}.Combo`)
	expect.truthy(#weapon.Combo >= 2, `{name}.Combo has at least 2 steps`)
	expect.positive(weapon.ComboReset, `{name}.ComboReset`)
	expect.type(weapon.SlashColor, "Color3", `{name}.SlashColor`)
	for i, step in weapon.Combo do
		local where = `{name}.Combo[{i}]`
		for _, field in { "Damage", "Reach", "Arc", "WindUp", "Active", "Recovery", "Cooldown" } do
			expect.positive(step[field], `{where}.{field}`)
		end
		expect.truthy(step.Arc <= 360, `{where}.Arc is at most 360`)
		expect.truthy(step.Reach <= 20, `{where}.Reach is at most 20 studs (melee, not a gun)`)
		expect.truthy(step.Cooldown >= step.WindUp + step.Active + step.Recovery - 1e-9,
			`{where}.Cooldown covers WindUp + Active + Recovery`)
		expect.truthy((step.Lunge or 0) * step.Active <= MeleeRules.MAX_LUNGE_DISTANCE + 1e-9,
			`{where} lunge (Lunge * Active) is at most {MeleeRules.MAX_LUNGE_DISTANCE} studs`)
		for _, field in { "Knockback", "Lunge" } do
			local value = step[field] or 0
			expect.truthy(type(value) == "number" and value >= 0 and value <= 60, `{where}.{field} is 0 to 60`)
		end
	end
	local first, last = weapon.Combo[1], weapon.Combo[#weapon.Combo]
	expect.truthy(last.Damage > first.Damage, `{name}'s finisher hits harder than its first step`)
	local ids = MeleeAnimations.Ids[name]
	expect.type(ids, "table", `MeleeAnimations.Ids["{name}"]`)
	expect.equal(#ids, #weapon.Combo, `MeleeAnimations.Ids["{name}"] has one slot per combo step`)
	for i, id in ids do
		expect.type(id, "string", `MeleeAnimations.Ids["{name}"][{i}]`)
	end
end

for name, weapon in Weapons do
	test(name, function()
		expect.truthy(Rarities[weapon.Rarity], `{name}.Rarity "{weapon.Rarity}" is a tier in Rarities.luau`)
		expect.truthy(WEAPON_KINDS[weapon.Kind], `{name}.Kind "{weapon.Kind}" is Hitscan, Heal, Projectile or MeleeCombo`)
		expect.type(weapon.Order, "number", `{name}.Order`)
		expect.type(weapon.Description, "string", `{name}.Description`)
		if name ~= Config.StarterWeapon then
			expect.positive(Rules.priceOf(weapon), `{name} price`)
		end
		if weapon.Kind == "MeleeCombo" then
			checkMelee(name, weapon)
			return
		end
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

-- Round features ------------------------------------------------------------

local Callouts = game.load("Shared/Callouts")
local Hazards = game.load("Shared/Hazards")
local SupplyDrops = game.load("Shared/SupplyDrops")

-- Hazard Kinds the server knows: every `function kinds.X` in Hazards.luau.
local hazardKinds = {}
for kind in string.gmatch(game.readSource("server/Hazards.luau"), "function kinds%.([%w_]+)") do
	hazardKinds[kind] = true
end

testkit.group("Round config")

test("round feature settings are positive numbers", function()
	for key, value in Config.Rounds do
		if typeof(value) ~= "boolean" then
			expect.positive(value, `Config.Rounds.{key}`)
		end
	end
	expect.type(Config.BossQueue, "boolean", "Config.BossQueue")
	expect.positive(Config.BossQueuePerRound, "Config.BossQueuePerRound")
	expect.truthy(Config.Rounds.ReviveHealth <= 1, "ReviveHealth is a share of max health (at most 1)")
end)

test("the boss queue is off by default (random boss is the owner's rule)", function()
	expect.equal(Config.BossQueue, false, "Config.BossQueue")
end)

testkit.group("Callouts")

test("1 to 8 messages, each with text", function()
	expect.truthy(#Callouts >= 1 and #Callouts <= 8, "between 1 and 8 callouts")
	for i, callout in Callouts do
		expect.type(callout.Text, "string", `Callouts[{i}].Text`)
		if callout.Color ~= nil then
			expect.type(callout.Color, "Color3", `Callouts[{i}].Color`)
		end
	end
end)

testkit.group("Hazards")

test("found the hazard Kinds in Hazards.luau", function()
	expect.truthy(next(hazardKinds) ~= nil, "at least one `function kinds.X`")
end)

test("every hazard has a known Kind and sensible numbers", function()
	for name, hazard in Hazards do
		expect.truthy(hazardKinds[hazard.Kind], `Hazards.{name}.Kind "{hazard.Kind}" is handled`)
		for _, key in { "Interval", "Warning", "Radius", "Damage" } do
			expect.positive(hazard[key], `Hazards.{name}.{key}`)
		end
		expect.type(hazard.Color, "Color3", `Hazards.{name}.Color`)
		expect.truthy(not string.find(name, ","), `Hazards.{name} has no comma (the attribute list uses commas)`)
		if hazard.Sound then
			expect.truthy(Sounds[hazard.Sound], `Hazards.{name}.Sound "{hazard.Sound}" is in Sounds.luau`)
		end
	end
end)

testkit.group("SupplyDrops")

test("every item has a name, a weight and does something", function()
	expect.truthy(#SupplyDrops > 0, "at least one item")
	for i, item in SupplyDrops do
		expect.type(item.Name, "string", `SupplyDrops[{i}].Name`)
		expect.positive(item.Weight, `SupplyDrops[{i}].Weight`)
		expect.truthy(item.Heal or item.Damage or item.Speed or item.Weapon, `SupplyDrops[{i}] heals, boosts or gives a weapon`)
		if item.Weapon then
			expect.truthy(Weapons[item.Weapon], `SupplyDrops[{i}].Weapon "{item.Weapon}" is in Weapons.luau`)
			expect.truthy(Weapons[item.Weapon].DropOnly, `SupplyDrops[{i}].Weapon "{item.Weapon}" is DropOnly`)
		end
		if item.Damage or item.Speed then
			expect.positive(item.Duration, `SupplyDrops[{i}].Duration`)
		end
	end
end)
