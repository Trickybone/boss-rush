-- Saves each player's points, weapons and wins between visits (DataStore),
-- and runs the weapon shop.
--
-- Saved per player: Points, Owned (weapon names), Equipped, Wins.
-- Shared with the client as player attributes:
--   Points          points to spend in the shop
--   OwnedWeapons    comma-separated weapon names (what the shop shows)
--   EquippedWeapon  the weapon you get next round
--   OwnedGadgets    comma-separated gadget ids (Shared/Gadgets.luau)
--   EquippedGadget  the gadget in your Utility slot ("" = none)
--   Level, LevelExp, LevelExpNeeded, TotalExp, Title, DailyStreak,
--   Skill_<id> (uses of each skill), WeaponBonuses and BossMastery (JSON)
--                   progression, shown on the HUD, shop and profile panel
-- Points, Wins and Level also show on the leaderboard (leaderstats).
--
-- Progression (EXP, skills, weapon bonus stats, boss mastery, the daily
-- reward) is saved in Data.Progress. The maths is in
-- Shared/ProgressionRules.luau; the numbers are in Shared/Progression.luau.
--
-- Also runs the cosmetics shop (Cosmetics.luau): saved as Cosmetics
-- (owned ids) and EquippedCosmetics (slot -> id), shared as attributes:
--   OwnedCosmetics     comma-separated cosmetic ids
--   EquippedCosmetics  comma-separated ids of the equipped cosmetics
--
-- DataStores only work in a published game. In Studio you must also turn
-- on Game Settings > Security > "Enable Studio Access to API Services".
-- If loading fails, the player plays with defaults and nothing is saved,
-- so a hiccup can never wipe their real progress.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Weapons = require(Shared.Weapons)
local Gadgets = require(Shared.Gadgets)
local Rules = require(Shared.Rules)
local ProgressionRules = require(Shared.ProgressionRules)
local Progression = require(Shared.Progression)
local Cosmetics = require(Shared.Cosmetics)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = {}

type Data = Rules.Data

type Session = {
	data: Data,
	canSave: boolean, -- false if loading failed: never overwrite real data
	leaving: boolean?, -- the final save (which releases the lock) has started
	lockId: string, -- this session's own lock id (server id + a fresh GUID)
}

-- Unique per server. Each session's lock id is this plus a fresh GUID, so
-- even a quick leave-and-rejoin on the SAME server sees the old session's
-- lock and waits for its final save, instead of loading stale data.
local SERVER_ID = HttpService:GenerateGUID(false)

local STORE_NAME = "PlayerData_v1"
local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("DataStore unavailable, progress won't be saved:", result)
	end
end

local studioUnlockAll = Config.StudioUnlockAll and RunService:IsStudio()

local sessions: { [Player]: Session } = {}
-- When each player last changed their equipped weapon. Every change is
-- sent to all clients (an attribute), so spamming it is rate limited.
local lastEquipAt: { [Player]: number } = {}
local lastGadgetEquipAt: { [Player]: number } = {}
local EQUIP_COOLDOWN = 0.25
local lastTitleAt: { [Player]: number } = {}
-- Skill uses earned this round, per player and skill (for the per-round
-- cap in Progression.MaxSkillUsesPerRound). Cleared by startRound().
local roundUses: { [Player]: { [string]: number } } = {}

-- Every boss definition, by id (file name), for mastery titles.
local bossDefs: { [string]: any } = {}
for _, module in Shared.Bosses:GetChildren() do
	if module:IsA("ModuleScript") then
		bossDefs[module.Name] = require(module) :: any
	end
end
-- Same for equipping cosmetics (separate, so the two don't block each other).
local lastCosmeticAt: { [Player]: number } = {}

-- The pure rules (default data, sanitising, shop checks) live in
-- Shared/Rules.luau so the automated tests can check them.
local defaultData = Rules.defaultData
local sanitize = Rules.sanitize

local function storeKey(player: Player): string
	return `u_{player.UserId}`
end

-- Does the player really own this weapon (ignoring the Studio unlock)?
function PlayerData.isUnlocked(player: Player, name: string): boolean
	local session = sessions[player]
	return session ~= nil and session.data.Owned[name] == true
end

-- Can the player use this weapon right now?
function PlayerData.canUse(player: Player, name: string): boolean
	if Weapons[name] == nil or Weapons[name].DropOnly then
		return false
	end
	return studioUnlockAll or PlayerData.isUnlocked(player, name)
end

function PlayerData.getEquipped(player: Player): string
	local session = sessions[player]
	local equipped = session and session.data.Equipped
	if equipped and PlayerData.canUse(player, equipped) then
		return equipped
	end
	return Config.StarterWeapon
end

-- Can the player use this gadget (owns it, or the Studio unlock is on)?
function PlayerData.canUseGadget(player: Player, id: string): boolean
	if Gadgets[id] == nil then
		return false
	end
	local session = sessions[player]
	return studioUnlockAll or (session ~= nil and session.data.OwnedGadgets[id] == true)
end

-- The gadget in the player's Utility slot, or nil for none.
function PlayerData.getGadget(player: Player): string?
	local session = sessions[player]
	local id = session and session.data.EquippedGadget
	if id and id ~= "" and PlayerData.canUseGadget(player, id) then
		return id
	end
	return nil
end

-- Copies the data into attributes/leaderstats so the client can see it.
local function publish(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	local names = {}
	for name in Weapons do
		if PlayerData.canUse(player, name) then
			table.insert(names, name)
		end
	end
	table.sort(names)
	player:SetAttribute("OwnedWeapons", table.concat(names, ","))
	player:SetAttribute("EquippedWeapon", session.data.Equipped)
	local gadgetIds = {}
	for id in Gadgets do
		if PlayerData.canUseGadget(player, id) then
			table.insert(gadgetIds, id)
		end
	end
	table.sort(gadgetIds)
	player:SetAttribute("OwnedGadgets", table.concat(gadgetIds, ","))
	player:SetAttribute("EquippedGadget", session.data.EquippedGadget)
	player:SetAttribute("Points", session.data.Points)

	-- Progression.
	local progress = session.data.Progress
	local level, into, needed = ProgressionRules.levelFromExp(progress.Exp)
	player:SetAttribute("Level", level)
	player:SetAttribute("LevelExp", into)
	player:SetAttribute("LevelExpNeeded", needed)
	player:SetAttribute("TotalExp", progress.Exp)
	player:SetAttribute("DailyStreak", progress.DailyStreak)
	for id in Progression.Skills do
		player:SetAttribute(`Skill_{id}`, progress.Skills[id] or 0)
	end
	player:SetAttribute("WeaponBonuses", HttpService:JSONEncode(progress.Bonuses))
	player:SetAttribute("BossMastery", HttpService:JSONEncode(progress.Mastery))
	-- A saved title is only shown while it's still earned (titles can be
	-- renamed or removed in the data files).
	local title = progress.Title
	if title ~= "" and not ProgressionRules.isTitleEarned(progress, bossDefs, title) then
		title = ""
	end
	player:SetAttribute("Title", title)
	local cosmeticIds = {}
	for id in Cosmetics do
		if PlayerData.canUseCosmetic(player, id) then
			table.insert(cosmeticIds, id)
		end
	end
	table.sort(cosmeticIds)
	player:SetAttribute("OwnedCosmetics", table.concat(cosmeticIds, ","))
	local equippedIds = {}
	for _, id in session.data.EquippedCosmetics do
		table.insert(equippedIds, id)
	end
	table.sort(equippedIds)
	player:SetAttribute("EquippedCosmetics", table.concat(equippedIds, ","))

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local points = leaderstats:FindFirstChild("Points") :: IntValue?
		local wins = leaderstats:FindFirstChild("Wins") :: IntValue?
		local levelValue = leaderstats:FindFirstChild("Level") :: IntValue?
		if points then
			points.Value = session.data.Points
		end
		if wins then
			wins.Value = session.data.Wins
		end
		if levelValue then
			levelValue.Value = level
		end
	end
end

-- A progression message (level up, new title, daily reward) for one
-- player. Shown as a small note that stacks, so several at once (e.g. at
-- the end of a round) don't hide each other or the round announcements.
local function tell(player: Player, text: string)
	Remotes.ProgressNotice:FireClient(player, text)
end

-- The daily login reward, once per UTC day. Only when this session's data
-- loaded (or in Studio, where nothing is saved anyway), so a failed load
-- can't hand out a reward that's then never recorded.
function PlayerData.checkDaily(player: Player)
	local session = sessions[player]
	if not session or not (session.canSave or RunService:IsStudio()) then
		return
	end
	local progress = session.data.Progress
	local reward = ProgressionRules.claimDaily(progress, ProgressionRules.dayNumber(os.time()))
	if reward > 0 then
		session.data.Points += reward
		publish(player)
		local streak = progress.DailyStreak
		local streakText = if streak > 1 then ` ({streak} days in a row!)` else ""
		tell(player, `Daily reward: +{reward} points{streakText}`)
	end
end

-- Saves the player's data. `release` = this is the last save (they're
-- leaving or the server is closing): it also removes the session lock.
-- UpdateAsync checks the lock and writes in one step, so if another server
-- has taken the data over meanwhile we write nothing (never overwrite theirs).
local function save(player: Player, release: boolean?)
	local session = sessions[player]
	if not (session and session.canSave and store) then
		return
	end
	if session.leaving and not release then
		return -- the final save is on its way; an autosave must not re-lock
	end
	if release then
		session.leaving = true
	end
	local dataStore = store :: DataStore
	-- DataStores sometimes fail for a moment: try a few times before
	-- giving up, so a hiccup when someone leaves doesn't lose their points.
	for attempt = 1, 3 do
		local lostLock = false
		local ok, err = pcall(function()
			dataStore:UpdateAsync(storeKey(player), function(old)
				if session.leaving and not release then
					return nil -- the final save came first: don't re-lock after it
				end
				local lock = if typeof(old) == "table" then old.SessionLock else nil
				if Rules.lockedByOther(lock, session.lockId, os.time(), Config.LockTimeout) then
					lostLock = true
					return nil -- cancel: someone else owns this data now
				end
				lostLock = false
				return Rules.dataToSave(session.data, session.lockId, os.time(), not release), { player.UserId }
			end)
		end)
		if ok then
			if lostLock then
				session.canSave = false
				warn(`{player.Name}'s data is locked by another server: not saving from this one.`)
			end
			return
		end
		warn(`Failed to save data for {player.Name} (attempt {attempt}):`, err)
		if session.leaving and not release then
			return
		end
		if attempt < 3 then
			task.wait(1)
		end
	end
end

-- Removes our lock from a player's save without changing anything else
-- (used when they leave while their data was still loading).
local function releaseLock(userId: number, lockId: string)
	local dataStore = store :: DataStore
	for _ = 1, 3 do
		local ok = pcall(function()
			dataStore:UpdateAsync(`u_{userId}`, function(old)
				if typeof(old) ~= "table" or typeof(old.SessionLock) ~= "table" or old.SessionLock.Id ~= lockId then
					return nil -- not ours: leave it alone
				end
				local new = table.clone(old)
				new.SessionLock = nil
				return new, { userId }
			end)
		end)
		if ok then
			return
		end
		task.wait(1)
	end
end

local function load(player: Player)
	local session: Session = { data = defaultData(), canSave = false, lockId = `{SERVER_ID}:{HttpService:GenerateGUID(false)}` }
	sessions[player] = session

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local points = Instance.new("IntValue")
	points.Name = "Points"
	points.Parent = leaderstats
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = leaderstats
	local level = Instance.new("IntValue")
	level.Name = "Level"
	level.Value = 1
	level.Parent = leaderstats
	leaderstats.Parent = player

	if store then
		local dataStore = store :: DataStore
		local startedAt = os.clock()
		local attempt = 0
		while player.Parent and attempt < 3 do
			-- Takes the session lock and reads the data in one UpdateAsync, so
			-- two servers can't both load the same save.
			local locked = false
			local ok, raw = pcall(function()
				return dataStore:UpdateAsync(storeKey(player), function(old)
					local current = if typeof(old) == "table" then old else {}
					if Rules.lockedByOther(current.SessionLock, session.lockId, os.time(), Config.LockTimeout) then
						locked = true
						return nil -- cancel: another server has this player
					end
					locked = false
					local new = table.clone(current)
					new.SessionLock = { Id = session.lockId, At = os.time() }
					return new, { player.UserId }
				end)
			end)
			if ok and locked then
				-- Probably the server they just left is still saving. Wait a
				-- little for it to let go (this doesn't use up an attempt).
				if os.clock() - startedAt >= Config.LockWait then
					warn(`{player.Name}'s data is in use by another server; playing without saving.`)
					-- Later, so the player's screen is ready to show it.
					task.delay(8, function()
						if player.Parent then
							tell(player, "Your data is still in use by another server, so this visit won't be saved. Rejoin in a few minutes.")
						end
					end)
					break
				end
				task.wait(Config.LockRetry)
			elseif ok then
				if not player.Parent then
					-- Left while we were waiting: let go of the lock again.
					task.spawn(releaseLock, player.UserId, session.lockId)
					return
				end
				session.data = sanitize(raw)
				session.canSave = true
				-- Owned weapons from before bonus stats existed (and the
				-- starter weapon on a first visit) roll their bonus now.
				ProgressionRules.fillMissingBonuses(session.data.Progress, session.data.Owned, math.random)
				break
			else
				attempt += 1
				warn(`Loading data for {player.Name} failed (attempt {attempt}):`, raw)
				if RunService:IsStudio() then
					break -- usually means API access is off in Studio; don't wait
				end
				task.wait(2)
			end
		end
	end
	if not session.canSave then
		warn(`{player.Name} is playing without saving this session.`)
		if RunService:IsStudio() then
			session.data.Points = Config.StudioTestPoints or 0
			-- So the starter weapon's bonus can be seen in Studio too.
			ProgressionRules.fillMissingBonuses(session.data.Progress, session.data.Owned, math.random)
		end
	end
	if player.Parent then
		publish(player)
		-- A moment later, so the player's screen is ready to show it.
		task.delay(6, function()
			if player.Parent then
				PlayerData.checkDaily(player)
			end
		end)
	end
end

function PlayerData.addPoints(player: Player, amount: number)
	local session = sessions[player]
	if session and amount > 0 then
		session.data.Points += math.floor(amount)
		publish(player)
	end
end

function PlayerData.priceOf(name: string): number?
	local weapon = Weapons[name]
	if not weapon then
		return nil
	end
	return Rules.priceOf(weapon)
end

-- Shop purchase. Returns (success, message for the player).
local function onBuyWeapon(player: Player, name: unknown): (boolean, string)
	local session = sessions[player]
	if not session then
		return false, "Your data is still loading."
	end
	local ok, problem = Rules.checkPurchase(session.data, name)
	if not ok then
		return false, problem :: string
	end
	local price = PlayerData.priceOf(name :: string) :: number

	session.data.Points -= price
	session.data.Owned[name] = true
	session.data.Equipped = name
	-- Every bought weapon rolls one random bonus stat (size by rarity).
	local bonus = ProgressionRules.rollBonus(Weapons[name], math.random)
	session.data.Progress.Bonuses[name] = bonus
	publish(player)
	task.spawn(save, player)
	return true, `Bought {name}, rolled {ProgressionRules.describeBonus(bonus)}! It's equipped for next round.`
end

-- Cosmetics ---------------------------------------------------------------

-- Can the player use this cosmetic (owned, or Studio unlocks everything)?
function PlayerData.canUseCosmetic(player: Player, id: string): boolean
	local session = sessions[player]
	if session == nil or Cosmetics[id] == nil then
		return false
	end
	return studioUnlockAll or session.data.Cosmetics[id] == true
end

-- The cosmetic the player has equipped in a slot ("Trail", "WeaponSkin",
-- "KillEffect" or "BossSkin:<boss id>"), as its Cosmetics.luau entry, or nil.
function PlayerData.getCosmetic(player: Player, slot: string): any?
	local session = sessions[player]
	local id = session and session.data.EquippedCosmetics[slot]
	if id and PlayerData.canUseCosmetic(player, id) then
		return Cosmetics[id]
	end
	return nil
end

-- Cosmetics shop purchase. Returns (success, message for the player).
local function onBuyCosmetic(player: Player, id: unknown): (boolean, string)
	local session = sessions[player]
	if not session then
		return false, "Your data is still loading."
	end
	local ok, problem = Rules.checkCosmeticPurchase(session.data, id)
	if not ok then
		return false, problem :: string
	end
	local item = Cosmetics[id :: string]
	session.data.Points -= item.Price
	session.data.Cosmetics[id :: string] = true
	session.data.EquippedCosmetics[Rules.cosmeticSlot(item)] = id :: string
	publish(player)
	task.spawn(save, player)
	return true, `Bought {item.DisplayName}! It's equipped.`
end

-- Equips a cosmetic, or takes it off if it's already equipped.
local function onEquipCosmetic(player: Player, id: unknown)
	local session = sessions[player]
	if not session or typeof(id) ~= "string" or not PlayerData.canUseCosmetic(player, id) then
		return
	end
	if not Rules.throttle(lastCosmeticAt, player, os.clock(), EQUIP_COOLDOWN) then
		return
	end
	if Rules.toggleCosmetic(session.data, id, true) then
		publish(player)
	end
end

-- Gadget shop purchase (Utility section). Returns (success, message).
local function onBuyGadget(player: Player, id: unknown): (boolean, string)
	local session = sessions[player]
	if not session then
		return false, "Your data is still loading."
	end
	local ok, problem = Rules.checkGadgetPurchase(session.data, id)
	if not ok then
		return false, problem :: string
	end
	local gadget = Gadgets[id :: string]
	session.data.Points -= Rules.priceOf(gadget)
	session.data.OwnedGadgets[id :: string] = true
	session.data.EquippedGadget = id :: string
	publish(player)
	task.spawn(save, player)
	return true, `Bought {gadget.DisplayName}! It's in your Utility slot for next round.`
end

-- Puts a gadget in the Utility slot ("" empties it).
local function onEquipGadget(player: Player, id: unknown)
	local session = sessions[player]
	if not session or typeof(id) ~= "string" then
		return
	end
	if id ~= "" and not PlayerData.canUseGadget(player, id) then
		return
	end
	if session.data.EquippedGadget == id then
		return
	end
	if not Rules.throttle(lastGadgetEquipAt, player, os.clock(), EQUIP_COOLDOWN) then
		return
	end
	session.data.EquippedGadget = id
	publish(player)
end

function PlayerData.addWin(player: Player)
	local session = sessions[player]
	if session then
		session.data.Wins += 1
		publish(player)
	end
end

-- Progression ---------------------------------------------------------------

-- The player's progress (EXP, skills, bonuses...), or nil if they've
-- left. While their save is still loading this is the default progress
-- (anything earned then is replaced when the save arrives). Read it
-- freely; change it only through the functions below.
function PlayerData.getProgress(player: Player): ProgressionRules.Progress?
	local session = sessions[player]
	return session and session.data.Progress
end

-- The rolled bonus stat of a weapon the player owns, or nil.
function PlayerData.weaponBonus(player: Player, name: string): ProgressionRules.Bonus?
	local progress = PlayerData.getProgress(player)
	return progress and progress.Bonuses[name]
end

-- Adds EXP (from a round). Level-ups pay their rewards from
-- Progression.LevelRewards and tell the player.
function PlayerData.addExp(player: Player, amount: number)
	local session = sessions[player]
	if not session or not (amount > 0) then
		return
	end
	local progress = session.data.Progress
	local oldLevel = ProgressionRules.levelFromExp(progress.Exp)
	progress.Exp = math.min(progress.Exp + math.floor(amount), 1e9)
	local newLevel = ProgressionRules.levelFromExp(progress.Exp)
	if newLevel > oldLevel then
		local points, titles = ProgressionRules.levelRewards(oldLevel, newLevel)
		session.data.Points += points
		local extras = {}
		if points > 0 then
			table.insert(extras, `+{points} points`)
		end
		if #titles > 0 then
			table.insert(extras, `new title: {table.concat(titles, ", ")}`)
		end
		local suffix = if #extras > 0 then `  ({table.concat(extras, ", ")})` else ""
		tell(player, `Level up! You're level {newLevel}{suffix}`)
	end
	publish(player)
end

-- Clears the per-round skill use counts (called when a round starts).
function PlayerData.startRound()
	table.clear(roundUses)
end

-- Counts uses of a skill (Progression.Skills). Capped per round. When the
-- skill levels up, the player is told. The new level applies at once,
-- except Move Speed: walk speed is set when a round starts, so it applies
-- from the next round.
-- True during a dev solo NPC round (RoundManager): skills don't grow, so a
-- dev test never changes anyone's save.
PlayerData.skillsPaused = false

function PlayerData.addSkillUses(player: Player, skillId: string, amount: number)
	local session = sessions[player]
	if PlayerData.skillsPaused or not session or Progression.Skills[skillId] == nil then
		return
	end
	local counts = roundUses[player]
	if not counts then
		counts = {}
		roundUses[player] = counts
	end
	local allowed = ProgressionRules.allowedUses(skillId, counts[skillId] or 0, amount)
	if allowed <= 0 then
		return
	end
	counts[skillId] = (counts[skillId] or 0) + allowed
	local skills = session.data.Progress.Skills
	local skill = Progression.Skills[skillId]
	local cap = ProgressionRules.usesForLevel(skillId, skill.MaxLevel)
	local before = skills[skillId] or 0
	if before >= cap then
		return -- already maxed
	end
	local after = math.min(before + allowed, cap)
	skills[skillId] = after
	local oldLevel = ProgressionRules.skillLevel(skillId, before)
	local newLevel = ProgressionRules.skillLevel(skillId, after)
	-- Uses change many times a second (every shot, every step), so the
	-- attribute is only sent on a level-up; publish() at round end
	-- refreshes the rest.
	if newLevel > oldLevel then
		player:SetAttribute(`Skill_{skillId}`, after)
		local bonus = math.floor(ProgressionRules.skillBonus(skillId, after) * 1000 + 0.5) / 10
		local when = if skillId == "MoveSpeed" then " from next round" else ""
		tell(player, `{skill.Name} is now level {newLevel}! (+{bonus}%{when})`)
	end
end

-- A round won as this boss (id = the boss file's name). Unlocks mastery
-- titles (in each boss file's Mastery list).
function PlayerData.addBossWin(player: Player, bossId: string)
	local session = sessions[player]
	local def = bossDefs[bossId]
	if not session or not def then
		return
	end
	local mastery = session.data.Progress.Mastery
	local wins = (mastery[bossId] or 0) + 1
	mastery[bossId] = wins
	for _, step in ProgressionRules.masterySteps(def) do
		if step.Wins == wins then
			tell(player, `New title unlocked: {step.Title}! Pick it in your Profile.`)
		end
	end
	publish(player)
end

-- The player picks a title they've earned ("" = none). Rate limited: the
-- title is an attribute every client receives.
local function onSetTitle(player: Player, title: unknown)
	local session = sessions[player]
	if not session or typeof(title) ~= "string" then
		return
	end
	local progress = session.data.Progress
	-- Cheap checks first, so spamming this costs the server little.
	if progress.Title == title or not Rules.throttle(lastTitleAt, player, os.clock(), EQUIP_COOLDOWN) then
		return
	end
	if title ~= "" and not ProgressionRules.isTitleEarned(progress, bossDefs, title) then
		return
	end
	progress.Title = title
	publish(player)
end

-- Dev mode only (DevMode.luau checks who may call these). They refuse
-- when this session saves for real: in Studio with "Enable Studio Access
-- to API Services" on, the saves are the published game's, and test EXP,
-- wins or streaks shouldn't end up in a real profile.
local function devRefusal(player: Player): string?
	local session = sessions[player]
	if not session then
		return "Your data is still loading."
	end
	if session.canSave then
		return "Refused: your progress is being saved for real. Turn off Studio API access to test this."
	end
	return nil
end

function PlayerData.devAddPoints(player: Player, amount: number): string
	local refusal = devRefusal(player)
	if refusal then
		return refusal
	end
	PlayerData.addPoints(player, amount)
	return `+{amount} points.`
end

function PlayerData.devAddExp(player: Player, amount: number): string
	local refusal = devRefusal(player)
	if refusal then
		return refusal
	end
	PlayerData.addExp(player, amount)
	return `+{amount} EXP.`
end

-- Pretends your last daily reward was claimed yesterday, then claims
-- today's, so the streak can be tested without waiting a day.
function PlayerData.devNextDay(player: Player): string
	local refusal = devRefusal(player)
	if refusal then
		return refusal
	end
	local session = sessions[player] :: Session
	local progress = session.data.Progress
	local today = ProgressionRules.dayNumber(os.time())
	progress.DailyDay = if progress.DailyDay > 0 then today - 1 else 0
	PlayerData.checkDaily(player)
	return `Daily streak: {progress.DailyStreak}`
end

function PlayerData.devAddBossWin(player: Player, bossId: string): string
	local refusal = devRefusal(player)
	if refusal then
		return refusal
	end
	PlayerData.addBossWin(player, bossId)
	return `+1 win as {bossId}.`
end

local function onEquipWeapon(player: Player, name: unknown)
	local session = sessions[player]
	if not session or typeof(name) ~= "string" or not PlayerData.canUse(player, name) then
		return
	end
	if session.data.Equipped == name then
		return -- already equipped: nothing to send
	end
	if not Rules.throttle(lastEquipAt, player, os.clock(), EQUIP_COOLDOWN) then
		return
	end
	session.data.Equipped = name
	publish(player)
end

function PlayerData.start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		save(player, true) -- the last save: also releases the session lock
		sessions[player] = nil
		lastEquipAt[player] = nil
		lastTitleAt[player] = nil
		roundUses[player] = nil
		lastGadgetEquipAt[player] = nil
		lastCosmeticAt[player] = nil
	end)

	-- When the server shuts down, save everyone before it closes.
	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				save(player, true) -- release the lock so a rejoin isn't delayed
				pending -= 1
			end)
		end
		local giveUpAt = os.clock() + 25
		while pending > 0 and os.clock() < giveUpAt do
			task.wait(0.1)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.AutosaveInterval)
			for player in sessions do
				task.spawn(save, player)
			end
		end
	end)

	Remotes.EquipWeapon.OnServerEvent:Connect(onEquipWeapon)
	Remotes.BuyWeapon.OnServerInvoke = onBuyWeapon
	Remotes.SetTitle.OnServerEvent:Connect(onSetTitle)
	-- Server-to-client only; a listener drains anything a client sends.
	Remotes.ProgressNotice.OnServerEvent:Connect(function() end)
	Remotes.EquipGadget.OnServerEvent:Connect(onEquipGadget)
	Remotes.BuyGadget.OnServerInvoke = onBuyGadget
	Remotes.EquipCosmetic.OnServerEvent:Connect(onEquipCosmetic)
	Remotes.BuyCosmetic.OnServerInvoke = onBuyCosmetic
end

return PlayerData
