-- Last Human: when only one fighter is still standing (alive and not
-- downed), they get Config.Rounds.LastHumanDamage x damage and
-- LastHumanSpeed x speed, and glow red so everyone can see who it is.
-- If a revive brings a teammate back, the buff goes away again.
--
-- Shared through the player attribute LastHuman (true while it lasts).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)
local Buffs = require(script.Parent.Buffs)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local LastHuman = {}

local GLOW_NAME = "LastHumanGlow"

local current: Player? = nil

local function removeFrom(player: Player)
	Buffs.set(player, "LastHuman", nil)
	player:SetAttribute("LastHuman", nil)
	local character = player.Character
	local glow = character and character:FindFirstChild(GLOW_NAME)
	if glow then
		glow:Destroy()
	end
end

local function giveTo(player: Player)
	local rules = Config.Rounds
	Buffs.set(player, "LastHuman", { Damage = rules.LastHumanDamage, Speed = rules.LastHumanSpeed })
	player:SetAttribute("LastHuman", true)
	local character = player.Character
	if character and not character:FindFirstChild(GLOW_NAME) then
		local glow = Instance.new("Highlight")
		glow.Name = GLOW_NAME
		glow.FillColor = Color3.fromRGB(255, 30, 30)
		glow.FillTransparency = 0.55
		glow.OutlineColor = Color3.fromRGB(255, 80, 80)
		glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop -- seen through walls
		glow.Parent = character
	end
	Remotes.Announce:FireAllClients(`{player.DisplayName} is the LAST HUMAN!`)
end

-- Called by the round manager every tick of the fight. `fighters` is
-- everyone who started the round as a fighter.
function LastHuman.update(fighters: { Player })
	local standing = {}
	for _, player in fighters do
		if
			player.Parent
			and player.Team
			and player.Team.Name == "Players"
			and Combat.aliveCharacter(player)
			and not player:GetAttribute("Downed")
		then
			table.insert(standing, player)
		end
	end
	local newLast = Rules.lastHuman(standing, #fighters)
	if newLast == current then
		return
	end
	if current and current.Parent then
		removeFrom(current)
	end
	current = newLast
	if newLast then
		giveTo(newLast)
	end
end

-- Round over: nobody is the Last Human.
function LastHuman.clear()
	if current and current.Parent then
		removeFrom(current)
	end
	current = nil
end

return LastHuman
