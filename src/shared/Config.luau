-- Game-wide tuning values. Shared so the client HUD can read them too.

local Config = {
	-- Fewest players needed to start a round (1 boss + at least 1 fighter).
	MinPlayers = 2,

	-- Seconds.
	IntermissionTime = 15,
	RoundTime = 300, -- when time runs out, the boss wins
	EndScreenTime = 6,
	LobbyRespawnTime = 3,
	FightMusicOn = false, -- fight music is off for now; set true to bring it back (client/Music.luau)
	MaxSpawnWait = 10, -- how long to wait for fighters' characters to load

	-- Where each group spawns if the map has no matching part.
	-- To place spawns yourself, make a Folder "Spawns" in Workspace with
	-- parts named "Lobby", "Boss" and "Players".
	SpawnFallbacks = {
		Lobby = Vector3.new(0, 0, 0),
		Boss = Vector3.new(0, 0, 115),
		Players = Vector3.new(0, 0, -115),
	},
	PlayerSpawnSpread = 30, -- fighters spawn in a square this many studs wide
	FighterWalkSpeed = 20, -- normal fighter speed (set in the map's StarterPlayer); only used as a fallback by scripts

	-- Round start: everyone is frozen for a short countdown, then fighters
	-- get a force field so they can't be hit the instant the fight starts.
	CountdownTime = 3,
	SpawnProtection = 3, -- seconds

	-- "The boss is almost dead!" alert when its health drops below this.
	BossLowThreshold = 0.25,

	-- The lobby is the Model named "Lobby" in Workspace; Lobby.luau adds
	-- the shop, leaderboard and lights to it. Only if there's no Lobby
	-- model at all is a plain one built at this position.
	LobbyPosition = Vector3.new(0, 0, 450),

	-- Weapons and points.
	StarterWeapon = "Blaster", -- everyone owns this
	-- Points earned each round, spent on weapons in the shop.
	-- Weapon prices are in Rarities.luau.
	Points = {
		PerDamage = 0.1, -- 1 point per 10 damage dealt (fighters and boss)
		PerHeal = 0.1, -- 1 point per 10 health healed on teammates
		BossKillBonus = 25, -- fighter who lands the killing blow on the boss
		FighterKillBonus = 15, -- boss, for each fighter killed
		Participation = 10, -- everyone who played the round
		WinBonus = 40, -- everyone on the winning side
		-- Rounds shorter than this (seconds of fighting) pay no Participation
		-- or WinBonus, so two accounts can't farm points by resetting the
		-- moment a round starts. Damage, healing and kills still pay.
		MinRoundTime = 30,
		-- Performance extras (see Rules.roundPoints):
		MVPBonus = 20, -- the round's MVP (best damage + healing + kills)
		-- The boss plays alone against everyone, so it earns this much per
		-- minute it fought (rounds shorter than MinRoundTime pay none).
		BossPerMinute = 8,
		-- Most points (and EXP) one player can earn in a single round, so
		-- alt accounts can't farm a round. Set well above a great round
		-- (about 250 for a fighter), so honest players never hit it.
		-- The boss plays alone, so it gets a higher cap.
		MaxPerRound = 300,
		BossMaxPerRound = 450,
		MaxExpPerRound = 300,
		BossMaxExpPerRound = 450,
	},

	-- Boss queue: when true, every round a fighter plays adds BossQueuePerRound
	-- queue points, and the player with the most becomes the next boss
	-- (their points go back to 0). When false (the default), the boss is
	-- picked at random, as before.
	BossQueue = false,
	BossQueuePerRound = 10,

	-- Queue Box (Queue.luau): when the map has a `QueueZone` part, only players
	-- standing in it take part in the next round. MinPlayers is 1 in Studio.
	-- LockSeconds: in the last seconds of the Intermission the queue is locked, so
	-- stepping out of the box (or being moved out) can no longer cancel the round.
	Queue = { MinPlayers = 2, MaxPlayers = 8, LockSeconds = 3 },

	-- Round features (RoundStats, LastHuman, Revive, Callouts, Hazards,
	-- SupplyDrops in src/server).
	Rounds = {
		-- Last Human: the only fighter still standing hits harder and runs faster.
		LastHumanDamage = 1.5,
		LastHumanSpeed = 1.5,
		-- Boss enrage: below BossLowThreshold health the boss runs faster.
		EnrageSpeed = 1.3,
		-- Live damage meter: how many names it shows.
		DamageMeterRows = 5,
		-- Revives: a fighter who would die is "downed" instead for
		-- ReviveWindow seconds; a teammate holding E for ReviveHoldTime
		-- brings them back with ReviveHealth of their max health.
		Revives = true,
		ReviveWindow = 10,
		ReviveHoldTime = 2.5,
		ReviveHealth = 0.35,
		ReviveDistance = 10,
		-- Callouts (hold Q): at most one every CalloutCooldown seconds.
		CalloutCooldown = 2,
		-- Supply drops: the first lands SupplyFirst seconds into the fight,
		-- then one every SupplyInterval seconds. Unclaimed crates vanish
		-- after SupplyLifetime seconds. Contents are in Shared/SupplyDrops.
		SupplyFirst = 45,
		SupplyInterval = 70,
		SupplyFallTime = 3,
		SupplyLifetime = 30,
		SupplyPickupDistance = 7,
	},
	-- Studio testing helpers (real games on Roblox ignore these):
	-- StudioUnlockAll: every weapon usable, so you can try them all. Turn
	-- it off to test buying in the shop.
	-- StudioTestPoints: points you start with when Studio can't load saved
	-- data (the usual case), so you can try the shop without grinding.
	StudioUnlockAll = false,
	StudioTestPoints = 2000,

	-- Saving (DataStore).
	AutosaveInterval = 120, -- seconds
	-- Session lock (PlayerData.luau): while a server has a player's data, it
	-- stamps a lock in the save so a second server can't load and then
	-- overwrite it (item duplication). The lock is released when the player
	-- leaves, and refreshed by every autosave. A lock older than LockTimeout
	-- is stale (the server crashed) and is taken over. A joining player waits
	-- up to LockWait seconds (trying every LockRetry) for a leaving server to
	-- release it, then plays without saving rather than risk the data.
	LockTimeout = 300, -- must be longer than AutosaveInterval
	LockWait = 25,
	LockRetry = 3,

	-- Dev mode: a "DEV" panel (or F2) with testing tools. The server checks
	-- who is allowed, so other players can never use it.
	Dev = {
		AllowInStudio = true, -- everyone in a Studio test is a dev
		-- Roblox user IDs allowed to use dev mode in the real game. Find
		-- yours on your Roblox profile: the number in the page address,
		-- roblox.com/users/<this number>/profile
		-- Only the owner (42028946) is a dev in the published game; everyone
		-- else is refused by DevMode.isDev, and AllowInStudio only counts
		-- inside Studio, so live servers never open dev mode to others.
		UserIds = { 42028946 },
		ShortIntermission = 3, -- seconds, when "Short timers" is on
		ShortEndScreen = 3,
		DummyHealth = 200,
		SoloDummies = 4, -- training dummies spawned for a solo round
		-- Solo NPC opponents (src/server/DevNpc.luau): the dev fights as a
		-- fighter. NpcBossUserId stands in for the boss's UserId (the
		-- BossUserId attribute); no real player has it. NpcThink = seconds
		-- between the AI's decisions.
		NpcBossUserId = -424242,
		NpcThink = 0.15,
		NpcRangedStop = 40, -- ranged NPC bosses stop this far from you
		-- The "Attacking dummy": a plain melee chaser for testing weapons,
		-- healing, revive and downed behaviour.
		AttackDummy = {
			Name = "Attacking Dummy",
			Health = 1500,
			WalkSpeed = 16,
			Scale = 1,
			Damage = 12,
			Cooldown = 1,
			Reach = 3,
			Radius = 5,
		},
	},

	-- Utility slot gadgets (the gadgets themselves are in Gadgets.luau).
	Gadgets = {
		Key = "G", -- key that uses the equipped gadget (hold it for the Medkit)
		-- After a Flash Camera blind ends, the boss can't be blinded again
		-- for this many seconds, so several cameras can't chain-blind it.
		BlindImmunity = 6,
	},

	-- Light anti-cheat (MovementCheck.luau). Characters move on each
	-- player's own device, so a cheater can teleport or fly. During a
	-- round the server checks, every CheckInterval seconds:
	AntiCheat = {
		CheckInterval = 0.5,
		-- Teleport check: sideways distance allowed per check is
		-- WalkSpeed * SpeedTolerance * time + SpeedSlack (slack covers lag).
		-- Launches the server sends (knockback, charge, leap, blink) are
		-- excused. Too far = moved back to the last good spot.
		-- (Server-side WalkSpeed already includes sprint and buffs.)
		SpeedTolerance = 1.25,
		SpeedSlack = 8,
		-- Sustained speed check: a leaky bucket. Every check adds the studs
		-- moved beyond WalkSpeed * SustainedTolerance * time, and walking
		-- normally drains it. Over SpeedDebtLimit = a speed hack that stays
		-- just under the one-step teleport limit. Lag bursts are a few studs.
		SustainedTolerance = 1.3, -- Jet Boots can reach about 1.25x
		SpeedDebtLimit = 14,
		-- Excuse windows (knockback, Dash, charge, leap, blink): a window is
		-- short (its seconds + ExcuseLag for one check and lag) AND has a
		-- distance budget, so it can't hide a long teleport. Both are capped.
		ExcuseLag = 0.75,
		MaxExcuseSeconds = 2,
		MaxExcuseDistance = 130,
		-- Arena bounds: anyone more than BoundsMargin studs outside the arena
		-- Model's box (sideways or below), or more than BoundsHeight studs
		-- above its highest Spawns part, for OutOfBoundsTime seconds dies.
		-- Stops a boss hiding in the sky until time runs out. (The height is
		-- measured from the spawns, not the box top: invisible walls make
		-- the box very tall.)
		BoundsMargin = 40,
		BoundsHeight = 80,
		OutOfBoundsTime = 3,
	},

	-- Sprint for fighters (Sprint.luau on the server and the client).
	-- Fighters walk at 20, so sprint is 24: still slower than the Brute
	-- (26), so the boss can catch a sprinter.
	Movement = {
		SprintMultiplier = 1.2, -- speed while sprinting, times walk speed
		SprintAccel = 0.25, -- seconds to reach full sprint speed (feel only)
		SprintDecel = 0.15, -- seconds to slow back down (feel only)
		SprintMax = 4, -- seconds of sprinting from a full stamina bar
		SprintRecharge = 1.5, -- stamina seconds regained per second
		SprintRestart = 0.5, -- stamina seconds needed to sprint again after running out
		SprintFireLock = 0.4, -- firing a weapon stops sprint for this long
		AutoSprintAbove = 0.9, -- phones: thumbstick pushed this far...
		AutoSprintTime = 0.3, -- ...for this long starts sprinting
	},
}

return Config
