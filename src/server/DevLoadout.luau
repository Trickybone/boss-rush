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

local Players = game:GetService("Players")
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

-- Gives one player a weapon. Returns (given, message).
local function giveWeaponTo(player: Player, weaponName: string): (boolean, string)
	local _, humanoid = Combat.aliveCharacter(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	if not (humanoid and backpack and character) then
		return false, "You need to be alive to get a weapon."
	end
	if not onFightersSide(player) then
		return false, "The boss can't hold fighter weapons."
	end
	if player:GetAttribute("Downed") then
		return false, "You're downed: a teammate has to revive you."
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
	return true, ""
end

-- Gives one player a gadget. Returns (given, message).
local function giveGadgetTo(player: Player, gadgetId: string): (boolean, string)
	local _, humanoid = Combat.aliveCharacter(player)
	if not humanoid then
		return false, "You need to be alive to get a gadget."
	end
	if not onFightersSide(player) then
		return false, "The boss never has a gadget."
	end
	if not Gadgets.devGive(player, gadgetId) then
		return false, "Couldn't set the gadget up."
	end
	return true, ""
end

-- Who a request is for: just the dev ("Me") or every player in the server
-- ("Everyone"). Returns nil + a message for a malformed target.
local function targetsOf(dev: Player, arg: unknown): ({ Player }?, string?)
	local target = LoadoutRules.parseTarget(arg)
	if not target then
		return nil, "Bad target."
	end
	if target == "Everyone" then
		return Players:GetPlayers(), nil
	end
	return { dev }, nil
end

-- Runs `apply` for each target and builds the reply. One target: the
-- plain message. Several: a count (players who can't get it, like the boss
-- or someone who is dead, are skipped).
local function applyToTargets(dev: Player, arg: unknown, apply: (Player) -> (boolean, string), done: string): string
	local targets, problem = targetsOf(dev, arg)
	if not targets then
		return problem :: string
	end
	if #targets == 1 and targets[1] == dev then
		local ok, message = apply(dev)
		return if ok then done else message
	end
	local given = 0
	for _, target in targets do
		if (apply(target)) then
			given += 1
		end
	end
	return `{done} For {given} of {#targets} players (the boss and anyone dead are skipped).`
end

function actions.GiveWeapon(player: Player, arg: unknown): string
	local id = LoadoutRules.requestId(arg)
	if not LoadoutRules.isValidId(WeaponDefs, id) then
		return "Unknown weapon."
	end
	local weaponName = id :: string
	local note = if WeaponDefs[weaponName].DropOnly then " (Mythic: this round only)" else ""
	return applyToTargets(player, arg, function(target)
		return giveWeaponTo(target, weaponName)
	end, `Equipped {weaponName}{note}. Not saved.`)
end

function actions.GiveGadget(player: Player, arg: unknown): string
	local id = LoadoutRules.requestId(arg)
	if not LoadoutRules.isValidId(GadgetDefs, id) then
		return "Unknown gadget."
	end
	local gadgetId = id :: string
	return applyToTargets(player, arg, function(target)
		return giveGadgetTo(target, gadgetId)
	end, `Gadget: {GadgetDefs[gadgetId].DisplayName}. Not saved. (Usable once a fighter is in a round.)`)
end

function actions.ResetGadgetCooldown(player: Player, arg: unknown): string
	return applyToTargets(player, arg, function(target)
		return Gadgets.devResetCooldown(target), "You have no gadget this round."
	end, "Gadget cooldown reset.")
end

function actions.RefillGadgetFuel(player: Player, arg: unknown): string
	return applyToTargets(player, arg, function(target)
		return Gadgets.devRefillFuel(target), "Your gadget has no fuel meter."
	end, "Gadget fuel refilled.")
end

function DevLoadout.start()
	for name, handler in actions do
		DevMode.actions[name] = handler
	end
end

return DevLoadout
