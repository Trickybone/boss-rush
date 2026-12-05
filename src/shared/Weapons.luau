-- Fighter weapons, keyed by the Tool's name.
-- Kind "Hitscan": instant ray from the head toward where the player aimed.

local Weapons = {
	Blaster = {
		Kind = "Hitscan",
		Damage = 12,
		Cooldown = 0.25, -- seconds between shots (hold to auto-fire)
		Range = 300,
		TracerColor = Color3.fromRGB(255, 220, 80),
	},
}

return Weapons
