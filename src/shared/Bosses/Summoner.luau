-- A boss that fights with an army: raises minions that chase fighters,
-- shoots bolts from range and blasts away anyone who gets too close.
-- See Brute.luau for what each field means.

return {
	DisplayName = "The Summoner",
	Description = "Raises an army of minions to hunt you down.",
	Scale = 1.6,
	BaseHealth = 320,
	HealthPerPlayer = 240,
	WalkSpeed = 23,
	Color = Color3.fromRGB(60, 200, 120),
	-- Boss mastery: titles unlocked by winning rounds as this boss
	-- (shown on the profile panel). Wins = wins needed.
	Mastery = {
		{ Wins = 1, Title = "Gravecaller" },
		{ Wins = 5, Title = "Lord of the Horde" },
		{ Wins = 15, Title = "Endless Legion" },
	},

	Attack = {
		Name = "Soul Bolt",
		Tip = "Click to fire a soul bolt",
		Kind = "Projectile",
		Damage = 16,
		Cooldown = 0.7,
		Speed = 100, -- studs per second
		Range = 280,
		Radius = 5, -- explosion size
		Size = 2, -- ball size
		Knockback = 15,
		Color = Color3.fromRGB(120, 255, 170),
	},

	Abilities = {
		{
			Name = "Raise",
			Key = "Q",
			Description = "Summon minions that hunt fighters",
			Kind = "Summon",
			CastSound = "NovaCharge", -- energy gathering while they rise
			Cooldown = 12,
			WindUp = 0.8, -- minions appear when the circles fill up
			Count = 3, -- minions per cast
			MaxAlive = 6, -- never more than this many at once
			Spread = 8, -- how far from the boss they appear
			Health = 60,
			WalkSpeed = 21, -- a normal fighter walks at 20
			Damage = 10, -- per hit
			AttackCooldown = 1.0, -- seconds between a minion's hits
			AttackRange = 5, -- how close a minion must be to hit
		},
		{
			Name = "Shadowstep", -- one word: it becomes the attribute CD_Shadowstep
			Key = "E",
			Description = "Teleport to your aim",
			Kind = "Blink",
			Cooldown = 8,
			Range = 56,
		},
		{
			Name = "Repel",
			Key = "R",
			Description = "Blast away everyone close to you",
			Kind = "Slam",
			ImpactSound = "Nova",
			Cooldown = 10,
			WindUp = 0.6,
			Radius = 16,
			Damage = 25,
			Knockback = 80,
			Lift = 40,
		},
	},
}
