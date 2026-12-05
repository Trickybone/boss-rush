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
}

return Config
