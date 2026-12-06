-- Cosmetics: looks you buy with points in the shop's Cosmetics tab.
-- They only change how things look and sound, never damage, health,
-- speed or anything else that affects the fight.
--
-- Each entry's key is its id (saved in the DataStore, so don't rename an
-- id once the game is published: players who bought it would lose it).
--
-- Fields every cosmetic has:
--   Category     "WeaponSkin", "Trail", "BossSkin" or "KillEffect"
--   DisplayName  shown in the shop
--   Description  one short line, shown in the shop
--   Price        points it costs
--   Order        position in the shop (lowest first)
--   Color        main colour (also the swatch in the shop)
--
-- Per category:
--   WeaponSkin  recolours your shots (tracers and rockets) and the
--               Skinnable parts of your gun model: Color and
--               Material. Only solid, easy-to-see materials (Neon,
--               SmoothPlastic, Foil, Metal): a see-through shot would be
--               harder for the boss to dodge, which would be an advantage.
--   Trail       a streak behind you while you move: Color (start) and
--               Color2 (end), Width (studs), Lifetime (seconds).
--   BossSkin    recolours one boss when you're picked as it: Boss (the
--               boss's file name in Shared/Bosses), Color (glow) and
--               BodyColor (your body parts).
--   KillEffect  a burst and a sound where your final hit lands: Color,
--               Size (studs) and Sound (a name from Sounds.luau, so only
--               licensed audio is ever used).
--
-- You can equip one cosmetic per slot: one weapon skin, one trail, one
-- kill effect, and one skin for each boss.

local Cosmetics = {
	-- Weapon skins ---------------------------------------------------------
	EmberRounds = {
		Category = "WeaponSkin",
		DisplayName = "Ember Rounds",
		Description = "Shots glow a hot orange.",
		Price = 300,
		Order = 1,
		Color = Color3.fromRGB(255, 110, 30),
		Material = Enum.Material.Neon,
	},
	FrostRounds = {
		Category = "WeaponSkin",
		DisplayName = "Frost Rounds",
		Description = "Icy blue, shiny shots.",
		Price = 500,
		Order = 2,
		Color = Color3.fromRGB(140, 210, 255),
		Material = Enum.Material.Foil,
	},
	PhantomRounds = {
		Category = "WeaponSkin",
		DisplayName = "Phantom Rounds",
		Description = "Bright violet shots.",
		Price = 900,
		Order = 3,
		Color = Color3.fromRGB(170, 90, 255),
		Material = Enum.Material.Neon,
	},

	-- Trails ---------------------------------------------------------------
	SparkTrail = {
		Category = "Trail",
		DisplayName = "Spark Trail",
		Description = "A short golden streak.",
		Price = 250,
		Order = 10,
		Color = Color3.fromRGB(255, 210, 60),
		Color2 = Color3.fromRGB(255, 120, 20),
		Width = 1.5,
		Lifetime = 0.4,
	},
	MintTrail = {
		Category = "Trail",
		DisplayName = "Mint Breeze",
		Description = "A cool green ribbon.",
		Price = 450,
		Order = 11,
		Color = Color3.fromRGB(90, 255, 170),
		Color2 = Color3.fromRGB(40, 140, 255),
		Width = 2,
		Lifetime = 0.6,
	},
	StarlightTrail = {
		Category = "Trail",
		DisplayName = "Starlight",
		Description = "A long pink-to-white comet tail.",
		Price = 1000,
		Order = 12,
		Color = Color3.fromRGB(255, 120, 220),
		Color2 = Color3.fromRGB(255, 255, 255),
		Width = 2.5,
		Lifetime = 0.9,
	},

	-- Boss skins (one or more per boss) ------------------------------------
	BruteMolten = {
		Category = "BossSkin",
		Boss = "Brute",
		DisplayName = "Molten Brute",
		Description = "The Brute, glowing like lava.",
		Price = 600,
		Order = 20,
		Color = Color3.fromRGB(255, 120, 0),
		BodyColor = Color3.fromRGB(60, 30, 20),
	},
	WarlockVoid = {
		Category = "BossSkin",
		Boss = "Warlock",
		DisplayName = "Void Warlock",
		Description = "The Warlock, wrapped in deep violet.",
		Price = 600,
		Order = 21,
		Color = Color3.fromRGB(120, 40, 255),
		BodyColor = Color3.fromRGB(25, 20, 40),
	},
	SummonerVerdant = {
		Category = "BossSkin",
		Boss = "Summoner",
		DisplayName = "Verdant Summoner",
		Description = "The Summoner, in moss green.",
		Price = 600,
		Order = 22,
		Color = Color3.fromRGB(80, 220, 90),
		BodyColor = Color3.fromRGB(30, 60, 30),
	},

	-- Kill effects ---------------------------------------------------------
	SparkPop = {
		Category = "KillEffect",
		DisplayName = "Spark Pop",
		Description = "A bright zap where the final hit lands.",
		Price = 350,
		Order = 30,
		Color = Color3.fromRGB(120, 220, 255),
		Size = 6,
		Sound = "KillSpark",
	},
	Inferno = {
		Category = "KillEffect",
		DisplayName = "Inferno",
		Description = "A fiery whoosh and burst.",
		Price = 700,
		Order = 31,
		Color = Color3.fromRGB(255, 90, 20),
		Size = 9,
		Sound = "KillInferno",
	},
	Supernova = {
		Category = "KillEffect",
		DisplayName = "Supernova",
		Description = "A huge spacey blast.",
		Price = 1500,
		Order = 32,
		Color = Color3.fromRGB(255, 240, 150),
		Size = 14,
		Sound = "KillSupernova",
	},
}

return Cosmetics
