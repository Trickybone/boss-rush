"""Authors the Warlock's actions into animation/Warlock.blend.

  blender -b --factory-startup --python tools/blender/author_warlock.py

Same method as author_brute.py: hand-written key tables, one pose per key,
every key says what the body is doing and why. Pose parameters are explained
in r15_rig.py (BASE_POSE). 30 fps. The shared rig is used unchanged.

The Warlock is dark, deliberate and powerful: tall and upright (the opposite
of the hunched Brute), narrow stance, slow controlled movement, hands held
in front of him as if something is always waiting to be cast. Nothing he
does is hurried; when he moves, it is sudden and exact.

Character motion only: no particles or magic circles. The markers (Appear,
Cast, Release...) are where effects can be attached later.

BATCH 1 holds Spawn, Idle and Attack. Heavy attack, AoE, teleport, hit
reaction, stagger and death come in batch 2.
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402
from r15_rig import BASE_POSE, pose  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RIG_FILE = os.path.join(REPO, "animation", "R15_Boss_Rig.blend")
OUT = os.path.join(REPO, "animation", "Warlock.blend")

# ---------------------------------------------------------------------------
# The resting stance: upright, feet close, a slight forward lean of the head
# (brooding), forearms raised in front of the belly with open hands.
# Idle f1 and the LAST frame of Spawn and Attack are exactly this.
# ---------------------------------------------------------------------------
STANCE = pose(
	BASE_POSE,
	hip=3, knee=6,
	stance=3,
	lean_lower=1, lean_upper=3,
	head_pitch=5,
	arm=(18, 12, 62, 14),
)

# ---------------------------------------------------------------------------
# IDLE: 120 frames (4 s), slow and calm. A long breath, the head turns slowly
# as if listening, and the left hand lifts and curls (a spell stirring), then
# everything returns to the start. The hand lags the chest (follow-through).
# ---------------------------------------------------------------------------
IDLE = [
	(1, STANCE),
	# f30: the breath fills; chest lifts, shoulders widen a touch.
	(30, pose(STANCE, lean_upper=1.5, lean_lower=0.5, head_pitch=3.5, arm=(18, 14, 62, 14))),
	# f42: forearms drift up slightly, still catching up with the chest.
	(42, pose(STANCE, lean_upper=1.2, head_pitch=3, armR=(20, 14, 64, 15), armL=(24, 13, 66, 16))),
	# f60: slow look to the left; the left hand rises and curls (conjuring).
	(60, pose(STANCE, lean_upper=2, head_pitch=4, head_yaw=-12, twist_upper=-2,
		armR=(18, 12, 62, 14), armL=(36, 12, 76, 30))),
	# f78: head returns; the hand holds, fingers flexing.
	(78, pose(STANCE, lean_upper=3.5, head_pitch=5.5, head_yaw=-5, twist_upper=-1,
		armR=(17, 12, 61, 14), armL=(30, 12, 70, 22))),
	# f96: breath out, shoulders sink a little below rest.
	(96, pose(STANCE, lean_upper=4, lean_lower=1.5, head_pitch=6, knee=6.5, arm=(16, 11, 60, 13))),
	# f121: identical to f1, so the loop is seamless.
	(121, STANCE),
]

# ---------------------------------------------------------------------------
# SPAWN: 96 frames (3.2 s). He appears kneeling, head bowed, arms folded over
# his chest, perfectly still (marker Appear at f8: the moment a vanish or
# smoke effect would clear). He rises slowly, straightens, then on f56 throws
# his arms wide and his head back (marker Cast: the power surging into him)
# and settles into the idle stance with a slow exhale.
#   1-12   held kneel, a faint breath
#   12-44  slow rise, arms still folded (anticipation)
#   44-56  chest opens, arms draw in tight then burst wide (windup, execution)
#   56-68  held, trembling (follow-through)
#   68-96  arms lower, head lowers, settles into STANCE
# ---------------------------------------------------------------------------
FOLDED = (40, 4, 118, 20)  # forearms crossed over the chest
KNEEL = pose(
	STANCE, hip=4, knee=100, stance=3, lean_lower=8, lean_upper=30, head_pitch=34,
	foot_flat=0.0, foot_extra=-90, arm=FOLDED,
)
SPAWN = [
	(1, KNEEL),
	# f8 Appear: a faint breath, the first sign of life.
	(8, pose(KNEEL, lean_upper=28, head_pitch=32)),
	(14, pose(KNEEL, lean_upper=30, head_pitch=34)),
	# f26: he begins to rise, torso first, head still bowed.
	# f20: the shins swing under him (held up a touch so the toes don't dig in).
	(20, pose(KNEEL, hip=20, knee=88, lean_lower=9, lean_upper=28, head_pitch=33, foot_extra=-70, height=0.3)),
	(26, pose(STANCE, hip=40, knee=76, stance=4, lean_lower=10, lean_upper=24, head_pitch=30, foot_flat=0.3, foot_extra=-30, height=0.3, arm=FOLDED)),
	# f40: nearly upright, still bowed, arms folded.
	(40, pose(STANCE, hip=10, knee=20, stance=3, lean_lower=3, lean_upper=10, head_pitch=22, arm=FOLDED)),
	# f48 ANTICIPATION: he stands tall, arms drawn in tight against the chest.
	(48, pose(STANCE, hip=2, knee=4, lean_lower=0, lean_upper=0, head_pitch=14, arm=(44, 2, 126, 22))),
	# f56 EXECUTION (Cast): arms burst wide, chest out, head back.
	(56, pose(STANCE, hip=0, knee=2, stance=5, lean_lower=-2, lean_upper=-8, head_pitch=-22,
		arm=(14, 64, 12, 6))),
	# f62-66: held, with a tremor as the power settles.
	(62, pose(STANCE, hip=0, knee=2, stance=5, lean_lower=-2, lean_upper=-7, head_pitch=-20,
		arm=(16, 62, 14, 8))),
	(66, pose(STANCE, hip=0, knee=2, stance=5, lean_lower=-2, lean_upper=-8.5, head_pitch=-22,
		arm=(13, 65, 11, 6))),
	# f76: arms lower slowly, head comes forward.
	(76, pose(STANCE, hip=2, knee=4, stance=4, lean_lower=0, lean_upper=-1, head_pitch=-4, arm=(16, 40, 40, 10))),
	# f88: settling.
	(88, pose(STANCE, lean_upper=2, head_pitch=3, arm=(18, 16, 58, 14))),
	(96, STANCE),
]

# ---------------------------------------------------------------------------
# ATTACK (basic Fireball): the server fires the Fireball the instant he
# clicks (no WindUp in Warlock.luau), so the cast is FAST: a quick draw-back
# (anticipation), then a sharp thrust of the right hand (Release at f5,
# 0.133 s, the moment the ball leaves), a held follow-through and a calm
# recovery. 24 frames = 0.8 s = the Fireball Cooldown, so it is finished
# before the next click. Left hand stays back for balance.
# ---------------------------------------------------------------------------
ATTACK = [
	(1, STANCE),
	# f3 ANTICIPATION / WINDUP: right hand pulled back to the shoulder, weight
	# rocks onto the back foot, chest turns away.
	(3, pose(STANCE, hip=5, knee=10, lean_lower=-1, lean_upper=-2, head_pitch=3, twist_upper=10,
		armR=(-18, 30, 95, 14), armL=(30, 16, 70, 14))),
	# f4: the arm is already whipping through (keeps the snap under 60 degrees per frame).
	(4, pose(STANCE, hip=4, knee=9, lean_lower=1, lean_upper=4, head_pitch=4, twist_upper=0,
		armR=(32, 20, 58, 8), armL=(26, 19, 72, 14))),
	# f5 EXECUTION (Release): the arm snaps forward and the body follows.
	(5, pose(STANCE, hip=4, knee=8, lean_lower=3, lean_upper=10, head_pitch=6, twist_upper=-12,
		armR=(82, 8, 8, 0), armL=(22, 22, 74, 14))),
	# f8 FOLLOW-THROUGH: arm fully extended, fingers spread, he holds it.
	(8, pose(STANCE, hip=4, knee=8, lean_lower=3, lean_upper=12, head_pitch=7, twist_upper=-14,
		armR=(96, 8, 4, -6), armL=(20, 24, 76, 14))),
	(12, pose(STANCE, hip=4, knee=8, lean_lower=2.5, lean_upper=11, head_pitch=7, twist_upper=-12,
		armR=(92, 9, 6, -4), armL=(20, 22, 74, 14))),
	# f18 RECOVERY: the arm drops back, the body straightens.
	(18, pose(STANCE, lean_upper=5, head_pitch=6, twist_upper=-3, armR=(34, 12, 50, 12), armL=(18, 14, 64, 14))),
	(24, STANCE),
]


def main():
	bpy.ops.wm.open_mainfile(filepath=RIG_FILE)
	scene = bpy.context.scene
	scene.name = "Warlock"
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	rig.hide_select = False

	# Preview body in the Warlock's purple (Color3 140,60,220).
	for material in bpy.data.materials:
		if material.name.startswith("Proxy_"):
			material.diffuse_color = (0.55, 0.24, 0.86, 1.0)

	def make(name, keys, **options):
		return r15_rig.author_action(rig, name, keys, boss="Warlock", **options)

	made = [
		make("Warlock_Idle", IDLE, loop=True,
			description="Looping idle: slow breath, slow look aside, left hand conjures."),
		make("Warlock_Spawn", SPAWN, ends_in_idle=True, markers=[(8, "Appear"), (56, "Cast")],
			description="Appears kneeling and bowed, rises, throws his arms wide as power surges in, settles into Warlock_Idle."),
		make("Warlock_Attack", ATTACK, ends_in_idle=True, holds_idle_stance=True, markers=[(5, "Release")],
			description="Basic Fireball: quick draw-back and a sharp one-handed thrust. Release = the ball leaves (server fires on click)."),
	]
	spawn = made[1]
	scene.frame_start, scene.frame_end = 1, 121
	r15_rig.assign_action(rig, spawn)
	scene.frame_set(1)

	bpy.ops.wm.save_as_mainfile(filepath=OUT)
	print(f"WARLOCK_SAVED {OUT} actions={[a.name for a in made]}")


main()
