-- The shop and loadout (button at bottom-left, or press L): a Weapons tab
-- and a Cosmetics tab (data in Shared/Cosmetics.luau), plus
-- the points summary shown after each round. Buying and equipping are
-- checked by the server; this only shows the menu and sends requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared:WaitForChild("Weapons"))
local Rarities = require(Shared:WaitForChild("Rarities"))
local Rules = require(Shared:WaitForChild("Rules"))
local ProgressionRules = require(Shared:WaitForChild("ProgressionRules"))
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)
local GadgetShop = require(script.Parent.GadgetShop)
local MenuActions = require(script.Parent.MenuActions)

local player = Players.LocalPlayer

local Loadout = {}

type Row = { name: string, price: number, button: TextButton, bonusLabel: TextLabel }

local GOLD = Color3.fromRGB(255, 200, 60)

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextSize = 14
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

local function statLine(weapon): string
	local rate = string.format("%.1f/s", 1 / weapon.Cooldown)
	if weapon.Kind == "Heal" then
		return `Heals {weapon.Heal} · {weapon.Damage} dmg · {rate}`
	elseif weapon.Pellets then
		return `{weapon.Pellets} × {weapon.Damage} dmg · {rate}`
	elseif weapon.Kind == "Projectile" then
		return `{weapon.Damage} splash dmg · {rate}`
	end
	return `{weapon.Damage} dmg · {rate}`
end

local priceOf = Rules.priceOf -- the same price the server charges

-- Each owned weapon's rolled bonus stat (sent by the server as JSON).
local function weaponBonuses(): { [string]: any }
	local ok, bonuses = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("WeaponBonuses") or "{}")
	return if ok and type(bonuses) == "table" then bonuses else {}
end

-- "Bonus: +12% Damage" for an owned weapon, or what buying it can roll.
local function bonusLine(name: string, owned: boolean, bonuses: { [string]: any }): string
	local bonus = bonuses[name]
	if owned and bonus then
		return `Bonus: {ProgressionRules.describeBonus(bonus)}`
	end
	local low, high = ProgressionRules.bonusRange(Weapons[name])
	return `Rolls a random bonus stat: +{math.floor(low * 100 + 0.5)}–{math.floor(high * 100 + 0.5)}%`
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	local owned = player:GetAttribute("OwnedWeapons") or ""
	for name in string.gmatch(owned, "[^,]+") do
		set[name] = true
	end
	return set
end

-- Weapon names sorted by their Order field.
local function sortedWeaponNames(): { string }
	local names = {}
	for name, weapon in Weapons do
		if not weapon.DropOnly then -- mythics are crate-only, not in the shop
			table.insert(names, name)
		end
	end
	table.sort(names, function(a, b)
		return (Weapons[a].Order or 99) < (Weapons[b].Order or 99)
	end)
	return names
end

function Loadout.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Loadout"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Opens the menu.
	local openButton = Instance.new("TextButton")
	Responsive.onInputChanged(function(touch)
		if touch then
			-- Phones and tablets have Roblox's thumbstick in the bottom-left
			-- corner, so the button joins the gear and ? buttons at the top
			-- of the left edge instead.
			openButton.AnchorPoint, openButton.Position = Responsive.leftRow(2, 12)
			openButton.Size = UDim2.new(0, 66, 0, 46)
			openButton.Text = "Shop"
		else
			openButton.AnchorPoint = Vector2.new(0, 1)
			openButton.Position = UDim2.new(0, 12, 1, -12)
			openButton.Size = UDim2.new(0, 130, 0, 40)
			openButton.Text = "Shop [L]"
		end
	end)
	openButton.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
	openButton.Font = Enum.Font.GothamBold
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.TextSize = 16
	corner(openButton, 8)
	openButton.Parent = gui
	openButton.Visible = false -- the Weapons tile (MenuTiles) and the L key open the shop now

	-- The menu itself.
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	-- 90% of the screen, so it fits a small phone; capped by sizeLimit, so
	-- computers see the same size as before.
	panel.Size = UDim2.new(0.9, 0, 0.9, 0)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	panel.Active = true -- taps on the panel don't fire your weapon
	panel.Visible = false
	corner(panel, 12)
	panel.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(540, 470)
	sizeLimit.Parent = panel

	text({
		Position = UDim2.new(0, 20, 0, 12),
		Size = UDim2.new(0.5, 0, 0, 30),
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		Text = "Shop",
	}).Parent = panel

	local pointsLabel = text({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -60, 0, 14),
		Size = UDim2.new(0, 200, 0, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	pointsLabel.Parent = panel

	-- Hints, and the result of the last purchase.
	local message = text({
		Position = UDim2.new(0, 20, 0, 42),
		Size = UDim2.new(1, -40, 0, 26),
		TextColor3 = Color3.fromRGB(170, 170, 180),
		TextWrapped = true,
		TextScaled = true, -- shrinks to fit a narrow phone screen
	})
	message.Parent = panel
	local messageTextLimit = Instance.new("UITextSizeConstraint")
	messageTextLimit.MaxTextSize = 14
	messageTextLimit.MinTextSize = 9
	messageTextLimit.Parent = message
	local DEFAULT_MESSAGE = "Earn points each round. Your equipped weapon is given when a round starts."
	message.Text = DEFAULT_MESSAGE

	local closeButton = Instance.new("TextButton")
	local closeSize = Responsive.tapSize(34)
	closeButton.Position = UDim2.new(1, -14 - closeSize, 0, 12)
	closeButton.Size = UDim2.new(0, closeSize, 0, closeSize)
	closeButton.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.TextSize = 18
	closeButton.Text = "X"
	corner(closeButton, 8)
	closeButton.Parent = panel

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.new(0, 12, 0, 112)
	list.Size = UDim2.new(1, -24, 1, -124)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local rows: { Row } = {}
	local buying = false

	-- The Utility section (gadgets), below the weapons. It updates itself.
	GadgetShop.build(list, function(reply: string, success: boolean)
		message.Text = reply
		message.TextColor3 = if success then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(255, 110, 110)
	end)

	local function refresh()
		local owned = ownedSet()
		local equipped = player:GetAttribute("EquippedWeapon")
		local points = player:GetAttribute("Points") or 0
		local bonuses = weaponBonuses()
		pointsLabel.Text = `{points} points`
		for _, row in rows do
			row.bonusLabel.Text = bonusLine(row.name, owned[row.name] == true, bonuses)
			row.bonusLabel.TextColor3 = if owned[row.name] and bonuses[row.name] then GOLD else Color3.fromRGB(130, 130, 140)
			local button = row.button
			if row.name == equipped then
				button.Text = "Equipped"
				button.BackgroundColor3 = Color3.fromRGB(40, 140, 70)
				button.AutoButtonColor = false
			elseif owned[row.name] then
				button.Text = "Equip"
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 160)
				button.AutoButtonColor = true
			elseif points >= row.price then
				button.Text = `Buy · {row.price}`
				button.BackgroundColor3 = Color3.fromRGB(190, 140, 20)
				button.AutoButtonColor = true
			else
				button.Text = `{row.price} pts`
				button.BackgroundColor3 = Color3.fromRGB(55, 55, 62)
				button.AutoButtonColor = false
			end
		end
	end

	local function onRowClicked(row: Row)
		if ownedSet()[row.name] then
			Remotes.EquipWeapon:FireServer(row.name)
			return
		end
		if buying then
			return
		end
		buying = true
		local ok, success, reply = pcall(function()
			return Remotes.BuyWeapon:InvokeServer(row.name)
		end)
		buying = false
		if not ok then
			message.Text = "Couldn't reach the shop. Try again."
			message.TextColor3 = Color3.fromRGB(255, 110, 110)
		else
			message.Text = reply
			message.TextColor3 = if success then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(255, 110, 110)
		end
		refresh()
	end

	-- One row per weapon.
	for index, name in sortedWeaponNames() do
		local weapon = Weapons[name]
		local rarity = Rarities[weapon.Rarity] or Rarities.Common

		local rowFrame = Instance.new("Frame")
		rowFrame.LayoutOrder = index
		rowFrame.Size = UDim2.new(1, -10, 0, 78)
		rowFrame.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
		corner(rowFrame, 8)
		rowFrame.Parent = list

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(0, 6, 1, 0)
		stripe.BackgroundColor3 = rarity.Color
		stripe.BorderSizePixel = 0
		corner(stripe, 3)
		stripe.Parent = rowFrame

		text({
			Position = UDim2.new(0, 18, 0, 6),
			Size = UDim2.new(1, -150, 0, 20),
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = rarity.Color,
			Text = `{name}  ·  {weapon.Rarity}`,
		}).Parent = rowFrame

		text({
			Position = UDim2.new(0, 18, 0, 26),
			Size = UDim2.new(1, -150, 0, 16),
			TextSize = 13,
			TextColor3 = Color3.fromRGB(200, 200, 210),
			Text = weapon.Description or "",
			TextTruncate = Enum.TextTruncate.AtEnd,
		}).Parent = rowFrame

		text({
			Position = UDim2.new(0, 18, 0, 42),
			Size = UDim2.new(1, -150, 0, 16),
			TextSize = 12,
			TextColor3 = Color3.fromRGB(150, 150, 160),
			Text = statLine(weapon),
		}).Parent = rowFrame

		-- The weapon's rolled bonus stat (filled in by refresh).
		local bonusLabel = text({
			Position = UDim2.new(0, 18, 0, 58),
			Size = UDim2.new(1, -150, 0, 16),
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		bonusLabel.Parent = rowFrame

		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		button.Size = UDim2.new(0, 118, 0, Responsive.tapSize(36))
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.TextColor3 = Color3.new(1, 1, 1)
		corner(button, 8)
		button.Parent = rowFrame

		local row: Row = { name = name, price = priceOf(weapon), button = button, bonusLabel = bonusLabel }
		button.Activated:Connect(function()
			onRowClicked(row)
		end)
		table.insert(rows, row)
	end

	-- Cosmetics tab ------------------------------------------------------
	-- Two tabs at the top of the panel: Weapons (the list above) and
	-- Cosmetics (looks only: weapon skins, trails, boss skins, kill
	-- effects). Buying and equipping are checked by the server, like weapons.
	local TAB_ON = Color3.fromRGB(70, 70, 90)
	local TAB_OFF = Color3.fromRGB(38, 38, 48)

	-- Same place and size as the weapons list.
	local cosmeticList = Instance.new("ScrollingFrame")
	cosmeticList.Position = list.Position
	cosmeticList.Size = list.Size
	cosmeticList.BackgroundTransparency = 1
	cosmeticList.BorderSizePixel = 0
	cosmeticList.ScrollBarThickness = 6
	cosmeticList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	cosmeticList.CanvasSize = UDim2.new()
	cosmeticList.Visible = false
	cosmeticList.Parent = panel
	local cosmeticLayout = Instance.new("UIListLayout")
	cosmeticLayout.Padding = UDim.new(0, 8)
	cosmeticLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cosmeticLayout.Parent = cosmeticList

	local function makeTab(label: string, x: number): TextButton
		local tab = Instance.new("TextButton")
		tab.Position = UDim2.new(x, if x == 0 then 12 else 4, 0, 74)
		tab.Size = UDim2.new(0.5, -16, 0, 32)
		tab.Font = Enum.Font.GothamBold
		tab.TextSize = 15
		tab.TextColor3 = Color3.new(1, 1, 1)
		tab.Text = label
		corner(tab, 8)
		tab.Parent = panel
		return tab
	end
	local weaponsTab = makeTab("Weapons", 0)
	local cosmeticsTab = makeTab("Cosmetics", 0.5)

	local function showTab(cosmetics: boolean)
		list.Visible = not cosmetics
		cosmeticList.Visible = cosmetics
		weaponsTab.BackgroundColor3 = if cosmetics then TAB_OFF else TAB_ON
		cosmeticsTab.BackgroundColor3 = if cosmetics then TAB_ON else TAB_OFF
	end
	weaponsTab.Activated:Connect(function()
		showTab(false)
	end)
	cosmeticsTab.Activated:Connect(function()
		showTab(true)
	end)
	showTab(false)

	local CATEGORY_TITLES = {
		WeaponSkin = "Weapon skins: recolour your shots",
		Trail = "Trails: a streak behind you",
		BossSkin = "Boss skins: used when you're that boss",
		KillEffect = "Kill effects: a burst when you land the final hit",
	}

	local function idSet(attribute: string): { [string]: boolean }
		local set = {}
		for id in string.gmatch(player:GetAttribute(attribute) or "", "[^,]+") do
			set[id] = true
		end
		return set
	end

	local cosmeticRows: { Row } = {}

	local function refreshCosmetics()
		local owned = idSet("OwnedCosmetics")
		local equipped = idSet("EquippedCosmetics")
		local points = player:GetAttribute("Points") or 0
		for _, row in cosmeticRows do
			local button = row.button
			if equipped[row.name] then
				button.Text = "Equipped"
				button.BackgroundColor3 = Color3.fromRGB(40, 140, 70)
				button.AutoButtonColor = true -- click again to take it off
			elseif owned[row.name] then
				button.Text = "Equip"
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 160)
				button.AutoButtonColor = true
			elseif points >= row.price then
				button.Text = `Buy · {row.price}`
				button.BackgroundColor3 = Color3.fromRGB(190, 140, 20)
				button.AutoButtonColor = true
			else
				button.Text = `{row.price} pts`
				button.BackgroundColor3 = Color3.fromRGB(55, 55, 62)
				button.AutoButtonColor = false
			end
		end
	end

	local function onCosmeticClicked(row: Row)
		if idSet("OwnedCosmetics")[row.name] then
			Remotes.EquipCosmetic:FireServer(row.name) -- equips, or takes off
			return
		end
		if buying then
			return
		end
		buying = true
		local ok, success, reply = pcall(function()
			return Remotes.BuyCosmetic:InvokeServer(row.name)
		end)
		buying = false
		if not ok then
			message.Text = "Couldn't reach the shop. Try again."
			message.TextColor3 = Color3.fromRGB(255, 110, 110)
		else
			message.Text = reply
			message.TextColor3 = if success then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(255, 110, 110)
		end
		refreshCosmetics()
	end

	-- Rows sorted by Order, with a heading before each category.
	local cosmeticIds = {}
	for id in Cosmetics do
		table.insert(cosmeticIds, id)
	end
	table.sort(cosmeticIds, function(a, b)
		return Cosmetics[a].Order < Cosmetics[b].Order
	end)
	local lastCategory = nil
	for index, id in cosmeticIds do
		local item = Cosmetics[id]
		if item.Category ~= lastCategory then
			lastCategory = item.Category
			local heading = text({
				Size = UDim2.new(1, -10, 0, 22),
				Font = Enum.Font.GothamBold,
				TextSize = 14,
				TextColor3 = GOLD,
				Text = CATEGORY_TITLES[item.Category] or item.Category,
			})
			heading.LayoutOrder = index * 2 - 1
			heading.Parent = cosmeticList
		end

		local rowFrame = Instance.new("Frame")
		rowFrame.LayoutOrder = index * 2
		rowFrame.Size = UDim2.new(1, -10, 0, 52)
		rowFrame.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
		corner(rowFrame, 8)
		rowFrame.Parent = cosmeticList

		-- A colour swatch: shows what the item looks like.
		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.new(0, 10, 0.5, -15)
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.BackgroundColor3 = item.Color
		corner(swatch, 15)
		swatch.Parent = rowFrame
		if item.Color2 then
			local gradient = Instance.new("UIGradient")
			gradient.Color = ColorSequence.new(item.Color, item.Color2)
			gradient.Parent = swatch
			swatch.BackgroundColor3 = Color3.new(1, 1, 1) -- the gradient tints it
		end

		text({
			Position = UDim2.new(0, 50, 0, 7),
			Size = UDim2.new(1, -180, 0, 20),
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			Text = item.DisplayName,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}).Parent = rowFrame

		text({
			Position = UDim2.new(0, 50, 0, 28),
			Size = UDim2.new(1, -180, 0, 16),
			TextSize = 13,
			TextColor3 = Color3.fromRGB(200, 200, 210),
			Text = item.Description,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}).Parent = rowFrame

		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		button.Size = UDim2.new(0, 118, 0, Responsive.tapSize(36))
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.TextColor3 = Color3.new(1, 1, 1)
		corner(button, 8)
		button.Parent = rowFrame

		local row: Row = { name = id, price = item.Price, button = button }
		button.Activated:Connect(function()
			onCosmeticClicked(row)
		end)
		table.insert(cosmeticRows, row)
	end

	player:GetAttributeChangedSignal("OwnedCosmetics"):Connect(refreshCosmetics)
	player:GetAttributeChangedSignal("EquippedCosmetics"):Connect(refreshCosmetics)
	player:GetAttributeChangedSignal("Points"):Connect(refreshCosmetics)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshCosmetics)
	refreshCosmetics()

	local function toggle()
		panel.Visible = not panel.Visible
		if panel.Visible then
			message.Text = DEFAULT_MESSAGE
			message.TextColor3 = Color3.fromRGB(170, 170, 180)
			refresh()
		end
	end

	openButton.Activated:Connect(toggle)
	closeButton.Activated:Connect(toggle)

	-- Opens the shop on a tab (the lobby tiles and pads use these). Opening
	-- again while it's already open just switches tab; it never closes it.
	local function openOn(cosmetics: boolean, scrollToGadgets: boolean)
		if not panel.Visible then
			toggle()
		end
		showTab(cosmetics)
		if scrollToGadgets then
			-- The Utility rows are the last ones in the weapons list; wait a
			-- frame so the list has its size, then scroll to the end.
			task.defer(function()
				list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y)
			end)
		else
			list.CanvasPosition = Vector2.zero
		end
	end
	MenuActions.register("Weapons", function()
		openOn(false, false)
	end)
	MenuActions.register("Gadgets", function()
		openOn(false, true)
	end)
	MenuActions.register("Cosmetics", function()
		openOn(true, false)
	end)

	-- The shop stand in the lobby.
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "ShopPrompt" and not panel.Visible then
			toggle()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.L then
			toggle()
		end
	end)
	player:GetAttributeChangedSignal("OwnedWeapons"):Connect(refresh)
	player:GetAttributeChangedSignal("EquippedWeapon"):Connect(refresh)
	player:GetAttributeChangedSignal("Points"):Connect(refresh)
	player:GetAttributeChangedSignal("WeaponBonuses"):Connect(refresh)
	refresh()

	-- Points summary after each round.
	local summary = Instance.new("Frame")
	summary.AnchorPoint = Vector2.new(0.5, 0)
	summary.Position = UDim2.new(0.5, 0, 0.42, 0)
	-- Lower on phones in landscape, clear of the announcement and kill feed.
	Responsive.onResize(function(screen)
		local y = if screen.Y < Responsive.SMALL_HEIGHT then 0.64 else 0.42
		summary.Position = UDim2.new(0.5, 0, y, 0)
	end)
	summary.Size = UDim2.new(0, 360, 0, 100)
	summary.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
	summary.Visible = false
	corner(summary, 12)
	summary.Parent = gui

	local summaryStroke = Instance.new("UIStroke")
	summaryStroke.Thickness = 3
	summaryStroke.Color = GOLD
	summaryStroke.Parent = summary

	local summaryTotal = text({
		Position = UDim2.new(0, 0, 0, 10),
		Size = UDim2.new(1, 0, 0, 40),
		Font = Enum.Font.GothamBold,
		TextSize = 30,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	summaryTotal.Parent = summary

	local summaryBreakdown = text({
		Position = UDim2.new(0, 10, 0, 52),
		Size = UDim2.new(1, -20, 0, 40),
		TextSize = 14,
		TextColor3 = Color3.fromRGB(210, 210, 220),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
	})
	summaryBreakdown.Parent = summary

	local summaryToken = 0
	Remotes.RoundSummary.OnClientEvent:Connect(function(points: number, breakdown: string)
		summaryTotal.Text = `+{points} points`
		summaryBreakdown.Text = breakdown
		summary.Visible = true
		summaryToken += 1
		local myToken = summaryToken
		task.delay(6, function()
			if summaryToken == myToken then
				summary.Visible = false
			end
		end)
	end)
end

return Loadout
