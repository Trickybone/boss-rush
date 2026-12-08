-- How each ranged fighter weapon LOOKS when fired, keyed by the weapon's
-- name in Weapons.luau. Looks only: nothing here changes damage, range or
-- fire rate (the tests check there are no stat fields). The shot colour
-- stays in Weapons.luau (TracerColor / Color), and a weapon skin still
-- replaces it. Drawn on the server by WeaponFX.luau so everyone sees it.
-- A weapon with no entry here (and every boss attack) keeps the plain thin
-- tracer it always had.
--
-- Theme    the model's colours (also for whoever builds it; see
--          WEAPON_MODELS.md): Body = main colour, Trim = metal details,
--          Glow = glowing parts (keep it close to the shot colour in
--          Weapons.luau). The Aura uses Glow; flashes, impacts and trails
--          use the shot colour, so a weapon skin recolours them too.
-- Tracer   the shot line (Hitscan and Heal weapons):
--   Style      "Line"      a thin flash of light (the old look)
--              "Bolt"      a bright slug at the target end of a faint
--                          streak (a fast energy bolt)
--              "Beam"      a thick beam that fades and narrows
--              "Lightning" a jagged bolt in Segments pieces
--   Width      thickness in studs
--   Lifetime   seconds it stays
--   Length     (Bolt) slug length in studs
--   Segments   (Lightning) number of jagged pieces
--   Jitter     (Lightning) how far each bend strays, in studs
-- Muzzle   a flash at the barrel each shot: Size (studs), Light (light
--          range in studs, 0 = no light). Leave out for no flash.
-- Impact   a spark where a shot hits something: Size (studs).
-- Projectile  (Projectile weapons):
--   Shape      "Ball" (default) or "Rocket" (a stretched cylinder)
--   Trail      { Color2, Lifetime, Width }: a trail behind the shell that
--              fades from the shell's colour to Color2
--   Light      light range around the shell in studs (0 = none)
-- Aura     Mythic flair on the held model: { Light, Rate } = a glow of
--          Theme.Glow and that many sparkles per second around the
--          Handle. Only shows when the weapon has a model.

local WeaponVisuals = {
	-- Starter pistol, the representative weapon for the new look:
	-- a compact arcane flintlock (walnut grip, brass frame, amber rune
	-- crystal) that fires short amber bolts.
	Blaster = {
		Theme = {
			Body = Color3.fromRGB(92, 58, 36), -- dark walnut
			Trim = Color3.fromRGB(196, 150, 70), -- brass
			Glow = Color3.fromRGB(255, 190, 70), -- amber crystal
		},
		Tracer = { Style = "Bolt", Width = 0.3, Length = 3, Lifetime = 0.12 },
		Muzzle = { Size = 0.8, Light = 8 },
		Impact = { Size = 0.8 },
	},
	-- Hornet repeater: a compact twin-barrel gun with a spinning drum of
	-- magenta crystals. Thin needle shots and tiny flashes (it fires fast,
	-- so no flash light and no impact spark: fewer parts per second).
	SMG = {
		Theme = {
			Body = Color3.fromRGB(55, 58, 68), -- gunmetal
			Trim = Color3.fromRGB(110, 70, 45), -- leather wraps
			Glow = Color3.fromRGB(255, 110, 200), -- magenta crystals
		},
		Tracer = { Style = "Line", Width = 0.1, Lifetime = 0.05 },
		Muzzle = { Size = 0.5, Light = 0 },
	},
	-- Dragonmaw: a heavy shotgun whose muzzle is a dragon's open jaw.
	-- A big ember flash and short pellet streaks.
	Shotgun = {
		Theme = {
			Body = Color3.fromRGB(110, 70, 40), -- oak
			Trim = Color3.fromRGB(70, 70, 76), -- iron bands
			Glow = Color3.fromRGB(255, 180, 90), -- embers
		},
		Tracer = { Style = "Line", Width = 0.12, Lifetime = 0.07 },
		Muzzle = { Size = 1.6, Light = 12 },
		Impact = { Size = 0.5 },
	},
	-- Skyline: a long, slim lever-action rifle in polished silver with a
	-- sapphire inlay. Clean cyan bolts.
	Rifle = {
		Theme = {
			Body = Color3.fromRGB(190, 195, 205), -- polished silver
			Trim = Color3.fromRGB(40, 42, 50), -- dark steel
			Glow = Color3.fromRGB(120, 220, 255), -- sapphire
		},
		Tracer = { Style = "Bolt", Width = 0.22, Length = 5, Lifetime = 0.1 },
		Muzzle = { Size = 0.9, Light = 8 },
		Impact = { Size = 0.9 },
	},
	-- Sanctum wand: a white-and-jade healing emitter with a ring of leaf
	-- crystals at the tip. A soft green beam.
	["Medic Beam"] = {
		Theme = {
			Body = Color3.fromRGB(235, 240, 245), -- white porcelain
			Trim = Color3.fromRGB(60, 170, 110), -- jade
			Glow = Color3.fromRGB(90, 255, 120), -- healing light
		},
		Tracer = { Style = "Beam", Width = 0.35, Lifetime = 0.18 },
		Muzzle = { Size = 0.6, Light = 6 },
		Impact = { Size = 1.2 },
	},
	-- Crimson Longshot: a very long, finned black rifle with a red glass
	-- scope. A lingering red beam and a big spark.
	Sniper = {
		Theme = {
			Body = Color3.fromRGB(30, 30, 35), -- black steel
			Trim = Color3.fromRGB(150, 30, 40), -- crimson
			Glow = Color3.fromRGB(255, 80, 80), -- red glass
		},
		Tracer = { Style = "Beam", Width = 0.3, Lifetime = 0.35 },
		Muzzle = { Size = 1.4, Light = 14 },
		Impact = { Size = 2 },
	},
	-- Siege cannon: a bronze shoulder cannon with a carved beast head.
	-- Fires a finned shell with a fire-and-smoke trail.
	["Rocket Launcher"] = {
		Theme = {
			Body = Color3.fromRGB(150, 95, 50), -- bronze
			Trim = Color3.fromRGB(55, 55, 60), -- iron
			Glow = Color3.fromRGB(255, 110, 40), -- fire
		},
		Muzzle = { Size = 1.6, Light = 12 },
		Projectile = {
			Shape = "Rocket",
			Trail = { Color2 = Color3.fromRGB(90, 90, 90), Lifetime = 0.5, Width = 1 },
			Light = 10,
		},
	},

	-- Mythic (supply crates only): brighter shots plus an Aura.
	-- Obsidian arm-cannon with shards floating around a black-hole core.
	["Void Cannon"] = {
		Theme = {
			Body = Color3.fromRGB(20, 15, 30), -- obsidian
			Trim = Color3.fromRGB(90, 40, 160), -- violet
			Glow = Color3.fromRGB(150, 60, 255), -- void light
		},
		Muzzle = { Size = 2.2, Light = 16 },
		Projectile = {
			Shape = "Ball",
			Trail = { Color2 = Color3.fromRGB(10, 0, 20), Lifetime = 0.7, Width = 2.5 },
			Light = 18,
		},
		Aura = { Light = 8, Rate = 10 },
	},
	-- Thunder gun: storm-grey and gold with lightning prongs. Jagged
	-- lightning only: it fires very fast, so no muzzle flash (fewer parts
	-- per second; the Aura already makes it stand out).
	Stormbreaker = {
		Theme = {
			Body = Color3.fromRGB(55, 60, 75), -- storm grey
			Trim = Color3.fromRGB(230, 190, 60), -- gold
			Glow = Color3.fromRGB(180, 210, 255), -- lightning
		},
		Tracer = { Style = "Lightning", Width = 0.18, Lifetime = 0.07, Segments = 3, Jitter = 1.2 },
		Aura = { Light = 8, Rate = 12 },
	},
	-- Holy emitter: white and gold with floating shield-shaped wings.
	-- A wide golden beam.
	["Aegis Beam"] = {
		Theme = {
			Body = Color3.fromRGB(245, 240, 225), -- ivory
			Trim = Color3.fromRGB(220, 170, 50), -- gold
			Glow = Color3.fromRGB(255, 220, 120), -- holy light
		},
		Tracer = { Style = "Beam", Width = 0.55, Lifetime = 0.2 },
		Muzzle = { Size = 1, Light = 10 },
		Impact = { Size = 1.8 },
		Aura = { Light = 8, Rate = 8 },
	},
}

return WeaponVisuals
