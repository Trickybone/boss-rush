-- Draws fighter weapon shots the way Shared/WeaponVisuals.luau describes:
-- tracer styles, muzzle flashes, impact sparks, projectile trails and the
-- Mythic aura. Looks only: Combat still does every hit and damage check
-- before calling these, and nothing here can hurt or block anyone (every
-- part is made by Effects.part: anchored, no collisions, no queries).
-- A nil `visual` (no entry, or a boss attack) gives the old plain tracer.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(script.Parent.Effects)
local WeaponVisuals = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponVisuals"))

local WeaponFX = {}

-- The old tracer, used when a weapon has no Tracer entry.
local DEFAULT_TRACER = { Style = "Line", Width = 0.15, Lifetime = 0.06 }

-- The looks of a fighter weapon by name, or nil.
function WeaponFX.visualFor(weaponName: string): any?
	return WeaponVisuals[weaponName]
end

-- A glowing stick from `a` to `b`. Returns nil if they're too close.
local function stick(a: Vector3, b: Vector3, width: number, color: Color3, material: Enum.Material?, lifetime: number): Part?
	local length = (b - a).Magnitude
	if length < 0.1 then
		return nil
	end
	local part = Effects.part(color, lifetime)
	if material then
		part.Material = material
	end
	part.Size = Vector3.new(width, width, length)
	part.CFrame = CFrame.lookAt(a, b) * CFrame.new(0, 0, -length / 2)
	return part
end

-- One shot's line from `start` to `finish`. `material` is a weapon skin's
-- (nil = neon).
function WeaponFX.tracer(visual: any?, start: Vector3, finish: Vector3, color: Color3, material: Enum.Material?)
	local tracer = (visual and visual.Tracer) or DEFAULT_TRACER
	local style = tracer.Style
	local width, lifetime = tracer.Width, tracer.Lifetime
	local distance = (finish - start).Magnitude
	if distance < 0.1 then
		return
	end

	if style == "Bolt" and distance > tracer.Length then
		-- A short slug that flies from the barrel to the hit point.
		local length = tracer.Length
		local direction = (finish - start).Unit
		local bolt = Effects.part(color, lifetime)
		if material then
			bolt.Material = material
		end
		bolt.Size = Vector3.new(width, width, length)
		bolt.CFrame = CFrame.lookAt(start, finish) * CFrame.new(0, 0, -length / 2)
		bolt.Parent = workspace
		local last = finish - direction * (length / 2)
		TweenService:Create(bolt, TweenInfo.new(lifetime, Enum.EasingStyle.Linear), {
			CFrame = CFrame.lookAt(last, last + direction),
		}):Play()
	elseif style == "Beam" then
		-- A thick beam that narrows and fades out.
		local beam = stick(start, finish, width, color, material, lifetime)
		if beam then
			beam.Transparency = 0.15
			beam.Parent = workspace
			TweenService:Create(beam, TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = Vector3.new(width * 0.2, width * 0.2, beam.Size.Z),
				Transparency = 1,
			}):Play()
		end
	elseif style == "Lightning" then
		-- A jagged bolt: the bends stray sideways at random.
		local segments = math.max(1, tracer.Segments)
		local frame = CFrame.lookAt(start, finish)
		local previous = start
		for i = 1, segments do
			local point = start + (finish - start) * (i / segments)
			if i < segments then
				local x = (math.random() * 2 - 1) * tracer.Jitter
				local y = (math.random() * 2 - 1) * tracer.Jitter
				point += frame.RightVector * x + frame.UpVector * y
			end
			local piece = stick(previous, point, width, color, material, lifetime)
			if piece then
				piece.Parent = workspace
			end
			previous = point
		end
	else
		-- "Line", a Bolt shorter than its slug, and anything unknown.
		local line = stick(start, finish, width, color, material, lifetime)
		if line then
			line.Parent = workspace
		end
	end
end

-- A quick flash at the barrel, once per trigger pull.
function WeaponFX.flash(visual: any?, position: Vector3, color: Color3)
	local muzzle = visual and visual.Muzzle
	if not muzzle then
		return
	end
	local flash = Effects.part(color, 0.06)
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.one * muzzle.Size
	flash.Position = position
	flash.Transparency = 0.2
	if muzzle.Light > 0 then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = muzzle.Light
		light.Brightness = 2
		light.Parent = flash
	end
	flash.Parent = workspace
end

-- A small spark where a shot hit something.
function WeaponFX.impact(visual: any?, position: Vector3, color: Color3)
	local impact = visual and visual.Impact
	if not impact then
		return
	end
	local spark = Effects.part(color, 0.12)
	spark.Shape = Enum.PartType.Ball
	spark.Size = Vector3.one * impact.Size * 0.5
	spark.Position = position
	spark.Parent = workspace
	TweenService:Create(spark, TweenInfo.new(0.12), {
		Size = Vector3.one * impact.Size,
		Transparency = 1,
	}):Play()
end

-- Dresses a projectile's flying part (before it's parented): its shape,
-- a trail and a light. `direction` is where it flies (a unit vector).
function WeaponFX.styleProjectile(visual: any?, ball: Part, color: Color3, direction: Vector3)
	local projectile = visual and visual.Projectile
	if not projectile then
		return
	end
	if projectile.Shape == "Rocket" then
		-- A cylinder lies along its X axis: turn X to face the flight.
		local size = ball.Size.X
		ball.Shape = Enum.PartType.Cylinder
		ball.Size = Vector3.new(size * 2, size * 0.6, size * 0.6)
		local position = ball.Position
		ball.CFrame = CFrame.lookAt(position, position + direction) * CFrame.Angles(0, math.rad(90), 0)
	end
	local trail = projectile.Trail
	if trail then
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, trail.Width / 2, 0)
		top.Parent = ball
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -trail.Width / 2, 0)
		bottom.Parent = ball
		local effect = Instance.new("Trail")
		effect.Attachment0 = top
		effect.Attachment1 = bottom
		effect.Color = ColorSequence.new(color, trail.Color2)
		effect.Transparency = NumberSequence.new(0.1, 1)
		effect.Lifetime = trail.Lifetime
		effect.LightEmission = 0.5
		effect.FaceCamera = true
		effect.Parent = ball
	end
	if (projectile.Light or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = projectile.Light
		light.Brightness = 2
		light.Parent = ball
	end
end

-- Mythic flair on a held model: a glow and slow sparkles on the Handle.
-- Not BaseParts, so weapon skins (CosmeticEffects.skinTool) leave them be.
function WeaponFX.addAura(weaponName: string, handle: BasePart)
	local visual = WeaponVisuals[weaponName]
	local aura = visual and visual.Aura
	if not aura then
		return
	end
	local glow = visual.Theme.Glow
	local light = Instance.new("PointLight")
	light.Name = "WeaponAura"
	light.Color = glow
	light.Range = aura.Light
	light.Brightness = 1
	light.Parent = handle
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "WeaponAura"
	sparkles.Color = ColorSequence.new(glow)
	sparkles.LightEmission = 1
	sparkles.Rate = aura.Rate
	sparkles.Lifetime = NumberRange.new(0.4, 0.8)
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new(0.2, 0)
	sparkles.Parent = handle
end

return WeaponFX
