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
-- Points and Wins also show on the leaderboard (leaderstats).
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
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Weapons = require(Shared.Weapons)
local Gadgets = require(Shared.Gadgets)
local Rules = require(Shared.Rules)
local Cosmetics = require(Shared.Cosmetics)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = {}

type Data = Rules.Data

type Session = {
	data: Data,
	canSave: boolean, -- false if loading failed: never overwrite real data
}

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
	if Weapons[name] == nil then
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
		if points then
			points.Value = session.data.Points
		end
		if wins then
			wins.Value = session.data.Wins
		end
	end
end

local function save(player: Player)
	local session = sessions[player]
	if not (session and session.canSave and store) then
		return
	end
	local dataStore = store :: DataStore
	-- DataStores sometimes fail for a moment: try a few times before
	-- giving up, so a hiccup when someone leaves doesn't lose their points.
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			dataStore:SetAsync(storeKey(player), session.data, { player.UserId })
		end)
		if ok then
			return
		end
		warn(`Failed to save data for {player.Name} (attempt {attempt}):`, err)
		if attempt < 3 then
			task.wait(1)
		end
	end
end

local function load(player: Player)
	local session: Session = { data = defaultData(), canSave = false }
	sessions[player] = session

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local points = Instance.new("IntValue")
	points.Name = "Points"
	points.Parent = leaderstats
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = leaderstats
	leaderstats.Parent = player

	if store then
		local dataStore = store :: DataStore
		for attempt = 1, 3 do
			local ok, raw = pcall(function()
				return dataStore:GetAsync(storeKey(player))
			end)
			if ok then
				session.data = sanitize(raw)
				session.canSave = true
				break
			end
			warn(`Loading data for {player.Name} failed (attempt {attempt}):`, raw)
			if RunService:IsStudio() then
				break -- usually means API access is off in Studio; don't wait
			end
			task.wait(2)
		end
	end
	if not session.canSave then
		warn(`{player.Name} is playing without saving this session.`)
		if RunService:IsStudio() then
			session.data.Points = Config.StudioTestPoints or 0
		end
	end
	if player.Parent then
		publish(player)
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
	publish(player)
	task.spawn(save, player)
	return true, `Bought {name}! It's equipped for next round.`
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
		save(player)
		sessions[player] = nil
		lastEquipAt[player] = nil
		lastGadgetEquipAt[player] = nil
		lastCosmeticAt[player] = nil
	end)

	-- When the server shuts down, save everyone before it closes.
	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				save(player)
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
	Remotes.EquipGadget.OnServerEvent:Connect(onEquipGadget)
	Remotes.BuyGadget.OnServerInvoke = onBuyGadget
	Remotes.EquipCosmetic.OnServerEvent:Connect(onEquipCosmetic)
	Remotes.BuyCosmetic.OnServerInvoke = onBuyCosmetic
end

return PlayerData
