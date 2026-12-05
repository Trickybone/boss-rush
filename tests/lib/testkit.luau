-- A very small test framework: `test` runs one check, `expect` helpers
-- raise a readable error when something is wrong.

local testkit = {}

export type Result = { name: string, ok: boolean, err: string? }

local results: { Result } = {}
local currentGroup = ""

-- Names the group the next tests belong to (shown in the output).
function testkit.group(name: string)
	currentGroup = name
end

-- Runs one test. A test fails if it raises an error.
function testkit.test(name: string, fn: () -> ())
	local fullName = if currentGroup ~= "" then `{currentGroup} > {name}` else name
	local ok, err = xpcall(fn, function(message)
		return tostring(message)
	end)
	table.insert(results, { name = fullName, ok = ok, err = if ok then nil else err })
end

function testkit.results(): { Result }
	return results
end

local function show(value: any): string
	if type(value) == "string" then
		return `"{value}"`
	end
	return tostring(value)
end

-- Deep equality for plain tables (good enough for game data).
local function same(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local expect = {}
testkit.expect = expect

-- actual == expected (tables are compared field by field).
function expect.equal(actual: any, expected: any, what: string?)
	if not same(actual, expected) then
		error(`{what or "value"}: expected {show(expected)}, got {show(actual)}`, 2)
	end
end

function expect.truthy(value: any, what: string?)
	if not value then
		error(`{what or "value"}: expected true, got {show(value)}`, 2)
	end
end

function expect.falsy(value: any, what: string?)
	if value then
		error(`{what or "value"}: expected false, got {show(value)}`, 2)
	end
end

-- A number greater than zero.
function expect.positive(value: any, what: string?)
	if type(value) ~= "number" or not (value > 0) then
		error(`{what or "value"}: expected a number above 0, got {show(value)}`, 2)
	end
end

-- value is of this type (typeof, so "Vector3" and "Color3" work too).
function expect.type(value: any, typeName: string, what: string?)
	if typeof(value) ~= typeName then
		error(`{what or "value"}: expected a {typeName}, got {typeof(value)} {show(value)}`, 2)
	end
end

return testkit
