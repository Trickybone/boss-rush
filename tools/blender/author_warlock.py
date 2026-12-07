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

# ===========================================================================
# BATCH 2
# Timing at 30 fps (marker time = (marker frame - 1) / 30):
#   Meteor  Cast f7  0.200 s (the server draws the warning circle on use and is
#                     busy for BusyTime 0.3 s); Impact f49 1.600 s = Meteor Delay
#   Nova    Impact f22 0.700 s = Nova (Slam) WindUp 0.7
#   Blink   Arrive f1: the server moves him on the click, so the clip starts
#           in the arrival pose
# ===========================================================================

# METEOR (R, heavy magical attack): a brief gathering dip, then both hands
# thrown to the sky and HELD while the rock falls (1.6 s), pulled down at the
# end as if dragging it to earth; Impact is the moment it lands. 72 frames.
SKY = pose(STANCE, hip=0, knee=2, stance=5, lean_lower=-2, lean_upper=-10, head_pitch=-26, arm=(170, 24, 8, 0))
METEOR = [
	(1, STANCE),
	# f3 ANTICIPATION: a small dip, hands gathering at his waist.
	(3, pose(STANCE, hip=10, knee=20, lean_lower=2, lean_upper=8, head_pitch=10, arm=(30, 20, 70, 10))),
	# f5 WINDUP: rising, arms swinging up.
	(5, pose(STANCE, hip=2, knee=4, lean_lower=0, lean_upper=-4, head_pitch=-8, arm=(112, 22, 30, 6))),
	# f7 EXECUTION (Cast): hands thrown to the sky, head back.
	(7, SKY),
	# f20-34: held, with a slow tremor and a slow drift upward.
	(20, pose(SKY, lean_upper=-11, head_pitch=-28, arm=(173, 26, 6, 0))),
	(34, pose(SKY, lean_upper=-9, head_pitch=-25, arm=(171, 22, 8, 0))),
	# f40-47: he drags the rock down, fists closing.
	(40, pose(SKY, lean_upper=-8, head_pitch=-20, arm=(160, 20, 14, 12))),
	(44, pose(STANCE, hip=6, knee=12, lean_lower=1, lean_upper=2, head_pitch=-2, arm=(108, 18, 36, 18))),
	(47, pose(STANCE, hip=14, knee=28, lean_lower=3, lean_upper=14, head_pitch=8, arm=(58, 14, 56, 22))),
	# f49 IMPACT: the weight lands in his stance, fists at his waist.
	(49, pose(STANCE, hip=18, knee=36, stance=5, lean_lower=4, lean_upper=18, head_pitch=12, arm=(40, 12, 70, 24))),
	# f53 FOLLOW-THROUGH: holds the crouch, a breath out.
	(53, pose(STANCE, hip=16, knee=32, stance=5, lean_lower=3.5, lean_upper=16, head_pitch=10, arm=(36, 14, 66, 22))),
	# f60-72 RECOVERY.
	(60, pose(STANCE, hip=7, knee=14, lean_lower=2, lean_upper=7, head_pitch=7, arm=(24, 14, 62, 16))),
	(72, STANCE),
]

# NOVA (Q, AoE): he draws everything in to his chest, rises onto his toes with
# his hands overhead (the charge), then drives both palms down and out so the
# shockwave leaves him. Impact lands at 0.7 s = the Slam WindUp. 60 frames.
NOVA = [
	(1, STANCE),
	# f5 ANTICIPATION: draws in, hunched, hands clasped at the chest.
	(5, pose(STANCE, hip=22, knee=44, stance=5, lean_lower=3, lean_upper=14, head_pitch=16, arm=(50, 6, 122, 22))),
	# f12 WINDUP: rises, hands lifting overhead.
	(12, pose(STANCE, hip=2, knee=4, lean_lower=-1, lean_upper=-6, head_pitch=-14, height=0.12, arm=(120, 18, 40, 10))),
	# f17: full stretch overhead, a held trembling beat.
	(17, pose(STANCE, hip=0, knee=2, stance=4, lean_lower=-2, lean_upper=-10, head_pitch=-22, height=0.2, arm=(158, 20, 14, 6))),
	(19, pose(STANCE, hip=2, knee=4, stance=4, lean_lower=0, lean_upper=-6, head_pitch=-18, height=0.14, arm=(138, 20, 20, 6))),
	# f22 EXECUTION / IMPACT: palms driven down and out, the body drops.
	(22, pose(STANCE, hip=32, knee=62, stance=8, lean_lower=6, lean_upper=26, head_pitch=14, arm=(22, 52, 8, 0))),
	# f25-34 FOLLOW-THROUGH: the shockwave leaves him; arms stay wide.
	(25, pose(STANCE, hip=34, knee=66, stance=8, lean_lower=7, lean_upper=28, head_pitch=16, arm=(26, 66, 6, 0))),
	(34, pose(STANCE, hip=30, knee=58, stance=7, lean_lower=6, lean_upper=24, head_pitch=14, arm=(28, 60, 12, 0))),
	# f46-60 RECOVERY: straightens, hands return to the front.
	(46, pose(STANCE, hip=10, knee=20, lean_lower=3, lean_upper=10, head_pitch=9, arm=(22, 26, 46, 10))),
	(60, STANCE),
]

# BLINK (E, teleport): the server moves him on the click, so the clip is the
# ARRIVAL: he lands low and leaning, cloak-arms trailing behind, then rises
# and settles. Marker Arrive at f1: a vanish effect belongs at the OLD spot
# before it, an appear effect here. 20 frames = 0.63 s.
BLINK = [
	(1, pose(STANCE, hip=22, knee=42, stance=6, lean_lower=6, lean_upper=18, head_pitch=14, arm=(-28, 20, 24, 6))),
	# f5: rising, arms start to sweep forward.
	(5, pose(STANCE, hip=14, knee=26, stance=5, lean_lower=4, lean_upper=12, head_pitch=10, arm=(6, 22, 40, 10))),
	# f9: upright, arms in front, a fraction of overshoot (follow-through).
	(9, pose(STANCE, hip=2, knee=4, lean_lower=-1, lean_upper=-2, head_pitch=2, arm=(38, 18, 54, 14))),
	(14, pose(STANCE, hip=3, knee=6, lean_lower=1, lean_upper=2, head_pitch=4, arm=(22, 13, 60, 14))),
	(20, STANCE),
]

# HIT REACTION: a short flinch of the chest, head and arms; the legs keep the
# idle stance (see the note on Brute_HitReact). Marker Hit at the blow.
# 18 frames = 0.6 s.
HIT_REACT = [
	(1, STANCE),
	# f3 the blow: chest snaps back, head jerks, arms flare.
	(3, pose(STANCE, lean_upper=-6, head_pitch=-14, arm=(10, 38, 48, 10))),
	(6, pose(STANCE, lean_upper=-8, head_pitch=-16, roll_upper=3, arm=(12, 42, 44, 8))),
	# f10 rebound: a short, controlled lean forward.
	(10, pose(STANCE, lean_upper=8, head_pitch=10, roll_upper=-1, arm=(16, 18, 66, 14))),
	(14, pose(STANCE, lean_upper=5, head_pitch=7, arm=(17, 14, 63, 14))),
	(18, STANCE),
]

# STAGGER: a heavy hit throws him off balance; he reels, catches himself, and
# straightens with a cold stare. Marker Hit at the blow. 46 frames = 1.5 s.
STAGGER = [
	(1, STANCE),
	# f4 the blow: knees give, head snaps back.
	(4, pose(STANCE, hip=16, knee=32, stance=6, lean_lower=2, lean_upper=-4, head_pitch=-20, arm=(20, 44, 30, 0))),
	# f9 thrown back, one arm flung out.
	(9, pose(STANCE, hip=8, knee=16, stance=7, lean_lower=-4, lean_upper=-10, head_pitch=-14, roll_upper=6, twist_upper=8,
		armR=(54, 40, 26, 0), armL=(-10, 50, 40, 0))),
	# f16 lurches forward, head down.
	(16, pose(STANCE, hip=18, knee=36, stance=6, lean_lower=8, lean_upper=26, head_pitch=22, roll_upper=-6, twist_upper=-8,
		sway=-0.1, armR=(20, 28, 30, 0), armL=(30, 30, 24, 0))),
	# f24 sways the other way, a hand reaching to steady himself.
	(24, pose(STANCE, hip=14, knee=28, stance=6, lean_lower=4, lean_upper=14, head_pitch=10, roll_lower=-3, roll_upper=-8,
		twist_upper=10, sway=0.12, armR=(-4, 46, 40, 6), armL=(46, 30, 30, 0))),
	# f32 catches himself and rises, head last.
	(32, pose(STANCE, hip=8, knee=16, stance=4, lean_lower=3, lean_upper=8, head_pitch=8, armR=(26, 20, 56, 12), armL=(28, 18, 56, 12))),
	(40, pose(STANCE, hip=4, knee=8, lean_lower=1.5, lean_upper=4, head_pitch=5.5, arm=(19, 13, 61, 14))),
	(46, STANCE),
]

# DEATH: the killing blow, he reels, falls to his knees head thrown back
# (defiant), the head sinks, he slumps forward and topples face down; the last
# frames are a held pose (stop on the last frame in Roblox). GroundHit is the
# body landing. 96 frames = 3.2 s.
W_KNEEL = pose(STANCE, hip=4, knee=95, stance=4, lean_lower=6, lean_upper=14, head_pitch=-16,
	foot_flat=0.0, foot_extra=-90, arm=(34, 30, 40, 4))
W_LYING = pose(
	STANCE, plant=False, height=-2.3, root_pitch=90, hip=-90, knee=2, stance=5, foot_flat=0.0,
	lean_lower=0, lean_upper=0, head_pitch=76, arm=(95, 12, 6, 0),
)
DEATH = [
	(1, STANCE),
	# f4 the killing blow.
	(4, pose(STANCE, hip=18, knee=36, stance=6, lean_lower=2, lean_upper=-4, head_pitch=-22, arm=(24, 46, 30, 0))),
	# f10 reels, arms out.
	(10, pose(STANCE, hip=8, knee=16, stance=7, lean_lower=-6, lean_upper=-10, head_pitch=-12, arm=(36, 54, 26, 0))),
	# f18 one knee buckles.
	(18, pose(STANCE, legR=(22, 62), legL=(8, 26), stance=6, lean_lower=2, lean_upper=6, head_pitch=-6, roll_upper=-5, arm=(20, 40, 34, 0))),
	# f22 down toward his knees (held up a touch so the toes don't dig in).
	(22, pose(STANCE, hip=7, knee=72, stance=4, lean_lower=4, lean_upper=10, head_pitch=-10, roll_upper=-3, foot_flat=0.0, foot_extra=-50, height=0.45, arm=(26, 32, 38, 2))),
	# f26-40 on both knees, head still thrown back, arms open: defiant to the end.
	(26, W_KNEEL),
	(40, pose(W_KNEEL, lean_upper=12, head_pitch=-20, arm=(30, 34, 40, 4))),
	# f50 the strength leaves him: head and chest sink.
	(50, pose(W_KNEEL, lean_lower=10, lean_upper=26, head_pitch=26, arm=(22, 20, 24, 0))),
	# f54-64 topples forward, face first.
	(54, pose(W_KNEEL, plant=False, height=-1.25, root_pitch=18, lean_lower=14, lean_upper=30, head_pitch=34, arm=(46, 12, 6, 0))),
	(60, pose(W_KNEEL, plant=False, height=-0.68, root_pitch=52, lean_lower=2, lean_upper=14, hip=-40, knee=20, foot_extra=-40, head_pitch=48, arm=(70, 12, 6, 0))),
	# f67 GROUND HIT, a small bounce, then still.
	(67, W_LYING),
	(70, pose(W_LYING, height=-2.15, head_pitch=70)),
	(78, W_LYING),
	(96, W_LYING),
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
		make("Warlock_Meteor", METEOR, ends_in_idle=True, markers=[(7, "Cast"), (49, "Impact")],
			description="R, heavy attack: hands thrown skyward and held while the rock falls, dragged down at the end. Impact = Meteor Delay."),
		make("Warlock_Nova", NOVA, ends_in_idle=True, markers=[(22, "Impact")],
			description="Q, AoE: draws in, rises overhead, drives both palms down and out. Impact = Nova WindUp."),
		make("Warlock_Blink", BLINK, ends_in_idle=True, markers=[(1, "Arrive")],
			description="E, teleport: the arrival (the server moves him on the click): lands low, rises, settles."),
		make("Warlock_HitReact", HIT_REACT, ends_in_idle=True, holds_idle_stance=True, markers=[(3, "Hit")],
			description="Short flinch: chest, head and arms react, legs hold the idle stance."),
		make("Warlock_Stagger", STAGGER, ends_in_idle=True, markers=[(4, "Hit")],
			description="Thrown off balance: reels, catches himself, straightens."),
		make("Warlock_Death", DEATH, markers=[(67, "GroundHit")],
			description="Killing blow, kneels defiant, slumps, topples face down (hold the last frame)."),
	]
	spawn = made[1]
	scene.frame_start, scene.frame_end = 1, 121
	r15_rig.assign_action(rig, spawn)
	scene.frame_set(1)

	bpy.ops.wm.save_as_mainfile(filepath=OUT)
	print(f"WARLOCK_SAVED {OUT} actions={[a.name for a in made]}")


main()
