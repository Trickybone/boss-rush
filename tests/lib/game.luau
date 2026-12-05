-- Loads the game's real source files outside Roblox.
--
-- The game's modules find each other through Instances
-- (`script.Parent.Config`, `ReplicatedStorage.Shared.Weapons`). Here we
-- fake just enough of that: each folder in src/ acts like a Folder and
-- each .luau file like a ModuleScript. Roblox data types (Vector3, Color3)
-- come from Lune's roblox library.
--
-- Only pure modules can be loaded this way. A module that uses services
-- like Players or DataStoreService will fail with a clear message: move the
-- logic you want to test into a pure module (see src/shared/Rules.luau).

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local game = {}

-- Paths are relative to the repo folder (run the tests from there).
local SRC = "src"

type Node = {
	Name: string,
	path: string, -- folder path, or file path for a module
	isModule: boolean,
	parent: Node?,
	virtualChildren: { [string]: Node }?,
}

-- Every file and folder in src/, read once now. Lune can't read files
-- inside a metamethod (like __index below), so we look things up here.
local isFile: { [string]: boolean } = {}
local isDir: { [string]: boolean } = {}
local entries: { [string]: { string } } = {}
local function scan(dir: string)
	isDir[dir] = true
	entries[dir] = fs.readDir(dir)
	for _, entry in entries[dir] do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			scan(path)
		else
			isFile[path] = true
		end
	end
end
scan(SRC)

local nodeMeta = {}
local cache: { [string]: any } = {}
local fakeGame

local function makeNode(name: string, path: string, isModule: boolean, parent: Node?): Node
	local node = { Name = name, path = path, isModule = isModule, parent = parent }
	return setmetatable(node, nodeMeta) :: any
end

-- Finds a child the way Roblox would see it after Rojo syncs the folder.
local function findChild(node: Node, name: string): Node?
	if node.virtualChildren then
		return node.virtualChildren[name]
	end
	if node.isModule then
		return nil -- our modules never have children
	end
	local file = `{node.path}/{name}.luau`
	if isFile[file] then
		return makeNode(name, file, true, node)
	end
	local dir = `{node.path}/{name}`
	if isDir[dir] then
		return makeNode(name, dir, false, node)
	end
	return nil
end

local methods = {}

function methods.FindFirstChild(node: Node, name: string): Node?
	return findChild(node, name)
end

function methods.WaitForChild(node: Node, name: string): Node
	local child = findChild(node, name)
	if not child then
		error(`{node.path} has no child named "{name}"`, 2)
	end
	return child
end

-- ModuleScripts only (skips init.*.luau scripts), sorted by name.
function methods.GetChildren(node: Node): { Node }
	local children = {}
	if node.virtualChildren then
		for _, child in node.virtualChildren do
			table.insert(children, child)
		end
	elseif not node.isModule then
		for _, entry in entries[node.path] or {} do
			local name = string.match(entry, "^(.-)%.luau$")
			if name and not string.find(name, "%.") and name ~= "init" then
				table.insert(children, makeNode(name, `{node.path}/{entry}`, true, node))
			elseif isDir[`{node.path}/{entry}`] then
				table.insert(children, makeNode(entry, `{node.path}/{entry}`, false, node))
			end
		end
	end
	table.sort(children, function(a, b)
		return a.Name < b.Name
	end)
	return children
end

function methods.IsA(node: Node, className: string): boolean
	if node.isModule then
		return className == "ModuleScript" or className == "LuaSourceContainer" or className == "Instance"
	end
	return className == "Folder" or className == "Instance"
end

nodeMeta.__index = function(node: Node, key: string)
	if key == "parent" or key == "virtualChildren" then
		return nil -- internal fields that weren't set
	elseif key == "Parent" then
		return node.parent
	elseif key == "ClassName" then
		return if node.isModule then "ModuleScript" else "Folder"
	elseif methods[key] then
		return methods[key]
	end
	local child = findChild(node, key)
	if child == nil then
		error(`{key} is not a valid member of {node.path}`, 2)
	end
	return child
end
nodeMeta.__tostring = function(node: Node)
	return node.Name
end

-- require() for the fake Instances: loads the file with `script`, `game`
-- and Roblox data types set up, once per file (like Roblox does).
local function requireNode(node: any): any
	if type(node) == "string" then
		return require(node) -- e.g. "@lune/fs"
	end
	if getmetatable(node) ~= nodeMeta or not node.isModule then
		error(`require() needs a ModuleScript, got {tostring(node)}`, 2)
	end
	local path = node.path
	if cache[path] == nil then
		local source = fs.readFile(path)
		local chunk = luau.load(source, {
			debugName = path,
			environment = {
				script = node,
				game = fakeGame,
				require = requireNode,
				Vector3 = roblox.Vector3,
				Vector2 = roblox.Vector2,
				Color3 = roblox.Color3,
				CFrame = roblox.CFrame,
				UDim2 = roblox.UDim2,
				NumberRange = roblox.NumberRange,
				Enum = roblox.Enum,
			},
		})
		cache[path] = chunk()
	end
	return cache[path]
end

-- ReplicatedStorage holds Shared, like default.project.json says.
local replicatedStorage = makeNode("ReplicatedStorage", "ReplicatedStorage", false, nil)
replicatedStorage.virtualChildren = {
	Shared = makeNode("Shared", `{SRC}/shared`, false, replicatedStorage),
}

fakeGame = {
	GetService = function(_, name: string)
		if name == "ReplicatedStorage" then
			return replicatedStorage
		end
		error(`Tests can't use {name}. Move the logic you're testing into a pure module (no services).`, 2)
	end,
}

-- The game's ReplicatedStorage.Shared folder.
game.Shared = replicatedStorage.virtualChildren.Shared

-- Loads a module by its path in the game, e.g. game.load("Shared/Rules").
function game.load(path: string): any
	local node: any = replicatedStorage
	for part in string.gmatch(path, "[^/]+") do
		node = node:WaitForChild(part)
	end
	return requireNode(node)
end

-- Loads every ModuleScript in a folder, as { [name] = module }.
function game.loadFolder(path: string): { [string]: any }
	local folder: any = replicatedStorage
	for part in string.gmatch(path, "[^/]+") do
		folder = folder:WaitForChild(part)
	end
	local modules = {}
	for _, child in folder:GetChildren() do
		if child.isModule then
			modules[child.Name] = requireNode(child)
		end
	end
	return modules
end

-- Reads a source file as text, e.g. to find the ability Kinds a script
-- handles without running it.
function game.readSource(path: string): string
	return fs.readFile(`{SRC}/{path}`)
end

return game
