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
}

return WeaponVisuals
