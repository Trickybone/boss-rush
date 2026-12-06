-- Menu pads: glowing flat parts in the lobby (Pad_Weapons = the shop, Pad_Gadgets,
-- Pad_Cosmetics, Pad_Profile, Pad_Daily). Stand on one and the matching
-- screen opens, the same as clicking its tile. The owner places the parts
-- in Studio; if there are none this does nothing. Nothing is sent to the
-- server: opening a screen only changes what this player sees.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MenuRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MenuRules"))
local MenuActions = require(script.Parent.MenuActions)

local player = Players.LocalPlayer

local MenuPads = {}

-- Every pad part in the Lobby model (it may be nested in folders).
local function findPads(): { BasePart }
	local pads = {}
	local lobby = workspace:FindFirstChild("Lobby")
	if not lobby then
		return pads
	end
	for _, item in lobby:GetDescendants() do
		if item:IsA("BasePart") and MenuRules.screenForPad(item.Name) then
			table.insert(pads, item)
		end
	end
	return pads
end

function MenuPads.start()
	local pads = findPads()
	local lastOpen: number? = nil
	-- A pad opens once when you step on it; you must step off (or wait out
	-- the cooldown and step back on) for it to open again.
	local standingOn: BasePart? = nil
	local sinceScan = 0

	RunService.Heartbeat:Connect(function(dt)
		-- The lobby may be built after we start, so look again now and then.
		sinceScan += dt
		if sinceScan > 5 then
			sinceScan = 0
			pads = findPads()
		end

		-- Pads are for the lobby; the tiles are hidden in a fight too.
		local team = player.Team and player.Team.Name
		if not MenuRules.tilesVisible(ReplicatedStorage:GetAttribute("RoundState"), team, false) then
			standingOn = nil
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			standingOn = nil
			return
		end

		local found: BasePart? = nil
		for _, pad in pads do
			if pad.Parent and MenuRules.onPad(pad.CFrame:PointToObjectSpace(root.Position), pad.Size) then
				found = pad
				break
			end
		end

		if found ~= standingOn then
			standingOn = found
			if found and MenuRules.padReady(os.clock(), lastOpen) then
				local screen = MenuRules.screenForPad(found.Name)
				if screen and MenuActions.open(screen) then
					lastOpen = os.clock()
				end
			end
		end
	end)
end

return MenuPads
