-- Callouts: fighters hold Q to pick a quick message ("Heal me!", "Boss
-- here!"...). The client sends only the message's number; the server
-- checks it, rate-limits it, and shows the text to the sender's team
-- only. Messages are fixed (Shared/Callouts.luau), never typed text, so
-- there's nothing to filter.
--
-- Remotes.Callout: client -> server (index)
--                  server -> teammates (sender name, index, ping position or nil)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local CalloutList = require(Shared.Callouts)
local Combat = require(script.Parent.Combat)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Callouts = {}

local lastSent: { [Player]: number } = {}

local function onCallout(player: Player, choice: unknown)
	if not Rules.isValidCallout(choice, #CalloutList) then
		return
	end
	-- Only fighters in a running round (the boss uses Q for an ability).
	if not (Combat.enabled and player.Team and player.Team.Name == "Players") then
		return
	end
	local _, _, root = Combat.aliveCharacter(player)
	if not root then
		return
	end
	if not Rules.throttle(lastSent, player, os.clock(), Config.Rounds.CalloutCooldown) then
		return -- too fast
	end
	local index = choice :: number
	-- The ping marker goes where the server sees the sender, not where the
	-- client says.
	local position = if CalloutList[index].Ping then root.Position else nil
	for _, teammate in player.Team:GetPlayers() do
		Remotes.Callout:FireClient(teammate, player.DisplayName, index, position)
	end
end

function Callouts.start()
	Remotes.Callout.OnServerEvent:Connect(onCallout)
	Players.PlayerRemoving:Connect(function(player)
		lastSent[player] = nil
	end)
end

return Callouts
