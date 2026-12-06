-- Quick messages for the callout wheel (fighters hold Q). The client sends
-- only the message's number in this list; the server checks it and shows
-- the text to the sender's team. Add or reorder freely (up to 8 fit).
--
-- Ping = true also puts a marker in the world where the sender stood.

return {
	{ Text = "Heal me!", Color = Color3.fromRGB(90, 255, 120) },
	{ Text = "Boss here!", Color = Color3.fromRGB(255, 80, 80), Ping = true },
	{ Text = "Group up!", Color = Color3.fromRGB(110, 170, 255), Ping = true },
	{ Text = "Revive me!", Color = Color3.fromRGB(255, 200, 80) },
	{ Text = "Supply drop!", Color = Color3.fromRGB(255, 230, 120), Ping = true },
	{ Text = "Thanks!", Color = Color3.fromRGB(220, 220, 230) },
}
