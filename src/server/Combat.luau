-- Server-side combat. Clients only say "I used tool X, aiming at point Y";
-- the server checks cooldowns, does the actual hit detection and applies
-- damage, so exploiters can't just send "deal 1000 damage".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Rules = require(ReplicatedStorage.Shared.Rules)
local ProgressionRules = require(ReplicatedStorage.Shared.ProgressionRules)
local MeleeRules = require(ReplicatedStorage.Shared.MeleeRules)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)
local PlayerData = require(script.Parent.PlayerData)
local CosmeticEffects = require(script.Parent.CosmeticEffects)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Combat = {}

-- Set by the round manager.
Combat.enabled = false -- damage only happens during an active round
-- Usually a Player. In a dev solo NPC round (DevNpc.luau) it is an "NPC
-- actor": a table with IsNpc = true that stands in for the boss's Player
-- (DisplayName, UserId, Team, Character, Parent, GetAttribute/SetAttribute).
-- Code that sends something to the attacker's client must check
-- Combat.isRealPlayer first.
Combat.bossPlayer = nil :: any
Combat.bossDef = nil :: any
-- Set by BossAbilities: the boss can't attack until this os.clock() time.
Combat.bossBusyUntil = 0

-- Handlers called when a hit would kill a player, before it lands
-- (Gadgets' Fake Death, Revive). One that returns true has dealt with the
-- hit and set the health itself, so the damage is skipped.
Combat.lethalHitHandlers = {} :: { (victim: Player, humanoid: Humanoid, amount: number) -> boolean }

-- Functions called each time a player's shot is accepted (Sprint uses it
-- to stop sprinting for a moment).
Combat.firedHandlers = {} :: { (player: Player) -> () }

-- What each player did this round, for points. Reset by the round manager.
export type Stats = { Damage: number, Healing: number, Kills: number }
Combat.stats = {} :: { [Player]: Stats }

-- Damage multipliers (Last Human, supply drop power-ups), kept up to date
-- by Buffs.luau. Missing = 1.
Combat.damageBoost = {} :: { [Player]: number }
-- Who last hit each player, so a takedown that downs them (Revive.luau)
-- can be credited to the attacker.
Combat.lastAttacker = {} :: { [Player]: Player }

local function statsFor(player: Player): Stats
	local stats = Combat.stats[player]
	if not stats then
		stats = { Damage = 0, Healing = 0, Kills = 0 }
		Combat.stats[player] = stats
	end
	return stats
end

-- Clears everyone's stats for a new round (and the RoundDamage attribute
-- spectators use to find the top damage player).
function Combat.resetStats()
	Combat.stats = {}
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RoundDamage", nil)
	end
end

-- How far lobby players' shots go (studs): enough for the practice range.
local LOBBY_RANGE = 120

local lastFired: { [Player]: { [string]: number } } = {}

-- The name of the player's team, or nil.
local function teamName(player: Player): string?
	return player.Team and player.Team.Name
end

-- How many times the player has used a skill (Progression.Skills).
function Combat.skillUses(player: Player, skillId: string): number
	local progress = PlayerData.getProgress(player)
	return progress and progress.Skills[skillId] or 0
end

-- The boss's close-range damage after its Melee skill.
function Combat.meleeDamage(player: Player, damage: number): number
	return damage * ProgressionRules.meleeMultiplier(Combat.skillUses(player, "Melee"))
end

-- False for a dev NPC actor (it has no client to send things to).
function Combat.isRealPlayer(who: any): boolean
	return typeof(who) == "Instance"
end

-- Returns character, humanoid, root part if the player is alive, else nil.
function Combat.aliveCharacter(player: Player)
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return character, humanoid, root
	end
	return nil
end

-- True for a real, finite Vector3 (rejects junk sent by exploiters).
-- Lives in Shared/Rules.luau so the automated tests can check it.
Combat.isPosition = Rules.isPosition

function Combat.makeTool(name: string, tip: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.ToolTip = tip
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	return tool
end

-- A fighter's weapon tool. If the map has a model for it in
-- ServerStorage.WeaponModels (a Model named like the weapon, whose
-- PrimaryPart is the grip), the tool shows that model in the hand.
-- Otherwise it is the plain invisible tool, so a missing model never
-- breaks the game. `owner` is the player holding it (for weapon skins).
-- The barrel should point along the Handle's front (-Z); the Tool's
-- default Grip then puts the gun pointing forward in the right hand.
function Combat.makeWeaponTool(owner: Player, name: string, tip: string): Tool
	local tool = Combat.makeTool(name, tip)
	local models = ServerStorage:FindFirstChild("WeaponModels")
	local model = models and models:FindFirstChild(name)
	if not (model and model:IsA("Model")) then
		return tool
	end
	local primary = model.PrimaryPart or model:FindFirstChild("Handle")
	if not (primary and primary:IsA("BasePart")) then
		warn(`WeaponModels.{name} has no PrimaryPart or Handle part; using an invisible tool`)
		return tool
	end

	local clone = model:Clone()
	primary = clone.PrimaryPart or clone:FindFirstChild("Handle")
	primary.Name = "Handle"
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			-- Welded decoration only: it must never push the player around,
			-- block shots or get in the way of touch events.
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	-- The Handle must be a direct child of the Tool; so are the other parts.
	for _, child in clone:GetChildren() do
		child.Parent = tool
	end
	clone:Destroy()
	local handle = tool:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		warn(`WeaponModels.{name}: the grip must be a direct part named Handle; using an invisible tool`)
		tool:Destroy()
		return Combat.makeTool(name, tip)
	end
	tool.RequiresHandle = true
	tool.Grip = CFrame.identity
	CosmeticEffects.skinTool(owner, tool)
	return tool
end

-- Where a shot visually leaves the gun: the tool's Muzzle attachment, or
-- nil if the weapon has no model or no Muzzle. Looks only; the damage ray
-- and projectile still start where they always did.
-- A Muzzle far from the shooter's body (a client can move its tool parts)
-- is ignored, so a cheater can't pick where shots appear to start.
local MAX_MUZZLE_DISTANCE = 6

local function muzzlePosition(tool: Tool, root: BasePart?): Vector3?
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		local position = muzzle.WorldPosition
		if root and (position - root.Position).Magnitude > MAX_MUZZLE_DISTANCE * (root.Parent :: Model):GetScale() then
			return nil
		end
		return position
	end
	return nil
end

local function humanoidFromPart(part: Instance): Humanoid?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			return humanoid
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- A hit on a lobby practice-range dummy (made by Lobby.luau): lobby
-- players only, any time. It shows the hit marker but counts for nothing:
-- no stats, points or kill feed.
local function damagePractice(attacker: Player, humanoid: Humanoid, amount: number): boolean
	if humanoid.Health <= 0 or not Rules.canHitPracticeTarget(teamName(attacker)) then
		return false
	end
	local dealt = math.min(amount, humanoid.Health)
	humanoid:TakeDamage(amount)
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Remotes.HitConfirm:FireClient(attacker, root.Position + Vector3.new(0, 3, 0), math.ceil(dealt), humanoid.Health <= 0, false)
	end
	return true
end

-- Deals damage if the attacker is allowed to hurt this humanoid.
-- Returns true if damage was dealt.
function Combat.damage(attacker: Player, humanoid: Humanoid, amount: number): boolean
	local model = humanoid.Parent
	if model and model:GetAttribute("PracticeTarget") then
		return damagePractice(attacker, humanoid, amount)
	end
	if not Combat.enabled or humanoid.Health <= 0 then
		return false
	end
	amount *= Combat.damageBoost[attacker] or 1
	local victim = Players:GetPlayerFromCharacter(model)
	local victimName
	local victimTeam: string?
	if victim then
		if victim == attacker then
			return false -- no hurting yourself
		end
		if victim:GetAttribute("DevGod") then
			return false -- dev god mode
		end
		if victim:GetAttribute("Downed") then
			return false -- already down: waiting for a revive
		end
		victimName = victim.DisplayName
		victimTeam = victim.Team and victim.Team.Name
		Combat.lastAttacker[victim] = attacker
	elseif model and model:GetAttribute("DummyTeam") then
		-- An NPC (dev training dummy or boss minion): it fights for the team
		-- in its DummyTeam attribute.
		victimName = model.Name
		victimTeam = model:GetAttribute("DummyTeam")
	else
		return false -- not a player or a dummy
	end
	-- Only the boss and the fighters fight, on opposite sides: no friendly
	-- fire, and nobody can hurt (or farm kill points on) lobby players.
	if not Rules.isEnemy(teamName(attacker), victimTeam) then
		return false
	end
	if model and model:FindFirstChildOfClass("ForceField") then
		return false -- spawn protection
	end
	if victim and amount >= humanoid.Health then
		for _, handler in Combat.lethalHitHandlers do
			if handler(victim, humanoid, amount) then
				return true -- absorbed: no damage, stats or kill
			end
		end
	end
	local dealt = math.min(amount, humanoid.Health)
	humanoid:TakeDamage(amount)
	local killed = humanoid.Health <= 0
	local stats = statsFor(attacker)
	-- A fighter's Decoy gadget pays the boss nothing: no damage points, no kill.
	local isDecoy = model ~= nil and model:GetAttribute("Decoy") == true
	if not isDecoy then
		stats.Damage += dealt
		attacker:SetAttribute("RoundDamage", math.floor(stats.Damage)) -- for spectators
		if victim then
			-- Health Regen grows from damage taken (whole points, so the
			-- Profile panel shows tidy numbers).
			PlayerData.addSkillUses(victim, "Regen", math.floor(dealt))
		end
	end
	-- Minion kills don't count as kills (that would pay the boss-kill bonus)
	-- and stay out of the kill feed so it doesn't fill up with them.
	local isMinion = model ~= nil and model:GetAttribute("Minion") == true
	if killed and not isMinion and not isDecoy then
		stats.Kills += 1
		Remotes.KillFeed:FireAllClients(attacker.DisplayName, victimName, attacker == Combat.bossPlayer)
		-- The attacker's kill effect (looks only), where the victim fell.
		local victimRoot = model and model:FindFirstChild("HumanoidRootPart")
		if victimRoot and victimRoot:IsA("BasePart") and Combat.isRealPlayer(attacker) then
			CosmeticEffects.killEffect(attacker, victimRoot.Position)
		end
	end

	-- Hit marker and damage number for the attacker.
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and Combat.isRealPlayer(attacker) then
		Remotes.HitConfirm:FireClient(attacker, root.Position + Vector3.new(0, 3, 0), math.ceil(dealt), killed, false)
	end
	return true
end

-- Launches a player's character. Characters are physically controlled by
-- their own player's device, so the server asks that device to do it.
-- `hold` keeps the sideways speed for that many seconds.
function Combat.push(humanoid: Humanoid, velocity: Vector3, hold: number?)
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		Remotes.ApplyVelocity:FireClient(player, velocity, hold or 0.25)
		-- Flat speed times the push time, plus some for the slide afterwards.
		local flatSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		Combat.excuseMovement(player, hold or 0.25, flatSpeed * ((hold or 0.25) + 0.3))
	end
end

-- Launches the boss's own character for Charge and Leap. A real boss's
-- device moves it (like Combat.push); a dev NPC has no device, so the server
-- sets the velocity itself and keeps the sideways speed for `hold` seconds.
function Combat.launchBoss(boss: any, velocity: Vector3, hold: number)
	if Combat.isRealPlayer(boss) then
		Remotes.ApplyVelocity:FireClient(boss, velocity, hold)
		return
	end
	local _, humanoid, root = Combat.aliveCharacter(boss)
	if not (humanoid and root) then
		return
	end
	if velocity.Y > 5 then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	root.AssemblyLinearVelocity = velocity
	task.spawn(function()
		local stopAt = os.clock() + hold
		while os.clock() < stopAt and root.Parent and humanoid.Health > 0 do
			local current = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(velocity.X, current.Y, velocity.Z)
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Moves the server caused (knockback, charge, leap, blink) are fast on
-- purpose: tell MovementCheck not to treat them as cheating. An excuse is
-- short (`seconds` of flight plus a little lag time) AND limited to
-- `distance` extra studs, so it can't hide a long teleport
-- (Rules.mergeExcuse caps both).
Combat.movementExcuse = {} :: { [any]: { untilTime: number, distance: number } }
function Combat.excuseMovement(player: Player, seconds: number, distance: number)
	Combat.movementExcuse[player] = Rules.mergeExcuse(Combat.movementExcuse[player], os.clock(), seconds, distance)
end

-- Every living humanoid with a part inside the sphere, once each.
function Combat.humanoidsInRadius(center: Vector3, radius: number, exclude: Instance?): { Humanoid }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if exclude then { exclude } else {}

	local found: { [Humanoid]: boolean } = {}
	local list = {}
	for _, part in workspace:GetPartBoundsInRadius(center, radius, params) do
		local humanoid = humanoidFromPart(part)
		if humanoid and humanoid.Health > 0 and not found[humanoid] then
			found[humanoid] = true
			table.insert(list, humanoid)
		end
	end
	return list
end

-- Damages everyone the attacker can hurt within `radius` and knocks them
-- away from the center.
function Combat.blast(attacker: Player, center: Vector3, radius: number, damage: number, knockback: number?, lift: number?)
	for _, humanoid in Combat.humanoidsInRadius(center, radius, attacker.Character) do
		if Combat.damage(attacker, humanoid, damage) and knockback and knockback > 0 then
			local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
			if root then
				local away = root.Position - center
				away = Vector3.new(away.X, 0, away.Z)
				local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.zero
				Combat.push(humanoid, direction * knockback + Vector3.new(0, lift or 0, 0))
			end
		end
	end
end

-- Heals a teammate (not yourself). Returns true if it healed.
function Combat.heal(healer: Player, humanoid: Humanoid, amount: number): boolean
	-- Only round players heal (lobby players have weapons for the
	-- practice range, but can't heal each other).
	if not Combat.enabled or humanoid.Health <= 0 or not Rules.isRoundTeam(teamName(healer)) then
		return false
	end
	local target = Players:GetPlayerFromCharacter(humanoid.Parent)
	if target == nil or target == healer or target.Team ~= healer.Team then
		return false
	end
	if target:GetAttribute("Downed") then
		return false -- downed players need a revive, not a heal
	end
	local healed = math.min(amount, humanoid.MaxHealth - humanoid.Health)
	if healed <= 0 then
		return false -- already full health: let the shot count as a miss
	end
	humanoid.Health += healed
	statsFor(healer).Healing += healed
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Remotes.HitConfirm:FireClient(healer, root.Position + Vector3.new(0, 3, 0), math.ceil(healed), false, true)
	end
	return true
end

-- What a shot ignores: the shooter, and for fighters their own team's
-- Shield Walls and Decoys (made by Gadgets.luau), which only stop the
-- boss's shots.
local function shotFilter(player: Player, character: Model): { Instance }
	local filter: { Instance } = { character }
	-- Lobby players (practice range, spectators) never block round shots.
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Character and not Rules.isRoundTeam(teamName(other)) then
			table.insert(filter, other.Character)
		end
	end
	if player ~= Combat.bossPlayer then
		for _, name in { "GadgetWalls", "GadgetDecoys" } do
			local folder = workspace:FindFirstChild(name)
			if folder then
				table.insert(filter, folder)
			end
		end
	end
	return filter
end

-- Tilts a direction randomly by up to `degrees`.
local function spreadDirection(direction: Vector3, degrees: number): Vector3
	if degrees <= 0 then
		return direction
	end
	local spin = math.random() * math.pi * 2
	local tilt = math.rad(math.random() * degrees)
	return (CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(0, 0, spin) * CFrame.Angles(tilt, 0, 0)).LookVector
end

-- A fighter's weapon skin (Cosmetics.luau), or nil. It only recolours
-- shots. The boss's attacks and heal beams keep their own colours, so
-- everyone can still tell what a shot is.
local function shotSkin(player: Player, def): any?
	if player == Combat.bossPlayer or def.Kind == "Heal" then
		return nil
	end
	return CosmeticEffects.weaponSkin(player)
end

-- Instant rays from the head toward the aim point (Hitscan and Heal kinds).
local function fireHitscan(player: Player, character: Model, root: BasePart, def, target: Vector3, muzzle: Vector3?)
	-- From the validated root, not the client-owned Head (same as fireProjectile).
	local origin = root.Position + Vector3.new(0, 1.5 * character:GetScale(), 0) -- scaled bosses shoot from higher up
	local offset = target - origin
	if offset.Magnitude < 0.1 then
		return
	end
	local aim = offset.Unit
	local skin = shotSkin(player, def)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = shotFilter(player, character)

	for _ = 1, def.Pellets or 1 do
		local direction = spreadDirection(aim, def.Spread or 0) * def.Range
		local result = workspace:Raycast(origin, direction, params)
		local hitPosition = if result then result.Position else origin + direction

		local humanoid = result and humanoidFromPart(result.Instance)
		if humanoid then
			local healed = def.Kind == "Heal" and def.Heal and Combat.heal(player, humanoid, def.Heal)
			if not healed then
				Combat.damage(player, humanoid, def.Damage)
			end
		end

		-- Tracer so everyone can see the shot. It starts at the gun's muzzle
		-- when there is one (looks only; the ray above started at the head).
		local start = muzzle or origin
		local length = (hitPosition - start).Magnitude
		if length < 0.1 then
			continue -- the target is right at the muzzle: nothing to draw
		end
		local tracer = Effects.part(if skin then skin.Color else def.TracerColor, 0.06)
		if skin then
			tracer.Material = skin.Material
		end
		tracer.Size = Vector3.new(0.15, 0.15, length)
		tracer.CFrame = CFrame.lookAt(start, hitPosition) * CFrame.new(0, 0, -length / 2)
		tracer.Parent = workspace
	end
end

local function fireMelee(player: Player, character: Model, root: BasePart, def)
	local center = root.Position + root.CFrame.LookVector * def.Reach
	for _, humanoid in Combat.humanoidsInRadius(center, def.Radius, character) do
		Combat.damage(player, humanoid, def.Damage)
	end
	Effects.burst(center, def.Radius, if Combat.bossDef then Combat.bossDef.Color else Color3.new(1, 0, 0))
	Effects.sound(def.Name or "Smash", center)
end

-- A ball that flies in a straight line and explodes on the first thing it hits.
local function fireProjectile(player: Player, character: Model, root: BasePart, def, target: Vector3, muzzle: Vector3?)
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local offset = target - origin
	if offset.Magnitude < 0.1 then
		return
	end
	local direction = offset.Unit
	local skin = shotSkin(player, def)
	local color = if skin then skin.Color else def.Color

	local ball = Effects.part(color)
	if skin then
		ball.Material = skin.Material
	end
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * def.Size
	-- The ball first appears at the muzzle (looks only); the flight below
	-- is still computed from `origin`.
	ball.Position = muzzle or origin
	ball.Parent = workspace

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = shotFilter(player, character)
	table.insert(filter, ball)
	params.FilterDescendantsInstances = filter

	task.spawn(function()
		local position = origin
		local travelled = 0
		while travelled < def.Range do
			local dt = RunService.Heartbeat:Wait()
			local step = direction * def.Speed * dt
			local result = workspace:Raycast(position, step, params)
			if result then
				position = result.Position
				break
			end
			position += step
			travelled += step.Magnitude
			ball.Position = position
		end
		ball:Destroy()
		Effects.burst(position, def.Radius, color)
		Effects.sound("Explosion", position)
		Combat.blast(player, position, def.Radius, def.Damage, def.Knockback, 15)
	end)
end

-- A dev NPC boss's main attack, through the same hit code as a real boss's
-- click (Melee, Projectile or Hitscan) so damage, kill feed and stats match.
function Combat.npcAttack(actor: any, def, target: Vector3)
	local character, _, root = Combat.aliveCharacter(actor)
	if not (character and root) or not Combat.enabled then
		return
	end
	if def.Kind == "Melee" then
		fireMelee(actor, character, root, def)
	elseif def.Kind == "Projectile" then
		Effects.sound(def.Name, root.Position)
		fireProjectile(actor, character, root, def, target)
	elseif def.Kind == "Hitscan" then
		Effects.sound(def.Name, root.Position)
		fireHitscan(actor, character, root, def, target)
	end
end

local function onFireWeapon(player: Player, weaponName: unknown, target: unknown)
	if typeof(weaponName) ~= "string" then
		return
	end
	-- Round players fire only while the round is on. Lobby players can fire
	-- any time, but their shots only hurt practice-range dummies (see
	-- Combat.damage), never a player.
	local team = teamName(player)
	local inFight = Combat.enabled and Rules.isRoundTeam(team)
	if not (inFight or Rules.canHitPracticeTarget(team)) then
		return
	end
	if player:GetAttribute("Downed") then
		return -- downed: can't shoot until revived
	end
	local character, _, root = Combat.aliveCharacter(player)
	if not character then
		return
	end

	-- The tool must actually be equipped.
	local tool = character:FindFirstChild(weaponName)
	if not (tool and tool:IsA("Tool")) then
		return
	end

	local def
	if player == Combat.bossPlayer then
		if os.clock() < Combat.bossBusyUntil and not DevMode.flags.NoCooldowns then
			return -- mid-ability
		end
		if Combat.bossDef and weaponName == Combat.bossDef.Attack.Name then
			def = Combat.bossDef.Attack
		end
	elseif Weapons[weaponName] then
		def = Weapons[weaponName]
		if def.Kind == "MeleeCombo" then
			return -- melee weapons swing through SwingWeapon (onSwingWeapon below)
		end
		if def and not inFight and def.Range then
			-- Lobby practice: a short range, so lobby shots can't reach a
			-- fight going on in an arena (they couldn't hurt anyone there,
			-- but tracers and explosions would still show).
			def = table.clone(def)
			def.Range = math.min(def.Range, LOBBY_RANGE)
		end
	end
	if not def then
		return
	end
	-- Cooldown, with a little slack for network jitter. A cheap first check
	-- with the fastest fire rate progression allows (Fire Rate skill and
	-- bonus stat together are under 2x), so spammed shots are thrown away
	-- before the work below; the exact check follows.
	local now = os.clock()
	local times = lastFired[player]
	if not times then
		times = {}
		lastFired[player] = times
	end
	local noCooldowns = DevMode.flags.NoCooldowns
	if not noCooldowns and now - (times[weaponName] or 0) < def.Cooldown * 0.9 * 0.5 then
		return
	end
	-- Progression: the weapon's rolled bonus stat (fighters' bought
	-- weapons), the Fire Rate skill and, for the boss's melee attack, the
	-- Melee skill. applyWeaponBonus returns a changed copy.
	local bonus = if player == Combat.bossPlayer then nil else PlayerData.weaponBonus(player, weaponName)
	def = ProgressionRules.applyWeaponBonus(def, bonus, Combat.skillUses(player, "FireRate"))
	if def.Kind == "Melee" then
		def.Damage = Combat.meleeDamage(player, def.Damage)
	end

	if not noCooldowns and now - (times[weaponName] or 0) < def.Cooldown * 0.9 then
		return
	end
	times[weaponName] = now
	for _, handler in Combat.firedHandlers do
		handler(player)
	end
	-- Skills level up from use (capped per round in PlayerData).
	PlayerData.addSkillUses(player, if def.Kind == "Melee" then "Melee" else "FireRate", 1)
	if def.Kind ~= "Melee" then
		Effects.sound(weaponName, root.Position)
	end

	if def.Kind == "Melee" then
		fireMelee(player, character, root, def)
	elseif Combat.isPosition(target) then
		if def.Kind == "Hitscan" or def.Kind == "Heal" then
			fireHitscan(player, character, root, def, target :: Vector3, muzzlePosition(tool, root))
		elseif def.Kind == "Projectile" then
			fireProjectile(player, character, root, def, target :: Vector3, muzzlePosition(tool, root))
		end
	end
end


-- Fighter melee weapons (Kind "MeleeCombo") ----------------------------------
-- The client only says "I swung this weapon, facing this way". The server
-- picks the combo step from its own clock (MeleeRules), refuses swings that
-- come too early, waits the step's WindUp, then checks the hit zone every
-- frame for the step's Active time. Each enemy is hit at most once per swing.

local meleeState: { [Player]: { weapon: string, character: Model, swing: number, combo: MeleeRules.State? } } = {}

-- Line of sight from the attacker to a target, so blades don't cut through
-- walls. Another body in the way is looked past (re-cast without it), so
-- someone standing against a wall can't let a swing through that wall.
local function canReach(player: Player, character: Model, from: Vector3, targetModel: Instance, to: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = shotFilter(player, character)
	for _ = 1, 4 do
		params.FilterDescendantsInstances = filter
		local result = workspace:Raycast(from, to - from, params)
		if result == nil or result.Instance:IsDescendantOf(targetModel) then
			return true
		end
		local blocker = humanoidFromPart(result.Instance)
		if not (blocker and blocker.Parent) then
			return false -- a wall or scenery
		end
		table.insert(filter, blocker.Parent)
	end
	return false
end

-- Is the swing still going: same character alive and holding the weapon,
-- not downed, and no newer swing started.
local function swingStillValid(player: Player, character: Model, weaponName: string, swingId: number): boolean
	local state = meleeState[player]
	if not (state and state.swing == swingId and player.Character == character) then
		return false
	end
	if player:GetAttribute("Downed") then
		return false
	end
	local alive = Combat.aliveCharacter(player)
	local tool = character:FindFirstChild(weaponName)
	return alive ~= nil and tool ~= nil and tool:IsA("Tool")
end

local function runSwing(player: Player, character: Model, root: BasePart, weaponName: string, swingId: number, step: MeleeRules.Step, direction: Vector3)
	task.wait(step.WindUp)
	if not swingStillValid(player, character, weaponName, swingId) then
		return
	end
	-- A short dash forward, done by the swinger's own device. It is NOT
	-- excused for MovementCheck: the data tests keep each lunge under
	-- MeleeRules.MAX_LUNGE_DISTANCE studs, which the check's normal slack
	-- covers. (Excusing it would let a cheater who ignores the dash save up
	-- free movement by swinging at air.)
	if step.Lunge > 0 then
		Remotes.ApplyVelocity:FireClient(player, direction * step.Lunge, step.Active)
	end

	local alreadyHit: { [Humanoid]: boolean } = {}
	local started = os.clock()
	repeat
		local origin = root.Position
		for _, target in Combat.humanoidsInRadius(origin, step.Reach + MeleeRules.MAX_BODY_RADIUS, character) do
			local model = target.Parent
			local targetRoot = model and model:FindFirstChild("HumanoidRootPart")
			if not alreadyHit[target] and model and model:IsA("Model") and targetRoot and targetRoot:IsA("BasePart") then
				local p = targetRoot.Position
				-- Big targets (a scaled-up boss) are wider and taller.
				local size = model:GetExtentsSize()
				local body = MeleeRules.bodyRadius(size.X, size.Z)
				if MeleeRules.inSwing(origin.X, origin.Z, direction.X, direction.Z, p.X, p.Z, step.Reach, step.Arc, body)
					and math.abs(p.Y - origin.Y) <= step.Reach + math.min(size.Y / 2, MeleeRules.MAX_BODY_RADIUS)
					and canReach(player, character, origin, model, p)
				then
					alreadyHit[target] = true
					-- Combat.damage does the rest: who may hit whom, practice
					-- dummies, lethal-hit handlers, stats, kill feed, hit markers.
					if Combat.damage(player, target, step.Damage) and step.Knockback > 0 then
						-- Fighters only hurt the boss and its side's NPCs. No
						-- knockback on the boss (a dagger shouldn't shove a giant,
						-- player or dev NPC): only minions and dummies fly.
						local velocity = direction * step.Knockback + Vector3.new(0, step.Knockback * 0.3, 0)
						local isBoss = Players:GetPlayerFromCharacter(model) ~= nil
							or (Combat.bossPlayer ~= nil and Combat.bossPlayer.Character == model)
						if not isBoss and not targetRoot.Anchored then
							targetRoot.AssemblyLinearVelocity = velocity
						end
					end
				end
			end
		end
		RunService.Heartbeat:Wait()
	until os.clock() - started >= step.Active or not swingStillValid(player, character, weaponName, swingId)
end

local function onSwingWeapon(player: Player, weaponName: unknown, aim: unknown)
	if typeof(weaponName) ~= "string" then
		return
	end
	local def = Weapons[weaponName]
	if not (def and def.Kind == "MeleeCombo") or player == Combat.bossPlayer then
		return
	end
	-- Same rules as shooting: round players swing during a round, lobby
	-- players any time (their swings only hurt practice dummies).
	local team = teamName(player)
	if not ((Combat.enabled and Rules.isRoundTeam(team)) or Rules.canHitPracticeTarget(team)) then
		return
	end
	if player:GetAttribute("Downed") then
		return
	end
	local character, _, root = Combat.aliveCharacter(player)
	if not character then
		return
	end
	local tool = character:FindFirstChild(weaponName)
	if not (tool and tool:IsA("Tool")) then
		return -- must actually be holding it
	end
	-- Swing direction: a flat unit vector from the client, else where the
	-- character faces. Junk (NaN, huge, straight up) falls back too.
	local direction = Rules.flatDirection(aim) or Rules.flatDirection(root.CFrame.LookVector)
	if not direction then
		return
	end

	local state = meleeState[player]
	if not state or state.weapon ~= weaponName or state.character ~= character then
		-- New weapon or new life: the combo starts fresh.
		state = { weapon = weaponName, character = character, swing = 0, combo = nil }
		meleeState[player] = state
	end
	local now = os.clock()
	local noCooldowns = DevMode.flags.NoCooldowns
	if not noCooldowns and not MeleeRules.canSwing(state.combo, now) then
		return -- too early: ignored, the combo carries on
	end

	-- Progression: the weapon's rolled bonus stat and the Fire Rate skill
	-- (which speeds up swings the same way it speeds up shots).
	local mult = ProgressionRules.applyWeaponBonus({ Damage = 1, Range = 1, Cooldown = 1 },
		PlayerData.weaponBonus(player, weaponName), Combat.skillUses(player, "FireRate"))
	local stepIndex = MeleeRules.nextStep(state.combo, #def.Combo, now)
	local step = MeleeRules.scaleStep(def.Combo[stepIndex], mult.Damage, mult.Range, 1 / mult.Cooldown)
	state.combo = MeleeRules.afterSwing(stepIndex, now, step.Cooldown, def.ComboReset)
	state.swing += 1
	for _, handler in Combat.firedHandlers do
		handler(player) -- e.g. Sprint stops sprinting for a moment, as for a shot
	end
	PlayerData.addSkillUses(player, "FireRate", 1) -- capped per round in PlayerData

	-- Visual only: every client plays the swing (animation or placeholder).
	local skin = CosmeticEffects.weaponSkin(player)
	Remotes.MeleeSwing:FireAllClients(player, weaponName, stepIndex, direction, {
		WindUp = step.WindUp,
		Active = step.Active,
		Recovery = step.Recovery,
		Reach = step.Reach,
		Arc = step.Arc,
		Cooldown = step.Cooldown,
		Finisher = stepIndex == #def.Combo,
		Color = if skin then skin.Color else def.SlashColor,
	})
	task.spawn(runSwing, player, character, root, weaponName, state.swing, step, direction)
end

function Combat.start()
	Remotes.FireWeapon.OnServerEvent:Connect(onFireWeapon)
	Remotes.SwingWeapon.OnServerEvent:Connect(onSwingWeapon)
	Players.PlayerRemoving:Connect(function(player)
		lastFired[player] = nil
		Combat.movementExcuse[player] = nil
		meleeState[player] = nil
		Combat.damageBoost[player] = nil
		Combat.lastAttacker[player] = nil
	end)
end

return Combat
