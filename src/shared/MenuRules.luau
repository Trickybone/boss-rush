-- Pure rules for the lobby tile menu and the menu pads (no Instances, so
-- tests/menu.spec.luau can run them): which tiles exist, when they show,
-- how they are laid out, and when standing on a pad opens its screen.

local MenuRules = {}

-- The tiles, top to bottom. `screen` is the name MenuActions opens.
-- `pad` is the part name in the Lobby model that opens the same screen
-- (Settings has no pad).
MenuRules.Tiles = {
	-- One Shop tile: weapons and gadgets (Utility rows) are in the same shop.
	{ id = "Weapons", label = "Shop", pad = "Pad_Weapons" },
	{ id = "Cosmetics", label = "Cosmetics", pad = "Pad_Cosmetics" },
	{ id = "Profile", label = "Profile", pad = "Pad_Profile" },
	{ id = "Daily", label = "Daily", pad = "Pad_Daily" },
	{ id = "Settings", label = "Settings", pad = nil },
}

-- Round states in which a fight is starting or running. The tiles stay
-- hidden then so the combat HUD stays clean.
local FIGHT_STATES = { Starting = true, Active = true }

-- Show the tiles only in the lobby: not during the countdown or a fight,
-- and not while spectating one. `team` is the player's team name (or nil).
function MenuRules.tilesVisible(roundState: any, team: any, spectating: boolean): boolean
	if spectating then
		return false
	end
	if type(roundState) == "string" and FIGHT_STATES[roundState] then
		return false
	end
	-- Anyone already on a fight team (Boss/Players) is not in the lobby.
	if team == "Boss" or (team == "Players" and roundState == "Ended") then
		return false
	end
	return true
end

export type Layout = {
	tile: Vector2, -- size of one tile in pixels
	gap: number,
	horizontal: boolean, -- true: a row, false: a column
	origin: Vector2, -- top-left of the first tile, in pixels
}

-- Small gap from the left edge: the old round side buttons are gone.
local EDGE = 8
-- Room kept free above the tiles for Roblox's own menu buttons (top-left)
-- and below them for the points counter.
local TOP_RESERVE = 60
local BOTTOM_RESERVE = 70

-- Where the tiles go. Computers: a column down the left that shrinks to
-- fit short windows. Phones: a compact row along the top, tap-sized.
function MenuRules.layout(screen: Vector2, touch: boolean, count: number): Layout
	if touch then
		local height = 48
		local width = math.clamp(math.floor((screen.X - EDGE - 150) / count) - 4, 44, 60)
		return {
			tile = Vector2.new(width, height),
			gap = 4,
			horizontal = true,
			origin = Vector2.new(EDGE, TOP_RESERVE - 4),
		}
	end
	local gap = 8
	local available = screen.Y - TOP_RESERVE - BOTTOM_RESERVE
	local size = math.clamp(math.floor(available / count) - gap, 52, 84)
	local total = count * size + (count - 1) * gap
	return {
		tile = Vector2.new(size, size),
		gap = gap,
		horizontal = false,
		origin = Vector2.new(EDGE, TOP_RESERVE + math.max(0, math.floor((available - total) / 2))),
	}
end

-- Top-left pixel position of tile number `index` (1 is first).
function MenuRules.tilePosition(layout: Layout, index: number): Vector2
	local step = (if layout.horizontal then layout.tile.X else layout.tile.Y) + layout.gap
	local offset = (index - 1) * step
	return if layout.horizontal
		then Vector2.new(layout.origin.X + offset, layout.origin.Y)
		else Vector2.new(layout.origin.X, layout.origin.Y + offset)
end

-- Compact number for the points counter: 1234 -> "1,234".
function MenuRules.formatPoints(points: any): string
	local n = if type(points) == "number" and points == points then math.max(0, math.floor(points)) else 0
	local text = tostring(n)
	local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

-- Pads: the screen a pad part name opens, or nil if it isn't a menu pad.
function MenuRules.screenForPad(partName: string): string?
	-- An old Pad_Gadgets in the map opens the merged shop (and scrolls to gadgets).
	if partName == "Pad_Gadgets" then
		return "Gadgets"
	end
	for _, tile in MenuRules.Tiles do
		if tile.pad and tile.pad == partName then
			return tile.id
		end
	end
	return nil
end

MenuRules.PAD_COOLDOWN = 2 -- seconds before a pad can open again
MenuRules.PAD_HEIGHT = 8 -- how far above a pad a player still counts as on it

-- Is a player at `offset` (their root part minus the pad's centre, in the
-- pad's own space) standing on a pad of size `padSize`? Flat pads are thin,
-- so the height check is generous; sideways it's the pad's footprint plus
-- a little slack.
function MenuRules.onPad(offset: Vector3, padSize: Vector3): boolean
	local slack = 1
	return math.abs(offset.X) <= padSize.X / 2 + slack
		and math.abs(offset.Z) <= padSize.Z / 2 + slack
		and offset.Y >= -2
		and offset.Y <= MenuRules.PAD_HEIGHT
end

-- May the pad open now? `lastOpen` is when any pad last opened (nil: never).
function MenuRules.padReady(now: number, lastOpen: number?): boolean
	return lastOpen == nil or now - lastOpen >= MenuRules.PAD_COOLDOWN
end

return MenuRules
