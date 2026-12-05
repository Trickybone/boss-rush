-- Boss abilities (Q/E/R). Each ability in a boss definition has a `Kind`
-- that picks one of the handlers below, plus its own numbers (damage,
-- radius, cooldown...). New bosses can mix and match kinds without new code.
--
-- A handler runs right away and returns true if the ability went off
-- (false = nothing happened, so no cooldown is spent). Anything that waits
-- (wind-ups, flight time) happens in a task.spawn inside the handler.
--
-- Cooldowns are shown to the boss through player attributes
-- "CD_<AbilityName>" = the server time the ability is ready again.
--
-- Sounds (names from Shared.Sounds): an ability can set CastSound (played
-- when it starts) and ImpactSound (played when it hits). Each Kind has a
-- default for both.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Combat = require(script.Parent.Combat)
local Effects = require(script.Parent.Effects)
local DevMode = require(script.Parent.DevMode)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BossAbilities = {}

type Context = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	target: Vector3, -- where the boss was aiming
	def: any, -- the boss definition
}

local lastUsed: { [string]: number } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Flat unit direction from the boss toward the aim point.
local function aimDirection(ctx: Context): Vector3
	local direction = flat(ctx.target - ctx.root.Position)
	if direction.Magnitude < 0.1 then
		direction = flat(ctx.root.CFrame.LookVector)
	end
	return direction.Unit
end

-- The floor point at the aim, no further than `range` (sideways) from the boss.
local function aimedGround(ctx: Context, range: number): Vector3?
	local offset = flat(ctx.target - ctx.root.Position)
	if offset.Magnitude > range then
		offset = offset.Unit * range
	end
	local point = ctx.root.Position + offset
	return Effects.groundAt(Vector3.new(point.X, ctx.target.Y, point.Z)) or Effects.groundAt(point)
end

-- Height of the boss's root part above the floor when standing.
local function standHeight(ctx: Context): number
	return ctx.humanoid.HipHeight + ctx.root.Size.Y / 2
end

-- Is the boss still alive and the round still on? Checked after every wait.
local function stillGoing(ctx: Context): boolean
	return Combat.enabled and Combat.bossPlayer == ctx.player and Combat.aliveCharacter(ctx.player) == ctx.character
end

local handlers: { [string]: (Context, any) -> boolean } = {}

-- Slam: a shockwave around the boss after a short warning.
-- Uses: WindUp, Radius, Damage, Knockback, Lift
function handlers.Slam(ctx, a)
	local center = Effects.groundAt(ctx.root.Position) or ctx.root.Position
	Effects.circle(center, a.Radius, a.WindUp, ctx.def.Color)
	Effects.sound(a.CastSound or "Warning", center)
	task.spawn(function()
		task.wait(a.WindUp)
		if not stillGoing(ctx) then
			return
		end
		Effects.burst(center, a.Radius, ctx.def.Color)
		Effects.sound(a.ImpactSound or "Slam", center)
		Combat.blast(ctx.player, center, a.Radius, a.Damage, a.Knockback, a.Lift)
	end)
	return true
end

-- Charge: shows a strip, then dashes along it hitting everyone in the way.
-- Uses: WindUp, Speed, Duration, Width, Damage, Knockback, Lift
function handlers.Charge(ctx, a)
	local direction = aimDirection(ctx)
	local start = Effects.groundAt(ctx.root.Position) or ctx.root.Position
	Effects.strip(start, direction, a.Speed * a.Duration, a.Width, a.WindUp, ctx.def.Color)
	Effects.sound(a.CastSound or "ChargeUp", ctx.root.Position)
	task.spawn(function()
		task.wait(a.WindUp)
		if not stillGoing(ctx) then
			return
		end
		Remotes.ApplyVelocity:FireClient(ctx.player, direction * a.Speed, a.Duration)
		Effects.sound(a.ImpactSound or "Charge", ctx.root.Position)

		local alreadyHit: { [Humanoid]: boolean } = {}
		local stopAt = os.clock() + a.Duration
		while os.clock() < stopAt and stillGoing(ctx) do
			for _, humanoid in Combat.humanoidsInRadius(ctx.root.Position, a.Width / 2 + 2, ctx.character) do
				if not alreadyHit[humanoid] then
					alreadyHit[humanoid] = true
					if Combat.damage(ctx.player, humanoid, a.Damage) then
						Combat.push(humanoid, direction * a.Knockback + Vector3.new(0, a.Lift, 0))
					end
				end
			end
			task.wait()
		end
	end)
	return true
end

-- Leap: jumps in an arc to the aimed spot and slams down where it lands.
-- Uses: Range, AirTime, Radius, Damage, Knockback, Lift
function handlers.Leap(ctx, a)
	local landing = aimedGround(ctx, a.Range)
	if not landing then
		return false
	end
	local start = ctx.root.Position
	local airTime = a.AirTime
	local rise = (landing.Y + standHeight(ctx)) - start.Y
	-- Speed needed to land exactly there after `airTime` seconds of gravity.
	local sideways = flat(landing - start) / airTime
	local upward = (rise + 0.5 * workspace.Gravity * airTime * airTime) / airTime

	Effects.circle(landing, a.Radius, airTime, ctx.def.Color)
	Effects.sound(a.CastSound or "Leap", start)
	Remotes.ApplyVelocity:FireClient(ctx.player, sideways + Vector3.new(0, upward, 0), airTime)
	task.spawn(function()
		task.wait(airTime)
		if not stillGoing(ctx) then
			return
		end
		local center = Effects.groundAt(ctx.root.Position) or ctx.root.Position
		Effects.burst(center, a.Radius, ctx.def.Color)
		Effects.sound(a.ImpactSound or "Slam", center) -- same crash as Slam
		Combat.blast(ctx.player, center, a.Radius, a.Damage, a.Knockback, a.Lift)
	end)
	return true
end

-- Blink: instant teleport to the aimed spot.
-- Uses: Range
function handlers.Blink(ctx, a)
	local spot = aimedGround(ctx, a.Range)
	if not spot then
		return false
	end
	Effects.burst(ctx.root.Position, 6, ctx.def.Color)
	local position = spot + Vector3.new(0, standHeight(ctx), 0)
	local facing = aimDirection(ctx)
	ctx.character:PivotTo(CFrame.lookAt(position, position + facing))
	Effects.burst(position, 6, ctx.def.Color)
	Effects.sound(a.CastSound or "Blink", position)
	return true
end

-- Meteor: a rock falls on the aimed spot after a warning.
-- Uses: Range, Delay, Radius, Damage, Knockback, Lift
function handlers.Meteor(ctx, a)
	local spot = aimedGround(ctx, a.Range)
	if not spot then
		return false
	end
	Effects.circle(spot, a.Radius, a.Delay, ctx.def.Color)
	Effects.sound("Warning", spot)

	local rock = Effects.part(ctx.def.Color, a.Delay)
	rock.Shape = Enum.PartType.Ball
	rock.Size = Vector3.one * 6
	rock.Position = spot + Vector3.new(0, 80, 0)
	rock.Parent = workspace
	TweenService:Create(rock, TweenInfo.new(a.Delay, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = spot,
	}):Play()

	task.spawn(function()
		task.wait(a.Delay)
		if not Combat.enabled then
			return
		end
		Effects.burst(spot, a.Radius, ctx.def.Color)
		Effects.sound("Explosion", spot)
		Combat.blast(ctx.player, spot, a.Radius, a.Damage, a.Knockback, a.Lift)
	end)
	return true
end

local function findAbility(def, name: string)
	for _, ability in def.Abilities or {} do
		if ability.Name == name then
			return ability
		end
	end
	return nil
end

local function onUseAbility(player: Player, name: unknown, target: unknown)
	if not Combat.enabled or player ~= Combat.bossPlayer then
		return
	end
	if typeof(name) ~= "string" or not Combat.isPosition(target) then
		return
	end
	local def = Combat.bossDef
	local ability = def and findAbility(def, name)
	if not ability then
		return
	end
	local handler = handlers[ability.Kind]
	if not handler then
		warn(`Boss ability {name} has unknown Kind "{ability.Kind}"`)
		return
	end
	local character, humanoid, root = Combat.aliveCharacter(player)
	if not character then
		return
	end

	local now = os.clock()
	local noCooldowns = DevMode.flags.NoCooldowns
	if not noCooldowns and now < Combat.bossBusyUntil then
		return
	end
	if not noCooldowns and now - (lastUsed[name] or -math.huge) < ability.Cooldown then
		return
	end

	local ctx: Context = {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		target = target :: Vector3,
		def = def,
	}
	if handler(ctx, ability) then
		lastUsed[name] = now
		Combat.bossBusyUntil = now + (ability.BusyTime or ability.WindUp or 0)
		local cooldown = if noCooldowns then 0 else ability.Cooldown
		player:SetAttribute(`CD_{name}`, workspace:GetServerTimeNow() + cooldown)
	end
end

-- Called when a new boss is set up: clears all cooldowns.
function BossAbilities.reset(player: Player, def)
	table.clear(lastUsed)
	Combat.bossBusyUntil = 0
	for _, ability in def.Abilities or {} do
		player:SetAttribute(`CD_{ability.Name}`, 0)
	end
end

function BossAbilities.start()
	Remotes.UseAbility.OnServerEvent:Connect(onUseAbility)
end

return BossAbilities
