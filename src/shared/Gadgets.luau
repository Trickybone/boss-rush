-- Fighter gadgets for the Utility slot, keyed by id. The id is what gets
-- saved and sent between client and server, so keep it one word and never
-- rename one that's already in the game (players would lose it).
--
-- Gadgets are bought with points in the shop (Utility section) and one is
-- equipped at a time. Fighters use it with G (or the gadget button on a
-- touch screen). The boss never has a gadget.
--
-- Kinds (handled in src/server/Gadgets.luau):
--   Heal       hold to heal the teammate you aim at (within Range), or
--              yourself more slowly. HealPerSecond / SelfHealPerSecond,
--              paid from fuel (1 fuel = 1 health).
--   Dash       a fast ground dash the way you're moving (or facing).
--              Speed (studs/s) for Duration seconds.
--   Jump       a boosted jump: Boost = upward speed. Costs FuelCost fuel.
--   Flash      blinds the boss's screen for BlindTime seconds if it's
--              within Range and nothing blocks your view of it.
--   Decoy      a copy of you that walks forward and soaks up hits.
--              Health, Lifetime (s), WalkSpeed.
--   FakeDeath  passive: the first hit that would kill you each round
--              leaves you on Health instead, invisible-ish and unhurtable
--              for HideTime seconds. The kill feed shows you as killed.
--   Wall       a see-through barrier in front of you that stops boss shots
--              (not slams or blasts). Width, Height, Lifetime.
--
-- Shared fields:
--   DisplayName, Description (shop), Order (shop position), Rarity (color
--   stripe, and price unless Price is set), Price, Cooldown (seconds after
--   each use; 0 = only fuel limits it), Sound (optional, a Sounds.luau name).
--   Fuel gadgets: MaxFuel, FuelRegen (per second), FuelCost (per use).
--   Fuel refills at the start of every round.

local Gadgets = {
	Medkit = {
		DisplayName = "Medkit",
		Order = 1,
		Rarity = "Common",
		Price = 250,
		Description = "Hold to heal a nearby teammate, or yourself more slowly.",
		Kind = "Heal",
		Cooldown = 0,
		Range = 12,
		HealPerSecond = 20,
		SelfHealPerSecond = 8,
		MaxFuel = 120, -- health it can give before it needs to recharge
		FuelRegen = 2,
	},
	BlinkDevice = {
		DisplayName = "Blink Device",
		Order = 2,
		Rarity = "Rare",
		Price = 400,
		Description = "Dash a short way along the ground, the way you're moving.",
		Kind = "Dash",
		Sound = "Blink", -- from Sounds.luau, played where it's used
		Cooldown = 20,
		Speed = 110,
		Duration = 0.2, -- about 22 studs
	},
	JetBoots = {
		DisplayName = "Jet Boots",
		Order = 3,
		Rarity = "Rare",
		Price = 450,
		Description = "A boosted jump. Fuel recharges over time.",
		Kind = "Jump",
		Sound = "Leap", -- from Sounds.luau, played where it's used
		Cooldown = 0.6,
		Boost = 65,
		MaxFuel = 100,
		FuelCost = 34, -- three boosts on a full tank
		FuelRegen = 8,
	},
	FlashCamera = {
		DisplayName = "Flash Camera",
		Order = 4,
		Rarity = "Epic",
		Price = 800,
		Description = "Blinds the boss for a moment if it's close and in sight.",
		Kind = "Flash",
		Sound = "Blink", -- from Sounds.luau, played where it's used
		Cooldown = 30,
		Range = 60,
		BlindTime = 2,
	},
	Decoy = {
		DisplayName = "Decoy",
		Order = 5,
		Rarity = "Epic",
		Price = 700,
		Description = "A copy of you that walks forward and draws the boss's attention.",
		Kind = "Decoy",
		Cooldown = 25,
		Health = 80,
		Lifetime = 8,
		WalkSpeed = 18,
	},
	FakeDeath = {
		DisplayName = "Fake Death",
		Order = 6,
		Rarity = "Legendary",
		Price = 1200,
		Description = "Passive. Once per round, survive a hit that would kill you.",
		Kind = "FakeDeath",
		Cooldown = 0,
		Health = 25, -- health left after the fake death
		HideTime = 3, -- seconds faded out and unhurtable
	},
	ShieldWall = {
		DisplayName = "Shield Wall",
		Order = 7,
		Rarity = "Legendary",
		Price = 1000,
		Description = "A short-lived barrier that blocks the boss's shots.",
		Kind = "Wall",
		Sound = "Warning", -- from Sounds.luau, played where it's used
		Cooldown = 25,
		Width = 12,
		Height = 9,
		Lifetime = 5,
		Color = Color3.fromRGB(110, 200, 255),
	},
}

return Gadgets
