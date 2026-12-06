-- Dev panel LOADOUT commands: swap your weapon or gadget instantly while
-- testing. They are added to DevMode.actions, so they only run after
-- DevMode's own checks (isDev, rate limit, "command is a string").
--
-- Nothing here touches a save: no ownership, no equipped choice, no points.
-- The weapon is just a Tool in your backpack and the gadget lives in this
-- round's Gadgets state, so both vanish with your character / the round and
-- the next round uses your real saved loadout. That includes Mythic
-- weapons, which stay round-only exactly like the crate ones.
--
-- The panel shows which weapon is "equipped" by looking at the Tool you
-- hold, so there is no extra state to keep in sync.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponDefs = require(Shared.Weapons)
local GadgetDefs = require(Shared.Gadgets)
local LoadoutRules = require(Shared.LoadoutRules)
local Combat = require(script.Parent.Combat)
local Gadgets = require(script.Parent.Gadgets)
local DevMode = require(script.Parent.DevMode)

local DevLoadout = {}

local actions = {}

-- Fighters and lobby players only: the boss's attacks are its own tools.
local function onFightersSide(player: Player): boolean
	return not (player.Team and player.Team.Name == "Boss")
end

function actions.GiveWeapon(player: Player, name: unknown): string
	if not LoadoutRules.isValidId(WeaponDefs, name) then
		return "Unknown weapon."
	end
	local weaponName = name :: string
	local _, humanoid = Combat.aliveCharacter(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	if not (humanoid and backpack and character) then
		return "You need to be alive to get a weapon."
	end
	if not onFightersSide(player) then
		return "The boss can't hold fighter weapons."
	end
	if player:GetAttribute("Downed") then
		return "You're downed: a teammate has to revive you."
	end
	-- Replace whatever fighter weapon you hold (same as the lobby does).
	for _, holder in { character, backpack } do
		for _, child in holder:GetChildren() do
			if child:IsA("Tool") and WeaponDefs[child.Name] then
				child:Destroy()
			end
		end
	end
	local def = WeaponDefs[weaponName]
	local tool = Combat.makeWeaponTool(player, weaponName, def.Description)
	tool.Parent = backpack
	humanoid:EquipTool(tool)
	local note = if def.DropOnly then " (Mythic: this round only)" else ""
	return `Equipped {weaponName}{note}. Not saved.`
end

function actions.GiveGadget(player: Player, id: unknown): string
	if not LoadoutRules.isValidId(GadgetDefs, id) then
		return "Unknown gadget."
	end
	local gadgetId = id :: string
	local _, humanoid = Combat.aliveCharacter(player)
	if not humanoid then
		return "You need to be alive to get a gadget."
	end
	if not onFightersSide(player) then
		return "The boss never has a gadget."
	end
	if not Gadgets.devGive(player, gadgetId) then
		return "Couldn't set the gadget up."
	end
	local inFight = player.Team and player.Team.Name == "Players"
	local hint = if inFight then "" else " (usable once you're a fighter in a round)"
	return `Gadget: {GadgetDefs[gadgetId].DisplayName}. Not saved.{hint}`
end

function actions.ResetGadgetCooldown(player: Player): string
	if not Gadgets.devResetCooldown(player) then
		return "You have no gadget this round."
	end
	return "Gadget cooldown reset."
end

function actions.RefillGadgetFuel(player: Player): string
	if not Gadgets.devRefillFuel(player) then
		return "Your gadget has no fuel meter."
	end
	return "Gadget fuel refilled."
end

function DevLoadout.start()
	for name, handler in actions do
		DevMode.actions[name] = handler
	end
end

return DevLoadout
