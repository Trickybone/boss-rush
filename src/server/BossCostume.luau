-- Dresses a boss in a costume built from parts that live in the map:
-- ServerStorage.BossModels[<boss id>] (see CLAUDE.md for the format).
-- Looks only: costume parts are part of the boss's character, so a hit on
-- one is a hit on the boss (Combat.humanoidFromPart), but they never collide,
-- weigh nothing and change no stat.
--
-- Call dress() BEFORE the character is scaled: the welds are made at normal
-- size and Model:ScaleTo scales them (and the parts) with the body.

local ServerStorage = game:GetService("ServerStorage")

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local BossCostume = {}

-- A costume is a few chunky parts, not a detailed build: more than this is
-- ignored (with a warning) so a boss can't become a lag source.
local MAX_PARTS = 40
-- How long to wait for a player's avatar (hair, clothes) to load.
local APPEARANCE_WAIT = 5

-- Marks the parts this module adds, so CosmeticEffects can find them.
BossCostume.ATTRIBUTE = "BossCostume"

-- Takes the avatar's hair, hats and clothes off and paints the body parts,
-- so the costume isn't fighting the player's own outfit.
local function stripAvatar(character: Model, model: Model)
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	local colors = {
		Skin = model:GetAttribute("SkinColor"),
		Shirt = model:GetAttribute("ShirtColor"),
		Pants = model:GetAttribute("PantsColor"),
	}
	for _, part in character:GetChildren() do
		local group = part:IsA("BasePart") and Rules.costumeColorGroup(part.Name)
		local color = group and colors[group]
		if typeof(color) == "Color3" then
			part.Color = color
		end
	end
end

-- Clones one costume part into the character and welds it to its limb.
-- Returns false if it has no valid Limb.
local function attach(character: Model, template: BasePart): boolean
	local limbName = template:GetAttribute("Limb")
	if not Rules.isCostumeLimb(limbName) then
		warn(`BossCostume: {template:GetFullName()} has no valid Limb attribute`)
		return false
	end
	local limb = character:FindFirstChild(limbName)
	if not (limb and limb:IsA("BasePart")) then
		return false -- e.g. an R6 avatar has no UpperTorso: skip quietly
	end
	local offset = template:GetAttribute("Offset")
	if typeof(offset) ~= "CFrame" then
		offset = CFrame.identity
	end

	local part = template:Clone()
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	part.CanQuery = true -- shots must still hit the boss through it
	part:SetAttribute(BossCostume.ATTRIBUTE, true)
	part.CFrame = limb.CFrame * offset

	local weld = Instance.new("Weld")
	weld.Part0 = limb
	weld.Part1 = part
	weld.C0 = offset -- Weld joints are scaled by Model:ScaleTo
	weld.Parent = part
	part.Parent = character
	return true
end

-- Gives `character` the costume for `bossId`, if the map has one. Does
-- nothing otherwise (the models and this code can land separately).
-- Pass the boss's `player` so it can wait for their avatar to finish loading
-- before the avatar is stripped. Yields briefly in that case.
function BossCostume.dress(character: Model, bossId: any, player: Player?)
	if type(bossId) ~= "string" or bossId == "" then
		return
	end
	local folder = ServerStorage:FindFirstChild("BossModels")
	local model = folder and folder:FindFirstChild(bossId)
	if not (model and model:IsA("Model")) then
		return
	end

	if model:GetAttribute("StripAvatar") == true then
		if player then
			local waited = 0
			while not player:HasAppearanceLoaded() and waited < APPEARANCE_WAIT and player.Parent do
				task.wait(0.1)
				waited += 0.1
			end
		end
		-- (The dev NPC isn't parented yet, so only check after a player wait.)
		if player and not character.Parent then
			return -- the boss left while we waited
		end
		stripAvatar(character, model)
	end

	local count = 0
	for _, template in model:GetChildren() do
		if template:IsA("BasePart") then
			if count >= MAX_PARTS then
				warn(`BossCostume: {bossId} has more than {MAX_PARTS} parts, ignoring the rest`)
				break
			end
			if attach(character, template) then
				count += 1
			end
		end
	end
end

return BossCostume
