-- Arena hazards: lava vents, falling icicles... dangers that hurt both
-- the fighters and the boss. Which hazards an arena has is set in the map:
-- the arena Model's "Hazards" attribute (e.g. "LavaVent, Icicles").
-- What each hazard does is data in Shared/Hazards.luau; each `Kind`
-- there needs a `function kinds.<Kind>` below (the tests check this).
--
-- Every hazard strike shows a warning circle first, so players can dodge.
-- Anything a strike builds goes in Workspace.HazardEffects, which is
-- emptied when the round ends.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared.Rules)
local HazardData = require(Shared.Hazards)
local Combat = require(script.Parent.Combat)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)

local Hazards = {}

local roundId = 0
local forceAll = false -- dev mode: every hazard in every arena

local function effectsFolder(): Folder
	local folder = workspace:FindFirstChild("HazardEffects")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "HazardEffects"
		folder.Parent = workspace
	end
	return folder :: Folder
end

-- Hurts anyone in the fight: fighters, the boss, minions and dummies.
-- Same protections as attacks (spawn shield, dev god mode, downed), and a
-- lethal hit on a fighter still downs them instead (Revive).
-- Returns true if the hazard hit them.
local function hurt(humanoid: Humanoid, data): boolean
	if not Combat.enabled or humanoid.Health <= 0 then
		return false
	end
	local model = humanoid.Parent
	if not model or model:FindFirstChildOfClass("ForceField") then
		return false
	end
	local player = Players:GetPlayerFromCharacter(model)
	local amount = data.Damage
	if player then
		if not Rules.isRoundTeam(player.Team and player.Team.Name) then
			return false
		end
		if player:GetAttribute("DevGod") or player:GetAttribute("Downed") then
			return false
		end
		if player == Combat.bossPlayer then
			amount = data.BossDamage or data.Damage
		end
		if amount >= humanoid.Health then
			-- Nobody gets a takedown for a hazard.
			Combat.lastAttacker[player] = nil
			for _, handler in Combat.lethalHitHandlers do
				if handler(player, humanoid, amount) then
					return true
				end
			end
		end
	elseif not model:GetAttribute("DummyTeam") then
		return false -- not part of the fight
	end
	humanoid:TakeDamage(amount)
	return true
end

local function hurtAround(center: Vector3, data, lift: number?)
	for _, humanoid in Combat.humanoidsInRadius(center, data.Radius) do
		local wasHit = hurt(humanoid, data)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		-- Only throw people the hazard actually hit (not shielded or downed ones).
		if wasHit and lift and humanoid.Health > 0 and not (player and player:GetAttribute("Downed")) then
			Combat.push(humanoid, Vector3.new(0, lift, 0))
		end
	end
end

-- What each Kind does when it lands at `ground` (after the warning).
local kinds = {}

-- Bursts up from the ground and throws people into the air.
function kinds.Eruption(ground: Vector3, data)
	local column = Effects.part(data.Color, 0.6)
	column.Shape = Enum.PartType.Cylinder
	column.Size = Vector3.new(1, data.Radius * 2, data.Radius * 2)
	column.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	column.Transparency = 0.3
	column.Parent = effectsFolder()
	TweenService:Create(column, TweenInfo.new(0.5), {
		Size = Vector3.new(18, data.Radius * 1.4, data.Radius * 1.4),
		CFrame = CFrame.new(ground + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
	}):Play()
	Effects.burst(ground, data.Radius, data.Color)
	hurtAround(ground + Vector3.new(0, 2, 0), data, data.Lift)
end

-- A block falls from above and shatters where it lands.
function kinds.Falling(ground: Vector3, data)
	Effects.burst(ground, data.Radius, data.Color)
	hurtAround(ground + Vector3.new(0, 2, 0), data, nil)
end

-- Seconds before landing that the Falling block appears above the spot.
local FALL_TIME = 0.45

local function strikeAt(ground: Vector3, data, myRound: number)
	Effects.circle(ground, data.Radius, data.Warning, data.Color)
	Effects.sound("Warning", ground)
	if data.Kind == "Falling" then
		task.delay(math.max(0, data.Warning - FALL_TIME), function()
			if roundId ~= myRound then
				return
			end
			local block = Effects.part(data.Color, FALL_TIME + 0.1)
			block.Material = Enum.Material.Ice
			block.Size = Vector3.new(2, 7, 2)
			block.CFrame = CFrame.new(ground + Vector3.new(0, 60, 0)) * CFrame.Angles(math.rad(180), 0, 0)
			block.Parent = effectsFolder()
			TweenService:Create(block, TweenInfo.new(FALL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(ground + Vector3.new(0, 3.5, 0)) * CFrame.Angles(math.rad(180), 0, 0),
			}):Play()
		end)
	end
	task.delay(data.Warning, function()
		if roundId ~= myRound or not Combat.enabled then
			return
		end
		local kind = kinds[data.Kind]
		if kind then
			kind(ground, data)
		end
		if data.Sound then
			Effects.sound(data.Sound, ground)
		end
	end)
end

-- A spot on the ground near a random player in the fight, or nil.
local function randomSpot(participants: { Player }, spread: number): Vector3?
	local roots = {}
	for _, player in participants do
		local _, _, root = Combat.aliveCharacter(player)
		if root and Rules.isRoundTeam(player.Team and player.Team.Name) then
			table.insert(roots, root)
		end
	end
	if #roots == 0 then
		return nil
	end
	local root = roots[math.random(1, #roots)]
	local angle = math.random() * math.pi * 2
	local distance = math.random() * spread
	local spot = root.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	return Effects.groundAt(spot)
end

-- Called by the round manager when the fight starts.
function Hazards.begin(arena: Model?, participants: { Player })
	roundId += 1
	local myRound = roundId
	local names = Rules.parseHazards(arena and arena:GetAttribute("Hazards"), HazardData)
	if forceAll then
		names = {}
		for name in HazardData do
			table.insert(names, name)
		end
	end
	for _, name in names do
		local data = HazardData[name]
		task.spawn(function()
			while true do
				task.wait(data.Interval)
				if roundId ~= myRound or not Combat.enabled then
					return
				end
				for _ = 1, data.Count or 1 do
					local spot = randomSpot(participants, data.Spread or 20)
					if spot then
						strikeAt(spot, data, myRound)
					end
				end
			end
		end)
	end
end

-- Round over: stop every hazard and remove what they built.
function Hazards.clear()
	roundId += 1
	effectsFolder():ClearAllChildren()
end

function Hazards.start()
	-- Dev command: hazards in every arena, from the next round.
	DevMode.actions.ToggleHazards = function()
		forceAll = not forceAll
		ReplicatedStorage:SetAttribute("DevAllHazards", forceAll)
		return `All hazards (from next round): {if forceAll then "ON" else "OFF"}`
	end
end

return Hazards
