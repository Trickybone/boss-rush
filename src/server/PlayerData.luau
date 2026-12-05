-- Saves each player's points, weapons and wins between visits (DataStore),
-- and runs the weapon shop.
--
-- Saved per player: Points, Owned (weapon names), Equipped, Wins.
-- Shared with the client as player attributes:
--   Points          points to spend in the shop
--   OwnedWeapons    comma-separated weapon names (what the shop shows)
--   EquippedWeapon  the weapon you get next round
-- Points and Wins also show on the leaderboard (leaderstats).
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
local Rarities = require(Shared.Rarities)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = {}

type Data = {
	Points: number,
	Owned: { [string]: boolean },
	Equipped: string,
	Wins: number,
}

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

local function defaultData(): Data
	return {
		Points = 0,
		Owned = { [Config.StarterWeapon] = true },
		Equipped = Config.StarterWeapon,
		Wins = 0,
	}
end

-- Turns whatever was stored into valid data (drops removed weapons, etc).
local function sanitize(raw: any): Data
	local data = defaultData()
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
	player:SetAttribute("Points", session.data.Points)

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
	local ok, err = pcall(function()
		dataStore:SetAsync(storeKey(player), session.data, { player.UserId })
	end)
	if not ok then
		warn(`Failed to save data for {player.Name}:`, err)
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
	local rarity = Rarities[weapon.Rarity]
	return weapon.Price or (rarity and rarity.Price) or 0
end

-- Shop purchase. Returns (success, message for the player).
local function onBuyWeapon(player: Player, name: unknown): (boolean, string)
	local session = sessions[player]
	if not session then
		return false, "Your data is still loading."
	end
	if typeof(name) ~= "string" or Weapons[name] == nil then
		return false, "That weapon doesn't exist."
	end
	if session.data.Owned[name] then
		return false, "You already own that."
	end
	local price = PlayerData.priceOf(name) :: number
	if session.data.Points < price then
		return false, `You need {price - session.data.Points} more points.`
	end

	session.data.Points -= price
	session.data.Owned[name] = true
	session.data.Equipped = name
	publish(player)
	task.spawn(save, player)
	return true, `Bought {name}! It's equipped for next round.`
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
end

return PlayerData
