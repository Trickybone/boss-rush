-- A boss definition. Every ModuleScript in this folder is a boss the round
-- manager can pick at random: copy this file to add another.
--
-- Ability Kinds available (see src/server/BossAbilities.luau):
--   Slam, Charge, Leap, Blink, Meteor, Summon
-- BusyTime = seconds the boss can't attack or use another ability after
-- using this one (defaults to WindUp).
-- Description = one short line about the boss, shown to everyone in the
-- intro banner at the start of the round (src/client/BossIntro.luau).

return {
	DisplayName = "The Brute",
	Description = "A hulking bruiser who crushes anyone who gets close.", -- one short line, shown in the round intro
	Scale = 2.0, -- character size multiplier
	BaseHealth = 400,
	HealthPerPlayer = 300, -- added for each fighter in the round
	WalkSpeed = 26,
	Color = Color3.fromRGB(200, 40, 40), -- highlight and effect color
	-- Boss mastery: titles unlocked by winning rounds as this boss
	-- (shown on the profile panel). Wins = wins needed.
	Mastery = {
		{ Wins = 1, Title = "Bruiser" },
		{ Wins = 5, Title = "Wall Breaker" },
		{ Wins = 15, Title = "Unstoppable" },
	},

	-- Main attack, used by clicking with the tool.
	Attack = {
		Name = "Smash", -- also the Tool's name
		Tip = "Click to smash players in front of you",
		Kind = "Melee",
		Damage = 40,
		Cooldown = 1.0,
		Reach = 8, -- how far in front of the boss the hit sphere sits
		Radius = 9, -- size of the hit sphere
	},

	Abilities = {
		{
			Name = "Slam",
			Key = "Q",
			Description = "Shockwave around you",
			Kind = "Slam",
			Cooldown = 8,
			WindUp = 0.6,
			Radius = 24,
			Damage = 30,
			Knockback = 70,
			Lift = 45,
		},
		{
			Name = "Charge",
			Key = "E",
			Description = "Dash toward your aim",
			Kind = "Charge",
			Cooldown = 10,
			WindUp = 0.35,
			BusyTime = 1.2, -- wind-up + dash
			Speed = 90,
			Duration = 0.85, -- 90 x 0.85 = about 76 studs
			Width = 8,
			Damage = 35,
			Knockback = 80,
			Lift = 30,
		},
		{
			Name = "Leap",
			Key = "R",
			Description = "Jump to your aim and crash down",
			Kind = "Leap",
			Cooldown = 14,
			BusyTime = 0.9,
			Range = 105,
			AirTime = 0.9,
			Radius = 18,
			Damage = 45,
			Knockback = 60,
			Lift = 40,
		},
	},
}
