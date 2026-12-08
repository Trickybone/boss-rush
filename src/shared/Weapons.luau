-- Fighter weapons, keyed by name (the name is also the Tool's name).
--
-- Kinds:
--   Hitscan    instant rays. Pellets = rays per shot, Spread = random
--              aim wobble in degrees.
--   Heal       like Hitscan, but heals teammates it hits (Heal) and does
--              Damage to the boss.
--   Projectile a flying ball that explodes (Radius) on impact.
--   MeleeCombo a close-range weapon swung with each click. It has no
--              Damage/Cooldown/Range of its own: see the Combo list below.
--
-- DropOnly = true: never shown in the shop and can't be bought or saved; the
-- weapon is only handed out by a supply crate (Shared/SupplyDrops.luau) and
-- lasts until the round ends.
--
-- Cooldown = seconds between shots (hold the mouse to keep firing).
-- Rarity must be one of the tiers in Rarities.luau, which also sets the
-- shop price (add Price = 123 to a weapon to override it). Order =
-- position in the shop.
--
-- MeleeCombo fields (all numbers are used by the server, none are hardcoded):
--   Combo       the steps, in order; clicking repeatedly walks through
--               them, and the last step is the heavy finisher. Per step:
--     Damage      damage to each enemy hit (once per swing)
--     Reach       studs in front of you the blade reaches
--     Arc         width of the swing in degrees (360 = all around)
--     WindUp      seconds from the click until the hit lands
--     Active      seconds the hit zone stays live after the wind-up
--     Recovery    seconds the swing animation takes to finish
--     Cooldown    seconds from this swing's start until the next may start
--                 (at least WindUp + Active + Recovery)
--     Knockback   push speed on a hit enemy (0 = none)
--     Lunge       forward dash speed (studs/s) during Active (0 = none);
--                 Lunge * Active must stay under MeleeRules.MAX_LUNGE_DISTANCE
--   ComboReset  seconds after the cooldown ends before the combo starts over
--   SlashColor  colour of the placeholder slash (a weapon skin overrides it)
-- Models and animations plug in later: see MeleeAnimations.luau.

local Weapons = {
	Blaster = {
		Rarity = "Common",
		Order = 1,
		Description = "Reliable all-rounder.",
		Kind = "Hitscan",
		Damage = 12,
		Cooldown = 0.25,
		Range = 300,
		TracerColor = Color3.fromRGB(255, 220, 80),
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
		TracerColor = Color3.fromRGB(255, 240, 160),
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
		TracerColor = Color3.fromRGB(120, 200, 255),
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

	-- Melee weapons -----------------------------------------------------------
	Runeblade = {
		Rarity = "Epic",
		Order = 8,
		Description = "Slow greatsword. Two wide swings, then a crushing finisher.",
		Kind = "MeleeCombo",
		ComboReset = 0.9,
		SlashColor = Color3.fromRGB(170, 90, 255),
		Combo = {
			{ Damage = 32, Reach = 9, Arc = 120, WindUp = 0.30, Active = 0.12, Recovery = 0.28, Cooldown = 0.70, Knockback = 20, Lunge = 25 },
			{ Damage = 34, Reach = 9, Arc = 140, WindUp = 0.30, Active = 0.12, Recovery = 0.30, Cooldown = 0.72, Knockback = 20, Lunge = 25 },
			{ Damage = 70, Reach = 11, Arc = 180, WindUp = 0.55, Active = 0.15, Recovery = 0.60, Cooldown = 1.30, Knockback = 45, Lunge = 26 },
		},
	},
	["Twin Fangs"] = {
		Rarity = "Rare",
		Order = 9,
		Description = "Fast daggers. Three quick stabs, then a lunging finisher.",
		Kind = "MeleeCombo",
		ComboReset = 0.6,
		SlashColor = Color3.fromRGB(120, 230, 200),
		Combo = {
			{ Damage = 11, Reach = 6, Arc = 90, WindUp = 0.08, Active = 0.08, Recovery = 0.10, Cooldown = 0.26, Knockback = 0, Lunge = 25 },
			{ Damage = 11, Reach = 6, Arc = 90, WindUp = 0.08, Active = 0.08, Recovery = 0.10, Cooldown = 0.26, Knockback = 0, Lunge = 25 },
			{ Damage = 11, Reach = 6, Arc = 90, WindUp = 0.08, Active = 0.08, Recovery = 0.10, Cooldown = 0.26, Knockback = 0, Lunge = 25 },
			{ Damage = 30, Reach = 7, Arc = 100, WindUp = 0.20, Active = 0.10, Recovery = 0.35, Cooldown = 0.65, Knockback = 15, Lunge = 40 },
		},
	},
	["Moonlit Katana"] = {
		Rarity = "Legendary",
		Order = 10,
		Description = "Balanced blade with long reach. Two slashes, then a piercing finisher.",
		Kind = "MeleeCombo",
		ComboReset = 0.7,
		SlashColor = Color3.fromRGB(190, 215, 255),
		Combo = {
			{ Damage = 22, Reach = 12, Arc = 90, WindUp = 0.15, Active = 0.10, Recovery = 0.20, Cooldown = 0.45, Knockback = 8, Lunge = 30 },
			{ Damage = 24, Reach = 12, Arc = 90, WindUp = 0.15, Active = 0.10, Recovery = 0.20, Cooldown = 0.45, Knockback = 8, Lunge = 30 },
			{ Damage = 55, Reach = 15, Arc = 70, WindUp = 0.30, Active = 0.12, Recovery = 0.40, Cooldown = 0.85, Knockback = 30, Lunge = 33 },
		},
	},
}

return Weapons
