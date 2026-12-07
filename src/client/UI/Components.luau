-- Ready-made UI pieces (panel, button, label, tabs, scroll list, progress
-- bar, toast) so every screen looks and behaves the same.
--
-- Colours always come from Theme tokens (see Theme.luau), never RGB values,
-- so switching the look recolours everything. Layouts use UIListLayout,
-- UIPadding and UISizeConstraint instead of hand-set pixel positions.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Responsive = require(script.Parent.Parent.Responsive)
local Theme = require(script.Parent.Theme)

local Components = {}

local reg = Theme.register
local Spacing = Theme.Spacing

-- Style name -> { font, size }. Use these instead of picking sizes by hand.
local TEXT_STYLES = {
	heading = { Theme.Font.Heading, Theme.TextSize.Heading },
	label = { Theme.Font.Label, Theme.TextSize.Label },
	body = { Theme.Font.Body, Theme.TextSize.Body },
	small = { Theme.Font.Body, Theme.TextSize.Small },
}

local TITLE_HEIGHT = 52
local FOOTER_HEIGHT = 64

local function tween(instance: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

----------------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------------

function Components.corner(parent: Instance, radius: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

function Components.padding(parent: Instance, top: number, sides: number?, bottom: number?): UIPadding
	local p = Instance.new("UIPadding")
	local side = sides or top
	p.PaddingTop = UDim.new(0, top)
	p.PaddingBottom = UDim.new(0, bottom or top)
	p.PaddingLeft = UDim.new(0, side)
	p.PaddingRight = UDim.new(0, side)
	p.Parent = parent
	return p
end

-- A 1 pixel outline in a Theme colour token (default: Line).
function Components.stroke(parent: Instance, token: string?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	reg(s, "Color", token or "Line")
	s.Parent = parent
	return s
end

-- A vertical stack (UIListLayout) with the given gap.
function Components.list(parent: Instance, gap: number?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap or Spacing.sm)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

-- A ScreenGui at one of the named layers (Theme.Layer: HUD, Overlay, Menu,
-- Modal, Toast, Dev). `offset` nudges it above/below others on the same layer.
function Components.screenGui(name: string, layer: string, offset: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = (Theme.Layer[layer] or 0) + (offset or 0)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

----------------------------------------------------------------------------
-- Label
----------------------------------------------------------------------------

-- style: "heading" | "label" | "body" | "small". `colorToken` defaults to
-- Text (or pass a Color3 for a fixed data colour). Grows downward to fit its text; set `.Size` for a fixed box.
function Components.label(parent: Instance, text: string, style: string?, colorToken: (string | Color3)?): TextLabel
	local spec = TEXT_STYLES[style or "body"] or TEXT_STYLES.body
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Font = spec[1]
	l.TextSize = spec[2]
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	if typeof(colorToken) == "Color3" then
		l.TextColor3 = colorToken -- a fixed data colour (e.g. a rarity), same in every look
	else
		reg(l, "TextColor3", colorToken or "Text")
	end
	l.Parent = parent
	return l
end

----------------------------------------------------------------------------
-- Button
----------------------------------------------------------------------------

-- What each kind of button looks like: background token, text token, and
-- whether it has an outline.
local BUTTON_KINDS = {
	primary = { bg = "Gold", text = "OnGold", outline = false },
	secondary = { bg = "Raised", text = "Text", outline = true },
	tab = { bg = "Panel", text = "Muted", outline = false },
	danger = { bg = "Danger", text = "OnDanger", outline = false },
	ghost = { bg = "Raised", text = "Text", outline = false, clear = true },
}

export type ButtonOptions = {
	size: UDim2?, -- default: full width
	height: number?, -- default 40 (raised to 44 on touch screens)
	kind: string?, -- "primary" | "secondary" | "danger" | "ghost" | "tab"
	style: string?, -- text style, default "label"
}

-- Hover brightens, pressing shrinks a little for Motion.Press seconds.
-- Connect to `.Activated` like any button.
function Components.button(parent: Instance, text: string, options: ButtonOptions?): TextButton
	local opts = options or {}
	local kind = BUTTON_KINDS[opts.kind or "secondary"] or BUTTON_KINDS.secondary
	local spec = TEXT_STYLES[opts.style or "label"] or TEXT_STYLES.label

	local b = Instance.new("TextButton")
	b.AutoButtonColor = false -- we do our own hover colour
	b.Size = opts.size or UDim2.new(1, 0, 0, Responsive.tapSize(opts.height or 40))
	b.Font = spec[1]
	b.TextSize = spec[2]
	b.Text = text
	reg(b, "BackgroundColor3", kind.bg)
	reg(b, "TextColor3", kind.text)
	b.BackgroundTransparency = if kind.clear then 1 else 0
	Components.corner(b, Theme.Radius.Button)
	if kind.outline then
		Components.stroke(b)
	end

	local scale = Instance.new("UIScale")
	scale.Parent = b

	-- The background token can be changed later (tab strips do) by setting
	-- the "BgToken" attribute, so hover colours follow it.
	local function bgToken(): string
		return b:GetAttribute("BgToken") or kind.bg
	end
	b.MouseEnter:Connect(function()
		if kind.clear then
			tween(b, Theme.Motion.Press, { BackgroundTransparency = 0.5 })
		else
			tween(b, Theme.Motion.Press, { BackgroundColor3 = Theme.color(bgToken()):Lerp(Color3.new(1, 1, 1), 0.15) })
		end
	end)
	b.MouseLeave:Connect(function()
		tween(scale, Theme.Motion.Press, { Scale = 1 })
		if kind.clear then
			tween(b, Theme.Motion.Press, { BackgroundTransparency = 1 })
		else
			tween(b, Theme.Motion.Press, { BackgroundColor3 = Theme.color(bgToken()) })
		end
	end)
	b.MouseButton1Down:Connect(function()
		tween(scale, Theme.Motion.Press, { Scale = 0.95 })
	end)
	b.MouseButton1Up:Connect(function()
		tween(scale, Theme.Motion.Press, { Scale = 1 })
	end)
	b.Parent = parent
	return b
end

----------------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------------

export type PanelOptions = {
	name: string?,
	title: string,
	size: UDim2?, -- default 360 x 300
	maxSize: Vector2?, -- stops it growing huge on big screens
	footer: boolean?, -- add a bottom bar for buttons
	onClose: (() -> ())?, -- default: just hide the panel
}

export type Panel = {
	frame: Frame, -- show/hide this one (Visible)
	content: Frame, -- put your stuff in here (it has a vertical list layout)
	footer: Frame?, -- bottom bar, only with `footer = true`
	title: TextLabel,
	closeButton: TextButton,
}

-- A centred window: soft shadow, rounded body with a 1px outline, a title
-- bar with a close button, a content area and an optional footer.
-- Starts hidden.
function Components.panel(parent: Instance, options: PanelOptions): Panel
	local root = Instance.new("Frame")
	root.Name = options.name or "Panel"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.new(0.5, 0, 0.5, 0)
	root.Size = options.size or UDim2.new(0, 360, 0, 300)
	root.BackgroundTransparency = 1
	root.Active = true -- taps on the panel don't fire your weapon
	root.Visible = false
	root.Parent = parent

	if options.maxSize then
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = options.maxSize
		limit.Parent = root
	end

	-- Soft shadow: a dim copy of the body, slightly lower and wider.
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.Position = UDim2.new(0.5, 0, 0.5, 6)
	shadow.Size = UDim2.new(1, 12, 1, 12)
	shadow.BackgroundTransparency = 0.75
	reg(shadow, "BackgroundColor3", "Shadow")
	Components.corner(shadow, Theme.Radius.Panel + 4)
	shadow.Parent = root

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 1, 0)
	reg(body, "BackgroundColor3", "Panel")
	Components.corner(body, Theme.Radius.Panel)
	Components.stroke(body)
	body.Parent = root

	-- Title bar
	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.Size = UDim2.new(1, 0, 0, TITLE_HEIGHT)
	bar.BackgroundTransparency = 1
	bar.Parent = body
	Components.padding(bar, Spacing.sm, Spacing.lg)

	local title = Components.label(bar, options.title, "heading", "Gold")
	title.AutomaticSize = Enum.AutomaticSize.None
	title.Size = UDim2.new(1, -52, 1, 0)
	title.TextWrapped = false
	title.TextTruncate = Enum.TextTruncate.AtEnd

	local closeButton = Components.button(bar, "X", {
		kind = "danger",
		size = UDim2.new(0, Responsive.TAP, 0, Responsive.TAP - Spacing.sm),
	})
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0.5)
	closeButton.Position = UDim2.new(1, 0, 0.5, 0)

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Position = UDim2.new(0, 0, 0, TITLE_HEIGHT)
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BorderSizePixel = 0
	reg(divider, "BackgroundColor3", "Line")
	divider.Parent = body

	-- Footer (optional)
	local footerHeight = if options.footer then FOOTER_HEIGHT else 0
	local footer: Frame? = nil
	if options.footer then
		local f = Instance.new("Frame")
		f.Name = "Footer"
		f.AnchorPoint = Vector2.new(0, 1)
		f.Position = UDim2.new(0, 0, 1, 0)
		f.Size = UDim2.new(1, 0, 0, footerHeight)
		f.BackgroundTransparency = 1
		f.Parent = body
		Components.padding(f, Spacing.md, Spacing.lg)

		local footerLine = Instance.new("Frame")
		footerLine.Name = "Divider"
		footerLine.AnchorPoint = Vector2.new(0, 1)
		footerLine.Position = UDim2.new(0, 0, 1, -footerHeight)
		footerLine.Size = UDim2.new(1, 0, 0, 1)
		footerLine.BorderSizePixel = 0
		reg(footerLine, "BackgroundColor3", "Line")
		footerLine.Parent = body
		footer = f
	end

	-- Content fills what's left between the title bar and the footer.
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.new(0, 0, 0, TITLE_HEIGHT + 1)
	content.Size = UDim2.new(1, 0, 1, -(TITLE_HEIGHT + 1 + footerHeight))
	content.BackgroundTransparency = 1
	content.Parent = body
	Components.padding(content, Spacing.md, Spacing.lg)
	Components.list(content, Spacing.sm)

	local onClose = options.onClose
	closeButton.Activated:Connect(function()
		if onClose then
			onClose()
		else
			root.Visible = false
		end
	end)

	return {
		frame = root,
		content = content,
		footer = footer,
		title = title,
		closeButton = closeButton,
	}
end

----------------------------------------------------------------------------
-- Tab strip
----------------------------------------------------------------------------

export type Tab = { id: string, label: string }

-- A row of tabs; the chosen one is gold on a raised background.
-- `onSelect(id)` runs when the player taps a tab. Returns the strip and a
-- `select(id)` function for choosing one from code (does not call onSelect).
function Components.tabStrip(
	parent: Instance,
	tabs: { Tab },
	onSelect: (string) -> ()
): (Frame, (string) -> ())
	local strip = Instance.new("Frame")
	strip.Name = "Tabs"
	strip.Size = UDim2.new(1, 0, 0, Responsive.tapSize(36))
	strip.BackgroundTransparency = 1
	strip.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, Spacing.xs)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = strip

	local buttons: { [string]: TextButton } = {}
	local function select(id: string)
		for tabId, button in buttons do
			local chosen = tabId == id
			local bg = if chosen then "Raised" else "Panel"
			button:SetAttribute("BgToken", bg) -- so hover returns to this colour
			reg(button, "BackgroundColor3", bg)
			reg(button, "TextColor3", if chosen then "Gold" else "Muted")
		end
	end

	for index, tab in tabs do
		local button = Components.button(strip, tab.label, {
			kind = "tab",
			size = UDim2.new(1 / #tabs, -Spacing.xs, 1, 0),
		})
		button.LayoutOrder = index
		buttons[tab.id] = button
		button.Activated:Connect(function()
			select(tab.id)
			onSelect(tab.id)
		end)
	end
	if tabs[1] then
		select(tabs[1].id)
	end
	return strip, select
end

----------------------------------------------------------------------------
-- Scroll list
----------------------------------------------------------------------------

-- A scrolling column. Put children straight into it; it grows its canvas
-- by itself. Fills its parent unless you change `.Size`.
function Components.scrollList(parent: Instance, gap: number?): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ScrollList"
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	reg(scroll, "ScrollBarImageColor3", "Line")
	scroll.Parent = parent
	Components.list(scroll, gap)
	-- Room on the right so the scroll bar doesn't sit on top of the content.
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, Spacing.md)
	pad.Parent = scroll
	return scroll
end

----------------------------------------------------------------------------
-- Progress bar
----------------------------------------------------------------------------

export type ProgressBar = {
	frame: Frame,
	label: TextLabel,
	-- fraction 0..1; `text` is shown on the bar; animates unless `instant`.
	set: (fraction: number, text: string?, instant: boolean?) -> (),
}

function Components.progressBar(parent: Instance, height: number?, fillToken: string?): ProgressBar
	local bar = Instance.new("Frame")
	bar.Name = "ProgressBar"
	bar.Size = UDim2.new(1, 0, 0, height or 28)
	reg(bar, "BackgroundColor3", "Base")
	Components.corner(bar, Theme.Radius.Button)
	Components.stroke(bar)
	bar.Parent = parent

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BorderSizePixel = 0
	reg(fill, "BackgroundColor3", fillToken or "Gold")
	Components.corner(fill, Theme.Radius.Button)
	fill.Parent = bar

	local text = Components.label(bar, "", "label", "Text")
	text.AutomaticSize = Enum.AutomaticSize.None
	text.Size = UDim2.new(1, 0, 1, 0)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.TextStrokeTransparency = 0.5
	text.ZIndex = 2

	local function set(fraction: number, label: string?, instant: boolean?)
		-- A NaN from bad maths would make the Size invalid; treat it as empty.
		if fraction ~= fraction then
			fraction = 0
		end
		fraction = math.clamp(fraction, 0, 1)
		local size = UDim2.new(fraction, 0, 1, 0)
		if instant then
			fill.Size = size
		else
			tween(fill, Theme.Motion.Fade, { Size = size })
		end
		fill.Visible = fraction > 0
		if label then
			text.Text = label
		end
	end

	return { frame = bar, label = text, set = set }
end

----------------------------------------------------------------------------
-- Toast
----------------------------------------------------------------------------

local toastHolder: Frame? = nil

-- A short message that slides in at the top, waits, then fades out.
-- kind: "info" | "good" | "danger" (colours the outline and text).
function Components.toast(text: string, kind: string?, seconds: number?)
	if not toastHolder or not toastHolder.Parent then
		local gui = Components.screenGui("Toasts", "Toast")
		local holder = Instance.new("Frame")
		holder.AnchorPoint = Vector2.new(0.5, 0)
		holder.Position = UDim2.new(0.5, 0, 0, Spacing.xl)
		holder.Size = UDim2.new(1, -Spacing.xl * 2, 1, 0)
		holder.BackgroundTransparency = 1
		holder.Parent = gui
		local layout = Components.list(holder, Spacing.sm)
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(420, math.huge)
		limit.Parent = holder
		toastHolder = holder
	end

	local accent = ({ info = "Info", good = "Good", danger = "Danger" })[kind or "info"] or "Info"

	local toast = Instance.new("Frame")
	toast.Size = UDim2.new(1, 0, 0, 0)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.BackgroundTransparency = 1
	reg(toast, "BackgroundColor3", "Raised")
	Components.corner(toast, Theme.Radius.Button)
	local stroke = Components.stroke(toast, accent)
	stroke.Transparency = 1
	Components.padding(toast, Spacing.sm, Spacing.md)
	toast.Parent = toastHolder

	local label = Components.label(toast, text, "label", accent)
	label.TextTransparency = 1

	-- Fade in, hold, fade out, remove.
	tween(toast, Theme.Motion.Fade, { BackgroundTransparency = 0.05 })
	tween(stroke, Theme.Motion.Fade, { Transparency = 0 })
	tween(label, Theme.Motion.Fade, { TextTransparency = 0 })
	task.delay(seconds or 3, function()
		tween(toast, Theme.Motion.Fade, { BackgroundTransparency = 1 })
		tween(stroke, Theme.Motion.Fade, { Transparency = 1 })
		tween(label, Theme.Motion.Fade, { TextTransparency = 1 })
		task.wait(Theme.Motion.Fade)
		toast:Destroy()
	end)
end

----------------------------------------------------------------------------
-- Shop-style helpers
----------------------------------------------------------------------------

-- A one-line label at a fixed place (rows in lists use these). Truncates
-- with "..." instead of wrapping so a row never grows.
function Components.textAt(
	parent: Instance,
	text: string,
	style: string?,
	colorToken: (string | Color3)?,
	position: UDim2,
	size: UDim2
): TextLabel
	local l = Components.label(parent, text, style, colorToken)
	l.AutomaticSize = Enum.AutomaticSize.None
	l.TextWrapped = false
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Position = position
	l.Size = size
	return l
end

-- What a shop button looks like in each state: background token, text token.
local STATE_LOOKS = {
	equipped = { "Good", "OnGold" },
	equip = { "Info", "OnGold" },
	buy = { "Gold", "OnGold" },
	locked = { "Base", "Muted" }, -- darker than the Raised row it sits on
}

-- Colours a button for a shop state: "equipped" | "equip" | "buy" | "locked".
-- Sets "BgToken" so the hover colour follows the new colour.
function Components.setButtonState(button: TextButton, state: string)
	local look = STATE_LOOKS[state] or STATE_LOOKS.locked
	button:SetAttribute("BgToken", look[1])
	reg(button, "BackgroundColor3", look[1])
	reg(button, "TextColor3", look[2])
end

-- A rounded row card (Raised colour) for lists; `height` in pixels.
function Components.card(parent: Instance, height: number, order: number?): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, height)
	f.BorderSizePixel = 0
	f.LayoutOrder = order or 0
	reg(f, "BackgroundColor3", "Raised")
	Components.corner(f, Theme.Radius.Button)
	f.Parent = parent
	return f
end

return Components
