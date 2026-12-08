"""Authors the Summoner's actions into animation/Summoner.blend.

  blender -b --factory-startup --python tools/blender/author_summoner.py

Same method as author_brute.py / author_warlock.py: hand-written key tables, one
pose per key, every key says what the body is doing and why. Pose parameters
are explained in r15_rig.py (BASE_POSE). 30 fps. The shared rig is used unchanged.

The Summoner is a strategic battlefield controller: calm, upright and a little
theatrical. He never swings or lunges; he DIRECTS. One hand is always raised as
if conducting, his head scans the field, his weight rests on one leg. Where the
Warlock is heavy and dark, the Summoner is precise and economical, and his
gestures are done with the hands and forearms first, the body second.

Character motion only: no particles, circles or portals. The markers (Appear,
Summon, Command, Release, Impact, Arrive...) are where effects attach later.

Ability mapping (src/shared/Bosses/Summoner.luau):
  Raise     (Q, Summon, WindUp 0.8)  -> Summoner_Summon      Summon marker at 0.8 s
  Soul Bolt (click, Projectile)      -> Summoner_Attack      Release early (fires on click)
  Repel     (R, Slam, WindUp 0.6)    -> Summoner_Repel       Impact at 0.6 s (a push, not a summon)
  Shadowstep(E, Blink, instant)      -> Summoner_Shadowstep  Arrive at frame 1
  "command minions" has NO ability -> Summoner_Command, a gesture only
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402
from r15_rig import BASE_POSE, pose  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RIG_FILE = os.path.join(REPO, "animation", "R15_Boss_Rig.blend")
OUT = os.path.join(REPO, "animation", "Summoner.blend")

# ---------------------------------------------------------------------------
# The resting stance: upright, feet a little apart, the right hand held out in
# front palm-down (conducting), the left forearm folded across the belly.
# Idle f1 and the LAST frame of every action that ends in Idle are this.
# ---------------------------------------------------------------------------
STANCE = pose(
	BASE_POSE,
	hip=4, knee=8,
	stance=4,
	lean_lower=1, lean_upper=2,
	head_pitch=3,
	armR=(34, 12, 48, 16),
	armL=(12, 12, 84, 14),
)

# ---------------------------------------------------------------------------
# IDLE: 108 frames (3.6 s), a loop. He surveys the field: the head scans slowly
# to one side and the other, and the raised right hand taps out a beat with its
# fingers as if directing unseen units. The left hand lags the breath.
# ---------------------------------------------------------------------------
IDLE = [
	(1, STANCE),
	# f24: breath in; the head begins to scan to the right.
	(24, pose(STANCE, lean_upper=1.2, head_pitch=2.5, head_yaw=10, twist_upper=2, armL=(12, 12, 85, 14))),
	# f36: the right hand lifts and the fingers curl (a silent order).
	(36, pose(STANCE, lean_upper=1.4, head_pitch=2, head_yaw=14, twist_upper=3, armR=(40, 12, 50, 30), armL=(12, 12, 85, 14))),
	# f46: the hand relaxes; the scan returns.
	(46, pose(STANCE, lean_upper=1.8, head_pitch=3, head_yaw=6, twist_upper=1, armR=(36, 12, 49, 20), armL=(12, 12, 84, 14))),
	# f66: now he looks the other way, the left hand giving a small flick.
	(66, pose(STANCE, lean_upper=2, head_pitch=3.5, head_yaw=-12, twist_upper=-2, armR=(33, 12, 47, 16), armL=(16, 12, 76, 26))),
	# f84: breath out, shoulders sink a touch.
	(84, pose(STANCE, lean_upper=3, lean_lower=1.5, head_pitch=4, head_yaw=-4, armR=(32, 11, 46, 15), armL=(11, 12, 84, 14))),
	# f109: identical to f1, so the loop is seamless.
	(109, STANCE),
]

# ---------------------------------------------------------------------------
# SPAWN: 90 frames (3 s). He is already crouched, one hand on the ground, head
# down (Appear at f8: where a smoke or portal effect clears). He rises slowly,
# unhurried, then sweeps his right arm out over the field in a long survey
# (Rise at f50), and settles into the idle stance.
# ---------------------------------------------------------------------------
CROUCH = pose(
	STANCE, hip=60, knee=112, stance=6, lean_lower=14, lean_upper=34, head_pitch=24,
	armR=(34, 14, 10, 0), armL=(40, 16, 30, 0),
)
SPAWN = [
	(1, CROUCH),
	(8, pose(CROUCH, lean_upper=33, head_pitch=23)),
	(18, pose(CROUCH, lean_upper=34, head_pitch=24)),
	# f30: starts to rise, the hand leaving the ground last.
	(30, pose(STANCE, hip=38, knee=72, stance=5, lean_lower=10, lean_upper=24, head_pitch=18, armR=(30, 14, 20, 0), armL=(30, 16, 40, 4))),
	# f42 ANTICIPATION: upright, chin still down, the right arm drawing across his chest.
	(42, pose(STANCE, hip=6, knee=12, lean_lower=2, lean_upper=6, head_pitch=14, armR=(48, 0, 84, 10), armL=(14, 12, 86, 14))),
	# f50 EXECUTION (Rise): the right arm sweeps out wide, the head lifts.
	(50, pose(STANCE, hip=2, knee=4, stance=5, lean_lower=-1, lean_upper=-4, head_pitch=-8, twist_upper=-6,
		armR=(66, 58, 10, 4), armL=(14, 14, 80, 14))),
	# f58-66: the survey, held a beat as the head scans across.
	(58, pose(STANCE, hip=2, knee=4, stance=5, lean_lower=-1, lean_upper=-3, head_pitch=-5, twist_upper=-8, head_yaw=-10,
		armR=(70, 64, 8, 4), armL=(14, 14, 80, 14))),
	(66, pose(STANCE, hip=3, knee=6, stance=5, lean_lower=0, lean_upper=-1, head_pitch=0, twist_upper=-4, head_yaw=-4,
		armR=(60, 40, 22, 8), armL=(13, 13, 82, 14))),
	# f78: the arm comes back to its conducting position.
	(78, pose(STANCE, lean_upper=1.6, head_pitch=2.5, armR=(38, 14, 46, 16))),
	(90, STANCE),
]

# ===========================================================================
# Combat actions. Timing at 30 fps (marker time = (marker frame - 1) / 30):
#   Summon     Summon f25  0.800 s = Raise WindUp 0.8
#   Command    Command f12 0.367 s (no server ability: a gesture only)
#   Attack     Release f5  0.133 s (Soul Bolt fires on the click, no WindUp);
#              20 frames = 0.63 s inside the 0.7 s Soul Bolt Cooldown
#   Repel      Impact f19  0.600 s = Repel (Slam) WindUp 0.6
#   Shadowstep Arrive f1: the server moves him on the click (the clip is the arrival)
# ===========================================================================

# SUMMON (Q, Raise): he rises, lifts both arms and holds them as the earth
# answers, then drives both hands to the ground. The Summon marker (minions
# appear) lands at 0.8 s = the Raise WindUp. 64 frames.
SUMMON = [
	(1, STANCE),
	# f5 ANTICIPATION: he rises onto straight legs, hands drawing up from his sides.
	(5, pose(STANCE, hip=2, knee=4, lean_lower=0, lean_upper=-2, head_pitch=-2, height=0.08, armR=(70, 22, 40, 14), armL=(60, 24, 50, 14))),
	# f12 WINDUP: both arms overhead, head back, fingers spread.
	(12, pose(STANCE, hip=0, knee=2, stance=6, lean_lower=-2, lean_upper=-8, head_pitch=-18, height=0.14, arm=(150, 26, 18, 4))),
	# f18: held, with a tremor.
	(18, pose(STANCE, hip=0, knee=2, stance=6, lean_lower=-2, lean_upper=-9, head_pitch=-20, height=0.16, arm=(154, 28, 14, 4))),
	# f22: the hands start down.
	(22, pose(STANCE, hip=14, knee=28, stance=6, lean_lower=2, lean_upper=6, head_pitch=0, arm=(110, 28, 24, 8))),
	# f25 EXECUTION (Summon): both hands driven toward the ground, he bows over them.
	(25, pose(STANCE, hip=30, knee=58, stance=7, lean_lower=6, lean_upper=26, head_pitch=14, arm=(40, 32, 10, 0))),
	# f32-42 FOLLOW-THROUGH: holds the crouch, palms to the earth.
	(32, pose(STANCE, hip=32, knee=62, stance=7, lean_lower=7, lean_upper=28, head_pitch=16, arm=(36, 34, 8, 0))),
	(42, pose(STANCE, hip=30, knee=58, stance=7, lean_lower=6, lean_upper=26, head_pitch=14, arm=(38, 32, 10, 0))),
	# f50-64 RECOVERY: straightens, hands return to the conducting pose.
	(50, pose(STANCE, hip=14, knee=26, lean_lower=3, lean_upper=10, head_pitch=6, armR=(40, 20, 40, 14), armL=(26, 16, 64, 14))),
	(64, STANCE),
]

# COMMAND (no matching ability: "command minions"): he points sharply forward,
# holds it, then sweeps the arm across the field to send the units out. The
# Command marker is the point. 54 frames.
COMMAND = [
	(1, STANCE),
	# f6 ANTICIPATION: the arm draws back to his chest, weight shifting back.
	(6, pose(STANCE, hip=6, knee=12, lean_lower=0, lean_upper=-1, head_pitch=2, twist_upper=8, armR=(30, 6, 100, 16), armL=(12, 12, 84, 14))),
	# f12 EXECUTION (Command): the arm snaps out, pointing.
	(12, pose(STANCE, hip=5, knee=10, lean_lower=2, lean_upper=8, head_pitch=4, twist_upper=-8, armR=(84, 8, 8, 0), armL=(14, 14, 80, 14))),
	# f20: held, pointing.
	(20, pose(STANCE, hip=5, knee=10, lean_lower=2, lean_upper=9, head_pitch=4, twist_upper=-9, armR=(88, 10, 6, -4), armL=(14, 14, 80, 14))),
	# f28: the arm sweeps outward across the field.
	(28, pose(STANCE, hip=5, knee=10, lean_lower=2, lean_upper=7, head_pitch=3, twist_upper=-18, head_yaw=10, armR=(80, 52, 8, -4), armL=(14, 14, 80, 14))),
	(38, pose(STANCE, hip=5, knee=10, lean_lower=2, lean_upper=6, head_pitch=3, twist_upper=-16, head_yaw=9, armR=(78, 54, 10, -2), armL=(14, 14, 80, 14))),
	# f46-54 RECOVERY.
	(46, pose(STANCE, lean_upper=3, head_pitch=3, twist_upper=-4, armR=(44, 18, 44, 14), armL=(12, 12, 84, 14))),
	(54, STANCE),
]

# ATTACK (Soul Bolt): the server fires on the click, so this is fast: the hand
# draws across his chest, then flicks forward (Release at f5, 0.133 s). Left arm
# stays folded. 20 frames = 0.63 s, inside the 0.7 s Cooldown.
ATTACK = [
	(1, STANCE),
	# f3 ANTICIPATION: right hand drawn across the body, a small turn away.
	(3, pose(STANCE, hip=5, knee=10, lean_upper=0, head_pitch=3, twist_upper=10, armR=(48, -6, 100, 18), armL=(12, 12, 84, 14))),
	# f4: the forearm whips through.
	(4, pose(STANCE, hip=5, knee=9, lean_upper=4, head_pitch=4, twist_upper=0, armR=(64, 8, 54, 8), armL=(12, 12, 84, 14))),
	# f5 EXECUTION (Release): the arm is out, the hand open.
	(5, pose(STANCE, hip=5, knee=9, lean_lower=2, lean_upper=8, head_pitch=5, twist_upper=-10, armR=(84, 12, 14, -4), armL=(12, 12, 84, 14))),
	# f8-11 FOLLOW-THROUGH.
	(8, pose(STANCE, hip=5, knee=9, lean_lower=2, lean_upper=9, head_pitch=5, twist_upper=-11, armR=(90, 12, 8, -6), armL=(12, 12, 84, 14))),
	(11, pose(STANCE, hip=5, knee=9, lean_lower=2, lean_upper=8, head_pitch=5, twist_upper=-10, armR=(88, 12, 10, -4), armL=(12, 12, 84, 14))),
	# f15 RECOVERY.
	(15, pose(STANCE, lean_upper=4, head_pitch=4, twist_upper=-3, armR=(50, 12, 46, 16), armL=(12, 12, 84, 14))),
	(20, STANCE),
]

# REPEL (R, Slam): he gathers both hands in front of his chest as if holding
# something back, then thrusts them out and apart; the force leaves him at
# Impact, 0.6 s = the Slam WindUp. 54 frames.
REPEL = [
	(1, STANCE),
	# f5 ANTICIPATION: weight sinks, both hands come to his chest.
	(5, pose(STANCE, hip=18, knee=34, stance=6, lean_lower=3, lean_upper=10, head_pitch=8, arm=(58, 8, 92, 14))),
	# f12 WINDUP: hands cupped in front, as if pressing against a wall.
	(12, pose(STANCE, hip=22, knee=42, stance=6, lean_lower=4, lean_upper=14, head_pitch=10, arm=(70, 12, 70, 10))),
	# f16: he draws them back for a last beat.
	(16, pose(STANCE, hip=24, knee=46, stance=7, lean_lower=3, lean_upper=10, head_pitch=6, arm=(52, 10, 96, 12))),
	# f19 EXECUTION / IMPACT: arms thrown wide and back, chest forced open.
	(19, pose(STANCE, hip=10, knee=20, stance=8, lean_lower=-2, lean_upper=-8, head_pitch=-10, arm=(26, 70, 10, 0))),
	# f24-32 FOLLOW-THROUGH: held open, he breathes out.
	(24, pose(STANCE, hip=10, knee=20, stance=8, lean_lower=-2, lean_upper=-7, head_pitch=-8, arm=(28, 74, 8, 0))),
	(32, pose(STANCE, hip=8, knee=16, stance=7, lean_lower=0, lean_upper=-2, head_pitch=-2, arm=(30, 60, 20, 4))),
	# f42-54 RECOVERY: the hands return to the conducting pose.
	(42, pose(STANCE, lean_upper=2, head_pitch=3, armR=(38, 24, 44, 14), armL=(16, 20, 70, 14))),
	(54, STANCE),
]

# SHADOWSTEP (E, Blink): the server moves him on the click, so the clip is the
# ARRIVAL: he lands low and sideways-on, one arm trailing, then rises and
# straightens his cuffs (Arrive at f1). 22 frames = 0.73 s.
SHADOWSTEP = [
	(1, pose(STANCE, hip=20, knee=38, stance=8, lean_lower=5, lean_upper=14, head_pitch=10, twist_upper=10,
		armR=(46, 16, 28, 6), armL=(-22, 22, 52, 6))),
	(6, pose(STANCE, hip=12, knee=24, stance=6, lean_lower=3, lean_upper=9, head_pitch=7, twist_upper=5,
		armR=(42, 14, 38, 10), armL=(-2, 18, 64, 10))),
	# f12: upright, a small overshoot as he settles his hands.
	(12, pose(STANCE, hip=3, knee=6, lean_lower=0, lean_upper=0, head_pitch=3, twist_upper=-2,
		armR=(38, 12, 50, 16), armL=(14, 12, 82, 14))),
	(17, pose(STANCE, lean_upper=2.5, head_pitch=3.5, armR=(35, 12, 48, 16), armL=(12, 12, 84, 14))),
	(22, STANCE),
]

# HIT REACTION: a short flinch; the chest and head recoil with a twist and the
# raised hand jerks. The legs keep the idle stance (see Brute_HitReact). 18 frames.
HIT_REACT = [
	(1, STANCE),
	# f3 the blow.
	(3, pose(STANCE, lean_upper=-5, head_pitch=-12, twist_upper=8, armR=(16, 34, 40, 6), armL=(8, 20, 70, 8))),
	(6, pose(STANCE, lean_upper=-7, head_pitch=-14, twist_upper=10, roll_upper=3, armR=(12, 38, 36, 4), armL=(6, 22, 66, 6))),
	# f10 rebound.
	(10, pose(STANCE, lean_upper=6, head_pitch=8, twist_upper=-3, armR=(30, 16, 56, 14), armL=(12, 14, 82, 12))),
	(14, pose(STANCE, lean_upper=4, head_pitch=5, twist_upper=-1, armR=(33, 12, 50, 15), armL=(12, 12, 84, 13))),
	(18, STANCE),
]

# STAGGER: knocked back a step, he reels, flails, catches himself and smooths
# himself down with a glare. 44 frames = 1.47 s.
STAGGER = [
	(1, STANCE),
	(4, pose(STANCE, hip=16, knee=32, stance=6, lean_lower=2, lean_upper=-4, head_pitch=-18, twist_upper=10,
		armR=(14, 46, 30, 0), armL=(-6, 38, 50, 0))),
	(9, pose(STANCE, hip=8, knee=16, stance=7, lean_lower=-4, lean_upper=-10, head_pitch=-12, roll_upper=-6, twist_upper=-8,
		armR=(60, 44, 20, 0), armL=(-14, 52, 36, 0))),
	(16, pose(STANCE, hip=18, knee=36, stance=6, lean_lower=8, lean_upper=24, head_pitch=20, roll_upper=6, twist_upper=8,
		sway=0.1, armR=(20, 30, 32, 0), armL=(30, 28, 26, 0))),
	(24, pose(STANCE, hip=14, knee=28, stance=6, lean_lower=4, lean_upper=14, head_pitch=10, roll_lower=3, roll_upper=8,
		twist_upper=-10, sway=-0.12, armR=(-2, 46, 40, 6), armL=(44, 28, 28, 0))),
	# f32: regains his footing, hands straightening his coat.
	(32, pose(STANCE, hip=8, knee=16, lean_lower=3, lean_upper=8, head_pitch=6, armR=(30, 18, 56, 14), armL=(20, 16, 72, 14))),
	(38, pose(STANCE, hip=5, knee=10, lean_lower=1.5, lean_upper=3.5, head_pitch=4, armR=(34, 12, 50, 16), armL=(13, 12, 84, 14))),
	(44, STANCE),
]

# DEATH: the killing blow, he reels, sinks to his knees with one hand still
# reaching out as if to give one last order, the hand falls, he slumps and
# topples face down. The last frames are a held pose. GroundHit at f67. 96 frames.
S_KNEEL = pose(STANCE, hip=4, knee=95, stance=4, lean_lower=6, lean_upper=18, head_pitch=22,
	foot_flat=0.0, foot_extra=-90, armR=(70, 14, 14, 0), armL=(30, 24, 40, 0))
S_LYING = pose(
	STANCE, plant=False, height=-2.3, root_pitch=90, hip=-90, knee=2, stance=5, foot_flat=0.0,
	lean_lower=0, lean_upper=0, head_pitch=76, arm=(95, 12, 6, 0),
)
DEATH = [
	(1, STANCE),
	(4, pose(STANCE, hip=18, knee=36, stance=6, lean_lower=2, lean_upper=-4, head_pitch=-18, twist_upper=10, armR=(22, 46, 28, 0), armL=(-4, 36, 50, 0))),
	(10, pose(STANCE, hip=8, knee=16, stance=7, lean_lower=-6, lean_upper=-8, head_pitch=-10, armR=(60, 40, 22, 0), armL=(20, 44, 36, 0))),
	(18, pose(STANCE, legR=(22, 62), legL=(8, 26), stance=6, lean_lower=2, lean_upper=8, head_pitch=4, roll_upper=-5, armR=(64, 20, 20, 0), armL=(24, 30, 40, 0))),
	(22, pose(STANCE, hip=7, knee=72, stance=4, lean_lower=4, lean_upper=12, head_pitch=14, roll_upper=-3, foot_flat=0.0, foot_extra=-50, height=0.45, armR=(68, 16, 16, 0), armL=(28, 26, 40, 0))),
	# f26-40: on both knees, the right hand still reaching forward.
	(26, S_KNEEL),
	(40, pose(S_KNEEL, lean_upper=20, head_pitch=26, armR=(72, 14, 12, 0))),
	# f50: the hand drops, the head sinks.
	(50, pose(S_KNEEL, lean_lower=10, lean_upper=28, head_pitch=30, armR=(30, 14, 10, 0), armL=(24, 20, 20, 0))),
	(54, pose(S_KNEEL, plant=False, height=-1.25, root_pitch=18, lean_lower=14, lean_upper=30, head_pitch=34, arm=(46, 12, 6, 0))),
	(60, pose(S_KNEEL, plant=False, height=-0.68, root_pitch=52, lean_lower=2, lean_upper=14, hip=-40, knee=20, foot_extra=-40, head_pitch=48, arm=(70, 12, 6, 0))),
	(67, S_LYING),
	(70, pose(S_LYING, height=-2.15, head_pitch=70)),
	(78, S_LYING),
	(96, S_LYING),
]


def main():
	bpy.ops.wm.open_mainfile(filepath=RIG_FILE)
	scene = bpy.context.scene
	scene.name = "Summoner"
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	rig.hide_select = False

	# Preview body in the Summoner's green.
	for material in bpy.data.materials:
		if material.name.startswith("Proxy_"):
			material.diffuse_color = (0.22, 0.66, 0.36, 1.0)

	def make(name, keys, **options):
		return r15_rig.author_action(rig, name, keys, boss="Summoner", **options)

	made = [
		make("Summoner_Idle", IDLE, loop=True, holds_idle_stance=True,
			description="Looping idle: surveys the field, head scans, the conducting hand taps out orders."),
		make("Summoner_Spawn", SPAWN, ends_in_idle=True, markers=[(8, "Appear"), (50, "Rise")],
			description="Crouched with a hand on the ground, rises unhurried, sweeps an arm over the field."),
		make("Summoner_Summon", SUMMON, ends_in_idle=True, markers=[(25, "Summon")],
			description="Q, Raise: both arms to the sky, held, then both hands driven to the earth. Summon = Raise WindUp."),
		make("Summoner_Command", COMMAND, ends_in_idle=True, holds_idle_stance=True, markers=[(12, "Command")],
			description="Gesture only (no ability): snaps out a pointing arm, then sweeps it across the field."),
		make("Summoner_Attack", ATTACK, ends_in_idle=True, holds_idle_stance=True, markers=[(5, "Release")],
			description="Soul Bolt: hand drawn across the chest, then flicked forward. Release = bolt leaves (fires on click)."),
		make("Summoner_Repel", REPEL, ends_in_idle=True, markers=[(19, "Impact")],
			description="R, Repel: presses both hands together, then thrusts them out and apart. Impact = Slam WindUp."),
		make("Summoner_Shadowstep", SHADOWSTEP, ends_in_idle=True, markers=[(1, "Arrive")],
			description="E, teleport: the arrival (the server moves him on the click): lands low, rises, composes himself."),
		make("Summoner_HitReact", HIT_REACT, ends_in_idle=True, holds_idle_stance=True, markers=[(3, "Hit")],
			description="Short flinch: chest, head and hands react, legs hold the idle stance."),
		make("Summoner_Stagger", STAGGER, ends_in_idle=True, markers=[(4, "Hit")],
			description="Knocked back a step: reels, flails, recovers and smooths himself down."),
		make("Summoner_Death", DEATH, markers=[(67, "GroundHit")],
			description="Killing blow, kneels with one hand still reaching, slumps, topples (hold the last frame)."),
	]
	spawn = made[1]
	scene.frame_start, scene.frame_end = 1, 109
	r15_rig.assign_action(rig, spawn)
	scene.frame_set(1)

	bpy.ops.wm.save_as_mainfile(filepath=OUT)
	print(f"SUMMONER_SAVED {OUT} actions={[a.name for a in made]}")


main()
