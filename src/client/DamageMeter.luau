-- Live damage meter: the top damage dealers of the current fight, on the
-- side of the screen. Reads each player's RoundDamage attribute (set by
-- the server's RoundStats.luau twice a second). Also shows your own
-- active boosts (Last Human, supply drop power-ups).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local DamageMeter = {}

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Theme.Font.Label
	Theme.register(l, "TextColor3", "Text")
	l.TextSize = Theme.TextSize.Body
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

function DamageMeter.start()
	local gui = Components.screenGui("DamageMeter", "HUD")

	local panel = Instance.new("Frame")
	panel.BackgroundTransparency = 0.12
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	Theme.register(panel, "BackgroundColor3", "Panel")
	Components.corner(panel, Theme.Radius.Button)
	Components.stroke(panel)
	panel.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = panel

	local title = label(panel, { Text = "DAMAGE", TextSize = Theme.TextSize.Small, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 0 })
	Theme.register(title, "TextColor3", "Gold")

	local boost = label(panel, { Text = "", TextSize = Theme.TextSize.Small, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 100 })
	Theme.register(boost, "TextColor3", "Gold")

	local rows: { TextLabel } = {}
	local maxRows = Config.Rounds.DamageMeterRows
	local rowHeight = 18
	for i = 1, maxRows do
		rows[i] = label(panel, { Size = UDim2.new(1, 0, 0, rowHeight), LayoutOrder = i, Visible = false })
	end

	-- Computers: beside the round buttons on the left. Phones and tablets
	-- (buttons in rows at the top left): below them, or on small phones on
	-- the right under the kill feed, with fewer names.
	local shownRows = maxRows
	local function place()
		local screen = Responsive.viewport()
		if screen.Y < Responsive.SMALL_HEIGHT then
			panel.AnchorPoint = Vector2.new(1, 0)
			panel.Position = UDim2.new(1, -12, 0, 214)
			panel.Size = UDim2.new(0, 170, 0, 0)
			shownRows = math.min(3, maxRows)
		elseif Responsive.touchOnly() then
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.new(0, 12, 0, 232)
			panel.Size = UDim2.new(0, 200, 0, 0)
			shownRows = maxRows
		else
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.new(0, 70, 0.5, -149)
			panel.Size = UDim2.new(0, 210, 0, 0)
			shownRows = maxRows
		end
	end
	Responsive.onResize(place)
	Responsive.onInputChanged(place)

	local bossId = 0
	local function refresh()
		local active = ReplicatedStorage:GetAttribute("RoundState") == "Active"
		panel.Visible = active
		if not active then
			return
		end
		bossId = ReplicatedStorage:GetAttribute("BossUserId") or 0
		local entries = {}
		local byName: { [string]: Player } = {}
		for _, p in Players:GetPlayers() do
			local damage = p:GetAttribute("RoundDamage")
			if typeof(damage) == "number" then
				-- Display names can repeat: add the user id so the lookup
				-- below can't mix two players up.
				local key = `{p.DisplayName}#{p.UserId}`
				byName[key] = p
				table.insert(entries, { name = key, damage = damage })
			end
		end
		local top = Rules.topDamage(entries, shownRows)
		for i, row in rows do
			local entry = top[i]
			if entry then
				local who = byName[entry.name]
				local isBoss = who ~= nil and who.UserId == bossId
				local isMe = who == player
				local name = if who then who.DisplayName else "?"
				row.Text = `{i}. {name}{if isBoss then " (boss)" else ""}   {entry.damage}`
				Theme.register(row, "TextColor3", if isBoss then "TeamBoss" else "TeamFighters")
				row.Font = if isMe then Theme.Font.Heading else Theme.Font.Label
				row.Visible = true
			else
				row.Visible = false
			end
		end
		title.Text = if #top == 0 then "DAMAGE  (no hits yet)" else "DAMAGE"

		-- Your boosts.
		local parts = {}
		if player:GetAttribute("LastHuman") then
			table.insert(parts, "LAST HUMAN")
		end
		local powerUp = player:GetAttribute("PowerUp")
		local endsAt = player:GetAttribute("PowerUpEndsAt")
		if typeof(powerUp) == "string" and typeof(endsAt) == "number" then
			local left = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
			table.insert(parts, `{powerUp} {left}s`)
		end
		local damageBoost = player:GetAttribute("DamageBoost")
		if typeof(damageBoost) == "number" then
			table.insert(parts, `x{math.floor(damageBoost * 100 + 0.5) / 100} dmg`)
		end
		boost.Text = table.concat(parts, "  ·  ")
		boost.Visible = #parts > 0
	end

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

return DamageMeter
