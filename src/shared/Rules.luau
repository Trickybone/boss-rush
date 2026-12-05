-- Pure game rules: maths and checks that don't touch the game world.
-- Kept here (not inside the scripts that use them) so the automated tests
-- in tests/ can run them from the command line, without Studio.
--
-- Nothing in this file may use game services, Instances or task.*: just
-- data in, answer out.

local Config = require(script.Parent.Config)
local Weapons = require(script.Parent.Weapons)
local Rarities = require(script.Parent.Rarities)

local Rules = {}

-- What PlayerData saves for each player.
export type Data = {
	Points: number,
	Owned: { [string]: boolean },
	Equipped: string,
	Wins: number,
}

-- What Combat counts for each player during a round.
export type Stats = { Damage: number, Healing: number, Kills: number }

-- Shop price of a weapon definition (from Weapons.luau): its own Price if
-- it has one, otherwise its rarity's price.
function Rules.priceOf(weapon: any): number
	local rarity = Rarities[weapon.Rarity]
	return weapon.Price or (rarity and rarity.Price) or 0
end

-- A brand-new player's data.
function Rules.defaultData(): Data
	return {
		Points = 0,
		Owned = { [Config.StarterWeapon] = true },
		Equipped = Config.StarterWeapon,
		Wins = 0,
	}
end

-- Turns whatever was stored into valid data (drops removed weapons, etc).
function Rules.sanitize(raw: any): Data
	local data = Rules.defaultData()
	if typeof(raw) ~= "table" then
		return data
	end
	if typeof(raw.Owned) == "table" then
		for name, owned in raw.Owned do
			if owned == true and Weapons[name] then
				data.Owned[name] = true
			end
		end
	end
	if typeof(raw.Equipped) == "string" and data.Owned[raw.Equipped] then
		data.Equipped = raw.Equipped
	end
	if typeof(raw.Wins) == "number" then
		data.Wins = math.max(0, math.floor(raw.Wins))
	end
	if typeof(raw.Points) == "number" then
		data.Points = math.max(0, math.floor(raw.Points))
	end
	return data
end

-- Can this player buy the weapon? `name` comes from the client, so it can
-- be anything. Returns true, or false and a message for the player.
function Rules.checkPurchase(data: Data, name: unknown): (boolean, string?)
	if typeof(name) ~= "string" or Weapons[name] == nil then
		return false, "That weapon doesn't exist."
	end
	if data.Owned[name] then
		return false, "You already own that."
	end
	local price = Rules.priceOf(Weapons[name])
	if data.Points < price then
		return false, `You need {price - data.Points} more points.`
	end
	return true, nil
end

-- Points a player earned this round, and a readable breakdown.
function Rules.roundPoints(stats: Stats?, isBoss: boolean, won: boolean): (number, string)
	local s = stats or { Damage = 0, Healing = 0, Kills = 0 }
	local rules = Config.Points
	local total = 0
	local parts = {}
	local function add(label: string, amount: number)
		amount = math.floor(amount)
		if amount > 0 then
			total += amount
			table.insert(parts, `{label} {amount}`)
		end
	end
	add("damage", s.Damage * rules.PerDamage)
	add("healing", s.Healing * rules.PerHeal)
	if isBoss then
		add("kills", s.Kills * rules.FighterKillBonus)
	else
		add("boss kill", s.Kills * rules.BossKillBonus)
	end
	add("played", rules.Participation)
	if won then
		add("win", rules.WinBonus)
	end
	return total, table.concat(parts, ", ")
end

-- True for a real, finite Vector3 (rejects junk sent by exploiters).
function Rules.isPosition(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local magnitude = (value :: Vector3).Magnitude
	return magnitude == magnitude and magnitude < 1e6
end

-- Arena vote -------------------------------------------------------------
-- `arenaIds` is the list of arena Model names, in the order they're shown.
-- `votes` maps each voter (any key, e.g. a Player) to the arena id they
-- picked.

-- Is `choice` (sent by a client, so it can be anything) a vote we accept?
function Rules.isValidVote(choice: unknown, arenaIds: { string }, votingOpen: boolean): boolean
	return votingOpen and typeof(choice) == "string" and table.find(arenaIds, choice :: string) ~= nil
end

-- Votes per arena. Every arena is listed (0 if nobody picked it); votes
-- for arenas that aren't in the list are ignored.
function Rules.countVotes(votes: { [any]: string }, arenaIds: { string }): { [string]: number }
	local counts = {}
	for _, id in arenaIds do
		counts[id] = 0
	end
	for _, id in votes do
		if counts[id] then
			counts[id] += 1
		end
	end
	return counts
end

-- The arena that won: the most votes; a tie (or no votes at all) is
-- settled at random among the leaders. `roll(n)` returns a whole number
-- from 1 to n (the game passes math.random; tests pass a fixed one).
-- Returns nil only if there are no arenas.
function Rules.pickArena(votes: { [any]: string }, arenaIds: { string }, roll: (number) -> number): string?
	if #arenaIds == 0 then
		return nil
	end
	local counts = Rules.countVotes(votes, arenaIds)
	local best = -1
	local leaders = {}
	for _, id in arenaIds do
		if counts[id] > best then
			best = counts[id]
			leaders = { id }
		elseif counts[id] == best then
			table.insert(leaders, id)
		end
	end
	return leaders[math.clamp(roll(#leaders), 1, #leaders)]
end

return Rules
