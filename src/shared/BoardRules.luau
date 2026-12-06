-- Pure maths for the lobby boards (no services, no Instances), so the
-- tests can load it. Lobby boards (src/server/LobbyBoards.luau) call these.

local BoardRules = {}

-- 30 -> "0:30", 125 -> "2:05". Junk (nil, NaN, negative) shows "0:00".
function BoardRules.formatTime(seconds: any): string
	if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
		return "0:00"
	end
	local whole = math.floor(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

export type TimerInfo = {
	state: any, -- ReplicatedStorage "RoundState"
	timeLeft: any,
	voting: any, -- "ArenaVoting"
	arenaName: any,
	bossName: any,
}

export type TimerText = {
	Headline: string,
	Arena: string, -- "" = nothing to show
	Boss: string,
	Mode: string, -- "wait" | "vote" | "countdown" | "fight" | "over" (picks the panel colour)
}

local function textOrEmpty(value: any): string
	return if type(value) == "string" then value else ""
end

-- What the timer board says for the current round state.
function BoardRules.timerText(info: TimerInfo): TimerText
	local arena = textOrEmpty(info.arenaName)
	local boss = textOrEmpty(info.bossName)
	local arenaLine = if arena ~= "" then `Arena: {arena}` else ""
	local bossLine = if boss ~= "" then `Boss: {boss}` else ""
	local time = BoardRules.formatTime(info.timeLeft)

	if info.state == "Intermission" then
		if info.voting == true then
			return { Headline = "Voting", Arena = `Round starts in {time}`, Boss = "", Mode = "vote" }
		end
		return { Headline = `Next round in {time}`, Arena = arenaLine, Boss = "", Mode = "countdown" }
	elseif info.state == "Starting" then
		return { Headline = "Get ready!", Arena = arenaLine, Boss = bossLine, Mode = "fight" }
	elseif info.state == "Active" then
		return { Headline = "Round in progress", Arena = arenaLine, Boss = bossLine, Mode = "fight" }
	elseif info.state == "Ended" then
		return { Headline = "Round over", Arena = "", Boss = "", Mode = "over" }
	end
	return { Headline = "Waiting for players", Arena = "", Boss = "", Mode = "wait" }
end

export type Entry = { name: string, value: number }

-- The best `count` entries: highest value first, ties by name. Doesn't
-- change the list it's given. Entries with a bad value count as 0.
function BoardRules.topN(entries: { Entry }, count: number): { Entry }
	local copy = {}
	for _, entry in entries do
		local value = if type(entry.value) == "number" and entry.value == entry.value then entry.value else 0
		table.insert(copy, { name = tostring(entry.name), value = value })
	end
	table.sort(copy, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.name < b.name
	end)
	local result = {}
	for i = 1, math.min(count, #copy) do
		result[i] = copy[i]
	end
	return result
end

-- Total boss wins from the BossMastery table (boss id -> wins).
function BoardRules.totalBossWins(mastery: any): number
	if type(mastery) ~= "table" then
		return 0
	end
	local total = 0
	for _, wins in mastery do
		if type(wins) == "number" and wins == wins and wins > 0 then
			total += math.floor(wins)
		end
	end
	return total
end

return BoardRules
