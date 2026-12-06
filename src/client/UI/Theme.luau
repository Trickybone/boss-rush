-- Design tokens for the whole client UI: colours, spacing, text sizes,
-- fonts, animation timings and ScreenGui layers.
--
-- There are two complete colour looks, "Navy" and "Bright" (the owner picks
-- one). Both define the SAME token names, so a screen never says "dark
-- grey": it says `Panel`, and the look decides what that is.
--
-- To get live switching, UI code doesn't set a colour directly. It calls
-- `Theme.register(instance, "BackgroundColor3", "Panel")`, which sets the
-- colour now and remembers it. `Theme.set("Bright")` then recolours every
-- registered instance without rebuilding anything.

local Theme = {}

----------------------------------------------------------------------------
-- Colours
----------------------------------------------------------------------------

export type Palette = { [string]: Color3 }

local rgb = Color3.fromRGB

Theme.Palettes = {
	Navy = {
		-- Surfaces, darkest to lightest
		Base = rgb(18, 20, 28),
		Panel = rgb(27, 30, 42),
		Raised = rgb(38, 42, 58),
		Line = rgb(62, 68, 92),
		-- Text
		Text = rgb(240, 243, 250),
		Muted = rgb(150, 158, 180),
		-- Meaning
		Gold = rgb(255, 200, 60), -- points, the main button
		OnGold = rgb(40, 28, 0), -- text on a gold button
		Danger = rgb(225, 65, 65), -- the boss, damage, close/danger buttons
		OnDanger = rgb(255, 255, 255),
		Good = rgb(70, 200, 120), -- healing, "ready", ON
		Info = rgb(90, 150, 255),
		-- Teams
		TeamFighters = rgb(90, 150, 255),
		TeamBoss = rgb(225, 65, 65),
		TeamLobby = rgb(150, 158, 180),
		-- Soft shadow under panels
		Shadow = rgb(0, 0, 0),
	},
	-- Lighter and more colourful: a rich purple-blue with bright accents.
	-- Surfaces are still mid-dark so white text stays easy to read.
	Bright = {
		Base = rgb(52, 44, 110),
		Panel = rgb(66, 58, 134),
		Raised = rgb(88, 78, 164),
		Line = rgb(140, 128, 220),
		Text = rgb(255, 255, 255),
		Muted = rgb(208, 202, 244),
		Gold = rgb(255, 214, 64),
		OnGold = rgb(50, 32, 0),
		Danger = rgb(255, 92, 112),
		OnDanger = rgb(255, 255, 255),
		Good = rgb(64, 222, 150),
		Info = rgb(80, 204, 255),
		TeamFighters = rgb(80, 204, 255),
		TeamBoss = rgb(255, 92, 112),
		TeamLobby = rgb(208, 202, 244),
		Shadow = rgb(20, 10, 60),
	},
}

Theme.DEFAULT = "Bright" -- the owner chose the Bright look

local currentName = Theme.DEFAULT

-- The colours of the look in use right now.
Theme.colors = Theme.Palettes[Theme.DEFAULT] :: Palette

----------------------------------------------------------------------------
-- Everything that isn't a colour
----------------------------------------------------------------------------

Theme.Spacing = { xs = 4, sm = 8, md = 12, lg = 16, xl = 24 }

Theme.Radius = { Panel = 12, Button = 8, Pill = 1000 }

-- Nothing under 12: smaller text is unreadable on a phone.
Theme.TextSize = { Small = 12, Body = 14, Label = 18, Heading = 24, Announce = 36 }

Theme.Font = {
	Heading = Enum.Font.GothamBlack,
	Label = Enum.Font.GothamBold,
	Body = Enum.Font.Gotham,
}

-- Animation lengths in seconds.
Theme.Motion = { Press = 0.12, Fade = 0.2, Panel = 0.3, CountUp = 0.6 }

-- DisplayOrder for each kind of ScreenGui, so screens stack the same way
-- everywhere. Screens that haven't been ported yet still use their own
-- numbers (BossIntro 7, GadgetInput's blind flash 50); these values keep
-- Menu below BossIntro and Dev above it.
Theme.Layer = { HUD = 1, Overlay = 3, Menu = 5, Modal = 8, Toast = 9, Dev = 10 }

----------------------------------------------------------------------------
-- Switching looks
----------------------------------------------------------------------------

-- instance -> { property -> token }. Weak keys, so an instance that is
-- thrown away doesn't stay in memory just because it's listed here.
local registry: { [Instance]: { [string]: string } } = setmetatable({}, { __mode = "k" }) :: any

local listeners: { (string) -> () } = {}

function Theme.current(): string
	return currentName
end

function Theme.color(token: string): Color3
	local color = Theme.colors[token]
	if color == nil then
		warn(`Theme: no colour token "{token}"`)
		return Color3.new(1, 0, 1) -- hot pink: easy to spot a typo
	end
	return color
end

-- Sets `instance[property]` to the token's colour now, and again every time
-- the look changes. Registering the same property again replaces the token.
function Theme.register(instance: Instance, property: string, token: string)
	local entry = registry[instance]
	if not entry then
		entry = {}
		registry[instance] = entry
		instance.Destroying:Once(function()
			registry[instance] = nil
		end)
	end
	entry[property] = token
	-- pcall: a typo'd property name should warn, not break the whole screen.
	local ok, err = pcall(function()
		(instance :: any)[property] = Theme.color(token)
	end)
	if not ok then
		warn(`Theme.register: {err}`)
	end
end

-- For things that aren't a plain property (e.g. a Color3 stored in a
-- table): `callback(lookName)` runs on every change.
function Theme.onChanged(callback: (string) -> ())
	table.insert(listeners, callback)
end

-- Switches the look ("Navy" or "Bright") and recolours everything
-- registered. Returns false for an unknown name.
function Theme.set(name: string): boolean
	local palette = Theme.Palettes[name]
	if not palette then
		warn(`Theme.set: unknown look "{name}"`)
		return false
	end
	currentName = name
	Theme.colors = palette
	for instance, properties in registry do
		for property, token in properties do
			pcall(function()
				(instance :: any)[property] = palette[token]
			end)
		end
	end
	for _, callback in listeners do
		task.spawn(callback, name)
	end
	return true
end

return Theme
