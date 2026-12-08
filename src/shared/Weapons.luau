-- Fighter weapons, keyed by name (the name is also the Tool's name).
--
-- Kinds:
--   Hitscan    instant rays. Pellets = rays per shot, Spread = random
--              aim wobble in degrees.
--   Heal       like Hitscan, but heals teammates it hits (Heal) and does
--              Damage to the boss.
--   Projectile a flying ball that explodes (Radius) on impact.
--
-- DropOnly = true: never shown in the shop and can't be bought or saved; the
-- weapon is only handed out by a supply crate (Shared/SupplyDrops.luau) and
-- lasts until the round ends.
--
-- Cooldown = seconds between shots (hold the mouse to keep firing).
-- Rarity must be one of the tiers in Rarities.luau, which also sets the
-- shop price (add Price = 123 to a weapon to override it). Order =
-- position in the shop.

local Weapons = {
	Blaster = {
		Rarity = "Common",
		Order = 1,
		Description = "Reliable all-rounder.",
		Kind = "Hitscan",
		Damage = 12,
		Cooldown = 0.25,
		Range = 300,
		TracerColor = Color3.fromRGB(255, 190, 70), -- amber, like its rune crystal
	},
	SMG = {
		Rarity = "Common",
		Order = 2,
		Description = "Sprays bullets fast. Each one hits lightly.",
		Kind = "Hitscan",
		Damage = 6,
		Cooldown = 0.09,
		Range = 200,
		Spread = 3,
		TracerColor = Color3.fromRGB(255, 110, 200), -- magenta crystals
	},
	Shotgun = {
		Rarity = "Rare",
		Order = 3,
		Description = "Devastating up close, useless far away.",
		Kind = "Hitscan",
		Damage = 7,
		Pellets = 8,
		Spread = 7,
		Cooldown = 0.9,
		Range = 90,
		TracerColor = Color3.fromRGB(255, 180, 90),
	},
	Rifle = {
		Rarity = "Rare",
		Order = 4,
		Description = "Accurate and steady at any range.",
		Kind = "Hitscan",
		Damage = 20,
		Cooldown = 0.35,
		Range = 500,
		TracerColor = Color3.fromRGB(120, 220, 255),
	},
	["Medic Beam"] = {
		Rarity = "Epic",
		Order = 5,
		Description = "Heals teammates you hit. Barely scratches the boss.",
		Kind = "Heal",
		Heal = 8,
		Damage = 4,
		Cooldown = 0.2,
		Range = 120,
		TracerColor = Color3.fromRGB(90, 255, 120),
	},
	Sniper = {
		Rarity = "Epic",
		Order = 6,
		Description = "Huge damage per shot, slow to fire.",
		Kind = "Hitscan",
		Damage = 75,
		Cooldown = 1.6,
		Range = 1000,
		TracerColor = Color3.fromRGB(255, 80, 80),
	},
	["Rocket Launcher"] = {
		Rarity = "Legendary",
		Order = 7,
		Description = "Explosive rockets with splash damage.",
		Kind = "Projectile",
		Damage = 55,
		Radius = 10, -- explosion size
		Speed = 130,
		Range = 400,
		Size = 1.5,
		Knockback = 30,
		Cooldown = 1.8,
		Color = Color3.fromRGB(255, 110, 40),
	},

	-- Mythic: supply-crate only (see DropOnly above).
	["Void Cannon"] = {
		Rarity = "Mythic",
		DropOnly = true,
		Order = 100,
		Description = "A slow black-hole shell. Huge blast, huge knockback.",
		Kind = "Projectile",
		Damage = 120,
		Radius = 18,
		Speed = 70,
		Range = 400,
		Size = 3,
		Knockback = 70,
		Cooldown = 2.6,
		Color = Color3.fromRGB(150, 60, 255),
	},
	Stormbreaker = {
		Rarity = "Mythic",
		DropOnly = true,
		Order = 101,
		Description = "A storm of lightning bolts. Melts anything that stands still.",
		Kind = "Hitscan",
		Damage = 9,
		Cooldown = 0.06,
		Range = 260,
		Spread = 3,
		TracerColor = Color3.fromRGB(180, 210, 255), -- white-blue lightning
	},
	["Aegis Beam"] = {
		Rarity = "Mythic",
		DropOnly = true,
		Order = 102,
		Description = "Heals teammates a lot, and still bites the boss.",
		Kind = "Heal",
		Heal = 24,
		Damage = 14,
		Cooldown = 0.15,
		Range = 160,
		TracerColor = Color3.fromRGB(255, 220, 120),
	},
}

return Weapons
