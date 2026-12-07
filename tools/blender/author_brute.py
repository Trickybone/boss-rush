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

	idle = r15_rig.author_action(
		rig, "Brute_Idle", IDLE, loop=True, boss="Brute",
		description="Looping idle: slow heavy breath, slow look left, right fist flex.",
	)
	spawn = r15_rig.author_action(
		rig, "Brute_Spawn", SPAWN, loop=False, boss="Brute",
		description="Falls from the sky, slams into the ground, rises, roars, settles into Brute_Idle.",
	)
	scene.frame_start, scene.frame_end = 1, 96
	r15_rig.assign_action(rig, spawn)  # leave Spawn showing when the file opens
	scene.frame_set(1)

	bpy.ops.wm.save_as_mainfile(filepath=OUT)
	print(f"BRUTE_SAVED {OUT} actions={[a.name for a in (idle, spawn)]}")


main()
