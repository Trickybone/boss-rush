"""Authors the Brute's actions (Brute_Spawn, Brute_Idle) into animation/Brute.blend.

  blender -b --factory-startup --python tools/blender/author_brute.py

The poses below are written out by hand, key by key, like an animator's
thumbnails: every key says what the Brute's body is doing at that frame and
WHY. Blender's curves ease between them. To change the performance, edit the
numbers here and re-run, or open animation/Brute.blend and adjust the keys in
the Dope Sheet / Graph Editor and save.

Pose parameters are explained in r15_rig.py (BASE_POSE). 30 fps.

The Brute is a heavy, hunched bruiser: low wide stance, knees bent, torso
leaning into the world, arms hanging out from his sides like they weigh a ton.
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402
from r15_rig import BASE_POSE, pose  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RIG_FILE = os.path.join(REPO, "animation", "R15_Boss_Rig.blend")
OUT = os.path.join(REPO, "animation", "Brute.blend")

# ---------------------------------------------------------------------------
# The Brute's resting stance. Idle frame 1 and the LAST frame of Spawn are
# both exactly this, so Spawn flows straight into Idle with no pop.
# ---------------------------------------------------------------------------
STANCE = pose(
	BASE_POSE,
	hip=12, knee=26,  # knees bent: he stands low, ready to pounce
	stance=9,  # feet wide apart
	lean_lower=6, lean_upper=14,  # hunched forward 20 degrees in total
	head_pitch=2,  # chin slightly down, glaring from under the brow
	arm=(6, 24, 26, 10),  # arms hang away from his body, elbows soft, fists curled
)

# ---------------------------------------------------------------------------
# IDLE: a 96-frame (3.2 s) loop. One slow, heavy breath, a slow look to the
# left, and a flex of the right fist, then back to the start.
# The arms and head trail the chest by a few frames (follow-through), so the
# breath travels through his body instead of everything moving at once.
# ---------------------------------------------------------------------------
IDLE = [
	# f1: breath fully out. The loop's start AND end pose.
	(1, STANCE),
	# f37: chest has risen (he stands a little taller and straighter); the
	# arms are only part-way there because they lag behind the chest.
	(37, pose(STANCE, lean_upper=9.8, lean_lower=4.6, knee=24.6, head_pitch=0.5, arm=(7.5, 27, 26, 10))),
	# f42: arms catch up and lift slightly out (shoulders broadening at the top
	# of the breath); the chest holds at the top for a beat; head lifts last.
	(42, pose(STANCE, lean_upper=9.4, lean_lower=4.5, knee=24.2, head_pitch=-0.5, arm=(9.5, 30, 27, 11))),
	# f50: the breath starts to go out; he begins to turn his head left (a
	# slow, menacing scan) and his weight rolls onto his right foot.
	(50, pose(STANCE, lean_upper=11.5, lean_lower=5.4, knee=25.3, head_pitch=1, head_yaw=-5,
		sway=0.03, roll_lower=0.8, roll_upper=-0.5, arm=(8, 27, 27, 11))),
	# f58-70: scan held, and the right fist flexes (clench, then relax):
	# personality that says "restless, itching for a fight".
	(58, pose(STANCE, lean_upper=12.3, lean_lower=5.7, knee=25.7, head_pitch=1.5, head_yaw=-7,
		sway=0.05, roll_lower=1.2, roll_upper=-0.8, armR=(7.5, 26, 33, 22), armL=(7, 26, 27, 11))),
	(66, pose(STANCE, lean_upper=13.2, lean_lower=6.0, knee=26.0, head_pitch=1.5, head_yaw=-7,
		sway=0.05, roll_lower=1.2, roll_upper=-0.8, armR=(7, 25, 30, 16), armL=(6.5, 25, 26, 10))),
	# f84: breath fully out and slightly past rest: his shoulders drop and the
	# weight settles (the arms hang a touch heavier), head turned back.
	(84, pose(STANCE, lean_upper=15.2, lean_lower=6.5, knee=26.6, head_pitch=2.5, head_yaw=-2,
		sway=0.01, roll_lower=0.2, roll_upper=-0.1, arm=(5.3, 23.3, 25.5, 9.5))),
	# f97: identical to f1, so the loop is seamless.
	(97, STANCE),
]

# ---------------------------------------------------------------------------
# SPAWN: 96 frames (3.2 s). The Brute drops out of the sky, SLAMS into the
# ground, rises slowly, ROARS, then settles into the idle stance.
#   1-21   fall (fists together overhead, then arms come down for the slam)
#   21-28  IMPACT: deep crouch, fists to the ground, held for effect
#   28-50  slow, heavy rise
#   50-56  anticipation: he breathes in, then throws his chest out
#   56-72  ROAR, trembling
#   72-96  release and settle into STANCE
# ---------------------------------------------------------------------------
IN_AIR = dict(plant=False)

SPAWN = [
	# f1: high in the air, body straight like a dive, fists clasped overhead.
	(1, pose(STANCE, height=14, hip=6, knee=10, lean_lower=4, lean_upper=8, head_pitch=6,
		stance=3, arm=(170, 10, 25, 0), **IN_AIR)),
	# Falling: height follows 14 * (1 - (t/20)^2), so he speeds up as he drops.
	(9, pose(STANCE, height=11.76, hip=7, knee=12, lean_lower=4, lean_upper=9, head_pitch=7,
		stance=4, arm=(165, 12, 25, 0), **IN_AIR)),
	# f15: the arms start to come down and the body hunches for the hit
	# (anticipation of the slam).
	(15, pose(STANCE, height=7.14, hip=18, knee=36, lean_lower=8, lean_upper=18, head_pitch=10,
		stance=6, arm=(130, 18, 28, 0), **IN_AIR)),
	(19, pose(STANCE, height=2.66, hip=38, knee=66, lean_lower=14, lean_upper=30, head_pitch=14,
		stance=10, arm=(75, 26, 18, 0), **IN_AIR)),
	# f21: CONTACT. Feet land wide, knees buckle, fists reach the ground.
	(21, pose(STANCE, hip=62, knee=118, stance=14, lean_lower=18, lean_upper=40, head_pitch=18,
		arm=(30, 30, 10, 0))),
	# f23: deepest squash from the impact, then held (a freeze on the hit).
	(23, pose(STANCE, hip=68, knee=132, stance=16, lean_lower=19, lean_upper=44, head_pitch=20,
		arm=(34, 34, 8, 0))),
	(27, pose(STANCE, hip=67, knee=130, stance=16, lean_lower=19, lean_upper=43, head_pitch=19,
		arm=(33, 36, 8, 0))),
	# f40: starts to push himself up, torso leading, arms dragging behind.
	(40, pose(STANCE, hip=36, knee=70, stance=13, lean_lower=12, lean_upper=30, head_pitch=14,
		arm=(10, 36, 24, 6))),
	# f50: nearly upright, hunched; the anticipation before the roar (he
	# sucks in air: chest back, shoulders drawn in).
	(50, pose(STANCE, hip=20, knee=40, stance=12, lean_lower=8, lean_upper=24, head_pitch=10,
		arm=(8, 20, 34, 8))),
	# f56: ROAR. The chest bursts out, back arches, head thrown back, arms
	# flung wide with fists clenched.
	(56, pose(STANCE, hip=6, knee=12, stance=14, lean_lower=-2, lean_upper=-10, head_pitch=-28,
		arm=(20, 62, 55, 15))),
	# f62-66: the roar trembles (chest and arms shudder).
	(62, pose(STANCE, hip=6, knee=12, stance=14, lean_lower=-2, lean_upper=-8.5, head_pitch=-26,
		arm=(22, 60, 57, 16))),
	(66, pose(STANCE, hip=6, knee=12, stance=14, lean_lower=-2, lean_upper=-10.5, head_pitch=-29,
		arm=(19, 63, 54, 14))),
	# f72: the roar ends; chest drops, head comes back down.
	(72, pose(STANCE, hip=7, knee=14, stance=13, lean_lower=2, lean_upper=0, head_pitch=-10,
		arm=(14, 54, 46, 14))),
	# f84: settling: shoulders sink, arms drift back toward his sides.
	(84, pose(STANCE, hip=11, knee=25, stance=10, lean_lower=5, lean_upper=10, head_pitch=4,
		arm=(8, 34, 30, 11))),
	# f96: exactly the idle stance, so Idle takes over without a pop.
	(96, STANCE),
]


# ---------------------------------------------------------------------------
# COMBAT ACTIONS. Each has anticipation (the body dips or coils), windup (the
# peak of the pull-back), execution (the strike), follow-through (momentum
# carries on) and recovery (back to STANCE so Idle takes over). Every one
# ends in STANCE, and has a named marker at the moment that matters; the
# server's timing in src/shared/Bosses/Brute.luau decides where that is.
#
# Timing at 30 fps (marker time = (marker frame - 1) / 30):
#   Smash   impact f8   0.233 s  (the server hits on the click, with no WindUp)
#   Slam    impact f19  0.600 s  = Slam WindUp 0.6
#   Charge  DashStart f11 0.333 s ~ Charge WindUp 0.35; DashEnd f37 1.200 s = BusyTime 1.2
#   Leap    Impact f28  0.900 s  = Leap AirTime 0.9
#
# HumanoidRootPart is never keyed (Roblox ignores it): the body moves through
# LowerTorso. Leap and Charge add NO body travel or height of their own: the
# server's physics moves the boss; the animation only poses it.
# ---------------------------------------------------------------------------

# The crash pose shared by Slam and Leap: feet wide, knees buckled, fists down.
CRASH = pose(STANCE, hip=60, knee=112, stance=15, lean_lower=18, lean_upper=40, head_pitch=18, arm=(30, 30, 10, 0))
CRASH_DEEP = pose(STANCE, hip=66, knee=128, stance=17, lean_lower=19, lean_upper=44, head_pitch=20, arm=(26, 34, 8, 0))

# SMASH (basic attack): a two-fisted overhead hammer blow. 28 frames = 0.93 s,
# inside the 1.0 s Attack Cooldown, so it is finished before the next click.
SMASH = [
	(1, STANCE),
	# f3 ANTICIPATION: he sinks and his fists start to rise.
	(3, pose(STANCE, hip=20, knee=40, lean_lower=2, lean_upper=4, head_pitch=-2, stance=11, arm=(70, 28, 45, 10))),
	# f5-6 WINDUP: fists overhead, chest thrown back, a held beat at the top.
	(5, pose(STANCE, hip=12, knee=24, lean_lower=-2, lean_upper=-8, head_pitch=-14, stance=12, arm=(150, 22, 45, 12))),
	(6, pose(STANCE, hip=12, knee=24, lean_lower=-2, lean_upper=-10, head_pitch=-16, stance=12, arm=(156, 22, 45, 12))),
	# f8 EXECUTION / IMPACT: the whole body drops its weight into the blow.
	(8, pose(STANCE, hip=34, knee=62, lean_lower=14, lean_upper=34, head_pitch=14, stance=12, arm=(42, 18, 16, 0))),
	# f10 FOLLOW-THROUGH: momentum carries the fists past the target.
	(10, pose(STANCE, hip=38, knee=70, lean_lower=16, lean_upper=40, head_pitch=18, stance=12, arm=(54, 16, 12, 0))),
	(13, pose(STANCE, hip=34, knee=62, lean_lower=14, lean_upper=36, head_pitch=16, stance=12, arm=(46, 16, 12, 0))),
	# f20-28 RECOVERY: straightens up, arms drift back to his sides.
	(20, pose(STANCE, hip=18, knee=36, lean_lower=8, lean_upper=22, head_pitch=6, stance=10, arm=(20, 24, 30, 8))),
	(28, STANCE),
]

# SLAM (Q, heavy AoE): gathers, leaps up with fists overhead, drives them into
# the ground. Impact lands at 0.6 s = the Slam WindUp. 64 frames = 2.1 s.
SLAM = [
	(1, STANCE),
	# f6 ANTICIPATION: a deep gathering crouch, fists pulled back.
	(6, pose(STANCE, hip=50, knee=96, stance=14, lean_lower=14, lean_upper=24, head_pitch=14, arm=(-28, 32, 28, 8))),
	# f12 he springs up off the ground, arms rising.
	(12, pose(STANCE, hip=8, knee=14, stance=9, lean_lower=-2, lean_upper=-10, head_pitch=-14, height=0.5, arm=(120, 24, 40, 12))),
	# f16 WINDUP: stretched to full height, fists overhead, back arched.
	(16, pose(STANCE, hip=0, knee=4, stance=8, lean_lower=-4, lean_upper=-16, head_pitch=-22, height=0.7, arm=(172, 14, 22, 10))),
	# f19 EXECUTION / IMPACT: crashes down, fists into the ground.
	(19, CRASH),
	# f21-26 FOLLOW-THROUGH: the squash from the impact, held.
	(21, CRASH_DEEP),
	(26, pose(CRASH_DEEP, hip=65, knee=126, lean_upper=43)),
	(32, pose(CRASH_DEEP, hip=64, knee=124, lean_upper=42, arm=(30, 38, 8, 0))),
	# f44-64 RECOVERY: pulls himself up, shoulders last.
	(44, pose(STANCE, hip=36, knee=70, stance=13, lean_lower=12, lean_upper=30, head_pitch=14, arm=(12, 34, 22, 6))),
	(54, pose(STANCE, hip=18, knee=36, lean_lower=7, lean_upper=18, head_pitch=6, stance=10, arm=(8, 28, 28, 10))),
	(64, STANCE),
]

# CHARGE (E, dash): windup 0.35 s, then a sprint, then a skid to a stop.
# Frames 11-37 are the dash (0.85 s + the windup = BusyTime 1.2 s) and contain
# two full strides: the pose at f37 equals the one at f11, so those frames can
# be looped if the dash runs longer. 61 frames = 2.03 s.
DASH = pose(STANCE, stance=3, lean_lower=14, lean_upper=24, head_pitch=6)
STRIDE_A = pose(DASH, legR=(38, 22), legL=(-32, 50), twist_upper=-12, armR=(-40, 18, 75, 10), armL=(60, 18, 80, 10), height=0.2)
STRIDE_B = pose(DASH, legR=(6, 14), legL=(20, 95), armR=(5, 18, 70, 10), armL=(10, 18, 75, 10), height=0.45)
STRIDE_C = pose(DASH, legL=(38, 22), legR=(-32, 50), twist_upper=12, armL=(-40, 18, 75, 10), armR=(60, 18, 80, 10), height=0.2)
STRIDE_D = pose(DASH, legL=(6, 14), legR=(20, 95), armL=(5, 18, 70, 10), armR=(10, 18, 75, 10), height=0.45)

CHARGE = [
	(1, STANCE),
	# f4 ANTICIPATION: rocks back, head lowered like a bull, arms drawn back.
	(4, pose(STANCE, hip=30, knee=58, stance=13, lean_lower=2, lean_upper=2, head_pitch=14, arm=(-30, 40, 30, 10))),
	# f8 WINDUP: coiled low and forward, ready to explode.
	(8, pose(STANCE, hip=52, knee=94, stance=14, lean_lower=16, lean_upper=26, head_pitch=10, arm=(-52, 28, 30, 10))),
	# f11 EXECUTION: bursts into the first stride.
	(11, STRIDE_A),
	(17, STRIDE_B),
	(24, STRIDE_C),
	(30, STRIDE_D),
	(37, STRIDE_A),
	# f41-61 RECOVERY: skids to a stop, leaning back with arms out for
	# balance, then rocks forward and straightens.
	(41, pose(STANCE, legR=(40, 30), legL=(34, 38), stance=12, lean_lower=0, lean_upper=8, head_pitch=-2, arm=(46, 36, 24, 6))),
	(47, pose(STANCE, hip=28, knee=48, stance=13, lean_lower=2, lean_upper=14, head_pitch=6, arm=(24, 32, 30, 8))),
	(55, pose(STANCE, hip=17, knee=35, stance=10, lean_lower=5.5, lean_upper=15, head_pitch=4, arm=(9, 26, 27, 10))),
	(61, STANCE),
]

# LEAP (R): launch, tuck, unfold, crash. The server throws him in the air at
# frame 1 and he lands 0.9 s later, so the animation starts moving at once (a
# very short crouch) and the crash lands at f28 = 0.9 s. No body height is
# keyed: the physics provides the arc. 66 frames = 2.2 s.
LEAP = [
	(1, STANCE),
	# f3 ANTICIPATION: a deep spring-loading crouch, arms swept back.
	(3, pose(STANCE, hip=46, knee=92, stance=13, lean_lower=16, lean_upper=22, head_pitch=10, arm=(40, 30, 30, 10))),
	# f4 the spring: legs already driving, arms swinging up.
	(4, pose(STANCE, plant=False, hip=18, knee=40, stance=9, lean_lower=6, lean_upper=8, head_pitch=-2, arm=(100, 22, 28, 10))),
	# f5 EXECUTION (launch): legs snap straight, arms thrown up.
	(5, pose(STANCE, plant=False, hip=-6, knee=4, stance=5, lean_lower=-2, lean_upper=-6, head_pitch=-12, arm=(150, 14, 25, 8))),
	(10, pose(STANCE, plant=False, hip=40, knee=80, stance=6, lean_lower=10, lean_upper=18, head_pitch=6, arm=(130, 16, 60, 10))),
	# f14 apex: a tight tuck.
	(14, pose(STANCE, plant=False, hip=62, knee=118, stance=7, lean_lower=14, lean_upper=26, head_pitch=14, arm=(115, 18, 85, 12))),
	# f20-26 falling: unfolds, legs reach for the ground, fists back over his head.
	(20, pose(STANCE, plant=False, hip=36, knee=70, stance=8, lean_lower=10, lean_upper=20, head_pitch=8, arm=(140, 18, 50, 8))),
	(26, pose(STANCE, plant=False, hip=14, knee=22, stance=10, lean_lower=2, lean_upper=-4, head_pitch=-8, arm=(120, 14, 22, 8))),
	# f28 IMPACT: crash landing.
	(28, CRASH),
	# f30-38 FOLLOW-THROUGH: squash and hold.
	(30, CRASH_DEEP),
	(38, pose(CRASH_DEEP, hip=65, knee=126, lean_upper=43)),
	# f50-66 RECOVERY.
	(50, pose(STANCE, hip=36, knee=70, stance=13, lean_lower=12, lean_upper=30, head_pitch=14, arm=(12, 34, 22, 6))),
	(58, pose(STANCE, hip=18, knee=36, lean_lower=7, lean_upper=18, head_pitch=6, stance=10, arm=(8, 28, 28, 10))),
	(66, STANCE),
]

# HIT REACTION: a short flinch. The chest, head and arms do the work; the
# hips and legs simply hold the idle stance (they are keyed too: a clip that
# did not key them would still export rest-pose tracks for them, which would
# straighten his legs for a moment whenever he is hit). Marker "Hit" is the
# moment of the blow. 18 frames = 0.6 s.
HIT_REACT = [
	(1, STANCE),
	# f3 the blow: chest snaps up and back, head thrown back, arms flare.
	(3, pose(STANCE, lean_upper=2, head_pitch=-14, arm=(14, 40, 18, 2))),
	(6, pose(STANCE, lean_upper=1, head_pitch=-18, roll_upper=3, arm=(18, 44, 16, 0))),
	# f10 rebound: overshoots forward as he fights the push.
	(10, pose(STANCE, lean_upper=16.5, head_pitch=5, roll_upper=-1, arm=(3, 22, 28, 10))),
	(14, pose(STANCE, lean_upper=14.8, head_pitch=2.6, arm=(5.5, 24.5, 26.5, 10))),
	(18, STANCE),
]

# STAGGER: a heavy blow knocks him off balance; he reels, sways, shakes his
# head clear and plants his feet again. Marker "Hit" at the blow. 48 frames = 1.6 s.
STAGGER = [
	(1, STANCE),
	# f4 the blow: knees buckle, head snaps back.
	(4, pose(STANCE, hip=22, knee=44, stance=12, lean_lower=3, lean_upper=0, head_pitch=-18, arm=(22, 46, 22, 0))),
	# f9 thrown back, arms flailing.
	(9, pose(STANCE, hip=10, knee=22, stance=14, lean_lower=-6, lean_upper=-8, head_pitch=-12, roll_upper=7, twist_upper=8,
		armR=(60, 38, 22, 0), armL=(-18, 56, 36, 0))),
	# f15 lurches forward, head hanging.
	(15, pose(STANCE, hip=20, knee=40, stance=13, lean_lower=10, lean_upper=34, head_pitch=26, roll_upper=-8, twist_upper=-10,
		sway=-0.12, armR=(14, 30, 16, 0), armL=(30, 34, 14, 0))),
	# f21 and f27 he sways one way, then the other.
	(21, pose(STANCE, hip=14, knee=30, stance=12, lean_lower=2, lean_upper=14, head_pitch=8, roll_lower=-4, roll_upper=-10,
		twist_upper=12, sway=0.15, armR=(-8, 52, 34, 6), armL=(40, 36, 24, 0))),
	(27, pose(STANCE, hip=18, knee=38, stance=12, lean_lower=6, lean_upper=20, head_pitch=12, roll_lower=4, roll_upper=9,
		twist_upper=-12, sway=-0.12, armR=(26, 36, 28, 4), armL=(-10, 48, 30, 6))),
	# f32-38 shakes his head to clear it.
	(32, pose(STANCE, hip=14, knee=30, stance=11, lean_lower=6, lean_upper=18, head_pitch=6, head_yaw=18, arm=(9, 30, 28, 10))),
	(35, pose(STANCE, hip=14, knee=30, stance=11, lean_lower=6, lean_upper=18, head_pitch=6, head_yaw=-18, arm=(9, 30, 28, 10))),
	(38, pose(STANCE, hip=13, knee=28, stance=10, lean_lower=6, lean_upper=17, head_pitch=4, head_yaw=8, arm=(8, 28, 27, 10))),
	(42, pose(STANCE, hip=12.5, knee=27, stance=9.5, lean_lower=6, lean_upper=15, head_pitch=2.5, arm=(7, 25, 26, 10))),
	(48, STANCE),
]

# PHASE TRANSITION (enrage): he folds in, shakes with building rage, then
# erupts with a roar. Marker "Roar" at the eruption. 66 frames = 2.2 s.
PHASE = [
	(1, STANCE),
	# f6 ANTICIPATION: curls in, fists clenched against his chest, head down.
	(6, pose(STANCE, hip=24, knee=48, stance=11, lean_lower=10, lean_upper=26, head_pitch=22, arm=(34, 10, 70, 26))),
	# f9-16 WINDUP: the rage builds as a tremble.
	(9, pose(STANCE, hip=28, knee=56, stance=11, lean_lower=11, lean_upper=30, head_pitch=28, arm=(38, 8, 78, 30))),
	(12, pose(STANCE, hip=26, knee=52, stance=11, lean_lower=10, lean_upper=28, head_pitch=26, arm=(36, 9, 74, 28))),
	(16, pose(STANCE, hip=29, knee=58, stance=11, lean_lower=11, lean_upper=31, head_pitch=29, arm=(39, 8, 80, 31))),
	# f20 EXECUTION: explodes upright, back arched, head to the sky, arms flung wide.
	(20, pose(STANCE, hip=4, knee=8, stance=15, lean_lower=-4, lean_upper=-14, head_pitch=-34, height=0.25, arm=(40, 70, 60, 18))),
	# f26-44 FOLLOW-THROUGH: the roar shudders through his whole body.
	(26, pose(STANCE, hip=4, knee=9, stance=15, lean_lower=-4, lean_upper=-12, head_pitch=-31, height=0.15, arm=(38, 66, 62, 18))),
	(32, pose(STANCE, hip=4, knee=8, stance=15, lean_lower=-4, lean_upper=-15, head_pitch=-35, height=0.28, arm=(42, 72, 58, 18))),
	(38, pose(STANCE, hip=4, knee=9, stance=15, lean_lower=-4, lean_upper=-12.5, head_pitch=-32, height=0.18, arm=(39, 67, 61, 18))),
	(44, pose(STANCE, hip=4, knee=8, stance=15, lean_lower=-4, lean_upper=-14.5, head_pitch=-34, height=0.24, arm=(41, 71, 59, 18))),
	# f50-66 RECOVERY: the roar ends and the rage settles into his idle stance.
	(50, pose(STANCE, hip=9, knee=18, stance=13, lean_lower=2, lean_upper=2, head_pitch=-8, arm=(24, 52, 44, 16))),
	(58, pose(STANCE, hip=14, knee=30, stance=10, lean_lower=5.5, lean_upper=12, head_pitch=3, arm=(10, 32, 30, 12))),
	(66, STANCE),
]

# DEATH: the killing blow, a stagger, one knee then both give way, he kneels,
# slumps, topples face down and lies still. The last frames are a held pose
# (Roblox: stop the animation on its last frame). Marker "GroundHit" is the
# thud of the body landing. 96 frames = 3.2 s.
KNEEL = pose(STANCE, hip=4, knee=95, stance=7, lean_lower=6, lean_upper=24, head_pitch=26, foot_flat=0.0, foot_extra=-90, arm=(10, 16, 10, 0))
LYING = pose(
	STANCE, plant=False, height=-2.3, root_pitch=90, hip=-90, knee=2, stance=8, foot_flat=0.0,
	lean_lower=0, lean_upper=0, head_pitch=76, arm=(95, 12, 6, 0),
)
DEATH = [
	(1, STANCE),
	# f4 the killing blow.
	(4, pose(STANCE, hip=22, knee=44, stance=12, lean_lower=2, lean_upper=-2, head_pitch=-20, arm=(28, 50, 20, 0))),
	# f10 staggers upright, arms out.
	(10, pose(STANCE, hip=8, knee=18, stance=13, lean_lower=-6, lean_upper=-10, head_pitch=-10, arm=(40, 56, 26, 0))),
	# f18 one knee buckles.
	(18, pose(STANCE, legR=(22, 62), legL=(8, 26), stance=12, lean_lower=2, lean_upper=10, head_pitch=14, roll_upper=-6, arm=(14, 40, 26, 0))),
	# f22 falling onto his knees (held up a touch so his toes don't dig in while the feet swing round).
	(22, pose(STANCE, hip=7, knee=72, stance=8, lean_lower=4, lean_upper=18, head_pitch=18, roll_upper=-3, foot_flat=0.0, foot_extra=-50, height=0.45, arm=(12, 28, 22, 0))),
	# f26-36 down on both knees, arms hanging limp.
	(26, KNEEL),
	(36, pose(KNEEL, lean_upper=30, head_pitch=32, roll_upper=4, arm=(12, 14, 8, 0))),
	# f46 slumps forward.
	(46, pose(KNEEL, lean_lower=14, lean_upper=34, head_pitch=34, arm=(30, 12, 6, 0))),
	# f54-64 topples forward, face first.
	(54, pose(KNEEL, plant=False, height=-1.25, root_pitch=18, lean_lower=14, lean_upper=30, head_pitch=34, arm=(46, 12, 6, 0))),
	(60, pose(KNEEL, plant=False, height=-0.68, root_pitch=52, lean_lower=2, lean_upper=14, hip=-40, knee=20, foot_extra=-40, head_pitch=48, arm=(70, 12, 6, 0))),
	# f67 GROUND HIT, a little bounce, then still.
	(67, LYING),
	(70, pose(LYING, height=-2.15, head_pitch=70)),
	(78, LYING),
	(96, LYING),
]


def main():
	bpy.ops.wm.open_mainfile(filepath=RIG_FILE)
	scene = bpy.context.scene
	scene.name = "Brute"
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	rig.hide_select = False

	# The preview body is Brute-red so the file is recognisable.
	for material in bpy.data.materials:
		if material.name.startswith("Proxy_"):
			material.diffuse_color = (0.78, 0.16, 0.16, 1.0)

	def make(name, keys, **options):
		return r15_rig.author_action(rig, name, keys, boss="Brute", **options)

	made = [
		make("Brute_Idle", IDLE, loop=True,
			description="Looping idle: slow heavy breath, slow look left, right fist flex."),
		make("Brute_Spawn", SPAWN, ends_in_idle=True, markers=[(21, "Impact"), (56, "Roar")],
			description="Falls from the sky, slams into the ground, rises, roars, settles into Brute_Idle."),
		make("Brute_Smash", SMASH, ends_in_idle=True, markers=[(8, "Impact")],
			description="Basic attack: two-fisted overhead hammer blow."),
		make("Brute_Slam", SLAM, ends_in_idle=True, markers=[(19, "Impact")],
			description="Q, heavy AoE: leaps and drives both fists into the ground. Impact = Slam WindUp."),
		make("Brute_Charge", CHARGE, ends_in_idle=True, markers=[(11, "DashStart"), (37, "DashEnd")],
			description="E, dash: coil, sprint (frames 11-37 are two strides, loopable), skid to a stop."),
		make("Brute_Leap", LEAP, ends_in_idle=True, markers=[(5, "Launch"), (28, "Impact")],
			description="R: spring, tuck, unfold, crash landing. Impact = Leap AirTime."),
		make("Brute_HitReact", HIT_REACT, ends_in_idle=True, holds_idle_stance=True, markers=[(3, "Hit")],
			description="Short flinch: chest, head and arms react, legs hold the idle stance."),
		make("Brute_Stagger", STAGGER, ends_in_idle=True, markers=[(4, "Hit")],
			description="Knocked off balance: reels, sways, shakes his head clear."),
		make("Brute_PhaseTransition", PHASE, ends_in_idle=True, markers=[(20, "Roar")],
			description="Enrage: folds in, trembles, erupts in a roar."),
		make("Brute_Death", DEATH, markers=[(67, "GroundHit")],
			description="Killing blow, kneels, topples face down, lies still (hold the last frame)."),
	]
	idle, spawn = made[0], made[1]
	scene.frame_start, scene.frame_end = 1, 96
	r15_rig.assign_action(rig, spawn)  # leave Spawn showing when the file opens
	scene.frame_set(1)

	bpy.ops.wm.save_as_mainfile(filepath=OUT)
	print(f"BRUTE_SAVED {OUT} actions={[a.name for a in made]}")


main()
