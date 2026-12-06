-- Pure rules for the dev panel's LOADOUT section (no Instances, so
-- tests/loadout.spec.luau can run it). Used by the client to build the
-- grouped, searchable list and by the server (DevLoadout.luau) to check
-- that a requested weapon or gadget really exists.

local LoadoutRules = {}

export type Item = {
	id: string, -- the key in Weapons.luau / Gadgets.luau
	label: string, -- what the button shows
	rarity: string,
	order: number,
}

export type Group = {
	title: string,
	kind: string, -- "Weapon" or "Gadget"
	rarity: string,
	items: { Item },
}

-- Is `id` a real entry of `defs` (a Weapons or Gadgets table)? Anything
-- that isn't a string, or isn't a key of the table, is refused.
function LoadoutRules.isValidId(defs: { [string]: any }, id: unknown): boolean
	return typeof(id) == "string" and id ~= "" and type(defs[id]) == "table"
end

-- Does the search text match? Empty text matches everything; otherwise
-- it's a case-insensitive "contains" on the label or the id. Spaces are
-- ignored so "void can" finds "Void Cannon".
function LoadoutRules.matches(query: unknown, label: string, id: string): boolean
	if typeof(query) ~= "string" then
		return true
	end
	local needle = string.lower((string.gsub(query, "%s+", "")))
	if needle == "" then
		return true
	end
	local text = string.lower((string.gsub(label .. id, "%s+", "")))
	return string.find(text, needle, 1, true) ~= nil
end

-- Who a loadout command is for. The panel sends { target = "Me" | "Everyone",
-- id = <weapon or gadget name> }. Returns the target, or nil when the
-- request is malformed (not a table, or a target that isn't one of the two
-- words; a missing target means "Me"). The id is checked separately with
-- isValidId.
LoadoutRules.TARGETS = { "Me", "Everyone" }

function LoadoutRules.parseTarget(arg: unknown): string?
	if typeof(arg) ~= "table" then
		return nil
	end
	local target = (arg :: any).target
	if target == nil then
		return "Me"
	end
	if typeof(target) == "string" and table.find(LoadoutRules.TARGETS, target) then
		return target
	end
	return nil
end

-- The id inside a request, or nil if the request isn't a table.
function LoadoutRules.requestId(arg: unknown): unknown
	if typeof(arg) ~= "table" then
		return nil
	end
	return (arg :: any).id
end

local function sortItems(items: { Item })
	table.sort(items, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.id < b.id
	end)
end

-- One group per rarity (in `rarityOrder`), weapons first and then gadgets,
-- skipping empty groups. Weapons with DropOnly (Mythic) get their own
-- group because Mythic is its own rarity.
function LoadoutRules.buildGroups(weapons: { [string]: any }, gadgets: { [string]: any }, rarityOrder: { string }): { Group }
	local groups: { Group } = {}
	local function addAll(kind: string, defs: { [string]: any })
		for _, rarity in rarityOrder do
			local items: { Item } = {}
			for id, def in defs do
				if def.Rarity == rarity then
					table.insert(items, {
						id = id,
						label = def.DisplayName or id,
						rarity = rarity,
						order = def.Order or 999,
					})
				end
			end
			if #items > 0 then
				sortItems(items)
				table.insert(groups, { title = `{string.upper(kind)}S: {string.upper(rarity)}`, kind = kind, rarity = rarity, items = items })
			end
		end
	end
	addAll("Weapon", weapons)
	addAll("Gadget", gadgets)
	return groups
end

return LoadoutRules
