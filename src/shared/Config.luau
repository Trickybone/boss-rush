-- Game-wide tuning values. Shared so the client HUD can read them too.

local Config = {
	-- Fewest players needed to start a round (1 boss + at least 1 fighter).
	MinPlayers = 2,

	-- Seconds.
	IntermissionTime = 15,
	RoundTime = 300, -- when time runs out, the boss wins
	EndScreenTime = 6,
	LobbyRespawnTime = 3,
	MaxSpawnWait = 10, -- how long to wait for fighters' characters to load

	-- Where each group spawns if the map has no matching part.
	-- To place spawns yourself, make a Folder "Spawns" in Workspace with
	-- parts named "Lobby", "Boss" and "Players".
	SpawnFallbacks = {
		Lobby = Vector3.new(0, 0, 0),
		Boss = Vector3.new(0, 0, 80),
		Players = Vector3.new(0, 0, -80),
	},
	PlayerSpawnSpread = 20, -- fighters spawn in a square this many studs wide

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
}

return Config
