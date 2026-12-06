-- What a supply crate can hold. One is picked at random, weighted by
-- Weight (a Weight 2 item is twice as likely as a Weight 1 item).
--
-- Heal:     health restored, as a share of max health (0.5 = half).
-- Damage:   damage multiplier while it lasts (1.3 = +30%).
-- Speed:    walk speed multiplier while it lasts.
-- Duration: seconds a Damage/Speed boost lasts.

return {
	{ Name = "Medkit", Weight = 3, Heal = 0.6, Color = Color3.fromRGB(90, 255, 120) },
	{ Name = "Overcharge", Weight = 2, Damage = 1.35, Duration = 20, Color = Color3.fromRGB(255, 150, 50) },
	{ Name = "Adrenaline", Weight = 2, Speed = 1.3, Duration = 20, Color = Color3.fromRGB(110, 200, 255) },
}
