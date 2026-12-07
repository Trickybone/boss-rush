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
			if owned == true and Weapons[name] and not Weapons[name].DropOnly then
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

-- Session lock -------------------------------------------------------------
-- The saved table carries a `SessionLock = { Id, At }` field while a server
-- has the player (see PlayerData.luau). `Id` is that server's unique id,
-- `At` is os.time() when it was last refreshed.

-- Is the save locked by a *different*, still-live server? A missing,
-- broken, own or expired (older than `timeout` seconds) lock is free.
function Rules.lockedByOther(lock: unknown, serverId: string, now: number, timeout: number): boolean
	if typeof(lock) ~= "table" then
		return false
	end
	local id, at = (lock :: any).Id, (lock :: any).At
	if typeof(id) ~= "string" or typeof(at) ~= "number" or at ~= at then
		return false -- junk lock: never let it block anyone
	end
	if id == serverId then
		return false
	end
	-- A stamp from the future (clock skew) counts as just made, but only
	-- up to `timeout` ahead, so a bad stamp can't lock the save for long.
	return now - at < timeout and at - now < timeout
end

-- The table to save: the player's data plus the lock (nil = release it).
-- A copy, so the live data never gets the lock field.
function Rules.dataToSave(data: Data, serverId: string, now: number, keepLock: boolean): { [string]: any }
	local copy = table.clone(data) :: any
	copy.SessionLock = if keepLock then { Id = serverId, At = now } else nil
	return copy
end

-- Can this player buy the weapon? `name` comes from the client, so it can
-- be anything. Returns true, or false and a message for the player.
function Rules.checkPurchase(data: Data, name: unknown): (boolean, string?)
	if typeof(name) ~= "string" or Weapons[name] == nil then
		return false, "That weapon doesn't exist."
	end
	if Weapons[name].DropOnly then
		return false, "That weapon can't be bought. Find it in a supply crate."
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
-- round shorter than Config.Points.MinRoundTime pays no "played", "win",
-- "MVP" or boss-time bonus, so resetting at the start of every round
-- can't farm points. `isMvp`: this player was the round's MVP.
function Rules.roundPoints(
	stats: Stats?,
	isBoss: boolean,
	won: boolean,
	activeSeconds: number?,
	isMvp: boolean?
): (number, string)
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
		if isMvp then
			add("MVP", rules.MVPBonus or 0)
		end
		if isBoss and s.Damage > 0 then
			-- The boss earns more for playing: per minute of fighting (only
			-- if it actually fought, so an idle boss doesn't get it).
			local seconds = math.min(activeSeconds or Config.RoundTime, Config.RoundTime)
			add("boss time", seconds / 60 * (rules.BossPerMinute or 0))
		end
	end
	-- The per-round cap (alt accounts can't farm one round).
	local capped = Rules.capRoundPoints(total, isBoss)
	if capped < total then
		table.insert(parts, `capped at {capped}`)
		total = capped
	end
	return total, table.concat(parts, ", ")
end

-- The most points one player can earn in a round (the boss has its own,
-- higher cap). Junk (NaN, negative) counts as 0.
function Rules.capRoundPoints(points: number, isBoss: boolean): number
	local cap = if isBoss then Config.Points.BossMaxPerRound else Config.Points.MaxPerRound
	if not (points > 0) then
		return 0
	end
	return math.min(math.floor(points), cap)
end

-- The most EXP one player can earn in a round (same idea as points).
function Rules.capRoundExp(exp: number, isBoss: boolean): number
	local cap = if isBoss then Config.Points.BossMaxExpPerRound else Config.Points.MaxExpPerRound
	if not (exp > 0) then
		return 0
	end
	return math.min(math.floor(exp), cap)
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

-- Sprint --------------------------------------------------------------------
-- Maths for Sprint.luau (server and client). Stamina is counted in seconds
-- of sprinting: 0 .. Config.Movement.SprintMax.

-- Stamina after `dt` seconds: drains 1 per second while sprinting, else
-- recharges SprintRecharge per second. Always stays between 0 and the max.
function Rules.sprintStamina(stamina: number, dt: number, sprinting: boolean): number
	local move = Config.Movement
	local change = if sprinting then -dt else dt * move.SprintRecharge
	return math.clamp(stamina + change, 0, move.SprintMax)
end

-- May a sprint start (or go on)? `exhausted` is true after stamina ran out
-- and means a short rest (SprintRestart seconds of stamina) is needed first.
function Rules.sprintAllowed(stamina: number, exhausted: boolean, now: number, fireLockUntil: number): boolean
	if now < fireLockUntil then
		return false
	end
	local needed = if exhausted then Config.Movement.SprintRestart else 0
	return stamina > needed
end

-- The speed the server sets while sprinting or not. A speed of 0 (frozen,
-- downed) stays 0.
function Rules.sprintSpeed(speed: number, sprinting: boolean): number
	if speed <= 0 then
		return 0
	end
	return if sprinting then speed * Config.Movement.SprintMultiplier else speed
end

-- Client feel: moves `current` speed toward `target` over `dt` seconds.
-- A target of 0 (freeze, downed) or a current speed of 0 (just unfrozen)
-- applies at once. Otherwise a full sprint step (speed * (mult - 1) / mult)
-- takes SprintAccel seconds up and SprintDecel seconds down.
function Rules.easeSpeed(current: number, target: number, dt: number): number
	if target <= 0 then
		return 0
	end
	if current <= 0 then
		return target
	end
	local move = Config.Movement
	local step = math.max(current, target) * (move.SprintMultiplier - 1) / move.SprintMultiplier
	if target > current then
		return math.min(target, current + step / move.SprintAccel * dt)
	end
	return math.max(target, current - step / move.SprintDecel * dt)
end

-- Movement checks ----------------------------------------------------------
-- Characters move on each player's device, so the server checks the
-- positions it sees. These are kept generous: a false alarm hurts an
-- honest player more than a missed cheat hurts the game.

-- Did the character move further sideways in `dt` seconds than walking
-- (plus lag slack) allows? Falling and jumping (up/down) are ignored.
function Rules.sidewaysDistance(from: Vector3, to: Vector3): number
	local dx, dz = to.X - from.X, to.Z - from.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- `extra` = extra studs allowed this check (an excuse window's distance
-- budget for a launch the server sent; 0/nil = none).
function Rules.movedTooFar(from: Vector3, to: Vector3, walkSpeed: number, dt: number, extra: number?): boolean
	local anti = Config.AntiCheat
	local sideways = Rules.sidewaysDistance(from, to)
	local allowed = math.max(walkSpeed, 0) * anti.SpeedTolerance * dt + anti.SpeedSlack + math.max(extra or 0, 0)
	-- NaN (a broken position) never compares as smaller, so treat it as too far.
	return not (sideways <= allowed)
end

-- Sustained speed (leaky bucket). Returns the new "debt": the old debt plus
-- the studs moved beyond WalkSpeed * SustainedTolerance * dt (+ `extra`),
-- never below 0, so slow walking pays it back. Beyond Config.AntiCheat.
-- SpeedDebtLimit (Rules.speedingTooLong) the player is speed hacking.
function Rules.speedDebt(debt: number, sideways: number, walkSpeed: number, dt: number, extra: number?): number
	local anti = Config.AntiCheat
	local allowed = math.max(walkSpeed, 0) * anti.SustainedTolerance * dt + math.max(extra or 0, 0)
	local over = sideways - allowed
	if over ~= over then
		return math.huge -- NaN position
	end
	return math.max(0, debt + over)
end

function Rules.speedingTooLong(debt: number): boolean
	return debt > Config.AntiCheat.SpeedDebtLimit
end

-- Excuse windows: the server launches someone (knockback, Dash, charge,
-- leap, blink), so the movement check must allow that one move. An excuse
-- is { untilTime, distance }: it ends after `seconds` (+ ExcuseLag) and lets
-- `distance` extra studs through in total. Both are capped, and a new
-- excuse only extends a live one up to the same caps, so many small
-- excuses can't add up to a long teleport.
type Excuse = { untilTime: number, distance: number }

function Rules.mergeExcuse(current: Excuse?, now: number, seconds: number, distance: number): Excuse
	local anti = Config.AntiCheat
	local safeSeconds = math.clamp(seconds == seconds and seconds or 0, 0, anti.MaxExcuseSeconds)
	local safeDistance = math.clamp(distance == distance and distance or 0, 0, anti.MaxExcuseDistance)
	local untilTime = now + safeSeconds + anti.ExcuseLag
	if current ~= nil and current.untilTime > now then
		untilTime = math.max(untilTime, current.untilTime)
		safeDistance = math.min(safeDistance + current.distance, anti.MaxExcuseDistance)
	end
	return { untilTime = untilTime, distance = safeDistance }
end

-- How many extra studs an excuse allows right now (0 once it has ended).
function Rules.excuseDistance(excuse: Excuse?, now: number): number
	if excuse and excuse.untilTime > now then
		return excuse.distance
	end
	return 0
end

-- The excuse after a check that saw `sideways` studs of movement: the
-- distance used up is gone for good. nil once the window has ended.
function Rules.spendExcuse(excuse: Excuse?, now: number, sideways: number): Excuse?
	if not excuse or excuse.untilTime <= now then
		return nil
	end
	return { untilTime = excuse.untilTime, distance = math.max(0, excuse.distance - sideways) }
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

-- Round stats and MVP -----------------------------------------------------

-- How well someone played, for picking the MVP: damage, healing and
-- kills (a kill is worth 100 damage).
function Rules.mvpScore(stats: Stats?): number
	if not stats then
		return 0
	end
	return stats.Damage + stats.Healing + stats.Kills * 100
end

-- The MVP: the entry with the best mvpScore (the first one on a tie).
-- `entries` is a list of { key = any, stats = Stats }. Nil if nobody
-- scored anything.
function Rules.pickMvp(entries: { { key: any, stats: Stats? } }): any
	local bestKey, bestScore = nil, 0
	for _, entry in entries do
		local score = Rules.mvpScore(entry.stats)
		if score > bestScore then
			bestKey, bestScore = entry.key, score
		end
	end
	return bestKey
end

-- The live damage meter: the `count` entries with the most damage, most
-- first (ties by name, so the list doesn't flicker). Entries with no
-- damage are left out. `entries` is a list of { name = string, damage = number }.
function Rules.topDamage(entries: { { name: string, damage: number } }, count: number): { { name: string, damage: number } }
	local list = {}
	for _, entry in entries do
		if typeof(entry.damage) == "number" and entry.damage > 0 then
			table.insert(list, entry)
		end
	end
	table.sort(list, function(a, b)
		if a.damage ~= b.damage then
			return a.damage > b.damage
		end
		return a.name < b.name
	end)
	local top = {}
	for i = 1, math.min(count, #list) do
		top[i] = list[i]
	end
	return top
end

-- Last Human ---------------------------------------------------------------

-- The Last Human: the one fighter still standing, but only in a round that
-- started with at least two fighters. `standing` lists the fighters who
-- are alive and not downed. Nil when there's no Last Human.
function Rules.lastHuman(standing: { any }, fightersAtStart: number): any
	if fightersAtStart >= 2 and #standing == 1 then
		return standing[1]
	end
	return nil
end

-- Buffs: the combined multipliers of every active buff (each a table with
-- optional Damage and Speed multipliers). Junk values count as 1, and the
-- result is kept between 0.25 and 4 so a data typo can't break a round.
function Rules.combineBuffs(buffs: { [any]: { Damage: number?, Speed: number? } }): (number, number)
	local damage, speed = 1, 1
	for _, buff in buffs do
		local d, s = buff.Damage, buff.Speed
		if typeof(d) == "number" and d == d and d > 0 then
			damage *= d
		end
		if typeof(s) == "number" and s == s and s > 0 then
			speed *= s
		end
	end
	return math.clamp(damage, 0.25, 4), math.clamp(speed, 0.25, 4)
end

-- Revives ------------------------------------------------------------------

-- Did someone really hold the revive button? `started` is when the server
-- saw the hold begin (nil = it never did), `now` the current time and
-- `holdTime` the prompt's HoldDuration. A little slack for network lag.
function Rules.heldLongEnough(started: number?, now: number, holdTime: number): boolean
	return started ~= nil and now - started >= holdTime * 0.8
end

-- Callouts -----------------------------------------------------------------

-- Is `choice` (sent by a client, so it can be anything) the number of one
-- of the `count` callout messages?
function Rules.isValidCallout(choice: unknown, count: number): boolean
	return typeof(choice) == "number" and choice == math.floor(choice) and choice >= 1 and choice <= count
end

-- Supply drops and hazards --------------------------------------------------

-- Picks one item from a list of tables with a Weight (a missing or bad
-- Weight counts as 0). `roll` is a number from 0 up to (not including) 1
-- (the game passes math.random(); tests pass a fixed one). Nil for an
-- empty list or all-zero weights.
function Rules.pickWeighted<T>(items: { T }, roll: number): T?
	local total = 0
	local function weightOf(item: any): number
		local w = item.Weight
		return if typeof(w) == "number" and w == w and w > 0 then w else 0
	end
	for _, item in items do
		total += weightOf(item)
	end
	if total <= 0 then
		return nil
	end
	local target = math.clamp(roll, 0, 0.999999) * total
	for _, item in items do
		target -= weightOf(item)
		if target < 0 then
			return item
		end
	end
	return nil
end

-- The hazards an arena turns on: its "Hazards" attribute is a list of
-- names separated by commas. Names not in `known` (Shared/Hazards) are
-- skipped, and each name counts once. Anything that isn't a string = none.
function Rules.parseHazards(attribute: unknown, known: { [string]: any }): { string }
	local list = {}
	if typeof(attribute) ~= "string" then
		return list
	end
	for name in string.gmatch(attribute :: string, "[^,]+") do
		name = string.match(name, "^%s*(.-)%s*$") :: string
		if known[name] and not table.find(list, name) then
			table.insert(list, name)
		end
	end
	return list
end

-- Boss pick ----------------------------------------------------------------

-- Picks the next boss from `candidates` (a list; usually Players).
-- Never `lastBoss` twice in a row when there's someone else.
-- `queue` (only when Config.BossQueue is on) maps candidates to their
-- queue points: the most points wins. Without a queue it's random.
-- `roll(n)` returns a whole number from 1 to n (math.random in the game).
function Rules.pickBoss(candidates: { any }, lastBoss: any, queue: { [any]: number }?, roll: (number) -> number): any
	local pool = {}
	for _, candidate in candidates do
		if candidate ~= lastBoss then
			table.insert(pool, candidate)
		end
	end
	if #pool == 0 then
		pool = table.clone(candidates)
	end
	if #pool == 0 then
		return nil
	end
	if queue then
		local best = -math.huge
		local leaders = {}
		for _, candidate in pool do
			local points = queue[candidate] or 0
			if points > best then
				best = points
				leaders = { candidate }
			elseif points == best then
				table.insert(leaders, candidate)
			end
		end
		pool = leaders
	end
	return pool[math.clamp(roll(#pool), 1, #pool)]
end

-- After a round with the boss queue on: every player who fought (not the
-- boss) gains `perRound` points; the boss goes back to 0. Changes `queue`.
function Rules.updateQueue(queue: { [any]: number }, fighters: { any }, boss: any, perRound: number)
	for _, fighter in fighters do
		queue[fighter] = (queue[fighter] or 0) + perRound
	end
	queue[boss] = 0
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

-- Dev "Drop Mythic crate": which crate item to force. `items` is
-- Shared/SupplyDrops.luau. `wanted` = a Mythic weapon's name, or nil for a
-- random Mythic (using `roll`, 0 <= roll < 1). Anything else, or a name that
-- isn't a Mythic item (e.g. "Medkit"), gives nil.
function Rules.pickMythicItem(items: { any }, wanted: unknown, roll: number): any?
	local mythics = {}
	for _, item in items do
		if item.Weapon ~= nil then
			table.insert(mythics, item)
		end
	end
	if #mythics == 0 then
		return nil
	end
	if wanted == nil then
		return mythics[math.clamp(math.floor(roll * #mythics) + 1, 1, #mythics)]
	end
	if typeof(wanted) ~= "string" then
		return nil
	end
	for _, item in mythics do
		if item.Name == wanted then
			return item
		end
	end
	return nil
end

-- Dev solo NPC opponent (src/server/DevNpc.luau) ---------------------------
-- The AI's decisions are pure maths so the tests can check them.

-- The solo opponent choices, in the order the dev panel cycles them.
-- "" = none (the dev plays the boss against training dummies).
Rules.SOLO_NPC_KINDS = { "", "Boss", "Dummy" }

-- The next choice after `current` (anything unknown counts as "").
function Rules.nextSoloNpc(current: unknown): string
	local index = table.find(Rules.SOLO_NPC_KINDS, current) or 1
	return Rules.SOLO_NPC_KINDS[index % #Rules.SOLO_NPC_KINDS + 1]
end

-- True for a valid saved choice ("" / "Boss" / "Dummy").
function Rules.isSoloNpc(value: unknown): boolean
	return table.find(Rules.SOLO_NPC_KINDS, value) ~= nil
end

-- How close an NPC walks to its target before it stops and attacks.
-- Melee attacks go right up to the hit sphere; ranged ones stop at
-- `rangedStop` studs (or less if the weapon can't reach that far).
function Rules.npcStopDistance(attack: { [string]: any }, rangedStop: number): number
	if attack.Kind == "Melee" then
		return math.max(1, (attack.Reach or 0) + (attack.Radius or 0) * 0.5)
	end
	return math.min(rangedStop, (attack.Range or rangedStop) * 0.8)
end

-- Can the NPC use its main attack at this distance?
function Rules.npcInAttackRange(attack: { [string]: any }, distance: number): boolean
	if attack.Kind == "Melee" then
		return distance <= (attack.Reach or 0) + (attack.Radius or 0) * 0.8
	end
	return distance <= (attack.Range or 0) * 0.9
end

-- Should the NPC fire this boss ability now? (Cooldowns are checked by
-- BossAbilities; this only says whether the moment makes sense.)
-- `minions` = how many of its summoned minions are alive.
function Rules.npcShouldUseAbility(ability: { [string]: any }, distance: number, minions: number): boolean
	local kind = ability.Kind
	if kind == "Slam" then
		return distance <= (ability.Radius or 0) * 0.8
	elseif kind == "Charge" then
		local reach = (ability.Speed or 0) * (ability.Duration or 0)
		return distance >= 12 and distance <= reach * 0.9
	elseif kind == "Leap" then
		return distance >= 25 and distance <= (ability.Range or 0)
	elseif kind == "Blink" then
		return distance >= 30 and distance <= (ability.Range or 0) + 20
	elseif kind == "Meteor" then
		return distance <= (ability.Range or 0)
	elseif kind == "Summon" then
		return minions == 0 and distance <= 90
	end
	return false
end

-- Boss costumes (ServerStorage.BossModels, see BossCostume.luau) ------------

-- Which colour an R15 body part takes when a costume says `StripAvatar`:
-- "Skin" (face, hands), "Shirt" (torso and arms), "Pants" (hips, legs, feet).
-- nil for a name that isn't a recolourable body part (HumanoidRootPart, typos).
local COSTUME_COLOR_GROUP = {
	Head = "Skin",
	LeftHand = "Skin",
	RightHand = "Skin",
	UpperTorso = "Shirt",
	LeftUpperArm = "Shirt",
	RightUpperArm = "Shirt",
	LeftLowerArm = "Shirt",
	RightLowerArm = "Shirt",
	LowerTorso = "Pants",
	LeftUpperLeg = "Pants",
	RightUpperLeg = "Pants",
	LeftLowerLeg = "Pants",
	RightLowerLeg = "Pants",
	LeftFoot = "Pants",
	RightFoot = "Pants",
}

function Rules.costumeColorGroup(partName: any): string?
	return COSTUME_COLOR_GROUP[partName]
end

-- Can a costume part be welded to this limb? Any body part, or the root
-- (for a cape on the back).
function Rules.isCostumeLimb(limbName: any): boolean
	return limbName == "HumanoidRootPart" or COSTUME_COLOR_GROUP[limbName] ~= nil
end

return Rules
