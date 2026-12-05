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
--
-- The filled-in IDs are from Roblox's free licensed libraries
-- (ProSoundEffects, APM), which any game may use.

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

	-- The Brute.
	-- Slam: a heavy rock-on-ground crunch when the shockwave hits (Leap's
	-- landing reuses it).
	Slam = { Id = "rbxassetid://9118617342", Volume = 1.2 }, -- Rock Impact Large Hit Scrape 1
	-- Charge: a deep growl while winding up, then a fast whoosh as it dashes.
	ChargeUp = { Id = "rbxassetid://9125467848", Volume = 0.9 }, -- Creature Growls Lion Deep Guttural Rumbling
	Charge = { Id = "rbxassetid://9126229255", Volume = 0.9 }, -- Whoosh By Fast Airy Swooshing Whipping Thuds
	-- Leap: a short, instant whoosh on take-off.
	Leap = { Id = "rbxassetid://9120709480", Volume = 0.9 }, -- Whoosh Fast Short Dull Several Versions 1

	-- The Warlock.
	-- Nova: a sci-fi energy charge, then a spacey blast.
	NovaCharge = { Id = "rbxassetid://9125973984", Volume = 0.7 }, -- Spaceship Blast High Pitch Energy Charge Up
	Nova = { Id = "rbxassetid://9126102254", Volume = 0.9 }, -- Time Warp Big Explosion Blast Boom Tonal Tail
	-- Blink: a quick zap as it teleports.
	Blink = { Id = "rbxassetid://9120984892", Volume = 0.7 }, -- Zap High Pitch Glassy Reversed Whoosh 9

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
