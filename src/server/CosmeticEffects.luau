-- Shows the cosmetics players have equipped (data in Shared/Cosmetics.luau,
-- ownership in PlayerData). Everything is made on the server so all
-- players see it. Cosmetics only change looks and sounds: nothing here
-- touches damage, health or speed.
--
--   Trail       a Trail on your character, added every time you spawn
--   WeaponSkin  Combat asks weaponSkin() when it draws your shots, and
--               skinTool() recolours the `Skinnable` parts of your gun model
--   BossSkin    RoundManager calls applyBossSkin() when you become a boss
--   KillEffect  Combat calls killEffect() when your hit is a kill

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PlayerData = require(script.Parent.PlayerData)
local Effects = require(script.Parent.Effects)
local BossCostume = require(script.Parent.BossCostume)
local Weapons = require(game:GetService("ReplicatedStorage").Shared.Weapons)

local CosmeticEffects = {}

local TRAIL_NAME = "CosmeticTrail"
-- The trail (its Cosmetics.luau entry) each player's character shows now,
-- false for none, so equipping something else doesn't rebuild it.
local shownTrail: { [Player]: any } = {}

-- Every trail being shown, and where its character was last frame. When a
-- character is teleported (spawning in the arena, the boss's Blink) the
-- trail is cleared, so it doesn't draw a streak across the map.
local TELEPORT_DISTANCE = 30 -- studs in one frame
local activeTrails: { [Trail]: { root: BasePart, last: Vector3 } } = {}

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
	shownTrail[player] = item or false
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
	activeTrails[trail] = { root = root, last = root.Position }
	trail.Destroying:Connect(function()
		activeTrails[trail] = nil
	end)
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
	-- Equipping or taking off a trail in the shop shows at once. Other
	-- cosmetics change this attribute too: only rebuild if the trail changed.
	player:GetAttributeChangedSignal("EquippedCosmetics"):Connect(function()
		local item = PlayerData.getCosmetic(player, "Trail")
		if shownTrail[player] ~= (item or false) then
			applyTrail(player)
		end
		CosmeticEffects.reskinWeapons(player)
	end)
end

-- The weapon skin a fighter has equipped (its Cosmetics.luau entry), or nil.
function CosmeticEffects.weaponSkin(player: Player): any?
	return PlayerData.getCosmetic(player, "WeaponSkin")
end

-- What each Skinnable weapon part looked like before a skin, so taking a
-- skin off restores it. Weak keys: destroyed parts drop out by themselves.
local originalLook = setmetatable({}, { __mode = "k" }) :: { [BasePart]: { Color: Color3, Material: Enum.Material } }

-- Recolours the `Skinnable = true` parts of a weapon tool's model with the
-- owner's equipped weapon skin (or restores them if there is none). Heal
-- weapons keep their look, like their beams (see Combat's shotSkin). Looks
-- only: the stats never see this.
function CosmeticEffects.skinTool(player: Player, tool: Tool)
	local def = Weapons[tool.Name]
	local item = if def and def.Kind ~= "Heal" then CosmeticEffects.weaponSkin(player) else nil
	for _, part in tool:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("Skinnable") == true then
			local original = originalLook[part]
			if not original then
				original = { Color = part.Color, Material = part.Material }
				originalLook[part] = original
			end
			part.Color = if item then item.Color else original.Color
			part.Material = if item then item.Material else original.Material
		end
	end
end

-- Re-skins every weapon the player holds (after equipping a skin in the shop).
function CosmeticEffects.reskinWeapons(player: Player)
	for _, holder in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if holder then
			for _, child in holder:GetChildren() do
				if child:IsA("Tool") and Weapons[child.Name] then
					CosmeticEffects.skinTool(player, child)
				end
			end
		end
	end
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
			-- Costume parts keep their own look unless the model marks them Skinnable.
			if not child:GetAttribute(BossCostume.ATTRIBUTE) or child:GetAttribute("Skinnable") == true then
				child.Color = item.BodyColor
			end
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
	Players.PlayerRemoving:Connect(function(player)
		shownTrail[player] = nil
	end)
	RunService.Heartbeat:Connect(function()
		for trail, info in activeTrails do
			if not trail:IsDescendantOf(workspace) then
				activeTrails[trail] = nil -- its character is gone
				continue
			end
			local position = info.root.Position
			if (position - info.last).Magnitude > TELEPORT_DISTANCE then
				trail:Clear()
			end
			info.last = position
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return CosmeticEffects
