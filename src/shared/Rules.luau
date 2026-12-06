-- Pure game rules: maths and checks that don't touch the game world.
-- Kept here (not inside the scripts that use them) so the automated tests
-- in tests/ can run them from the command line, without Studio.
--
-- Nothing in this file may use game services, Instances or task.*: just
-- data in, answer out.

local Config = require(script.Parent.Config)
local Weapons = require(script.Parent.Weapons)
local Rarities = require(script.Parent.Rarities)
local ProgressionRules = require(script.Parent.ProgressionRules)
local Gadgets = require(script.Parent.Gadgets)
local Cosmetics = require(script.Parent.Cosmetics)

local Rules = {}

-- What PlayerData saves for each player.
export type Data = {
	Points: number,
	Owned: { [string]: boolean },
	Equipped: string,
	OwnedGadgets: { [string]: boolean }, -- gadget ids (Gadgets.luau)
	EquippedGadget: string, -- "" = no gadget
	Wins: number,
	-- EXP, skills, weapon bonuses, boss mastery, daily streak
	-- (see ProgressionRules.luau).
	Progress: ProgressionRules.Progress,
	-- Cosmetics owned (ids from Cosmetics.luau) and the one equipped in
	-- each slot (see Rules.cosmeticSlot).
	Cosmetics: { [string]: boolean },
	EquippedCosmetics: { [string]: string },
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
		OwnedGadgets = {},
		EquippedGadget = "",
		Wins = 0,
		Progress = ProgressionRules.defaultProgress(),
		Cosmetics = {},
		EquippedCosmetics = {},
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
	if typeof(raw.OwnedGadgets) == "table" then
		for id, owned in raw.OwnedGadgets do
			if owned == true and Gadgets[id] then
				data.OwnedGadgets[id] = true
			end
		end
	end
	if typeof(raw.EquippedGadget) == "string" and data.OwnedGadgets[raw.EquippedGadget] then
		data.EquippedGadget = raw.EquippedGadget
	end
	if typeof(raw.Wins) == "number" then
		data.Wins = math.max(0, math.floor(raw.Wins))
	end
	if typeof(raw.Points) == "number" then
		data.Points = math.max(0, math.floor(raw.Points))
	end
	data.Progress = ProgressionRules.sanitize(raw.Progress, data.Owned)
	Rules.sanitizeCosmetics(raw, data)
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

-- Can this player buy the gadget? `id` comes from the client. Returns
-- true, or false and a message for the player.
function Rules.checkGadgetPurchase(data: Data, id: unknown): (boolean, string?)
	if typeof(id) ~= "string" or Gadgets[id] == nil then
		return false, "That gadget doesn't exist."
	end
	if data.OwnedGadgets[id] then
		return false, "You already own that."
	end
	local price = Rules.priceOf(Gadgets[id])
	if data.Points < price then
		return false, `You need {price - data.Points} more points.`
	end
	return true, nil
end

-- Points a player earned this round, and a readable breakdown.
-- `activeSeconds` is how long the fight lasted (nil = a full round). A
-- round shorter than Config.Points.MinRoundTime pays no "played" or "win"
-- bonus, so resetting at the start of every round can't farm points.
function Rules.roundPoints(stats: Stats?, isBoss: boolean, won: boolean, activeSeconds: number?): (number, string)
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
	local longEnough = activeSeconds == nil or activeSeconds >= (rules.MinRoundTime or 0)
	if longEnough then
		add("played", rules.Participation)
		if won then
			add("win", rules.WinBonus)
		end
	end
	return total, table.concat(parts, ", ")
end

-- Does a won round count as a win (Wins, boss mastery)? Not if the fight
-- was shorter than Config.Points.MinRoundTime, so two accounts can't farm
-- wins and mastery titles by resetting the moment a round starts.
function Rules.countsAsWin(activeSeconds: number): boolean
	return activeSeconds >= (Config.Points.MinRoundTime or 0)
end

-- Teams -------------------------------------------------------------------
-- Only the two round teams fight. Anyone else (the "Lobby" team, or no
-- team) can't hurt or be hurt, so nobody can farm kills on lobby players.

function Rules.isRoundTeam(teamName: string?): boolean
	return teamName == "Players" or teamName == "Boss"
end

-- Can someone on `attackerTeam` hurt someone on `victimTeam`? Both must be
-- in the round, on different sides. (Dummies and minions pass their
-- DummyTeam attribute as their team.)
function Rules.isEnemy(attackerTeam: string?, victimTeam: string?): boolean
	return Rules.isRoundTeam(attackerTeam) and Rules.isRoundTeam(victimTeam) and attackerTeam ~= victimTeam
end

-- Can someone on `attackerTeam` hit a practice-range dummy in the lobby?
-- Only lobby players: the range is for trying weapons between rounds, and
-- its hits never count for points (Combat.damage skips stats for them).
function Rules.canHitPracticeTarget(attackerTeam: string?): boolean
	return attackerTeam == "Lobby"
end

-- Rate limit ---------------------------------------------------------------

-- Lets an action through at most once every `cooldown` seconds per key
-- (usually a Player). `lastTimes` remembers when each key last got
-- through; `now` is the current time (os.clock() in the game).
-- Returns true if the action may go ahead.
function Rules.throttle(lastTimes: { [any]: number }, key: any, now: number, cooldown: number): boolean
	local last = lastTimes[key]
	if last and now - last < cooldown then
		return false
	end
	lastTimes[key] = now
	return true
end

-- Movement checks ----------------------------------------------------------
-- Characters move on each player's device, so the server checks the
-- positions it sees. These are kept generous: a false alarm hurts an
-- honest player more than a missed cheat hurts the game.

-- Did the character move further sideways in `dt` seconds than walking
-- (plus lag slack) allows? Falling and jumping (up/down) are ignored.
function Rules.movedTooFar(from: Vector3, to: Vector3, walkSpeed: number, dt: number): boolean
	local anti = Config.AntiCheat
	local dx, dz = to.X - from.X, to.Z - from.Z
	local sideways = math.sqrt(dx * dx + dz * dz)
	local allowed = math.max(walkSpeed, 0) * anti.SpeedTolerance * dt + anti.SpeedSlack
	-- NaN (a broken position) never compares as smaller, so treat it as too far.
	return not (sideways <= allowed)
end

-- Is `position` inside the arena? The arena is a box (its Model's
-- GetBoundingBox: centre `boxCFrame`, size `boxSize`) with
-- Config.AntiCheat.BoundsMargin extra room sideways and below, and a
-- ceiling BoundsHeight studs above `floorY` (the top of its highest
-- Spawns part).
function Rules.isInBounds(boxCFrame: CFrame, boxSize: Vector3, floorY: number, position: Vector3): boolean
	local anti = Config.AntiCheat
	local localPos = boxCFrame:PointToObjectSpace(position)
	local half = boxSize / 2
	local margin = anti.BoundsMargin
	return math.abs(localPos.X) <= half.X + margin
		and math.abs(localPos.Z) <= half.Z + margin
		and localPos.Y >= -half.Y - margin
		and position.Y <= floorY + anti.BoundsHeight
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

-- Is it time for a new arena vote? `roundsPlayed` is how many rounds were
-- fought on the current arena since it was picked (0 if none yet);
-- `every` is Config.ArenaVoteEvery (a vote every that many rounds; bad
-- values count as 1, a vote every round).
function Rules.isVoteDue(roundsPlayed: number, every: unknown): boolean
	local n = if typeof(every) == "number" and every == every then math.max(1, math.floor(every)) else 1
	return roundsPlayed <= 0 or roundsPlayed >= n
end

-- Gadgets ----------------------------------------------------------------
-- The maths behind the Utility slot (src/server/Gadgets.luau).

-- Fuel after `elapsed` seconds of recharging at `regen` per second,
-- never above `max`. Bad numbers (NaN, negative time) change nothing.
function Rules.regenFuel(fuel: number, max: number, regen: number, elapsed: number): number
	if not (elapsed > 0) or not (regen > 0) then
		return math.clamp(fuel, 0, max)
	end
	return math.clamp(fuel + regen * elapsed, 0, max)
end

-- Spends `cost` fuel if there's enough. Returns whether it was spent and
-- the fuel left.
function Rules.spendFuel(fuel: number, cost: number): (boolean, number)
	if fuel >= cost then
		return true, fuel - cost
	end
	return false, fuel
end

-- A flat (sideways) unit direction from a client value, or nil if it's
-- junk: not a Vector3, NaN, or (almost) straight up or down.
function Rules.flatDirection(value: unknown): Vector3?
	if not Rules.isPosition(value) then
		return nil
	end
	local v = value :: Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 0.01 then
		return nil
	end
	return flat.Unit
end

-- Can the boss be blinded right now? Not while already blinded, and not
-- during the immunity after a blind (so several Flash Cameras can't keep
-- the boss blind for the whole round). Times are in seconds.
function Rules.canBlind(now: number, blindedUntil: number, immuneUntil: number): boolean
	return now >= blindedUntil and now >= immuneUntil
end

-- Does Fake Death save this player from a hit of `amount` damage?
-- Only a hit that would kill (health drops to 0 or below), and only if
-- it hasn't been used this round.
function Rules.fakeDeathSaves(health: number, amount: number, ready: boolean): boolean
	return ready and health > 0 and amount >= health
end

-- Cosmetics -----------------------------------------------------------------
-- Looks bought in the shop's Cosmetics tab (data in Cosmetics.luau). They
-- never change stats. Ids come from clients, so every check here treats
-- them as untrusted.

-- Which slot a cosmetic goes in: one per category, except boss skins,
-- which get one slot per boss ("BossSkin:Brute").
function Rules.cosmeticSlot(item: any): string
	if item.Category == "BossSkin" then
		return `BossSkin:{item.Boss}`
	end
	return item.Category
end

-- Fills `data` with the valid cosmetics in `raw` (saved data): drops
-- removed or unknown ids, and equipped items that aren't owned or sit in
-- the wrong slot.
function Rules.sanitizeCosmetics(raw: any, data: Data)
	if typeof(raw.Cosmetics) == "table" then
		for id, owned in raw.Cosmetics do
			if owned == true and typeof(id) == "string" and Cosmetics[id] then
				data.Cosmetics[id] = true
			end
		end
	end
	if typeof(raw.EquippedCosmetics) == "table" then
		for slot, id in raw.EquippedCosmetics do
			if typeof(id) == "string" and data.Cosmetics[id] and Rules.cosmeticSlot(Cosmetics[id]) == slot then
				data.EquippedCosmetics[slot] = id
			end
		end
	end
end

-- Can this player buy the cosmetic? Returns true, or false and a message.
function Rules.checkCosmeticPurchase(data: Data, id: unknown): (boolean, string?)
	if typeof(id) ~= "string" or Cosmetics[id] == nil then
		return false, "That item doesn't exist."
	end
	if data.Cosmetics[id] then
		return false, "You already own that."
	end
	local price = Cosmetics[id].Price
	if data.Points < price then
		return false, `You need {price - data.Points} more points.`
	end
	return true, nil
end

-- Equips the cosmetic in its slot, or takes it off if it's already
-- equipped there. `canUse` is true if the player owns it (or Studio
-- unlocks everything). Returns true if anything changed.
function Rules.toggleCosmetic(data: Data, id: unknown, canUse: boolean): boolean
	if typeof(id) ~= "string" or Cosmetics[id] == nil or not canUse then
		return false
	end
	local slot = Rules.cosmeticSlot(Cosmetics[id])
	if data.EquippedCosmetics[slot] == id then
		data.EquippedCosmetics[slot] = nil
	else
		data.EquippedCosmetics[slot] = id
	end
	return true
end

return Rules
