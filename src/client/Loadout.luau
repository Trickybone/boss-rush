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
local Theme = require(script.Parent.UI.Theme)
local Components = require(script.Parent.UI.Components)

local player = Players.LocalPlayer

local Loadout = {}

type Row = { name: string, price: number, button: TextButton, bonusLabel: TextLabel }

local function statLine(weapon): string
	if weapon.Kind == "MeleeCombo" then
		-- Melee: no fire rate; show the combo instead.
		local total = 0
		for _, step in weapon.Combo do
			total += step.Damage
		end
		return `Melee · {#weapon.Combo}-hit combo · {total} dmg`
	end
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
	local gui = Components.screenGui("Loadout", "Menu")

	-- Opens the menu.
	local openButton = Components.button(gui, "", { kind = "secondary", size = UDim2.new(0, 130, 0, 40) })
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
	openButton.Visible = false -- the Weapons tile (MenuTiles) and the L key open the shop now

	-- The menu itself: 90% of the screen so it fits a small phone, capped so
	-- computers get the same size as before.
	local shopPanel = Components.panel(gui, {
		name = "ShopPanel",
		title = "Shop",
		size = UDim2.new(0.9, 0, 0.9, 0),
		maxSize = Vector2.new(540, 470),
	})
	local panel = shopPanel.frame
	local content = shopPanel.content

	-- Points, in the title bar beside the close button.
	local pointsLabel = Components.label(panel.Body.TitleBar, "", "label", "Gold")
	pointsLabel.AutomaticSize = Enum.AutomaticSize.None
	pointsLabel.AnchorPoint = Vector2.new(1, 0.5)
	pointsLabel.Position = UDim2.new(1, -52, 0.5, 0)
	pointsLabel.Size = UDim2.new(0, 150, 1, 0)
	pointsLabel.TextXAlignment = Enum.TextXAlignment.Right
	pointsLabel.TextWrapped = false

	-- Hints, and the result of the last purchase.
	local message = Components.label(content, "", "small", "Muted")
	message.AutomaticSize = Enum.AutomaticSize.None
	message.Size = UDim2.new(1, 0, 0, 40) -- room for 3 short lines on a narrow phone
	message.LayoutOrder = 1
	local DEFAULT_MESSAGE = "Earn points each round. Your equipped weapon is given when a round starts."
	message.Text = DEFAULT_MESSAGE

	local function setMessage(reply: string, success: boolean?)
		message.Text = reply
		Theme.register(message, "TextColor3", if success == nil then "Muted" elseif success then "Good" else "Danger")
	end

	-- Two tabs (Weapons and Cosmetics) over a box that holds the two lists.
	local weaponsList: ScrollingFrame, cosmeticList: ScrollingFrame
	local tabStrip, selectTab
	local function showTab(cosmetics: boolean)
		weaponsList.Visible = not cosmetics
		cosmeticList.Visible = cosmetics
		selectTab(if cosmetics then "cosmetics" else "weapons")
	end
	tabStrip, selectTab = Components.tabStrip(content, {
		{ id = "weapons", label = "Weapons" },
		{ id = "cosmetics", label = "Cosmetics" },
	}, function(id)
		showTab(id == "cosmetics")
	end)
	tabStrip.LayoutOrder = 2

	-- Both lists fill what is left under the message and the tabs.
	local listBox = Instance.new("Frame")
	listBox.LayoutOrder = 3
	listBox.BackgroundTransparency = 1
	listBox.Size = UDim2.new(1, 0, 1, -(40 + Responsive.tapSize(36) + Theme.Spacing.sm * 2))
	listBox.Parent = content
	weaponsList = Components.scrollList(listBox, Theme.Spacing.sm)
	cosmeticList = Components.scrollList(listBox, Theme.Spacing.sm)
	local list = weaponsList

	local rows: { Row } = {}
	local buying = false

	-- The Utility section (gadgets), below the weapons. It updates itself.
	GadgetShop.build(list, setMessage)

	local function refresh()
		local owned = ownedSet()
		local equipped = player:GetAttribute("EquippedWeapon")
		local points = player:GetAttribute("Points") or 0
		local bonuses = weaponBonuses()
		pointsLabel.Text = `{points} points`
		for _, row in rows do
			local hasBonus = owned[row.name] and bonuses[row.name]
			row.bonusLabel.Text = bonusLine(row.name, owned[row.name] == true, bonuses)
			Theme.register(row.bonusLabel, "TextColor3", if hasBonus then "Gold" else "Muted")
			local button = row.button
			if row.name == equipped then
				button.Text = "Equipped"
				Components.setButtonState(button, "equipped")
			elseif owned[row.name] then
				button.Text = "Equip"
				Components.setButtonState(button, "equip")
			elseif points >= row.price then
				button.Text = `Buy · {row.price}`
				Components.setButtonState(button, "buy")
			else
				button.Text = `{row.price} pts`
				Components.setButtonState(button, "locked")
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
			setMessage("Couldn't reach the shop. Try again.", false)
		else
			setMessage(reply, success)
		end
		refresh()
	end

	-- The Buy / Equip button on the right of a row.
	local function rowButton(parent: Instance): TextButton
		local button = Components.button(parent, "", {
			size = UDim2.new(0, 118, 0, Responsive.tapSize(36)),
			style = "body",
		})
		button.Font = Theme.Font.Label
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		return button
	end

	-- One row per weapon.
	for index, name in sortedWeaponNames() do
		local weapon = Weapons[name]
		local rarity = Rarities[weapon.Rarity] or Rarities.Common

		local rowFrame = Components.card(list, 86, index)

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(0, 6, 1, 0)
		stripe.BackgroundColor3 = rarity.Color -- data colour, same in every look
		stripe.BorderSizePixel = 0
		Components.corner(stripe, 3)
		stripe.Parent = rowFrame

		local textWidth = UDim2.new(1, -150, 0, 18)
		Components.textAt(rowFrame, `{name}  ·  {weapon.Rarity}`, "label", rarity.Color, UDim2.new(0, 18, 0, 6), UDim2.new(1, -150, 0, 22))
		Components.textAt(rowFrame, weapon.Description or "", "body", "Muted", UDim2.new(0, 18, 0, 29), textWidth)
		Components.textAt(rowFrame, statLine(weapon), "small", "Muted", UDim2.new(0, 18, 0, 49), UDim2.new(1, -150, 0, 16))
		-- The weapon's rolled bonus stat (filled in by refresh).
		local bonusLabel = Components.textAt(rowFrame, "", "small", "Muted", UDim2.new(0, 18, 0, 66), UDim2.new(1, -150, 0, 16))
		bonusLabel.Font = Theme.Font.Label

		local button = rowButton(rowFrame)
		local row: Row = { name = name, price = priceOf(weapon), button = button, bonusLabel = bonusLabel }
		button.Activated:Connect(function()
			onRowClicked(row)
		end)
		table.insert(rows, row)
	end

	-- Cosmetics tab ------------------------------------------------------
	-- Looks only: weapon skins, trails, boss skins, kill effects. Buying and
	-- equipping are checked by the server, like weapons.
	cosmeticList.Visible = false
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
				button.Text = "Equipped" -- click again to take it off
				Components.setButtonState(button, "equipped")
			elseif owned[row.name] then
				button.Text = "Equip"
				Components.setButtonState(button, "equip")
			elseif points >= row.price then
				button.Text = `Buy · {row.price}`
				Components.setButtonState(button, "buy")
			else
				button.Text = `{row.price} pts`
				Components.setButtonState(button, "locked")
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
			setMessage("Couldn't reach the shop. Try again.", false)
		else
			setMessage(reply, success)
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
			local heading = Components.textAt(
				cosmeticList,
				CATEGORY_TITLES[item.Category] or item.Category,
				"label",
				"Gold",
				UDim2.new(),
				UDim2.new(1, 0, 0, 26)
			)
			heading.LayoutOrder = index * 2 - 1
		end

		local rowFrame = Components.card(cosmeticList, 56, index * 2)

		-- A colour swatch: shows what the item looks like.
		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.new(0, 10, 0.5, -15)
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.BackgroundColor3 = item.Color
		Components.corner(swatch, 15)
		Components.stroke(swatch, "Text")
		swatch.Parent = rowFrame
		if item.Color2 then
			local gradient = Instance.new("UIGradient")
			gradient.Color = ColorSequence.new(item.Color, item.Color2)
			gradient.Parent = swatch
			swatch.BackgroundColor3 = Color3.new(1, 1, 1) -- the gradient tints it
		end

		Components.textAt(rowFrame, item.DisplayName, "label", "Text", UDim2.new(0, 50, 0, 6), UDim2.new(1, -180, 0, 22))
		Components.textAt(rowFrame, item.Description, "body", "Muted", UDim2.new(0, 50, 0, 30), UDim2.new(1, -180, 0, 18))

		local button = rowButton(rowFrame)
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
			setMessage(DEFAULT_MESSAGE, nil)
			refresh()
		end
	end

	openButton.Activated:Connect(toggle)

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
	summary.Visible = false
	Theme.register(summary, "BackgroundColor3", "Panel")
	Components.corner(summary, Theme.Radius.Panel)
	Components.stroke(summary, "Gold", 3)
	summary.Parent = gui

	local summaryTotal = Components.label(summary, "", "heading", "Gold")
	summaryTotal.AutomaticSize = Enum.AutomaticSize.None
	summaryTotal.Position = UDim2.new(0, 0, 0, 10)
	summaryTotal.Size = UDim2.new(1, 0, 0, 40)
	summaryTotal.TextXAlignment = Enum.TextXAlignment.Center

	local summaryBreakdown = Components.label(summary, "", "body", "Muted")
	summaryBreakdown.AutomaticSize = Enum.AutomaticSize.None
	summaryBreakdown.Position = UDim2.new(0, 10, 0, 52)
	summaryBreakdown.Size = UDim2.new(1, -20, 0, 40)
	summaryBreakdown.TextXAlignment = Enum.TextXAlignment.Center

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
