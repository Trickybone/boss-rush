-- A tiny phone book for menu screens. Each screen (shop, profile,
-- settings) registers a function that opens it; the lobby tiles and the
-- menu pads then call `MenuActions.open("Weapons")` without needing to
-- know how each screen is built. Nothing here talks to the server.

local MenuActions = {}

local openers: { [string]: () -> () } = {}

function MenuActions.register(id: string, opener: () -> ())
	openers[id] = opener
end

-- Opens the screen called `id` (see MenuRules.Tiles). False if no screen
-- registered it (yet).
function MenuActions.open(id: string): boolean
	local opener = openers[id]
	if not opener then
		return false
	end
	opener()
	return true
end

return MenuActions
