-- Visual effects made on the server so every player sees them:
-- warning circles/strips before attacks land, and bursts when they hit.

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local Effects = {}

-- A glowing, non-solid part that removes itself after `lifetime` seconds.
function Effects.part(color: Color3, lifetime: number?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	if lifetime then
		Debris:AddItem(part, lifetime)
	end
	return part
end

local function characters(): { Instance }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- The floor point below `position`, ignoring characters. Nil over the void.
function Effects.groundAt(position: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = characters()
	-- Fighters' Shield Walls and Decoys (Gadgets.luau) aren't floor to land on.
	for _, name in { "GadgetWalls", "GadgetDecoys" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(position + Vector3.new(0, 5, 0), Vector3.new(0, -500, 0), params)
	return result and result.Position
end

-- Warning circle on the ground. The inner disc grows until it fills the
-- outline, at which point the attack lands.
function Effects.circle(center: Vector3, radius: number, duration: number, color: Color3)
	local flat = CFrame.new(center + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))

	local outline = Effects.part(color, duration)
	outline.Shape = Enum.PartType.Cylinder
	outline.Size = Vector3.new(0.2, radius * 2, radius * 2)
	outline.CFrame = flat
	outline.Transparency = 0.7
	outline.Parent = workspace

	local fill = Effects.part(color, duration)
	fill.Shape = Enum.PartType.Cylinder
	fill.Size = Vector3.new(0.25, 0.5, 0.5)
	fill.CFrame = flat
	fill.Transparency = 0.35
	fill.Parent = workspace
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.25, radius * 2, radius * 2),
	}):Play()
end

-- Warning strip on the ground from `start` along `direction` (flat unit vector).
function Effects.strip(start: Vector3, direction: Vector3, length: number, width: number, duration: number, color: Color3)
	local strip = Effects.part(color, duration)
	strip.Size = Vector3.new(width, 0.2, length)
	strip.CFrame = CFrame.lookAt(start, start + direction) * CFrame.new(0, 0.1, -length / 2)
	strip.Transparency = 0.5
	strip.Parent = workspace
end

-- Expanding ball that fades: the moment an attack hits.
function Effects.burst(center: Vector3, radius: number, color: Color3)
	local ball = Effects.part(color, 0.3)
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * radius
	ball.Position = center
	ball.Transparency = 0.4
	ball.Parent = workspace
	TweenService:Create(ball, TweenInfo.new(0.3), {
		Size = Vector3.one * radius * 2,
		Transparency = 1,
	}):Play()
end

-- Plays a sound from Sounds.luau at a spot in the world, for everyone.
-- Does nothing if that sound has no Id yet.
function Effects.sound(name: string, position: Vector3)
	local info = Sounds[name]
	if not (info and info.Id ~= "") then
		return
	end
	local holder = Effects.part(Color3.new(), 6)
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = position
	local sound = Instance.new("Sound")
	sound.SoundId = info.Id
	sound.Volume = info.Volume or 0.5
	sound.RollOffMaxDistance = 300
	sound.Parent = holder
	holder.Parent = workspace
	sound:Play()
end

return Effects
