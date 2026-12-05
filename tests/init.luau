-- Runs every *.spec.luau file in this folder and prints the results.
-- Run from the repo folder:   lune run tests
-- Exits with code 1 if any test fails, so scripts and agents can tell.

local fs = require("@lune/fs")
local process = require("@lune/process")
local testkit = require("@self/lib/testkit")

local specs = {}
for _, entry in fs.readDir("tests") do
	local name = string.match(entry, "^(.+)%.spec%.luau$")
	if name then
		table.insert(specs, name)
	end
end
table.sort(specs)

-- A spec file that crashes while loading (e.g. a syntax error in the game
-- file it tests) counts as one failed test.
for _, name in specs do
	testkit.group(name)
	local ok, err = pcall(require, `@self/{name}.spec`)
	if not ok then
		testkit.test("(file failed to load)", function()
			error(err, 0)
		end)
	end
end

local passed, failed = 0, 0
for _, result in testkit.results() do
	if result.ok then
		passed += 1
	else
		failed += 1
		print(`FAIL  {result.name}\n      {result.err}`)
	end
end

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	print("TESTS FAILED")
	process.exit(1)
end
print("ALL TESTS PASSED")
