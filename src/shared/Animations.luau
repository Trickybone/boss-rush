-- Tuning and animation ids for the client animation layer
-- (src/client/Animations.luau). Data only.
--
-- Animation ids: an empty "" means "use Roblox's default animation", which
-- is read at runtime from the character's own `Animate` script. To use a
-- custom animation later, upload it and paste its id here, for example
-- Id = "rbxassetid://123456789". No code needs to change.

local Animations = {
	Tracks = {
		-- Rate: how fast this animation fades in and out (higher = quicker).
		idle = { Id = "", Rate = 6 },
		walk = { Id = "", Rate = 10 },
		run = { Id = "", Rate = 8 },
		jump = { Id = "", Rate = 18 },
		fall = { Id = "", Rate = 8 },
	},

	-- Walk/run animations play at (speed / ReferenceSpeed). Roblox's default
	-- walk animation looks right at 16 studs per second.
	ReferenceSpeed = 16,
	MinPlaySpeed = 0.4, -- never slower than this multiple (no moonwalking at a crawl)
	MaxPlaySpeed = 2, -- never faster than this multiple

	-- The run animation fades in between these speeds (sprinting forces it).
	RunFromSpeed = 24,
	RunToSpeed = 28,

	-- A walking-speed ramp: below this speed the character counts as standing.
	MoveThreshold = 0.5,

	-- Falling for less than this long (walking off a kerb) doesn't play the
	-- fall animation, so it doesn't flicker.
	FallDelay = 0.12,

	-- How quickly things blend (higher = snappier):
	FadeRate = 14, -- moving between idle / walk / run when no per-track rate applies
	LeanRate = 9, -- leaning into movement
	FacingRate = 22, -- turning the body toward the camera in combat stance
	LegRate = 14, -- turning the legs while strafing

	-- Procedural lean, in degrees.
	Lean = {
		Forward = 5, -- tilt forward at full walking speed
		Sprint = 12, -- tilt forward while sprinting
		Side = 4, -- tilt into a sideways move
	},

	-- Landing recovery: a quick bow and dip. Falls slower than MinSpeed
	-- (studs per second) do nothing; LandingFullSpeed is the biggest dip.
	LandingMinSpeed = 18,
	LandingFullSpeed = 90,
	Landing = {
		Bow = 22, -- degrees the upper body folds forward at full impact
		Dip = 0.35, -- studs the hips drop at full impact
		Spring = 70, -- how stiff the recovery is
		Damping = 11, -- how fast it settles (higher = less bounce)
		Impulse = 10, -- how hard a full-size landing kicks the spring
	},

	-- Combat stance: how long after a server push (knockback, charge, leap)
	-- the character is left alone, at least.
	LaunchSettle = 0.35,
}

return Animations
