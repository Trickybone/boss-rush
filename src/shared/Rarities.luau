-- Weapon rarity tiers. Price = points a weapon of this tier costs in the
-- shop (a weapon can override it with its own Price field).
-- BonusMin/BonusMax = size of the random bonus stat a weapon of this tier
-- rolls when bought (0.10 = +10%; see Progression.luau, BonusStats).

return {
	Order = { "Common", "Rare", "Epic", "Legendary", "Mythic" },

	Common = { Color = Color3.fromRGB(180, 180, 180), Price = 150, BonusMin = 0.08, BonusMax = 0.12 },
	Rare = { Color = Color3.fromRGB(70, 140, 255), Price = 400, BonusMin = 0.15, BonusMax = 0.25 },
	Epic = { Color = Color3.fromRGB(170, 80, 255), Price = 900, BonusMin = 0.25, BonusMax = 0.4 },
	Legendary = { Color = Color3.fromRGB(255, 170, 30), Price = 2000, BonusMin = 0.4, BonusMax = 0.6 },
	-- Mythic weapons are never sold: they only come from rare supply crates
	-- (DropOnly in Weapons.luau), so the price is just a placeholder.
	Mythic = { Color = Color3.fromRGB(255, 60, 120), Price = 6000, BonusMin = 0.4, BonusMax = 0.6 },
}
