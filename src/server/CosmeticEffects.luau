-- Shows the cosmetics players have equipped (data in Shared/Cosmetics.luau,
-- ownership in PlayerData). Everything is made on the server so all
-- players see it. Cosmetics only change looks and sounds: nothing here
-- touches damage, health or speed.
--
--   Trail       a Trail on your character, added every time you spawn
--   WeaponSkin  Combat asks weaponSkin() when it draws your shots
--   BossSkin    RoundManager calls applyBossSkin() when you become a boss
--   KillEffect  Combat calls killEffect() when your hit is a kill

local Players = game:GetService("Players")

local PlayerData = require(script.Parent.PlayerData)
local Effects = require(script.Parent.Effects)

local CosmeticEffects = {}

local TRAIL_NAME = "CosmeticTrail"

-- Removes the old trail (if any) and adds the equipped one.
local function applyTrail(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	-- The trail and its two attachments share one name, so one loop
	-- cleans up all three.
	for _, child in root:GetChildren() do
		if child.Name == TRAIL_NAME then
			child:Destroy()
		end
	end

	local item = PlayerData.getCosmetic(player, "Trail")
	if not item then
		return
	end
	-- A Trail is drawn between two attachments, so their distance is its width.
	local top = Instance.new("Attachment")
	top.Name = TRAIL_NAME
	top.Position = Vector3.new(0, item.Width / 2, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = TRAIL_NAME
	bottom.Position = Vector3.new(0, -item.Width / 2, 0)
	bottom.Parent = root

	local trail = Instance.new("Trail")
	trail.Name = TRAIL_NAME
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(item.Color, item.Color2)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Lifetime = item.Lifetime
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Parent = root
end

local function onCharacterAdded(player: Player, character: Model)
	-- The root part can arrive a moment after the character.
	character:WaitForChild("HumanoidRootPart", 5)
	if player.Character == character then
		applyTrail(player)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
	-- Equipping or taking off a trail in the shop shows at once.
	player:GetAttributeChangedSignal("EquippedCosmetics"):Connect(function()
		applyTrail(player)
	end)
end

-- The weapon skin a fighter has equipped (its Cosmetics.luau entry), or nil.
function CosmeticEffects.weaponSkin(player: Player): any?
	return PlayerData.getCosmetic(player, "WeaponSkin")
end

-- Recolours a new boss if its player has a skin for that boss. `highlight`
-- is the glow RoundManager put on the boss. Only colours change.
function CosmeticEffects.applyBossSkin(player: Player, character: Model, bossId: string, highlight: Highlight)
	local item = PlayerData.getCosmetic(player, `BossSkin:{bossId}`)
	if not item then
		return
	end
	highlight.FillColor = item.Color
	highlight.OutlineColor = item.Color
	-- Body colours: the BodyColors object if the avatar has one, and the
	-- body parts themselves (accessories and clothing keep their looks).
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors.HeadColor3 = item.BodyColor
		bodyColors.TorsoColor3 = item.BodyColor
		bodyColors.LeftArmColor3 = item.BodyColor
		bodyColors.RightArmColor3 = item.BodyColor
		bodyColors.LeftLegColor3 = item.BodyColor
		bodyColors.RightLegColor3 = item.BodyColor
	end
	for _, child in character:GetChildren() do
		if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
			child.Color = item.BodyColor
		end
	end
end

-- The killer's kill effect (if any) at the spot where the victim fell.
function CosmeticEffects.killEffect(killer: Player, position: Vector3)
	local item = PlayerData.getCosmetic(killer, "KillEffect")
	if not item then
		return
	end
	Effects.burst(position, item.Size, item.Color)
	Effects.sound(item.Sound, position)
end

function CosmeticEffects.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return CosmeticEffects
