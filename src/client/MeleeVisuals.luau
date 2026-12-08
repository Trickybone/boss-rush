-- Shows melee swings (the server sends MeleeSwing to everyone when anyone
-- swings a melee weapon). Purely visual: the server already did the hit.
--
-- Hooks for later art:
--   * Animations: put asset ids in Shared/MeleeAnimations.luau. A filled
--     slot plays that animation on the swinger; an empty one ("") shows
--     the placeholder slash below.
--   * MeleeVisuals.listeners: other client scripts (weapon models, trails,
--     sounds) can add a function here; each is called with
--     (swinger: Player, weaponName, step, direction, info) for every swing.
--     `info` has WindUp, Active, Recovery, Cooldown, Reach, Arc, Finisher, Color.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeleeAnimations = require(Shared:WaitForChild("MeleeAnimations"))
local MeleeSwing = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeleeSwing")

local MeleeVisuals = {}

export type SwingInfo = {
	WindUp: number, Active: number, Recovery: number, Cooldown: number,
	Reach: number, Arc: number, Finisher: boolean, Color: Color3,
}
MeleeVisuals.listeners = {} :: { (Player, string, number, Vector3, SwingInfo) -> () }

-- Loaded animation tracks, per Animator and id, so each loads only once.
local tracks: { [Animator]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function playAnimation(humanoid: Humanoid, id: string, length: number)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local cache = tracks[animator]
	if not cache then
		cache = {}
		tracks[animator] = cache
	end
	local track = cache[id]
	if not track then
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		track = animator:LoadAnimation(animation)
		track.Priority = Enum.AnimationPriority.Action
		cache[id] = track
	end
	track:Play(0.05)
	-- Stretch the animation to the swing's length (Fire Rate makes swings faster).
	if track.Length > 0 and length > 0 then
		track:AdjustSpeed(track.Length / length)
	end
end

-- Placeholder: a flat glowing blade-shaped flash in front of the swinger
-- while the hit is live, fading out during Recovery.
local function placeholderSlash(root: BasePart, direction: Vector3, info: SwingInfo)
	task.wait(info.WindUp)
	if not root.Parent then
		return
	end
	local width = math.clamp(2 * info.Reach * math.sin(math.rad(math.min(info.Arc, 180) / 2)), 1, info.Reach * 2)
	local slash = Instance.new("Part")
	slash.Name = "MeleeSlash"
	slash.Anchored = true
	slash.CanCollide = false
	slash.CanQuery = false
	slash.CanTouch = false
	slash.CastShadow = false
	slash.Material = Enum.Material.Neon
	slash.Color = info.Color
	slash.Transparency = if info.Finisher then 0.2 else 0.45
	slash.Size = Vector3.new(width, 0.2, info.Reach)
	slash.CFrame = CFrame.lookAt(root.Position, root.Position + direction) * CFrame.new(0, 0, -info.Reach / 2)
	slash.Parent = workspace
	local fade = info.Active + info.Recovery
	TweenService:Create(slash, TweenInfo.new(fade), { Transparency = 1 }):Play()
	Debris:AddItem(slash, fade + 0.1)
end

local function onSwing(swinger: Player, weaponName: string, step: number, direction: Vector3, info: SwingInfo)
	if typeof(swinger) ~= "Instance" or typeof(direction) ~= "Vector3" or type(info) ~= "table" then
		return
	end
	local character = swinger.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local ids = MeleeAnimations.Ids[weaponName]
	local id = ids and ids[step]
	if type(id) == "string" and id ~= "" then
		playAnimation(humanoid, id, info.WindUp + info.Active + info.Recovery)
	else
		task.spawn(placeholderSlash, root, direction, info)
	end
	for _, listener in MeleeVisuals.listeners do
		task.spawn(listener, swinger, weaponName, step, direction, info)
	end
end

function MeleeVisuals.start()
	MeleeSwing.OnClientEvent:Connect(onSwing)
end

return MeleeVisuals
