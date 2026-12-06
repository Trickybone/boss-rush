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
	Blaster = { Id = "rbxassetid://9118792325", Volume = 0.5 }, -- Sci- Fi Weapon 9
	SMG = { Id = "rbxassetid://9113181885", Volume = 0.3 }, -- Assault Rifle 23
	Shotgun = { Id = "rbxassetid://9112913564", Volume = 0.7 }, -- 12 Gauge Shotgun 9
	Rifle = { Id = "rbxassetid://9113180934", Volume = 0.45 }, -- Assault Rifle 13
	["Medic Beam"] = { Id = "rbxassetid://9113397314", Volume = 0.25 }, -- Beeps Light Shimmering 5
	Sniper = { Id = "rbxassetid://9118173988", Volume = 0.8 }, -- Rifle Single Shots 3
	["Rocket Launcher"] = { Id = "rbxassetid://9118591176", Volume = 0.7 }, -- Rocket Amateur Model Ignite Quick Burn 1

	-- Boss attacks and abilities.
	Smash = { Id = "rbxassetid://9120729007", Volume = 0.8 }, -- Whoosh Heavy Punches 3
	Fireball = { Id = "rbxassetid://9114446852", Volume = 0.6 }, -- Fire Whoosh 15
	-- Warning plays when a warning circle appears.
	Warning = { Id = "rbxassetid://9113085665", Volume = 0.5 }, -- Alarm Buzzer 3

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
	Hit = { Id = "rbxassetid://9119717950", Volume = 0.4 }, -- your shot hit. Switch Clicks Metallic Dull Pops 7
	Kill = { Id = "rbxassetid://9126073001", Volume = 0.6 }, -- your hit was a kill. Synth Sparkle Tone High Pitch Bell Tone Ding 4
	Heal = { Id = "rbxassetid://9126085292", Volume = 0.3 }, -- you healed a teammate. Synth Tone High Pitch Short Waa Tone Swell Ui 13

	-- Round events (everyone hears these).
	CountdownBeep = { Id = "rbxassetid://9113880475", Volume = 0.5 }, -- Computer Keyboard Beep 3
	RoundStart = { Id = "rbxassetid://9114631036", Volume = 0.7 }, -- Gong Whoosh 1
	BossLow = { Id = "rbxassetid://9119662934", Volume = 0.6 }, -- Submarine Alarm Klaxon 6

	-- Cosmetic kill effects (Cosmetics.luau), heard by everyone nearby.
	-- They reuse licensed sounds from above for now; swap in your own
	-- (from the licensed libraries) to make each one unique.
	KillSpark = { Id = "rbxassetid://9126073001", Volume = 0.6 }, -- Synth Sparkle Tone High Pitch Bell Tone Ding 4
	KillInferno = { Id = "rbxassetid://9114446852", Volume = 0.6 }, -- Fire Whoosh 15
	KillSupernova = { Id = "rbxassetid://9126102254", Volume = 0.7 }, -- Time Warp Big Explosion Blast Boom Tonal Tail

	-- Music (loops) and end-of-round stings.
	LobbyMusic = { Id = "rbxassetid://80257380636383", Volume = 0.25 }, -- Game Lobby (APM, 3 min)
	FightMusic = { Id = "rbxassetid://1837301451", Volume = 0.3 }, -- Epic Battle Simulator (APM, 4 min)
	WinSting = { Id = "rbxassetid://1836473422", Volume = 0.6 }, -- Victory Fanfare Sting (APM)
	LoseSting = { Id = "rbxassetid://9040342373", Volume = 0.6 }, -- Game Over Sting 1 (APM)
}

return Sounds
