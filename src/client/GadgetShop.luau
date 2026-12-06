-- The "Utility" section of the shop (Loadout.luau): a heading, then one
-- row per gadget in Shared/Gadgets.luau, below the weapons. Buying and
-- equipping are checked by the server (PlayerData.luau); this only shows
-- the rows and sends requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GadgetDefs = require(Shared:WaitForChild("Gadgets"))
local Config = require(Shared:WaitForChild("Config"))
local Rarities = require(Shared:WaitForChild("Rarities"))
local Rules = require(Shared:WaitForChild("Rules"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Responsive = require(script.Parent.Responsive)

local player = Players.LocalPlayer

local GadgetShop = {}

-- Rows go after the weapons: weapon rows use LayoutOrder 1, 2, 3...
local FIRST_ORDER = 1000

local function ownedSet(): { [string]: boolean }
	local set = {}
	for id in string.gmatch(player:GetAttribute("OwnedGadgets") or "", "[^,]+") do
		set[id] = true
	end
	return set
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Gotham
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextSize = 14
	for key, value in props do
		(l :: any)[key] = value
	end
	return l
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- One short line of numbers for the row.
local function statLine(def): string
	local kind = def.Kind
	if kind == "Heal" then
		return `{def.HealPerSecond} HP/s on teammates · {def.SelfHealPerSecond} HP/s on you`
	elseif kind == "Dash" or kind == "Flash" or kind == "Decoy" or kind == "Wall" then
		return `{def.Cooldown} s cooldown`
	elseif kind == "Jump" then
		return `{math.floor(def.MaxFuel / def.FuelCost)} boosts per tank`
	elseif kind == "FakeDeath" then
		return "Once per round"
	end
	return ""
end

-- Adds the section to `list` (the shop's ScrollingFrame). `showMessage`
-- shows the server's answer in the shop. Returns a function that updates
-- the buttons (call it whenever the shop refreshes).
function GadgetShop.build(list: ScrollingFrame, showMessage: (string, boolean) -> ()): () -> ()
	local heading = label({
		LayoutOrder = FIRST_ORDER,
		Size = UDim2.new(1, -10, 0, 34),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	heading.Parent = list
	Responsive.onInputChanged(function(touch)
		heading.Text = if touch
			then "Utility  ·  one gadget, use its button"
			else `Utility  ·  one gadget, used with {Config.Gadgets.Key}`
	end)

	local ids = {}
	for id in GadgetDefs do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return (GadgetDefs[a].Order or 99) < (GadgetDefs[b].Order or 99)
	end)

	type Row = { id: string, price: number, button: TextButton }
	local rows: { Row } = {}
	local buying = false

	local function refresh()
		local owned = ownedSet()
		local equipped = player:GetAttribute("EquippedGadget") or ""
		local points = player:GetAttribute("Points") or 0
		for _, row in rows do
			local button = row.button
			if row.id == equipped then
				button.Text = "Equipped"
				button.BackgroundColor3 = Color3.fromRGB(40, 140, 70)
			elseif owned[row.id] then
				button.Text = "Equip"
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 160)
			elseif points >= row.price then
				button.Text = `Buy · {row.price}`
				button.BackgroundColor3 = Color3.fromRGB(190, 140, 20)
			else
				button.Text = `{row.price} pts`
				button.BackgroundColor3 = Color3.fromRGB(55, 55, 62)
			end
			button.AutoButtonColor = owned[row.id] or points >= row.price
		end
	end

	local function onClicked(row: Row)
		local owned = ownedSet()
		if owned[row.id] then
			-- Clicking the equipped gadget takes it out of the slot.
			local equipped = player:GetAttribute("EquippedGadget") or ""
			Remotes.EquipGadget:FireServer(if equipped == row.id then "" else row.id)
			return
		end
		if buying then
			return
		end
		buying = true
		local ok, success, reply = pcall(function()
			return Remotes.BuyGadget:InvokeServer(row.id)
		end)
		buying = false
		if not ok then
			showMessage("Couldn't reach the shop. Try again.", false)
		else
			showMessage(reply, success)
		end
		refresh()
	end

	for index, id in ids do
		local def = GadgetDefs[id]
		local rarity = Rarities[def.Rarity] or Rarities.Common

		local rowFrame = Instance.new("Frame")
		rowFrame.LayoutOrder = FIRST_ORDER + index
		rowFrame.Size = UDim2.new(1, -10, 0, 64)
		rowFrame.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
		corner(rowFrame, 8)
		rowFrame.Parent = list

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(0, 6, 1, 0)
		stripe.BackgroundColor3 = rarity.Color
		stripe.BorderSizePixel = 0
		corner(stripe, 3)
		stripe.Parent = rowFrame

		label({
			Position = UDim2.new(0, 18, 0, 6),
			Size = UDim2.new(1, -150, 0, 20),
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = rarity.Color,
			Text = `{def.DisplayName}  ·  Utility`,
		}).Parent = rowFrame

		label({
			Position = UDim2.new(0, 18, 0, 26),
			Size = UDim2.new(1, -150, 0, 16),
			TextSize = 13,
			TextColor3 = Color3.fromRGB(200, 200, 210),
			Text = def.Description or "",
			TextTruncate = Enum.TextTruncate.AtEnd,
		}).Parent = rowFrame

		label({
			Position = UDim2.new(0, 18, 0, 42),
			Size = UDim2.new(1, -150, 0, 16),
			TextSize = 12,
			TextColor3 = Color3.fromRGB(150, 150, 160),
			Text = statLine(def),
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

		local row: Row = { id = id, price = Rules.priceOf(def), button = button }
		button.Activated:Connect(function()
			onClicked(row)
		end)
		table.insert(rows, row)
	end

	player:GetAttributeChangedSignal("OwnedGadgets"):Connect(refresh)
	player:GetAttributeChangedSignal("EquippedGadget"):Connect(refresh)
	player:GetAttributeChangedSignal("Points"):Connect(refresh)
	refresh()
	return refresh
end

return GadgetShop
