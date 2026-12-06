-- Dev mode access: the live-game dev list must hold only real user ids.

local game = require("./lib/game")
local testkit = require("./lib/testkit")

local test, expect = testkit.test, testkit.expect
local Config = game.load("Shared/Config")

testkit.group("dev access")

test("Dev.UserIds holds only positive whole numbers", function()
	for _, id in Config.Dev.UserIds do
		expect.truthy(type(id) == "number" and id > 0 and id == math.floor(id), `bad dev id {id}`)
	end
end)

test("the NPC boss stand-in id is never a dev", function()
	expect.truthy(table.find(Config.Dev.UserIds, Config.Dev.NpcBossUserId) == nil, "stand-in id listed")
end)

test("the owner is the only dev listed", function()
	expect.equal(#Config.Dev.UserIds, 1)
	expect.equal(Config.Dev.UserIds[1], 42028946)
end)
