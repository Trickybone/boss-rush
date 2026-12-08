-- Animation hook for melee weapons. Leave an id empty ("") and the client
-- shows a simple placeholder slash instead (client/MeleeVisuals.luau).
-- When an animation is made, paste its asset id ("rbxassetid://123")
-- into the right slot: Ids[weaponName][comboStep]. The animation is played
-- on the swinger's Humanoid and stretched to the step's length, so make it
-- play the strike at WindUp (see the step's numbers in Weapons.luau).

return {
	Ids = {
		Runeblade = { "", "", "" },
		["Twin Fangs"] = { "", "", "", "" },
		["Moonlit Katana"] = { "", "", "" },
	},
}
