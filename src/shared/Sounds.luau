-- Every sound and music track the game plays, by name.
--
-- Fill in each Id with a Roblox audio asset, e.g. "rbxassetid://1234567890".
-- To find one: Studio Toolbox > Audio, search (e.g. "laser shot"), right-
-- click a result > Copy Asset ID. Only use audio that's public or that you
-- uploaded yourself, or it won't play in your game.
-- An empty Id means "silent": the game still works, that sound just
-- doesn't play.
--
-- Volume is 0 to 1 (louder sounds can go a little above 1).

local Sounds = {
	-- Fighter weapons (names must match Weapons.luau).
	Blaster = { Id = "", Volume = 0.5 },
	SMG = { Id = "", Volume = 0.35 },
	Shotgun = { Id = "", Volume = 0.7 },
	Rifle = { Id = "", Volume = 0.5 },
	["Medic Beam"] = { Id = "", Volume = 0.3 },
	Sniper = { Id = "", Volume = 0.8 },
	["Rocket Launcher"] = { Id = "", Volume = 0.7 },

	-- Boss attacks and abilities.
	Smash = { Id = "", Volume = 0.8 },
	Fireball = { Id = "", Volume = 0.6 },
	Warning = { Id = "", Volume = 0.6 }, -- when a warning circle appears
	Slam = { Id = "", Volume = 1 },
	Charge = { Id = "", Volume = 0.8 },
	Leap = { Id = "", Volume = 0.8 },
	Blink = { Id = "", Volume = 0.7 },
	Explosion = { Id = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.8 }, -- built into Roblox

	-- Feedback (only you hear these).
	Hit = { Id = "", Volume = 0.4 }, -- your shot hit
	Kill = { Id = "", Volume = 0.6 }, -- your hit was a kill
	Heal = { Id = "", Volume = 0.3 }, -- you healed a teammate

	-- Round events (everyone hears these).
	CountdownBeep = { Id = "", Volume = 0.5 },
	RoundStart = { Id = "", Volume = 0.7 },
	BossLow = { Id = "", Volume = 0.7 },

	-- Music (loops) and end-of-round stings.
	LobbyMusic = { Id = "", Volume = 0.25 },
	FightMusic = { Id = "", Volume = 0.3 },
	WinSting = { Id = "", Volume = 0.6 },
	LoseSting = { Id = "", Volume = 0.6 },
}

return Sounds
