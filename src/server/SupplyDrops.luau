-- Supply drops: during a fight a crate falls near the fighters (first at
-- Config.Rounds.SupplyFirst seconds, then every SupplyInterval). The first
-- fighter to walk up to it gets what's inside: health, or a short damage
-- or speed boost. The contents are data in Shared/SupplyDrops.luau.
--
-- The server decides who's close enough (from the positions it sees);
-- clients never say "I picked it up".
--
-- Crates live in Workspace.SupplyDrops, emptied when the round ends.
-- Shared through player attributes PowerUp (item name) and PowerUpEndsAt
-- (workspace:GetServerTimeNow() when it wears off) while a boost lasts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Items = require(Shared.SupplyDrops)
local Weapons = require(Shared.Weapons)
local Combat = require(script.Parent.Combat)
local Buffs = require(script.Parent.Buffs)
local MovementCheck = require(script.Parent.MovementCheck)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local SupplyDrops = {}

local CRATE_COLOR = Color3.fromRGB(255, 200, 60)
local MYTHIC_COLOR = Color3.fromRGB(255, 60, 120)
local FALL_HEIGHT = 120

local roundId = 0
local participants: { Player } = {}
-- Each boost gets a number (never reused), so an old boost wearing off
-- can't remove a newer one, even one from a later round.
local boostToken: { [Player]: number } = {}
local nextToken = 0

local function folder(): Folder
	local f = workspace:FindFirstChild("SupplyDrops")
	if not f then
		f = Instance.new("Folder")
		f.Name = "SupplyDrops"
		f.Parent = workspace
	end
	return f :: Folder
end

-- Fighters who can grab a crate: alive, not downed.
local function standingFighters(): { Player }
	local list = {}
	for _, player in participants do
		if player.Parent and player.Team and player.Team.Name == "Players" and not player:GetAttribute("Downed") then
			if Combat.aliveCharacter(player) then
				table.insert(list, player)
			end
		end
	end
	return list
end

local function giveItem(player: Player, item)
	local _, humanoid = Combat.aliveCharacter(player)
	if not humanoid then
		return
	end
	if item.Heal then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * item.Heal)
	end
	if item.Damage or item.Speed then
		nextToken += 1
		local token = nextToken
		boostToken[player] = token
		local duration = item.Duration or 15
		Buffs.set(player, "Supply", { Damage = item.Damage, Speed = item.Speed })
		player:SetAttribute("PowerUp", item.Name)
		player:SetAttribute("PowerUpEndsAt", workspace:GetServerTimeNow() + duration)
		task.delay(duration, function()
			if boostToken[player] == token and player.Parent then
				Buffs.set(player, "Supply", nil)
				player:SetAttribute("PowerUp", nil)
				player:SetAttribute("PowerUpEndsAt", nil)
			end
		end)
	end
	if item.Weapon then
		-- A Mythic weapon: a tool just for this round. It's destroyed with the
		-- character (back to the lobby), and Lobby/RoundManager remove
		-- fighter weapons anyway when the round ends.
		local def = Weapons[item.Weapon]
		local backpack = player:FindFirstChildOfClass("Backpack")
		local character = player.Character
		if def and backpack and character and not backpack:FindFirstChild(item.Weapon) and not character:FindFirstChild(item.Weapon) then
			local tool = Combat.makeWeaponTool(player, item.Weapon, def.Description)
			tool.Parent = backpack
			humanoid:EquipTool(tool)
		end
		Remotes.Announce:FireAllClients(`{player.DisplayName} found the MYTHIC {item.Name}!`)
		return
	end
	Remotes.Announce:FireAllClients(`{player.DisplayName} grabbed a {item.Name}!`)
end

local function makeCrate(position: Vector3, mythic: boolean): Part
	local crate = Instance.new("Part")
	crate.Name = "SupplyCrate"
	crate.Anchored = true
	crate.CanCollide = false
	crate.CanQuery = false
	crate.CanTouch = false
	crate.Size = Vector3.new(4, 4, 4)
	crate.Material = Enum.Material.WoodPlanks
	local color = if mythic then MYTHIC_COLOR else CRATE_COLOR
	crate.Color = color
	crate.Position = position

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = if mythic then 28 else 14
	light.Brightness = if mythic then 4 else 2
	light.Parent = crate

	local glow = Instance.new("Highlight")
	glow.FillTransparency = 1
	glow.OutlineColor = color
	glow.Parent = crate

	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.new(0, 180, 0, 30)
	tag.StudsOffset = Vector3.new(0, 4, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 250
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 18
	text.TextColor3 = color
	text.TextStrokeTransparency = 0.3
	text.Text = if mythic then "MYTHIC SUPPLIES" else "SUPPLIES"
	text.Parent = tag
	tag.Parent = crate
	return crate
end

-- Drops one crate near a random fighter. Returns false if nobody's there.
-- Dev mode (DropMythic below) can force what's inside (`forcedItem`, an entry
-- of Shared/SupplyDrops.luau) and who it lands near (`nearPlayer`, who must be
-- a standing fighter); normal rounds pass neither.
function SupplyDrops.drop(forcedItem: any?, nearPlayer: Player?): boolean
	local fighters = standingFighters()
	if #fighters == 0 then
		return false
	end
	local target = if nearPlayer then (if table.find(fighters, nearPlayer) then nearPlayer else nil) else fighters[math.random(1, #fighters)]
	if not target then
		return false
	end
	local _, _, root = Combat.aliveCharacter(target)
	if not root then
		return false
	end
	local angle = math.random() * math.pi * 2
	local distance = 10 + math.random() * 15
	local ground = Effects.groundAt(root.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance))
	if not ground then
		return false
	end
	local myRound = roundId
	local rules = Config.Rounds
	local resting = ground + Vector3.new(0, 2, 0)

	-- What's inside is rolled now, so a Mythic crate can look special.
	local item = forcedItem or Rules.pickWeighted(Items, math.random())
	if not item then
		return false
	end
	local mythic = item.Weapon ~= nil
	Remotes.Announce:FireAllClients(if mythic then "A MYTHIC supply drop is incoming!" else "Supply drop incoming!")
	Effects.circle(ground, if mythic then 6 else 4, rules.SupplyFallTime, if mythic then MYTHIC_COLOR else CRATE_COLOR)
	local crate = makeCrate(resting + Vector3.new(0, FALL_HEIGHT, 0), mythic)
	crate.Parent = folder()
	TweenService:Create(crate, TweenInfo.new(rules.SupplyFallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = resting,
	}):Play()

	task.spawn(function()
		task.wait(rules.SupplyFallTime)
		if roundId ~= myRound or not crate.Parent then
			return
		end
		Effects.burst(resting, 5, CRATE_COLOR)
		Effects.sound("Slam", resting)
		-- Wait for a fighter to walk up to it. Positions are the ones the
		-- movement check approved, and a fighter must be close on two checks
		-- in a row, so teleporting to the crate for a moment doesn't work.
		local expires = os.clock() + rules.SupplyLifetime
		local closeBefore: { [Player]: boolean } = {}
		while roundId == myRound and crate.Parent and Combat.enabled and os.clock() < expires do
			local closeNow: { [Player]: boolean } = {}
			for _, player in standingFighters() do
				local position = MovementCheck.trustedPosition(player)
				if position and (position - resting).Magnitude <= rules.SupplyPickupDistance then
					closeNow[player] = true
				end
			end
			for player in closeNow do
				if closeBefore[player] then
					crate:Destroy()
					giveItem(player, item) -- only the first fighter there gets it
					return
				end
			end
			closeBefore = closeNow
			task.wait(0.25)
		end
		crate:Destroy()
	end)
	return true
end

-- Called by the round manager when the fight starts.
function SupplyDrops.begin(roundParticipants: { Player })
	roundId += 1
	local myRound = roundId
	participants = roundParticipants
	local rules = Config.Rounds
	task.spawn(function()
		local waitTime = rules.SupplyFirst
		while true do
			task.wait(waitTime)
			if roundId ~= myRound or not Combat.enabled then
				return
			end
			SupplyDrops.drop()
			waitTime = rules.SupplyInterval
		end
	end)
end

-- Round over: remove crates and boosts.
function SupplyDrops.clear()
	roundId += 1
	folder():ClearAllChildren()
	participants = {}
	for player in boostToken do
		if player.Parent then
			player:SetAttribute("PowerUp", nil)
			player:SetAttribute("PowerUpEndsAt", nil)
		end
	end
	table.clear(boostToken)
end

function SupplyDrops.start()
	Players.PlayerRemoving:Connect(function(player)
		boostToken[player] = nil
	end)
	-- Dev command: a Mythic crate near you, now. The optional argument names
	-- a Mythic weapon; anything else (or nothing) = a random one.
	DevMode.actions.DropMythic = function(player, weaponName)
		if not Combat.enabled then
			return "Only during a fight."
		end
		local item = Rules.pickMythicItem(Items, weaponName, math.random())
		if not item then
			return "No Mythic weapon with that name."
		end
		return if SupplyDrops.drop(item, player) then `Mythic crate dropped ({item.Name}).` else "You need to be a standing fighter."
	end
	DevMode.actions.DropSupply = function()
		if not Combat.enabled then
			return "Only during a fight."
		end
		return if SupplyDrops.drop() then "Supply crate dropped." else "No fighter to drop it near."
	end
end

return SupplyDrops
