-- Finds the arenas in the map: Models in Workspace.Arenas that follow the
-- map contract (see "Names the scripts look for in the map" in CLAUDE.md).
-- Used by ArenaVote (the vote) and DevMode (the "Next arena" button), so
-- both agree on which arenas exist.

local Arenas = {}

export type Arena = { id: string, name: string, image: string, model: Model }

local function hasSpawn(spawns: Instance, name: string): boolean
	local part = spawns:FindFirstChild(name)
	return part ~= nil and part:IsA("BasePart")
end

-- Reads Workspace.Arenas, sorted by name. Anything that doesn't match the
-- map contract is skipped (with a warning if `warnBroken`), so one broken
-- arena can't stop rounds.
function Arenas.find(warnBroken: boolean?): { Arena }
	local found = {}
	local folder = workspace:FindFirstChild("Arenas")
	if not folder then
		return found
	end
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
		})
	end
	-- Same order for everyone, every round.
	table.sort(found, function(a, b)
		return a.id < b.id
	end)
	return found
end

return Arenas
