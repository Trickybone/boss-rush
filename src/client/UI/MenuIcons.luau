-- Simple icons for the lobby tiles, drawn from plain rounded shapes (no
-- images, so nothing is copied from anywhere). Every shape is placed with
-- scale (0..1 of the icon box), so the icon grows and shrinks with its tile.

local MenuIcons = {}

local WHITE = Color3.new(1, 1, 1)

-- One shape inside `box`. x, y, w, h are 0..1 fractions; `round` is the
-- corner radius as a fraction of the shape (1 = a circle/pill).
local function shape(box: Instance, x: number, y: number, w: number, h: number, color: Color3?, round: number?, rotation: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x + w / 2, y + h / 2)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color or WHITE
	f.BorderSizePixel = 0
	f.Rotation = rotation or 0
	if round and round > 0 then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(math.min(round, 1) * 0.5, 0)
		c.Parent = f
	end
	f.Parent = box
	return f
end

-- `tint` is the tile's colour, used for the "cut-out" details.
local builders: { [string]: (Instance, Color3) -> () } = {
	-- A blaster: body, barrel, grip and a sight.
	Weapons = function(box, tint)
		shape(box, 0.08, 0.30, 0.62, 0.24, WHITE, 0.3)
		shape(box, 0.66, 0.34, 0.28, 0.12, WHITE, 0.4)
		shape(box, 0.20, 0.50, 0.20, 0.34, WHITE, 0.3, -12)
		shape(box, 0.30, 0.22, 0.14, 0.10, WHITE, 0.4)
		shape(box, 0.18, 0.36, 0.20, 0.06, tint, 0.5)
	end,
	-- A medkit: a case with a handle and a cross.
	Gadgets = function(box, tint)
		shape(box, 0.12, 0.28, 0.76, 0.58, WHITE, 0.25)
		shape(box, 0.34, 0.14, 0.32, 0.18, WHITE, 0.4)
		shape(box, 0.42, 0.40, 0.16, 0.34, tint, 0.2)
		shape(box, 0.33, 0.49, 0.34, 0.16, tint, 0.2)
	end,
	-- A sparkle: two squares turned into a star, plus a small one.
	Cosmetics = function(box, _tint)
		shape(box, 0.22, 0.22, 0.44, 0.44, WHITE, 0.1, 0)
		shape(box, 0.22, 0.22, 0.44, 0.44, WHITE, 0.1, 45)
		shape(box, 0.66, 0.60, 0.22, 0.22, WHITE, 0.1, 0)
		shape(box, 0.66, 0.60, 0.22, 0.22, WHITE, 0.1, 45)
	end,
	-- A head and shoulders.
	Profile = function(box, _tint)
		shape(box, 0.33, 0.12, 0.34, 0.34, WHITE, 1)
		shape(box, 0.16, 0.54, 0.68, 0.36, WHITE, 0.7)
	end,
	-- A calendar page: a header strip with rings, a grid of dots.
	Daily = function(box, tint)
		shape(box, 0.14, 0.18, 0.72, 0.68, WHITE, 0.2)
		shape(box, 0.14, 0.18, 0.72, 0.20, tint, 0, 0).BackgroundTransparency = 0.35
		shape(box, 0.28, 0.08, 0.10, 0.20, WHITE, 1)
		shape(box, 0.62, 0.08, 0.10, 0.20, WHITE, 1)
		for row = 0, 1 do
			for col = 0, 2 do
				shape(box, 0.24 + col * 0.21, 0.46 + row * 0.20, 0.13, 0.13, tint, 0.3)
			end
		end
	end,
	-- A gear: a ring, four teeth and a hub.
	Settings = function(box, tint)
		for angle = 0, 135, 45 do
			shape(box, 0.42, 0.10, 0.16, 0.80, WHITE, 0.3, angle)
		end
		shape(box, 0.22, 0.22, 0.56, 0.56, WHITE, 1)
		shape(box, 0.38, 0.38, 0.24, 0.24, tint, 1)
	end,
	-- The coin for the points counter.
	Coin = function(box, tint)
		shape(box, 0.04, 0.04, 0.92, 0.92, Color3.fromRGB(255, 214, 64), 1)
		shape(box, 0.16, 0.16, 0.68, 0.68, Color3.fromRGB(255, 240, 150), 1)
		shape(box, 0.28, 0.28, 0.44, 0.44, Color3.fromRGB(255, 190, 40), 1)
		shape(box, 0.43, 0.34, 0.14, 0.32, tint, 0.3)
	end,
}

-- Adds the icon called `id` to `parent` as a square box. Returns it.
function MenuIcons.build(parent: Instance, id: string, tint: Color3): Frame
	local box = Instance.new("Frame")
	box.Name = "Icon"
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = box
	local build = builders[id]
	if build then
		build(box, tint)
	end
	box.Parent = parent
	return box
end

return MenuIcons
