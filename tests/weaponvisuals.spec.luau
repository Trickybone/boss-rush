-- Tests for src/shared/WeaponVisuals.luau: every entry belongs to a ranged
-- fighter weapon, has the fields WeaponFX.luau reads, and changes looks
-- only (no stat fields).

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local WeaponVisuals = game.load("Shared/WeaponVisuals")
local Weapons = game.load("Shared/Weapons")

local RANGED_KINDS = { Hitscan = true, Heal = true, Projectile = true }
local TRACER_STYLES = { Line = true, Bolt = true, Beam = true, Lightning = true }
local PROJECTILE_SHAPES = { Ball = true, Rocket = true }

-- Fields that would change the fight. A visual entry must never have them.
local STAT_FIELDS = {
	"Damage", "Cooldown", "Range", "Heal", "Speed", "Radius", "Knockback",
	"Pellets", "Spread", "Kind", "Rarity", "Price",
}

-- A number from `low` to `high` (sizes and times stay sensible, so an
-- effect can never fill the screen or hang around).
local function between(value: any, low: number, high: number, what: string)
	expect.type(value, "number", what)
	expect.truthy(value >= low and value <= high, `{what} is {low} to {high} (got {value})`)
end

for name, visual in WeaponVisuals do
	test(name, function()
		local weapon = Weapons[name]
		expect.truthy(weapon, `"{name}" is a weapon in Weapons.luau`)
		expect.truthy(RANGED_KINDS[weapon.Kind], `{name} is a ranged weapon (Hitscan, Heal or Projectile)`)
		for _, field in STAT_FIELDS do
			expect.equal(visual[field], nil, `{name}.{field} (visuals never change stats)`)
		end

		expect.type(visual.Theme, "table", `{name}.Theme`)
		for _, part in { "Body", "Trim", "Glow" } do
			expect.type(visual.Theme[part], "Color3", `{name}.Theme.{part}`)
		end

		if visual.Tracer ~= nil then
			local tracer = visual.Tracer
			expect.truthy(weapon.Kind ~= "Projectile", `{name}.Tracer only for Hitscan/Heal weapons`)
			expect.truthy(TRACER_STYLES[tracer.Style], `{name}.Tracer.Style "{tracer.Style}" is Line, Bolt, Beam or Lightning`)
			between(tracer.Width, 0.05, 1, `{name}.Tracer.Width`)
			between(tracer.Lifetime, 0.02, 0.5, `{name}.Tracer.Lifetime`)
			if tracer.Style == "Bolt" then
				between(tracer.Length, 0.5, 10, `{name}.Tracer.Length`)
			elseif tracer.Style == "Lightning" then
				between(tracer.Segments, 1, 8, `{name}.Tracer.Segments`)
				between(tracer.Jitter, 0, 3, `{name}.Tracer.Jitter`)
			end
		end
		if visual.Muzzle ~= nil then
			between(visual.Muzzle.Size, 0.1, 3, `{name}.Muzzle.Size`)
			between(visual.Muzzle.Light, 0, 20, `{name}.Muzzle.Light`)
		end
		if visual.Impact ~= nil then
			between(visual.Impact.Size, 0.1, 3, `{name}.Impact.Size`)
		end
		if visual.Projectile ~= nil then
			local projectile = visual.Projectile
			expect.equal(weapon.Kind, "Projectile", `{name}.Projectile only for Projectile weapons`)
			if projectile.Shape ~= nil then
				expect.truthy(PROJECTILE_SHAPES[projectile.Shape], `{name}.Projectile.Shape is Ball or Rocket`)
			end
			if projectile.Trail ~= nil then
				expect.type(projectile.Trail.Color2, "Color3", `{name}.Projectile.Trail.Color2`)
				between(projectile.Trail.Lifetime, 0.05, 1.5, `{name}.Projectile.Trail.Lifetime`)
				between(projectile.Trail.Width, 0.1, 4, `{name}.Projectile.Trail.Width`)
			end
			if projectile.Light ~= nil then
				between(projectile.Light, 0, 20, `{name}.Projectile.Light`)
			end
		end
		if visual.Aura ~= nil then
			between(visual.Aura.Light, 0, 16, `{name}.Aura.Light`)
			between(visual.Aura.Rate, 0, 20, `{name}.Aura.Rate`)
		end
	end)
end
