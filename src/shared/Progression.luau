-- Progression tuning: levels, level rewards, skills, weapon bonus stats,
-- boss mastery and the daily login reward. Data only; the maths that uses
-- it is in ProgressionRules.luau (tested in tests/progression.spec.luau).
--
-- Weapon bonus sizes per rarity are in Rarities.luau (BonusMin/BonusMax).
-- Boss mastery titles are in each boss file (Mastery = { ... }).

return {
	-- Levels ---------------------------------------------------------------
	-- EXP earned in a round = the points earned that round × ExpPerPoint.
	ExpPerPoint = 1,
	-- EXP to go from level N to N+1 = ExpBase + ExpGrowth × (N - 1).
	-- So level 2 takes 100 EXP, level 3 another 150, level 4 another 200...
	ExpBase = 100,
	ExpGrowth = 50,
	MaxLevel = 100,

	-- What you get on reaching a level. Points are added once, when you
	-- level up; a Title can then be picked on the profile panel.
	LevelRewards = {
		[2] = { Points = 100 },
		[3] = { Points = 150 },
		[5] = { Points = 250, Title = "Rookie" },
		[10] = { Points = 500, Title = "Veteran" },
		[15] = { Points = 750 },
		[20] = { Points = 1000, Title = "Elite" },
		[30] = { Points = 1500, Title = "Champion" },
		[50] = { Points = 3000, Title = "Living Legend" },
	},

	-- Skills -------------------------------------------------------------
	-- Each skill levels up from use, up to MaxLevel. Every level adds Step
	-- (0.04 = +4%). Level N needs UsesPerLevel × (1 + 2 + ... + N) uses in
	-- total, so each level takes a bit longer than the last.
	-- Order = position on the profile panel.
	Skills = {
		MoveSpeed = {
			Name = "Move Speed",
			Description = "Walk faster in rounds.",
			Uses = "studs walked in rounds",
			Order = 1,
			Step = 0.03, -- +3% walk speed per level (up to +15%)
			MaxLevel = 5,
			UsesPerLevel = 2000,
		},
		Regen = {
			Name = "Health Regen",
			Description = "Heal slowly after a few seconds without being hurt.",
			Uses = "damage taken in rounds",
			Order = 2,
			-- Max health healed per second, per level: 0.5% (up to 2.5%/s).
			-- The boss gets BossFactor of it, since its health is huge.
			Step = 0.005,
			MaxLevel = 5,
			UsesPerLevel = 300,
			Delay = 5, -- seconds without damage before healing starts
			BossFactor = 0.25,
		},
		FireRate = {
			Name = "Fire Rate",
			Description = "Shoot faster with every weapon.",
			Uses = "shots fired in rounds",
			Order = 3,
			Step = 0.04, -- +4% shots per second per level (up to +20%)
			MaxLevel = 5,
			UsesPerLevel = 250,
		},
		Reload = {
			Name = "Reload",
			Description = "Boss abilities (Q/E/R) recharge faster.",
			Uses = "boss abilities used",
			Order = 4,
			Step = 0.05, -- 5% shorter ability cooldowns per level (up to 25%)
			MaxLevel = 5,
			UsesPerLevel = 12,
		},
		Melee = {
			Name = "Melee Damage",
			Description = "Boss close-range hits (melee attack, Slam, Charge) hurt more.",
			Uses = "boss melee attacks",
			Order = 5,
			Step = 0.05, -- +5% damage per level (up to +25%)
			MaxLevel = 5,
			UsesPerLevel = 30,
		},
	},
	-- The most uses one skill can gain in one round, so leaving a macro
	-- running can't max a skill in one sitting.
	MaxSkillUsesPerRound = {
		MoveSpeed = 4000,
		Regen = 600,
		FireRate = 500,
		Reload = 25,
		Melee = 60,
	},

	-- Weapon bonus stats ------------------------------------------------------
	-- When you buy a weapon, it rolls one of these at random (the starter
	-- weapon rolls on your first visit). Size depends on the weapon's
	-- rarity (Rarities.luau). OnlyFor = only weapons of that Kind roll it.
	BonusStats = {
		Damage = { Name = "Damage" },
		FireRate = { Name = "Fire rate" },
		Range = { Name = "Range" },
		Heal = { Name = "Healing", OnlyFor = "Heal" },
	},

	-- Boss mastery --------------------------------------------------------------
	-- Bosses without their own Mastery list (in their boss file) use this:
	-- `{boss}` is replaced by the boss's name without "The ".
	DefaultMastery = {
		{ Wins = 3, Title = "{boss} Apprentice" },
		{ Wins = 10, Title = "{boss} Master" },
	},

	-- Daily login reward ------------------------------------------------------
	-- Points for the 1st, 2nd, 3rd... day in a row you play. After the last
	-- one, every day pays the last amount. Missing a day starts over at 1.
	-- Days are counted in UTC (the same for every server).
	DailyRewards = { 50, 75, 100, 125, 150, 200, 300 },
}
