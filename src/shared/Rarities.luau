-- Weapon rarity tiers. Price = points a weapon of this tier costs in the
-- shop (a weapon can override it with its own Price field).

return {
	Order = { "Common", "Rare", "Epic", "Legendary" },

	Common = { Color = Color3.fromRGB(180, 180, 180), Price = 150 },
	Rare = { Color = Color3.fromRGB(70, 140, 255), Price = 400 },
	Epic = { Color = Color3.fromRGB(170, 80, 255), Price = 900 },
	Legendary = { Color = Color3.fromRGB(255, 170, 30), Price = 2000 },
}
