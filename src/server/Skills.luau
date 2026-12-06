-- The two progression skills that aren't tied to an attack:
--   Move Speed:   levels up from walking in rounds (measured here, on the
--                 server), makes you walk a little faster in rounds.
--   Health Regen: levels up from damage taken (counted in Combat.damage),
--                 heals you slowly after a few seconds without being hurt.
-- Fire Rate, Melee and Reload are handled where attacks happen (Combat,
-- BossAbilities). Numbers are in Shared/Progression.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Progression)
local ProgressionRules = require(Shared.ProgressionRules)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local PlayerData = require(script.Parent.PlayerData)

local Skills = {}

local TICK = 0.5 -- seconds between checks

-- When each player last lost health (os.clock()).
local lastHurtAt: { [Player]: number } = {}
-- Last position seen and studs walked not yet counted (only whole studs
-- are added to the skill).
local lastPosition: { [Player]: Vector3 } = {}
local walkedLeftover: { [Player]: number } = {}

-- Makes a fighter or boss a little faster, from their Move Speed skill.
-- Called by RoundManager right after it sets the round's walk speed.
function Skills.applyMoveSpeed(player: Player, humanoid: Humanoid)
	humanoid.WalkSpeed = ProgressionRules.moveSpeed(humanoid.WalkSpeed, Combat.skillUses(player, "MoveSpeed"))
end

local function inFight(player: Player): boolean
	return Combat.enabled and Rules.isRoundTeam(player.Team and player.Team.Name)
end

local function trackHealth(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local previous = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < previous then
			lastHurtAt[player] = os.clock()
		end
		previous = health
	end)
end

local function tick()
	local regen = Progression.Skills.Regen
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character, humanoid, root = Combat.aliveCharacter(player)
		if not (character and inFight(player)) then
			lastPosition[player] = nil
			continue
		end

		-- Move Speed: sideways distance walked since the last check. Never
		-- more than walking could cover, so launches (knockback, charge,
		-- leap) and teleports don't count.
		local position = root.Position
		local previous = lastPosition[player]
		lastPosition[player] = position
		if previous and humanoid.WalkSpeed > 0 then
			local moved = Vector3.new(position.X - previous.X, 0, position.Z - previous.Z).Magnitude
			local walked = math.min(moved, humanoid.WalkSpeed * TICK * 1.1) + (walkedLeftover[player] or 0)
			local whole = math.floor(walked)
			walkedLeftover[player] = walked - whole
			if whole > 0 then
				PlayerData.addSkillUses(player, "MoveSpeed", whole)
			end
		end

		-- Health Regen.
		local perSecond = ProgressionRules.regenPerSecond(
			humanoid.MaxHealth,
			Combat.skillUses(player, "Regen"),
			player == Combat.bossPlayer
		)
		local quietFor = now - (lastHurtAt[player] or 0)
		if perSecond > 0 and quietFor >= regen.Delay and humanoid.Health < humanoid.MaxHealth and not player:GetAttribute("Downed") then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + perSecond * TICK)
		end
	end
end

function Skills.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			trackHealth(player, character)
		end)
		if player.Character then
			task.spawn(trackHealth, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastHurtAt[player] = nil
		lastPosition[player] = nil
		walkedLeftover[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return Skills
