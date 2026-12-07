-- Temporary boosts on a player: more damage and/or more speed.
-- Used by Last Human, boss enrage and supply drop power-ups. Each source
-- sets its own named buff, so they stack and can be removed separately:
--   Buffs.set(player, "LastHuman", { Damage = 1.5, Speed = 1.5 })
--   Buffs.set(player, "LastHuman", nil) -- remove it
--
-- Damage goes through Combat.damageBoost (read by Combat.damage); speed
-- changes the humanoid's WalkSpeed, measured from the speed it had before
-- any buff (saved on the humanoid as the BaseWalkSpeed attribute).
-- The maths is Rules.combineBuffs (tested in tests/round.spec.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage.Shared.Rules)
local Combat = require(script.Parent.Combat)

local Buffs = {}

export type Buff = { Damage: number?, Speed: number? }

local active: { [Player]: { [string]: Buff } } = {}

-- Who is sprinting right now (set by Sprint.luau, which then calls refresh).
Buffs.sprinting = {} :: { [Player]: boolean }

-- The humanoid's walk speed without buffs. Saved the first time it's
-- needed, so later changes are always measured from the real base.
function Buffs.baseSpeed(humanoid: Humanoid): number
	local base = humanoid:GetAttribute("BaseWalkSpeed")
	if typeof(base) ~= "number" then
		base = humanoid.WalkSpeed
		humanoid:SetAttribute("BaseWalkSpeed", base)
	end
	return base :: number
end

-- Re-applies the player's buffs (call after anything that changes them,
-- or after a revive). Downed players don't move at all.
function Buffs.refresh(player: Player)
	local damage, speed = Rules.combineBuffs(active[player] or {})
	Combat.damageBoost[player] = if damage ~= 1 then damage else nil
	-- Shown on the HUD (DamageMeter.luau), read-only for clients.
	player:SetAttribute("DamageBoost", if damage ~= 1 then damage else nil)
	player:SetAttribute("SpeedBoost", if speed ~= 1 then speed else nil)

	local _, humanoid = Combat.aliveCharacter(player)
	if not humanoid then
		return
	end
	local base = Buffs.baseSpeed(humanoid)
	if player:GetAttribute("Downed") then
		humanoid.WalkSpeed = 0
	else
		-- Sprint (Sprint.luau) multiplies on top of the buffs.
		local plain = base * speed
		humanoid.WalkSpeed = Rules.sprintSpeed(plain, Buffs.sprinting[player] == true)
		-- Slowing down: the movement check's next look still covers some
		-- time at the old, faster speed, so excuse that one check. (Speeding
		-- up needs nothing: the check uses the current WalkSpeed. Downed
		-- players get no excuse; Revive keeps them in place.)
		-- Only real slowdowns (not ending a sprint, which the check's normal
		-- tolerance covers): otherwise a cheater could toggle sprint to keep
		-- the movement check switched off.
		local lastPlain = humanoid:GetAttribute("PlainSpeed")
		if typeof(lastPlain) == "number" and plain < lastPlain then
			Combat.excuseMovement(player, 0, lastPlain * Config.AntiCheat.CheckInterval)
		end
		humanoid:SetAttribute("PlainSpeed", plain)
	end
end

function Buffs.set(player: Player, name: string, buff: Buff?)
	local list = active[player]
	if not list then
		list = {}
		active[player] = list
	end
	list[name] = buff
	Buffs.refresh(player)
end

function Buffs.has(player: Player, name: string): boolean
	local list = active[player]
	return list ~= nil and list[name] ~= nil
end

-- Removes every buff from everyone (round end).
function Buffs.clearAll()
	for player in active do
		active[player] = nil
		if player.Parent then
			Buffs.refresh(player)
		end
	end
	table.clear(Combat.damageBoost)
end

function Buffs.start()
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
	end)
end

return Buffs
