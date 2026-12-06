-- Finds the arenas and puts the round's arena into the world.
--
-- Arenas are Models that follow the map contract (see "Names the scripts
-- look for in the map" in CLAUDE.md). They're kept in ServerStorage.Arenas,
-- out of the world: only the arena that wins the vote is cloned into
-- Workspace (inside a Folder "LoadedArena") when the round starts, and the
-- clone is destroyed when the round ends. That keeps the world small: less
-- to render and stream, and nobody wanders into an empty arena.
--
-- Fallback: if ServerStorage has no valid arena, the old layout is used,
-- Models in Workspace.Arenas that stay in the world and are never cloned.
--
-- Used by ArenaVote (the vote), RoundManager (load/unload) and DevMode
-- (the "Next arena" button), so they all agree on which arenas exist.

local ServerStorage = game:GetService("ServerStorage")

local Arenas = {}

-- `model` is the stored Model (in ServerStorage.Arenas or Workspace.Arenas).
-- `stored` is true when it lives in ServerStorage and must be cloned in.
export type Arena = { id: string, name: string, image: string, model: Model, stored: boolean }

local LOADED_FOLDER = "LoadedArena"

local function hasSpawn(spawns: Instance, name: string): boolean
	local part = spawns:FindFirstChild(name)
	return part ~= nil and part:IsA("BasePart")
end

-- Reads the valid arenas in one folder, sorted by name.
local function readFolder(folder: Instance, stored: boolean, warnBroken: boolean?): { Arena }
	local found = {}
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then
			continue
		end
		local spawns = model:FindFirstChild("Spawns")
		if not (spawns and hasSpawn(spawns, "Boss") and hasSpawn(spawns, "Players")) then
			if warnBroken then
				warn(`Arena "{model.Name}" skipped: it needs a Spawns folder with parts Boss and Players.`)
			end
			continue
		end
		local duplicate = false
		for _, other in found do
			duplicate = duplicate or other.id == model.Name
		end
		if duplicate then
			if warnBroken then
				warn(`Arena "{model.Name}" skipped: another arena has the same name.`)
			end
			continue
		end
		if warnBroken and not ((spawns:FindFirstChild("Boss") :: BasePart).Anchored and (spawns:FindFirstChild("Players") :: BasePart).Anchored) then
			-- An unanchored part falls, and a nearby player's client can move it.
			warn(`Arena "{model.Name}": anchor its Spawns parts Boss and Players.`)
		end
		local displayName = model:GetAttribute("DisplayName")
		local image = model:GetAttribute("Image")
		if typeof(image) == "number" then
			image = `rbxassetid://{image}` -- a bare asset id number works too
		end
		table.insert(found, {
			id = model.Name,
			name = if typeof(displayName) == "string" and displayName ~= "" then displayName else model.Name,
			image = if typeof(image) == "string" then image else "",
			model = model,
			stored = stored,
		})
	end
	-- Same order for everyone, every round.
	table.sort(found, function(a, b)
		return a.id < b.id
	end)
	return found
end

-- The valid arenas: ServerStorage.Arenas if it has any, otherwise
-- Workspace.Arenas (the old layout). Anything that doesn't match the map
-- contract is skipped (with a warning if `warnBroken`), so one broken
-- arena can't stop rounds.
function Arenas.find(warnBroken: boolean?): { Arena }
	local storedFolder = ServerStorage:FindFirstChild("Arenas")
	local worldFolder = workspace:FindFirstChild("Arenas")
	if storedFolder then
		local found = readFolder(storedFolder, true, warnBroken)
		if #found > 0 then
			if warnBroken and worldFolder then
				warn("Both ServerStorage.Arenas and Workspace.Arenas exist: only ServerStorage.Arenas is used. Delete Workspace.Arenas.")
			end
			return found
		end
	end
	if worldFolder then
		return readFolder(worldFolder, false, warnBroken)
	end
	return {}
end

-- Puts the arena into the world for a round and returns the Model to
-- fight in (the clone for a stored arena, the Model itself otherwise), or
-- nil if the arena was deleted meanwhile (Studio edits while testing).
-- Any arena left over from an earlier round is removed first.
function Arenas.load(arena: Arena): Model?
	Arenas.unload()
	if not arena.stored then
		return if arena.model:IsDescendantOf(workspace) then arena.model else nil
	end
	if not arena.model:IsDescendantOf(ServerStorage) then
		return nil
	end
	local clone = arena.model:Clone()
	if not clone then
		warn(`Arena "{arena.id}" can't be cloned: turn Archivable on for its Model.`)
		return nil
	end
	-- Parts with Archivable off are left out of a clone, so check the
	-- copy still has its spawns.
	local spawns = clone:FindFirstChild("Spawns")
	if not (spawns and hasSpawn(spawns, "Boss") and hasSpawn(spawns, "Players")) then
		warn(`Arena "{arena.id}": its Spawns parts weren't cloned. Turn Archivable on for them.`)
		clone:Destroy()
		return nil
	end
	-- Our own Folder, so an arena's name can never clash with something
	-- else in Workspace (such as "Lobby" or "Spawns").
	local folder = Instance.new("Folder")
	folder.Name = LOADED_FOLDER
	clone.Parent = folder
	folder.Parent = workspace
	return clone
end

-- Removes the loaded arena clone from the world, if any. Arenas from the
-- old Workspace.Arenas layout are never touched. With `only`, it removes
-- the clone only if that's still the one loaded, so a late clean-up can't
-- remove the next round's arena.
function Arenas.unload(only: Model?)
	if only and not (only.Parent and only.Parent.Name == LOADED_FOLDER and only.Parent.Parent == workspace) then
		return
	end
	local folder = workspace:FindFirstChild(LOADED_FOLDER)
	while folder do
		folder:Destroy()
		folder = workspace:FindFirstChild(LOADED_FOLDER)
	end
end

return Arenas
