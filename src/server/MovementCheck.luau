-- Light anti-cheat for movement. Each player's character moves on their
-- own device (that's how Roblox works), so a cheater can teleport or fly.
-- While a round is on, every Config.AntiCheat.CheckInterval seconds the
-- server looks at each fighter and the boss:
--
--   1. Teleport check: moved much further sideways than walking allows?
--      Put them back where they last were. Launches the server itself
--      sent (knockback, Dash, charge, leap, blink) are excused through
--      Combat.excuseMovement, but only for a short time and a limited
--      distance, so an excuse can't hide a long teleport.
--      Also a "speed debt" (leaky bucket): running a bit too fast for
--      several checks in a row (a speed hack under the teleport limit) is
--      caught too.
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
local Lobby = require(script.Parent.Lobby)

local MovementCheck = {}

type LastGood = { character: Model, pivot: CFrame, at: number }

local lastGood: { [Player]: LastGood } = {}
local outsideSince: { [Player]: number } = {}
local speedDebt: { [Player]: number } = {}

-- The arena's box, worked out once per round from the live arena in
-- Workspace (nil = no bounds check, e.g. the map has no arenas and rounds
-- use Workspace.Spawns).
local boxCFrame: CFrame? = nil
local boxSize: Vector3? = nil
local floorY = 0 -- top of the arena's highest Spawns part: the ceiling is measured from here

-- Called by the round manager when the round's arena is loaded (and with
-- nil when the round ends).
function MovementCheck.setArena(arena: Model?)
	boxCFrame, boxSize = nil, nil
	if not arena then
		return
	end
	-- pcall: GetBoundingBox errors on an empty Model, and a broken arena
	-- must never stop rounds. (No bounds check this round, then.)
	local ok, err = pcall(function()
		local spawns = arena:FindFirstChild("Spawns")
		local highest = -math.huge
		for _, part in if spawns then spawns:GetChildren() else {} do
			if part:IsA("BasePart") then
				highest = math.max(highest, part.Position.Y + part.Size.Y / 2)
			end
		end
		if highest == -math.huge then
			return -- no spawn parts: can't tell where the floor is
		end
		floorY = highest
		boxCFrame, boxSize = arena:GetBoundingBox()
	end)
	if not ok then
		warn("Couldn't measure the arena for the movement check:", err)
	end
end

local function forget(player: Player)
	lastGood[player] = nil
	outsideSince[player] = nil
	speedDebt[player] = nil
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
	local excuse = Combat.movementExcuse[player]
	local extra = Rules.excuseDistance(excuse, now) -- 0 once the window has ended
	local caught = false
	if previous and previous.character == character then
		local sideways = Rules.sidewaysDistance(previous.pivot.Position, position)
		-- Downed fighters have WalkSpeed 0 and are pinned by Revive: no speed
		-- debt for them (small slides would otherwise add up).
		local debt = 0
		if not character:GetAttribute("Downed") then
			debt = Rules.speedDebt(speedDebt[player] or 0, sideways, humanoid.WalkSpeed, dt, extra)
		end
		caught = Rules.movedTooFar(previous.pivot.Position, position, humanoid.WalkSpeed, dt, extra)
			or Rules.speedingTooLong(debt)
		speedDebt[player] = if caught then 0 else debt
		-- The excuse's distance is used up only by movement beyond normal
		-- walking, so walking around doesn't eat a launch's budget.
		local walked = math.max(humanoid.WalkSpeed, 0) * Config.AntiCheat.SpeedTolerance * dt
		Combat.movementExcuse[player] = Rules.spendExcuse(excuse, now, math.max(0, sideways - walked))
	else
		speedDebt[player] = 0
	end
	if caught and previous then
		character:PivotTo(previous.pivot) -- back to the last good spot
		position = previous.pivot.Position
	else
		lastGood[player] = { character = character, pivot = character:GetPivot(), at = now }
	end

	-- 2. Arena bounds.
	if boxCFrame and boxSize and not Rules.isInBounds(boxCFrame, boxSize, floorY, position) then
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

-- Lobby players (and spectators) must stay near the lobby while a round is
-- on, so they can't walk into the arena and block shots. Anyone outside the
-- lobby's box (plus the usual margin) is put back at the lobby spawn.
local function checkLobbyPlayer(player: Player)
	local character, _, root = Combat.aliveCharacter(player)
	if not character then
		return
	end
	local boxCFrame, boxSize, spawnY = Lobby.bounds()
	local spawnPosition = Lobby.spawnPosition()
	if not (boxCFrame and boxSize and spawnY and spawnPosition) then
		return
	end
	if not Rules.isInBounds(boxCFrame, boxSize, spawnY, root.Position) then
		character:PivotTo(CFrame.new(spawnPosition + Vector3.new(0, 5, 0)))
	end
end

-- Where the player was at the last check that found nothing wrong, if
-- that was in the last second; else nil. Features that reward standing
-- somewhere (revives, supply crates) use this instead of the live
-- position, so a quick teleport there and back doesn't count.
function MovementCheck.trustedPosition(player: Player): Vector3?
	local good = lastGood[player]
	if good and good.character == player.Character and os.clock() - good.at <= 1 then
		return good.pivot.Position
	end
	return nil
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
						local ok, err = pcall(checkLobbyPlayer, player)
						if not ok then
							warn("Lobby bounds check failed:", err)
						end
					end
				end
			else
				-- Between rounds everyone is respawned and moved: start fresh.
				table.clear(lastGood)
				table.clear(outsideSince)
				table.clear(speedDebt)
			end
		end
	end)
end

return MovementCheck
