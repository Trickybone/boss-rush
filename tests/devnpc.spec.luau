-- Tests for the dev solo NPC rules in src/shared/Rules.luau (the AI's
-- decisions) and that Config.Dev.AttackDummy and every boss file work with them.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect

local Rules = game.load("Shared/Rules")
local Config = game.load("Shared/Config")

testkit.group("solo opponent choice")

test("cycles none -> Boss -> Dummy -> none", function()
	expect.equal(Rules.nextSoloNpc(""), "Boss")
	expect.equal(Rules.nextSoloNpc("Boss"), "Dummy")
	expect.equal(Rules.nextSoloNpc("Dummy"), "")
end)

test("junk values count as none", function()
	expect.equal(Rules.nextSoloNpc(nil), "Boss")
	expect.equal(Rules.nextSoloNpc(42), "Boss")
	expect.equal(Rules.nextSoloNpc("Hacker"), "Boss")
	expect.truthy(not Rules.isSoloNpc("Hacker"), "unknown kind")
	expect.truthy(not Rules.isSoloNpc(true), "boolean")
	expect.truthy(Rules.isSoloNpc("Dummy"), "Dummy is valid")
	expect.truthy(Rules.isSoloNpc(""), "none is valid")
end)

testkit.group("NPC attack and movement")

local melee = { Kind = "Melee", Reach = 8, Radius = 9 }
local ranged = { Kind = "Projectile", Range = 280 }

test("melee NPCs walk up close and swing inside the hit sphere", function()
	local stop = Rules.npcStopDistance(melee, 40)
	expect.truthy(stop > 1 and stop < melee.Reach + melee.Radius, "stops short of the sphere edge")
	expect.truthy(Rules.npcInAttackRange(melee, stop), "in range where it stops")
	expect.truthy(not Rules.npcInAttackRange(melee, 40), "not at 40 studs")
end)

test("ranged NPCs keep their distance and shoot from afar", function()
	expect.equal(Rules.npcStopDistance(ranged, 40), 40)
	expect.equal(Rules.npcStopDistance({ Kind = "Projectile", Range = 30 }, 40), 24) -- short weapons close in
	expect.truthy(Rules.npcInAttackRange(ranged, 100), "in range at 100")
	expect.truthy(not Rules.npcInAttackRange(ranged, 300), "out of range at 300")
end)

testkit.group("NPC abilities")

test("Slam only when you're close", function()
	local slam = { Kind = "Slam", Radius = 24 }
	expect.truthy(Rules.npcShouldUseAbility(slam, 10, 0), "close")
	expect.truthy(not Rules.npcShouldUseAbility(slam, 60, 0), "far")
end)

test("Charge needs a gap but must reach", function()
	local charge = { Kind = "Charge", Speed = 90, Duration = 0.85 }
	expect.truthy(not Rules.npcShouldUseAbility(charge, 5, 0), "too close")
	expect.truthy(Rules.npcShouldUseAbility(charge, 40, 0), "lined up")
	expect.truthy(not Rules.npcShouldUseAbility(charge, 120, 0), "too far to reach")
end)

test("Leap and Blink close distance", function()
	local leap = { Kind = "Leap", Range = 105 }
	local blink = { Kind = "Blink", Range = 63 }
	expect.truthy(not Rules.npcShouldUseAbility(leap, 10, 0), "no leap when close")
	expect.truthy(Rules.npcShouldUseAbility(leap, 70, 0), "leap at range")
	expect.truthy(not Rules.npcShouldUseAbility(blink, 10, 0), "no blink when close")
	expect.truthy(Rules.npcShouldUseAbility(blink, 50, 0), "blink at range")
end)

test("Meteor in range, Summon only with no minions", function()
	expect.truthy(Rules.npcShouldUseAbility({ Kind = "Meteor", Range = 210 }, 150, 0), "meteor")
	expect.truthy(not Rules.npcShouldUseAbility({ Kind = "Meteor", Range = 210 }, 300, 0), "meteor out of range")
	local summon = { Kind = "Summon" }
	expect.truthy(Rules.npcShouldUseAbility(summon, 30, 0), "summon with none alive")
	expect.truthy(not Rules.npcShouldUseAbility(summon, 30, 2), "no summon with minions")
end)

test("unknown ability kinds are never used", function()
	expect.truthy(not Rules.npcShouldUseAbility({ Kind = "Nope" }, 10, 0), "unknown kind")
end)

testkit.group("NPC config")

test("the attacking dummy has what the AI and Combat need", function()
	local dummy = Config.Dev.AttackDummy
	for _, field in { "Health", "WalkSpeed", "Scale", "Damage", "Cooldown", "Reach", "Radius" } do
		expect.truthy(type(dummy[field]) == "number" and dummy[field] > 0, `AttackDummy.{field} must be a positive number`)
	end
	expect.truthy(type(dummy.Name) == "string" and dummy.Name ~= "", "AttackDummy.Name")
	expect.truthy(Config.Dev.NpcBossUserId <= 0, "the stand-in UserId must not be a real player's")
	expect.truthy(Config.Dev.NpcThink > 0, "NpcThink")
end)

test("the dummy's attack is in range where it stops walking", function()
	local d = Config.Dev.AttackDummy
	local attack = { Kind = "Melee", Reach = d.Reach, Radius = d.Radius }
	expect.truthy(Rules.npcInAttackRange(attack, Rules.npcStopDistance(attack, Config.Dev.NpcRangedStop)), "dummy can hit where it stops")
end)

testkit.group("dev Mythic crate")

local Items = game.load("Shared/SupplyDrops")

test("a random pick is always a Mythic weapon item", function()
	for _, roll in { 0, 0.34, 0.67, 0.999 } do
		local item = Rules.pickMythicItem(Items, nil, roll)
		expect.truthy(item ~= nil and item.Weapon ~= nil, `roll {roll} must give a Mythic`)
	end
end)

test("a named Mythic is found; other names and junk are refused", function()
	expect.equal(Rules.pickMythicItem(Items, "Void Cannon", 0).Weapon, "Void Cannon")
	expect.equal(Rules.pickMythicItem(Items, "Medkit", 0), nil)
	expect.equal(Rules.pickMythicItem(Items, 5, 0), nil)
	expect.equal(Rules.pickMythicItem(Items, {}, 0), nil)
end)
