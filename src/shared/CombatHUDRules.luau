-- Pure maths for the Combat HUD (src/client/UI/CombatHUD.luau): number and
-- time formatting, bar fractions and the HUD's size on screen. No Instances
-- or services, so tests/combathud.spec.luau can run it outside Roblox.

local CombatHUDRules = {}

-- The screen size the HUD was designed at. Everything in CombatHUD is
-- drawn in pixels for this size, then shrunk or grown with a UIScale.
CombatHUDRules.ReferenceWidth = 1600
CombatHUDRules.ReferenceHeight = 900

-- Smallest and largest UIScale. Below 0.65 the small labels become
-- unreadable on a phone; above 1.6 the HUD covers too much of a 4K screen.
CombatHUDRules.MinScale = 0.65
CombatHUDRules.MaxScale = 1.6

-- Returns `value` if it is a real, finite number, otherwise `default`.
-- Guards against nil, strings, NaN (NaN ~= NaN) and infinity.
function CombatHUDRules.safeNumber(value: any, default: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return default
	end
	return value
end

-- How full a bar is, from 0 to 1. A max of 0 (or less) gives 0 instead of
-- dividing by zero.
function CombatHUDRules.fraction(current: any, max: any): number
	local c = CombatHUDRules.safeNumber(current, 0)
	local m = CombatHUDRules.safeNumber(max, 0)
	if m <= 0 then
		return 0
	end
	return math.clamp(c / m, 0, 1)
end

-- A whole number with commas every three digits: 3100 -> "3,100".
-- Decimals are rounded; bad values show as "0".
function CombatHUDRules.formatNumber(value: any): string
	local n = math.floor(CombatHUDRules.safeNumber(value, 0) + 0.5)
	local negative = n < 0
	local digits = tostring(math.abs(n))
	-- Insert a comma before every group of three digits, from the right.
	local out = ""
	while #digits > 3 do
		out = "," .. string.sub(digits, -3) .. out
		digits = string.sub(digits, 1, -4)
	end
	out = digits .. out
	return if negative then "-" .. out else out
end

-- Seconds as minutes:seconds, e.g. 192 -> "3:12". Rounds up, so "0:00"
-- only shows when the time is really over. Never negative.
function CombatHUDRules.formatTime(seconds: any): string
	local total = math.max(0, math.ceil(CombatHUDRules.safeNumber(seconds, 0)))
	return string.format("%d:%02d", total // 60, total % 60)
end

-- The number shown on a slot that is recharging: whole seconds, rounded
-- up so it never shows "0" while still waiting. "" means ready.
function CombatHUDRules.cooldownText(seconds: any): string
	local s = CombatHUDRules.safeNumber(seconds, 0)
	if s <= 0 then
		return ""
	end
	return tostring(math.ceil(s))
end

-- Where the thin gold phase lines go on the boss bar, as fractions of its
-- width: 2 phases -> { 0.5 }, 3 phases -> { 1/3, 2/3 }. 1 phase -> none.
function CombatHUDRules.phaseTicks(maxPhase: any): { number }
	local count = math.floor(CombatHUDRules.safeNumber(maxPhase, 1))
	local ticks = {}
	-- Cap it: a silly number of phases shouldn't make hundreds of lines.
	count = math.clamp(count, 1, 10)
	for i = 1, count - 1 do
		table.insert(ticks, i / count)
	end
	return ticks
end

-- Spreads letters apart for the "tracked" look of the titles (Roblox text
-- has no letter-spacing setting), by putting a thin space between them.
-- `gap` is how many thin spaces (default 1).
function CombatHUDRules.track(text: string, gap: number?): string
	local space = string.rep("\u{2009}", gap or 1)
	local letters = {}
	for _, code in utf8.codes(text) do
		table.insert(letters, utf8.char(code))
	end
	return table.concat(letters, space)
end

-- The UIScale for a screen of this size: 1 at 1600x900, following
-- whichever side is tighter, kept between MinScale and MaxScale.
function CombatHUDRules.hudScale(width: any, height: any): number
	local w = CombatHUDRules.safeNumber(width, CombatHUDRules.ReferenceWidth)
	local h = CombatHUDRules.safeNumber(height, CombatHUDRules.ReferenceHeight)
	if w <= 0 or h <= 0 then
		return 1
	end
	local scale = math.min(w / CombatHUDRules.ReferenceWidth, h / CombatHUDRules.ReferenceHeight)
	return math.clamp(scale, CombatHUDRules.MinScale, CombatHUDRules.MaxScale)
end

return CombatHUDRules
