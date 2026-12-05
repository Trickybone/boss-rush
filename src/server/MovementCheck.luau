-- Light anti-cheat for movement. Each player's character moves on their
-- own device (that's how Roblox works), so a cheater can teleport or fly.
-- While a round is on, every Config.AntiCheat.CheckInterval seconds the
-- server looks at each fighter and the boss:
--
--   1. Teleport check: moved much further sideways than walking allows?
--      Put them back where they last were. Launches the server itself
--      sent (knockback, charge, leap, blink) are excused through
--      Combat.excuseMovement.
--   2. Arena bounds: outside the arena (with a generous margin) for a few
--      seconds? They die. This stops a boss hiding in the sky until time
--      runs out, which would otherwise be a free win every round.
--
-- It's deliberately forgiving (see Config.AntiCheat): a false alarm
-- hurts an honest player more than a missed cheat hurts the game.
-- The rules themselves live in Shared/Rules.luau so the tests can check them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Combat = require(script.Parent.Combat)

local MovementCheck = {}

type LastGood = { character: Model, pivot: CFrame }

local lastGood: { [Player]: LastGood } = {}
local outsideSince: { [Player]: number } = {}

-- The arena's box, worked out once per round (nil = no bounds check, e.g.
-- the map has no Workspace.Arenas and rounds use Workspace.Spawns).
local boxCFrame: CFrame? = nil
local boxSize: Vector3? = nil

-- Called by the round manager when the round's arena is chosen.
function MovementCheck.setArena(arena: Model?)
	if arena then
		boxCFrame, boxSize = arena:GetBoundingBox()
	else
		boxCFrame, boxSize = nil, nil
	end
end

local function forget(player: Player)
	lastGood[player] = nil
	outsideSince[player] = nil
end

local function checkPlayer(player: Player, now: number, dt: number)
	local character, humanoid, root = Combat.aliveCharacter(player)
	if not character then
		forget(player)
		return
	end
	local position = root.Position

	-- 1. Teleport check.
	local previous = lastGood[player]
	local excused = (Combat.movementExcusedUntil[player] or 0) > now
	if
		previous
		and previous.character == character
		and not excused
		and Rules.movedTooFar(previous.pivot.Position, position, humanoid.WalkSpeed, dt)
	then
		character:PivotTo(previous.pivot) -- back to the last good spot
		position = previous.pivot.Position
	else
		lastGood[player] = { character = character, pivot = character:GetPivot() }
	end

	-- 2. Arena bounds.
	if boxCFrame and boxSize and not Rules.isInBounds(boxCFrame, boxSize, position) then
		local since = outsideSince[player] or now
		outsideSince[player] = since
		if now - since >= Config.AntiCheat.OutOfBoundsTime then
			humanoid.Health = 0
			forget(player)
		end
	else
		outsideSince[player] = nil
	end
end

function MovementCheck.start()
	Players.PlayerRemoving:Connect(forget)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Config.AntiCheat.CheckInterval)
			local now = os.clock()
			local dt = now - last
			last = now
			if Combat.enabled then
				for _, player in Players:GetPlayers() do
					if Rules.isRoundTeam(player.Team and player.Team.Name) then
						-- pcall: one odd character must never stop the checks.
						local ok, err = pcall(checkPlayer, player, now, dt)
						if not ok then
							warn("Movement check failed:", err)
						end
					else
						forget(player)
					end
				end
			else
				-- Between rounds everyone is respawned and moved: start fresh.
				table.clear(lastGood)
				table.clear(outsideSince)
			end
		end
	end)
end

return MovementCheck
