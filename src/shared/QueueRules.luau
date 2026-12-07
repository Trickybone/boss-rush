-- Queue Box rules (pure maths, no Roblox services, so the tests can load it).
-- The server's Queue.luau and the client's QueueBoard.luau both use it.

local QueueRules = {}

-- Is a point (already in the zone's own space, centre = 0,0,0) inside a
-- box of this size? Anything that isn't a finite number is "outside".
function QueueRules.insideLocal(lx: number, ly: number, lz: number, sx: number, sy: number, sz: number): boolean
	local values = { lx, ly, lz, sx, sy, sz }
	for _, v in values do
		if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	return math.abs(lx) <= sx / 2 and math.abs(ly) <= sy / 2 and math.abs(lz) <= sz / 2
end

-- Who gets to play: the people standing in the box, first come first
-- served, at most `max` of them. Each entry is { since = <time they stepped
-- in>, order = <tie-break number>, ... }. Returns a new list of the chosen
-- entries (the same tables), earliest first.
function QueueRules.choose(entries: { any }, max: number): { any }
	local sorted = table.clone(entries)
	table.sort(sorted, function(a, b)
		if a.since ~= b.since then
			return a.since < b.since
		end
		return a.order < b.order
	end)
	local chosen = {}
	for i = 1, math.min(#sorted, math.max(0, math.floor(max))) do
		chosen[i] = sorted[i]
	end
	return chosen
end

-- Fewest queued players needed to start a round. In Studio it is 1, so one
-- tester can try the box alone.
function QueueRules.minPlayers(configMin: number, isStudio: boolean): number
	if isStudio then
		return 1
	end
	return math.max(1, math.floor(configMin))
end

-- The small message the board shows the local player.
-- queued: are they in the queue; inBox: are they standing in the box
-- (they can be in the box but over the limit); count/max: the queue size.
function QueueRules.message(queued: boolean, inBox: boolean, count: number, max: number): string
	if queued then
		return "You are in the queue"
	elseif inBox and count >= max then
		return "The queue is full, wait for the next round"
	end
	return "Step into the Queue Box to play"
end

-- The line under the player count.
-- state: the RoundState attribute. needed: players needed to start.
function QueueRules.statusLine(state: string, timeLeft: number, count: number, needed: number): string
	if state == "Intermission" then
		return `Match starts in: {timeLeft}s`
	elseif state == "Starting" or state == "Active" then
		return "Round in progress"
	elseif state == "Ended" then
		return "Round over"
	end
	return `Waiting for {math.max(0, needed - count)} more`
end

return QueueRules
