-- Arena hazards: dangers that hurt fighters AND the boss.
--
-- Turn them on for an arena by giving its Model (in ServerStorage.Arenas) a
-- string attribute "Hazards" listing hazard names, separated by commas:
--   Hazards = "LavaVent"            or   "Icicles, LavaVent"
-- Arenas without the attribute have no hazards.
--
-- Every Interval seconds (during a fight) each listed hazard strikes Count
-- times, near random players: a warning circle shows for Warning seconds,
-- then everyone inside Radius takes Damage (the boss takes BossDamage,
-- since it has far more health).
--
-- Kind:
--   "Eruption"  bursts up from the ground and throws people upward (Lift).
--   "Falling"   a block drops from above and shatters on landing.

return {
	LavaVent = {
		Kind = "Eruption",
		Interval = 9,
		Count = 4,
		Warning = 1.6,
		Radius = 7,
		Damage = 25,
		BossDamage = 120,
		Lift = 60,
		Spread = 30, -- studs from the chosen player
		Color = Color3.fromRGB(255, 110, 30),
		Sound = "Explosion",
	},
	Icicles = {
		Kind = "Falling",
		Interval = 7,
		Count = 6,
		Warning = 1.4,
		Radius = 5,
		Damage = 20,
		BossDamage = 100,
		Spread = 25,
		Color = Color3.fromRGB(170, 220, 255),
		Sound = "Slam",
	},
}
