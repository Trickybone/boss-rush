-- A ranged boss: throws fireballs and keeps its distance.
-- See Brute.luau for what each field means.

return {
	DisplayName = "The Warlock",
	Description = "Rains fire from afar and blinks out of reach.",
	Scale = 1.3,
	BaseHealth = 300,
	HealthPerPlayer = 220,
	WalkSpeed = 18,
	Color = Color3.fromRGB(140, 60, 220),
	-- Boss mastery: titles unlocked by winning rounds as this boss
	-- (shown on the profile panel). Wins = wins needed.
	Mastery = {
		{ Wins = 1, Title = "Spellslinger" },
		{ Wins = 5, Title = "Hexmaster" },
		{ Wins = 15, Title = "Archwarlock" },
	},

	Attack = {
		Name = "Fireball",
		Tip = "Click to throw a fireball",
		Kind = "Projectile",
		Damage = 22,
		Cooldown = 0.8,
		Speed = 90, -- studs per second
		Range = 250,
		Radius = 5, -- explosion size
		Size = 2.5, -- ball size
		Knockback = 25,
		Color = Color3.fromRGB(255, 120, 40),
	},

	Abilities = {
		{
			Name = "Nova",
			Key = "Q",
			Description = "Blast away everyone close to you",
			Kind = "Slam",
			CastSound = "NovaCharge", -- energy gathering before the blast
			ImpactSound = "Nova", -- spacey energy boom instead of a ground slam
			Cooldown = 9,
			WindUp = 0.7,
			Radius = 14,
			Damage = 30,
			Knockback = 90,
			Lift = 50,
		},
		{
			Name = "Blink",
			Key = "E",
			Description = "Teleport to your aim",
			Kind = "Blink",
			Cooldown = 7,
			Range = 45,
		},
		{
			Name = "Meteor",
			Key = "R",
			Description = "Drop a meteor on your aim",
			Kind = "Meteor",
			Cooldown = 12,
			BusyTime = 0.3,
			Range = 150,
			Delay = 1.6,
			Radius = 12,
			Damage = 60,
			Knockback = 60,
			Lift = 50,
		},
	},
}
