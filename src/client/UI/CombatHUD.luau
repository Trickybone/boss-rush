-- The Combat HUD from the owner's UI concept sheet (dark fantasy-tactical
-- look): a stand-alone ScreenGui. It is NOT hooked up to the game yet; it
-- starts with the placeholder values from the concept picture, and other
-- scripts feed it live values later through the functions below.
--
-- Five zones:
--   top-left      match info: time left, fighters alive
--   top-centre    boss bar: name, ENRAGED tag, HP bar with phase lines
--   bottom-centre revive prompt
--   bottom-left   player: portrait diamond, name, HP, stamina, buff tag
--   bottom-right  weapon name + rarity, three ability slots
--
-- Use:
--   local CombatHUD = require(path.to.UI.CombatHUD)
--   local hud = CombatHUD.new()            -- parent defaults to PlayerGui
--   hud:UpdateBossHP(1480, 3100, 2, 2, true) -- current, max, phase, maxPhase, enraged
--   hud:SetBossName("The Brute")
--   hud:UpdateMatch(192, 4, 5)              -- seconds left, alive, total
--   hud:UpdatePlayerHP(82, 100)
--   hud:UpdateStamina(0.55)                 -- 0 to 1
--   hud:SetPlayer("Aerin", "A")             -- name, letter in the diamond
--   hud:SetBuff("DAMAGE BOOST · 8s")        -- nil hides the tag
--   hud:SetWeapon("Rifle", "Rare", color)   -- color is optional (cyan)
--   hud:UpdateCooldown("Gadget", 6)         -- slots: "Fire", "Gadget", "Sprint"; 0 = ready
--   hud:SetActiveSlot("Fire")               -- the slot with the cyan border
--   hud:SetRevivePrompt(true, "Hold to revive Rin · bleeds out in 9")
--   hud:SetVisible(false)
--   hud:Destroy()
--
-- How it fits every screen: each zone is drawn in pixels as on a
-- 1600x900 screen, pinned to its corner/edge with Scale positions, and
-- shrunk or grown by a UIScale (CombatHUDRules.hudScale) so it looks the
-- same from a phone to a 4K monitor. All the maths (number formatting,
-- bar fractions, NaN guards) is in Shared/CombatHUDRules, which is tested.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatHUDRules"))
local Theme = require(script.Parent.Theme)

----------------------------------------------------------------------------
-- Look
----------------------------------------------------------------------------

local rgb = Color3.fromRGB

local COLOR = {
	Panel = rgb(13, 16, 23), -- #0D1017
	Line = rgb(42, 49, 64), -- #2A3140
	Gold = rgb(200, 169, 110), -- #C8A96E
	Crimson = rgb(217, 67, 67), -- #D94343
	Cyan = rgb(91, 192, 235), -- #5BC0EB
	Text = rgb(236, 239, 245),
	Muted = rgb(138, 147, 166),
	Track = rgb(8, 10, 15), -- empty part of a bar
	Trail = rgb(96, 82, 78), -- the "damage just taken" part of the boss bar
	EnragedFill = rgb(58, 14, 18),
	EnragedLine = rgb(150, 44, 48),
}

local PANEL_TRANSPARENCY = 0.2 -- panels are ~80% opaque

-- Built-in Roblox font families (no uploads needed).
local FONT = {
	Serif = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	Bold = Font.fromEnum(Enum.Font.GothamBold),
	Medium = Font.fromEnum(Enum.Font.GothamMedium),
	Black = Font.fromEnum(Enum.Font.GothamBlack),
	Mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
}

-- How long the boss bar's trailing part waits, then slides, after a hit.
local TRAIL_DELAY = 0.25
local TRAIL_TIME = 0.6

-- The three ability slots, left to right, and their keybind labels.
local SLOTS = {
	{ name = "Fire", key = "M1" },
	{ name = "Gadget", key = "G" },
	{ name = "Sprint", key = "SHIFT" },
}

-- Placeholder values from the concept picture, shown until real ones come.
local PLACEHOLDER_TRAIL = 0.52

----------------------------------------------------------------------------
-- Small builders
----------------------------------------------------------------------------

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

-- A frame with no background (a box to hold other things).
local function holder(parent: Instance, props: { [string]: any }): Frame
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	return make("Frame", props, parent)
end

-- A dark translucent panel with a 1px border, like every box in the HUD.
local function panel(parent: Instance, props: { [string]: any }, borderColor: Color3?): (Frame, UIStroke)
	props.BackgroundColor3 = props.BackgroundColor3 or COLOR.Panel
	props.BackgroundTransparency = props.BackgroundTransparency or PANEL_TRANSPARENCY
	props.BorderSizePixel = 0
	local frame = make("Frame", props, parent)
	local stroke = make("UIStroke", {
		Color = borderColor or COLOR.Line,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, frame)
	return frame, stroke
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.TextColor3 = props.TextColor3 or COLOR.Text
	props.FontFace = props.FontFace or FONT.Bold
	return make("TextLabel", props, parent)
end

-- A row or column that lines up its children.
local function list(parent: Instance, direction: Enum.FillDirection, padding: number, align: Enum.HorizontalAlignment?, vAlign: Enum.VerticalAlignment?)
	make("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, padding),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Center,
	}, parent)
end

-- A straight line from (x1, y1) to (x2, y2) in pixels, for drawing icons
-- out of plain Frames (a thin frame, rotated to point the right way).
local function line(parent: Instance, x1: number, y1: number, x2: number, y2: number, thickness: number, color: Color3?, zIndex: number?)
	local dx, dy = x2 - x1, y2 - y1
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2),
		-- A little longer than the gap so joined lines meet without a notch.
		Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thickness * 0.5, thickness),
		Rotation = math.deg(math.atan2(dy, dx)),
		BackgroundColor3 = color or COLOR.Text,
		BorderSizePixel = 0,
		ZIndex = zIndex or 2,
	}, parent)
end

-- A small solid diamond (a square turned 45°).
local function diamond(parent: Instance, size: number, color: Color3, order: number): Frame
	return make("Frame", {
		Size = UDim2.fromOffset(size, size),
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		LayoutOrder = order,
	}, parent)
end

-- A bar: a dark track with a coloured fill whose width is set by Scale.
local function bar(parent: Instance, position: UDim2, size: UDim2, fillColor: Color3): (Frame, Frame, UIStroke)
	local track, stroke = panel(parent, {
		Position = position,
		Size = size,
		BackgroundColor3 = COLOR.Track,
		BackgroundTransparency = 0.15,
		ClipsDescendants = true,
	})
	local fill = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	return track, fill, stroke
end

local function upper(text: any): string
	return string.upper(if type(text) == "string" then text else tostring(text or ""))
end

----------------------------------------------------------------------------
-- The HUD object
----------------------------------------------------------------------------

local CombatHUD = {}
CombatHUD.__index = CombatHUD

export type SlotName = "Fire" | "Gadget" | "Sprint"

type Slot = {
	stroke: UIStroke,
	overlay: Frame,
	count: TextLabel,
}

type Fields = {
	gui: ScreenGui,
	_connections: { RBXScriptConnection },
	_trailTween: Tween?,
	_bossFraction: number?, -- nil until the first UpdateBossHP
	_trailFraction: number,
	_maxPhase: number,
	_slots: { [string]: Slot },

	_bossTitle: TextLabel,
	_enraged: Frame,
	_bossFill: Frame,
	_bossTrail: Frame,
	_tickLayer: Frame,
	_phaseText: TextLabel,
	_bossHPText: TextLabel,
	_timeText: TextLabel,
	_fightersText: TextLabel,
	_portraitLetter: TextLabel,
	_playerName: TextLabel,
	_hpText: TextLabel,
	_hpFill: Frame,
	_staminaFill: Frame,
	_buff: Frame,
	_buffText: TextLabel,
	_weaponName: TextLabel,
	_rarity: TextLabel,
	_revive: Frame,
	_reviveText: TextLabel,
}

export type CombatHUD = typeof(setmetatable({} :: Fields, CombatHUD))

-- Builds the HUD (with the concept picture's placeholder values) and
-- returns it. `parent` defaults to the local player's PlayerGui.
function CombatHUD.new(parent: Instance?): CombatHUD
	local self = setmetatable({} :: any, CombatHUD) :: CombatHUD
	self._connections = {}
	self._trailFraction = 0
	self._maxPhase = 1
	self._slots = {}

	local gui = make("ScreenGui", {
		Name = "CombatHUD",
		IgnoreGuiInset = true, -- use the whole screen; we dodge Roblox's top bar ourselves
		ResetOnSpawn = false, -- keep it when the character respawns
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = Theme.Layer.HUD + 1, -- just above the current HUD
	})
	-- Ignore Roblox's top bar (we dodge it ourselves in `layout`), but stay
	-- clear of phone notches and rounded corners.
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	self.gui = gui

	-- One UIScale per zone, all set together by `layout` below.
	local scales: { UIScale } = {}
	local function zone(name: string, anchor: Vector2, position: UDim2, size: Vector2): Frame
		local frame = holder(gui, {
			Name = name,
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.fromOffset(size.X, size.Y),
		})
		table.insert(scales, make("UIScale", {}, frame))
		return frame
	end

	------------------------------------------------------------------
	-- 1. Top-left: match info
	------------------------------------------------------------------
	local match = zone("MatchInfo", Vector2.new(0, 0), UDim2.fromScale(40 / 1600, 33 / 900), Vector2.new(170, 44))

	local function stat(x: number, title: string): TextLabel
		label(match, {
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(80, 12),
			Text = Rules.track(title, 2),
			TextColor3 = COLOR.Muted,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		return label(match, {
			Position = UDim2.fromOffset(x, 16),
			Size = UDim2.fromOffset(90, 26),
			FontFace = FONT.Black,
			TextSize = 22,
			RichText = true, -- so "/ 5" can be smaller and muted
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Bottom,
		})
	end
	self._timeText = stat(0, "TIME")
	self._fightersText = stat(62, "FIGHTERS")

	------------------------------------------------------------------
	-- 2. Top-centre: boss bar
	------------------------------------------------------------------
	local boss = zone("BossBar", Vector2.new(0.5, 0), UDim2.fromScale(0.5, 28 / 900), Vector2.new(820, 76))

	local titleRow = holder(boss, { Size = UDim2.fromOffset(820, 30) })
	list(titleRow, Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Center)
	diamond(titleRow, 9, COLOR.Gold, 1)
	self._bossTitle = label(titleRow, {
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = FONT.Serif,
		TextSize = 26,
	})
	local enraged = panel(titleRow, {
		LayoutOrder = 3,
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLOR.EnragedFill,
		BackgroundTransparency = 0.3,
	}, COLOR.EnragedLine)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, enraged)
	label(enraged, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = Rules.track("ENRAGED"),
		TextColor3 = COLOR.Crimson,
		TextSize = 10,
	})
	self._enraged = enraged
	diamond(titleRow, 9, COLOR.Gold, 4)

	-- The bar itself. The track clips the fill; the phase lines sit in a
	-- layer on top that doesn't clip, so they can poke out above and below.
	local barTrack, bossFill, barStroke = bar(boss, UDim2.fromOffset(0, 40), UDim2.fromOffset(820, 16), Color3.new(1, 1, 1))
	barStroke.Color = COLOR.Gold
	barStroke.Transparency = 0.7
	make("UIGradient", {
		Color = ColorSequence.new(rgb(170, 40, 46), rgb(236, 104, 92)), -- crimson to coral
	}, bossFill)
	self._bossFill = bossFill
	self._bossTrail = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = COLOR.Trail,
		BorderSizePixel = 0,
		ZIndex = 1, -- under the fill, so only the part ahead of it shows
	}, barTrack)
	self._tickLayer = holder(boss, { Position = UDim2.fromOffset(0, 40), Size = UDim2.fromOffset(820, 16), ZIndex = 3 })

	self._phaseText = label(boss, {
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.fromOffset(300, 14),
		TextColor3 = COLOR.Gold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._bossHPText = label(boss, {
		Position = UDim2.fromOffset(520, 62),
		Size = UDim2.fromOffset(300, 14),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	------------------------------------------------------------------
	-- 3. Bottom-centre: revive prompt
	------------------------------------------------------------------
	local revive, reviveStroke = panel(gui, {
		Name = "RevivePrompt",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1 - 150 / 900),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
	}, COLOR.Cyan)
	reviveStroke.Transparency = 0.6
	table.insert(scales, make("UIScale", {}, revive))
	make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 18) }, revive)
	list(revive, Enum.FillDirection.Horizontal, 12)
	local key = panel(revive, { LayoutOrder = 1, Size = UDim2.fromOffset(26, 22), BackgroundTransparency = 0.4 }, COLOR.Cyan)
	label(key, { Size = UDim2.fromScale(1, 1), Text = "E", TextSize = 12 })
	self._reviveText = label(revive, {
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = FONT.Mono,
		TextSize = 14,
	})
	self._revive = revive

	------------------------------------------------------------------
	-- 4. Bottom-left: player status
	------------------------------------------------------------------
	local status = zone("PlayerStatus", Vector2.new(0, 1), UDim2.fromScale(32 / 1600, 1 - 34 / 900), Vector2.new(470, 96))

	-- Portrait: a square turned 45° with a gold border, and an upright
	-- letter on top of it (a sibling, so the letter isn't turned too).
	local portrait = holder(status, { Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(92, 92) })
	local _, diamondStroke = panel(portrait, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(64, 64),
		Rotation = 45,
	}, COLOR.Gold)
	diamondStroke.Thickness = 1.5
	self._portraitLetter = label(portrait, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		FontFace = FONT.Serif,
		TextSize = 24,
		ZIndex = 2,
	})

	self._playerName = label(status, {
		Position = UDim2.fromOffset(102, 8),
		Size = UDim2.fromOffset(220, 22),
		FontFace = FONT.Serif,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self._hpText = label(status, {
		Position = UDim2.fromOffset(262, 8),
		Size = UDim2.fromOffset(200, 22),
		FontFace = FONT.Black,
		TextSize = 18,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local _, hpFill = bar(status, UDim2.fromOffset(102, 36), UDim2.fromOffset(360, 14), Color3.new(1, 1, 1))
	make("UIGradient", {
		Color = ColorSequence.new(rgb(244, 246, 250), rgb(176, 182, 196)), -- bright white to silver
	}, hpFill)
	self._hpFill = hpFill
	local _, staminaFill = bar(status, UDim2.fromOffset(102, 56), UDim2.fromOffset(360, 5), COLOR.Cyan)
	self._staminaFill = staminaFill

	local buff, buffStroke = panel(status, {
		Position = UDim2.fromOffset(102, 69),
		Size = UDim2.fromOffset(0, 21),
		AutomaticSize = Enum.AutomaticSize.X,
	}, COLOR.Gold)
	buffStroke.Transparency = 0.25
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, buff)
	self._buffText = label(buff, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = COLOR.Gold,
		TextSize = 10,
	})
	self._buff = buff

	------------------------------------------------------------------
	-- 5. Bottom-right: weapon and ability slots
	------------------------------------------------------------------
	local SLOT_SIZE, SLOT_GAP = 74, 10
	local slotsWidth = #SLOTS * SLOT_SIZE + (#SLOTS - 1) * SLOT_GAP
	local weapons = zone("WeaponBar", Vector2.new(1, 1), UDim2.fromScale(1 - 40 / 1600, 1 - 40 / 900), Vector2.new(slotsWidth, 108))

	local header = holder(weapons, { Size = UDim2.fromOffset(slotsWidth, 24) })
	list(header, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	self._weaponName = label(header, {
		LayoutOrder = 1,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = FONT.Serif,
		TextSize = 17,
	})
	self._rarity = label(header, {
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = COLOR.Cyan,
		TextSize = 10,
	})

	local row = holder(weapons, { Position = UDim2.fromOffset(0, 34), Size = UDim2.fromOffset(slotsWidth, SLOT_SIZE) })
	list(row, Enum.FillDirection.Horizontal, SLOT_GAP, Enum.HorizontalAlignment.Right)

	-- Icons, drawn inside a 32x32 box in the middle of each slot.
	local icons: { [string]: (Frame) -> () } = {
		-- Crosshair: a ring, four ticks and a dot.
		Fire = function(box: Frame)
			local ring = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(20, 20),
				BackgroundTransparency = 1,
				ZIndex = 2,
			}, box)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
			make("UIStroke", { Color = COLOR.Text, Thickness = 1.5 }, ring)
			line(box, 16, 2, 16, 8, 1.5)
			line(box, 16, 24, 16, 30, 1.5)
			line(box, 2, 16, 8, 16, 1.5)
			line(box, 24, 16, 30, 16, 1.5)
			local dot = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(3, 3),
				BackgroundColor3 = COLOR.Text,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, box)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
		end,
		-- Gadget: a hexagon outline (six lines).
		Gadget = function(box: Frame)
			local points = {}
			for i = 0, 5 do
				local angle = math.rad(60 * i - 90)
				table.insert(points, Vector2.new(16 + 12 * math.cos(angle), 16 + 12 * math.sin(angle)))
			end
			for i = 1, 6 do
				local a, b = points[i], points[i % 6 + 1]
				line(box, a.X, a.Y, b.X, b.Y, 1.5)
			end
		end,
		-- Sprint: a rising zig-zag arrow.
		Sprint = function(box: Frame)
			line(box, 3, 24, 12, 14, 1.5)
			line(box, 12, 14, 18, 20, 1.5)
			line(box, 18, 20, 29, 8, 1.5)
			line(box, 29, 8, 21, 8, 1.5)
			line(box, 29, 8, 29, 16, 1.5)
		end,
	}

	for index, info in SLOTS do
		local slot, stroke = panel(row, {
			Name = info.name,
			LayoutOrder = index,
			Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE),
		})
		local box = holder(slot, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, -3),
			Size = UDim2.fromOffset(32, 32),
			ZIndex = 2,
		})
		icons[info.name](box)

		-- Cooldown: a dark cover over the whole slot with the seconds left.
		local overlay = make("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 3,
		}, slot)
		local count = label(overlay, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, -3),
			Size = UDim2.fromOffset(40, 30),
			FontFace = FONT.Black,
			TextSize = 22,
			ZIndex = 4,
		})

		label(slot, {
			Position = UDim2.new(0, 5, 1, -15),
			Size = UDim2.fromOffset(SLOT_SIZE - 10, 12),
			Text = info.key,
			TextColor3 = COLOR.Muted,
			TextSize = 9,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 5,
		})

		self._slots[info.name] = { stroke = stroke, overlay = overlay, count = count }
	end

	------------------------------------------------------------------
	-- Fit the screen: scale every zone, and keep the match info below
	-- Roblox's top-bar buttons (they sit in the top-left corner).
	------------------------------------------------------------------
	local function layout()
		local screen = gui.AbsoluteSize
		local scale = Rules.hudScale(screen.X, screen.Y)
		for _, uiScale in scales do
			uiScale.Scale = scale
		end
		local topBar = GuiService.TopbarInset.Max.Y
		if topBar <= 0 then
			topBar = GuiService:GetGuiInset().Y
		end
		match.Position = UDim2.new(40 / 1600, 0, 0, math.max(screen.Y * 33 / 900, topBar + 8))

		-- The boss bar is centred. On a narrow screen it can reach the
		-- top-bar buttons on either side; then it moves down below them.
		local inset = GuiService.TopbarInset
		local halfWidth = boss.Size.X.Offset * scale / 2
		local left, right = screen.X / 2 - halfWidth, screen.X / 2 + halfWidth
		local clashes = inset.Width > 0 and (left < inset.Min.X or right > inset.Max.X)
		local bossY = screen.Y * 28 / 900
		boss.Position = UDim2.new(0.5, 0, 0, if clashes then math.max(bossY, topBar + 8) else bossY)
	end
	table.insert(self._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	table.insert(self._connections, GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layout))

	-- Placeholder values from the concept picture.
	self:SetBossName("The Brute")
	self:UpdateBossHP(1480, 3100, 2, 2, true)
	self:_setTrail(PLACEHOLDER_TRAIL, false) -- show the "just hit" part
	self:UpdateMatch(192, 4, 5)
	self:SetPlayer("Aerin", "A")
	self:UpdatePlayerHP(82, 100)
	self:UpdateStamina(0.55)
	self:SetBuff("DAMAGE BOOST · 8s")
	self:SetWeapon("Rifle", "Rare")
	self:UpdateCooldown("Fire", 0)
	self:UpdateCooldown("Gadget", 6)
	self:UpdateCooldown("Sprint", 0)
	self:SetActiveSlot("Fire")
	self:SetRevivePrompt(true, "Hold to revive Rin · bleeds out in 9")

	gui.Parent = parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	layout()
	return self
end

----------------------------------------------------------------------------
-- Boss
----------------------------------------------------------------------------

-- Moves the muted "damage just taken" bar. Animated: it waits a moment,
-- then slides down to the fill, so a hit is easy to see.
function CombatHUD._setTrail(self: CombatHUD, fraction: number, animate: boolean)
	if self._trailTween then
		self._trailTween:Cancel()
		self._trailTween = nil
	end
	self._trailFraction = fraction
	local size = UDim2.fromScale(fraction, 1)
	if animate then
		local tween = TweenService:Create(
			self._bossTrail,
			TweenInfo.new(TRAIL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, TRAIL_DELAY),
			{ Size = size }
		)
		self._trailTween = tween
		tween:Play()
	else
		self._bossTrail.Size = size
	end
end

function CombatHUD.SetBossName(self: CombatHUD, name: string)
	self._bossTitle.Text = Rules.track(upper(name), 2)
end

-- current/max: boss HP. phase/maxPhase: e.g. 2 of 2 (lines are drawn
-- between phases; with 1 phase the PHASE text hides). enraged: shows the
-- red ENRAGED tag.
function CombatHUD.UpdateBossHP(self: CombatHUD, current: number, max: number, phase: number, maxPhase: number, enraged: boolean)
	local hp = math.max(0, Rules.safeNumber(current, 0))
	local hpMax = math.max(0, Rules.safeNumber(max, 0))
	local fraction = Rules.fraction(hp, hpMax)

	self._bossFill.Size = UDim2.fromScale(fraction, 1)
	local previous = self._bossFraction
	if previous == nil or fraction > previous then
		-- First value, or the boss healed: no trail to show.
		self:_setTrail(fraction, false)
	elseif fraction < previous then
		-- A hit: the trail waits, then slides down to the fill.
		self:_setTrail(fraction, true)
	end
	-- Same HP as before (e.g. only "enraged" changed): leave the trail alone.
	self._bossFraction = fraction
	self._bossHPText.Text = Rules.track(`{Rules.formatNumber(hp)} / {Rules.formatNumber(hpMax)}`)

	-- Phase lines: rebuilt only when the number of phases changes.
	local phases = math.clamp(math.floor(Rules.safeNumber(maxPhase, 1)), 1, 10)
	if phases ~= self._maxPhase then
		self._tickLayer:ClearAllChildren()
		for _, at in Rules.phaseTicks(phases) do
			make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(at, 0.5),
				Size = UDim2.new(0, 2, 1, 10), -- pokes 5px above and below the bar
				BackgroundColor3 = COLOR.Gold,
				BorderSizePixel = 0,
				ZIndex = 3,
			}, self._tickLayer)
		end
		self._maxPhase = phases
	end
	local onPhase = math.clamp(math.floor(Rules.safeNumber(phase, 1)), 1, phases)
	self._phaseText.Visible = phases > 1
	self._phaseText.Text = Rules.track(`PHASE {onPhase} OF {phases}`, 2)

	self._enraged.Visible = enraged == true
end

----------------------------------------------------------------------------
-- Match, player, weapon
----------------------------------------------------------------------------

-- timeLeftSeconds: round time left. alive/total: fighters standing.
function CombatHUD.UpdateMatch(self: CombatHUD, timeLeftSeconds: number, alive: number, total: number)
	self._timeText.Text = Rules.formatTime(timeLeftSeconds)
	local a = math.max(0, math.floor(Rules.safeNumber(alive, 0)))
	local t = math.max(0, math.floor(Rules.safeNumber(total, 0)))
	self._fightersText.Text = `{a} <font size="13" color="#8A93A6">/ {t}</font>`
end

function CombatHUD.UpdatePlayerHP(self: CombatHUD, current: number, max: number)
	local hp = math.max(0, Rules.safeNumber(current, 0))
	local hpMax = math.max(0, Rules.safeNumber(max, 0))
	self._hpFill.Size = UDim2.fromScale(Rules.fraction(hp, hpMax), 1)
	-- Round up so a player on 0.4 HP still reads 1, not a scary 0.
	local shown = Rules.formatNumber(math.ceil(hp))
	self._hpText.Text = `{shown} <font size="12" color="#8A93A6">/ {Rules.formatNumber(hpMax)}</font>`
end

-- fraction: 0 (empty) to 1 (full).
function CombatHUD.UpdateStamina(self: CombatHUD, fraction: number)
	self._staminaFill.Size = UDim2.fromScale(Rules.fraction(fraction, 1), 1)
end

-- name: shown in capitals. initial: the letter in the diamond (defaults to
-- the name's first letter).
function CombatHUD.SetPlayer(self: CombatHUD, name: string, initial: string?)
	local shownName = upper(name)
	self._playerName.Text = shownName
	local letter = if type(initial) == "string" and initial ~= "" then initial else shownName
	-- utf8.offset finds where the 2nd character starts, so one whole letter
	-- is kept even if it isn't plain ASCII.
	local cut = utf8.offset(letter, 2)
	self._portraitLetter.Text = string.upper(if cut then string.sub(letter, 1, cut - 1) else letter)
end

-- text: e.g. "DAMAGE BOOST · 8s". nil (or "") hides the tag.
function CombatHUD.SetBuff(self: CombatHUD, text: string?)
	local show = type(text) == "string" and text ~= ""
	self._buff.Visible = show
	if show then
		self._buffText.Text = Rules.track(text :: string)
	end
end

-- name: weapon name. rarityName: e.g. "Rare". rarityColor: defaults to cyan
-- (pass the colour from Shared/Rarities to match the shop).
function CombatHUD.SetWeapon(self: CombatHUD, name: string, rarityName: string, rarityColor: Color3?)
	self._weaponName.Text = upper(name)
	self._rarity.Text = Rules.track(upper(rarityName), 2)
	self._rarity.TextColor3 = if typeof(rarityColor) == "Color3" then rarityColor else COLOR.Cyan
end

----------------------------------------------------------------------------
-- Ability slots
----------------------------------------------------------------------------

local function findSlot(self: CombatHUD, slot: string): Slot?
	local found = self._slots[slot]
	if not found then
		warn(`CombatHUD: no slot named "{tostring(slot)}" (use "Fire", "Gadget" or "Sprint")`)
	end
	return found
end

-- seconds: time until the slot is ready again. 0 (or less) = ready.
function CombatHUD.UpdateCooldown(self: CombatHUD, slot: SlotName, seconds: number)
	local found = findSlot(self, slot)
	if not found then
		return
	end
	local text = Rules.cooldownText(seconds)
	found.overlay.Visible = text ~= ""
	found.count.Text = text
end

-- The slot in use gets the cyan border; the others go back to grey.
function CombatHUD.SetActiveSlot(self: CombatHUD, slot: SlotName)
	if not findSlot(self, slot) then
		return
	end
	for name, info in self._slots do
		local active = name == slot
		info.stroke.Color = if active then COLOR.Cyan else COLOR.Line
		info.stroke.Thickness = if active then 1.5 else 1
	end
end

----------------------------------------------------------------------------
-- Revive prompt, visibility, clean-up
----------------------------------------------------------------------------

-- text is optional: leave it out to keep the last text.
function CombatHUD.SetRevivePrompt(self: CombatHUD, visible: boolean, text: string?)
	self._revive.Visible = visible == true
	if type(text) == "string" then
		self._reviveText.Text = text
	end
end

function CombatHUD.SetVisible(self: CombatHUD, visible: boolean)
	self.gui.Enabled = visible == true
end

function CombatHUD.Destroy(self: CombatHUD)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._trailTween then
		self._trailTween:Cancel()
		self._trailTween = nil
	end
	self.gui:Destroy()
end

return CombatHUD
