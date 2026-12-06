-- Tests for src/shared/MenuRules.luau: when the lobby tiles show, their
-- layout, and the menu pads.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local roblox = require("@lune/roblox")
local Vector2, Vector3 = roblox.Vector2, roblox.Vector3

local test, expect = testkit.test, testkit.expect

local MenuRules = game.load("Shared/MenuRules")

testkit.group("tile visibility")

test("tiles show in the lobby states", function()
	expect.truthy(MenuRules.tilesVisible("Waiting", "Lobby", false), "waiting")
	expect.truthy(MenuRules.tilesVisible("Intermission", "Lobby", false), "intermission")
	expect.truthy(MenuRules.tilesVisible(nil, nil, false), "before the state loads")
end)

test("tiles hide during the countdown and the fight", function()
	expect.truthy(not MenuRules.tilesVisible("Starting", "Players", false), "starting")
	expect.truthy(not MenuRules.tilesVisible("Active", "Lobby", false), "active")
end)

test("tiles hide while spectating", function()
	expect.truthy(not MenuRules.tilesVisible("Intermission", "Lobby", true), "spectating")
end)

test("the boss never sees the tiles", function()
	expect.truthy(not MenuRules.tilesVisible("Intermission", "Boss", false), "boss")
end)

testkit.group("layout")

test("computers get a column that fits the window", function()
	for _, height in { 480, 720, 1080 } do
		local layout = MenuRules.layout(Vector2.new(1920, height), false, #MenuRules.Tiles)
		expect.truthy(not layout.horizontal, "column")
		local last = MenuRules.tilePosition(layout, #MenuRules.Tiles)
		expect.truthy(last.Y + layout.tile.Y <= height, `fits {height}`)
		-- The points counter (44 tall, 12 from the bottom) must stay clear.
		expect.truthy(last.Y + layout.tile.Y <= height - 56, `clear of the counter at {height}`)
		expect.truthy(layout.origin.X <= 10, "close to the left edge")
		expect.truthy(layout.tile.X >= 52, "big enough")
	end
end)

test("phones get a tap-sized row that fits across", function()
	local screen = Vector2.new(667, 375)
	local layout = MenuRules.layout(screen, true, #MenuRules.Tiles)
	expect.truthy(layout.horizontal, "row")
	expect.truthy(layout.tile.Y >= 44 and layout.tile.X >= 44, "tap size")
	local last = MenuRules.tilePosition(layout, #MenuRules.Tiles)
	expect.truthy(last.X + layout.tile.X <= screen.X, "fits across")
end)

test("tile positions step by size plus gap", function()
	local layout = MenuRules.layout(Vector2.new(1920, 1080), false, 6)
	local a, b = MenuRules.tilePosition(layout, 1), MenuRules.tilePosition(layout, 2)
	expect.equal(b.Y - a.Y, layout.tile.Y + layout.gap)
	expect.equal(a.X, b.X)
end)

testkit.group("points text")

test("adds thousands commas and survives junk", function()
	expect.equal(MenuRules.formatPoints(0), "0")
	expect.equal(MenuRules.formatPoints(999), "999")
	expect.equal(MenuRules.formatPoints(1234), "1,234")
	expect.equal(MenuRules.formatPoints(1234567), "1,234,567")
	expect.equal(MenuRules.formatPoints(nil), "0")
	expect.equal(MenuRules.formatPoints(-5), "0")
	expect.equal(MenuRules.formatPoints(0 / 0), "0")
end)

testkit.group("pads")

test("pad names map to screens", function()
	expect.equal(MenuRules.screenForPad("Pad_Weapons"), "Weapons")
	expect.equal(MenuRules.screenForPad("Pad_Daily"), "Daily")
	expect.equal(MenuRules.screenForPad("Pad_Settings"), nil)
	expect.equal(MenuRules.screenForPad("Floor"), nil)
end)

test("standing on a pad", function()
	local size = Vector3.new(10, 1, 10)
	expect.truthy(MenuRules.onPad(Vector3.new(0, 3, 0), size), "centre")
	expect.truthy(MenuRules.onPad(Vector3.new(5.5, 3, 0), size), "edge slack")
	expect.truthy(not MenuRules.onPad(Vector3.new(8, 3, 0), size), "beside it")
	expect.truthy(not MenuRules.onPad(Vector3.new(0, 30, 0), size), "flying above")
	expect.truthy(not MenuRules.onPad(Vector3.new(0, -10, 0), size), "far below")
end)

test("pad cooldown", function()
	expect.truthy(MenuRules.padReady(100, nil), "first time")
	expect.truthy(not MenuRules.padReady(100.5, 100), "too soon")
	expect.truthy(MenuRules.padReady(103, 100), "after the cooldown")
end)

