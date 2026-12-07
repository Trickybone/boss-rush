-- Round statistics: the live damage meter during a fight, and the
-- end-of-round stats screen with points and the MVP.
--
-- Damage dealt, healing and kills are counted by Combat (Combat.stats).
-- Damage taken is counted here, by watching each fighter's and the boss's
-- health go down (so every source counts: attacks, minions, hazards).
--
-- Shared with clients:
--   player attribute RoundDamage   damage dealt this round (for the meter and
--                                  spectators), set by Combat on every hit
--   Remotes.RoundStats             fired to everyone when the round ends
--                                  with one row per player (see finish)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local PlayerData = require(script.Parent.PlayerData)
local ProgressionRules = require(Shared.ProgressionRules)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local RoundStats = {}

local taken: { [Player]: number } = {}
local connections: { RBXScriptConnection } = {}

-- Counts how much health the character loses from now on.
local function watch(player: Player)
	local _, humanoid = Combat.aliveCharacter(player)
	if not humanoid then
		return
	end
	local last = humanoid.Health
	table.insert(
		connections,
		humanoid.HealthChanged:Connect(function(health)
			if health < last and Combat.enabled then
				taken[player] = (taken[player] or 0) + (last - health)
			end
			last = health
		end)
	)
end

-- Called when the fight starts: everyone in it starts at zero.
function RoundStats.begin(participants: { Player })
	RoundStats.clear()
	for _, player in participants do
		player:SetAttribute("RoundDamage", 0)
		watch(player)
	end
end

-- Called when the round ends: works out everyone's points (adding them),
-- sends each player their own summary and everyone the stats table.
-- `result` is "PlayersWin", "BossWins" or "TimeUp"; `bossId` is the boss
-- type's id (its module name in Shared.Bosses), for boss mastery.
-- `devNpc` is true for a dev solo NPC round (DevNpc.luau): `boss` is then the
-- NPC's stand-in actor, and nothing is paid: no wins, mastery, points, EXP
-- or daily reward, so a dev test never changes anyone's save.
function RoundStats.finish(participants: { Player }, boss: any, bossId: string, result: string, fightSeconds: number, devNpc: boolean?)
	local present = {}
	local entries = {}
	for _, player in participants do
		if player.Parent then
			table.insert(present, player)
			table.insert(entries, { key = player, stats = Combat.stats[player] })
		end
	end
	local mvp = Rules.pickMvp(entries)
	local fightersWon = result == "PlayersWin"

	local rows = {}
	for _, player in present do
		local isBoss = player == boss
		local won = if isBoss then not fightersWon else fightersWon
		if won and not devNpc and Rules.countsAsWin(fightSeconds) then
			PlayerData.addWin(player)
			if isBoss then
				PlayerData.addBossWin(player, bossId) -- boss mastery
			end
		end
		local stats = Combat.stats[player]
		-- The maths is in Shared/Rules.luau (tested in tests/rules.spec.luau).
		local points, breakdown = 0, "Dev test round: nothing is saved."
		if not devNpc then
			points, breakdown = Rules.roundPoints(stats, isBoss, won, fightSeconds, player == mvp)
			PlayerData.addPoints(player, points)
			-- EXP follows the points (Shared/Progression.luau).
			-- (also capped per round, like the points inside roundPoints)
			PlayerData.addExp(player, Rules.capRoundExp(ProgressionRules.expForPoints(points), isBoss))
			-- Someone who's been on since yesterday gets today's reward.
			PlayerData.checkDaily(player)
		end
		Remotes.RoundSummary:FireClient(player, points, breakdown, won)
		player:SetAttribute("RoundDamage", math.floor(if stats then stats.Damage else 0))
		table.insert(rows, {
			Name = player.DisplayName,
			UserId = player.UserId,
			IsBoss = isBoss,
			Damage = math.floor(if stats then stats.Damage else 0),
			Taken = math.floor(taken[player] or 0),
			Healing = math.floor(if stats then stats.Healing else 0),
			Kills = if stats then stats.Kills else 0,
			Points = points,
			MVP = player == mvp,
		})
	end
	if devNpc then
		local stats = Combat.stats[boss]
		table.insert(rows, {
			Name = boss.DisplayName,
			UserId = boss.UserId,
			IsBoss = true,
			Damage = math.floor(if stats then stats.Damage else 0),
			Taken = 0,
			Healing = 0,
			Kills = if stats then stats.Kills else 0,
			Points = 0,
			MVP = false,
		})
	end
	-- Most damage first (the boss row first, since it's on its own side).
	table.sort(rows, function(a, b)
		if a.IsBoss ~= b.IsBoss then
			return a.IsBoss
		end
		return a.Damage > b.Damage
	end)
	Remotes.RoundStats:FireAllClients(rows)
end

-- Forgets this round's numbers and stops watching health.
function RoundStats.clear()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(taken)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RoundDamage", nil)
	end
end

function RoundStats.start()
	Players.PlayerRemoving:Connect(function(player)
		taken[player] = nil
	end)
end

return RoundStats
