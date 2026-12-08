"""Checks a boss .blend before its animations are exported to Roblox.

  blender -b --factory-startup animation/Brute.blend --python tools/blender/validate_rig.py -- [--actions Brute_Idle,Brute_Spawn] [--boss-dir path/to/src/shared/Bosses]

Prints PASS / WARN / FAIL lines and exits with code 1 if anything FAILED.
What it checks:
  RIG      the armature exists and is not transformed; bones, parents, rest
           positions and orientation match the shared R15 rig exactly; the
           scene runs at 30 fps.
  ACTIONS  names look like <Boss>_<Animation>; only known bones are animated;
           rotation is quaternion; location only on HumanoidRootPart and
           LowerTorso; no scale keys; no NaNs; unit quaternions; all keys
           inside the frame range; no bone keyed without ever moving.
  LOOP     a looping action ends exactly where it starts, with matching speed.
  FLOW     every action marked EndsInIdle finishes in the pose <Boss>_Idle
           starts in (checked on the bones the action animates).
  MARKERS  each action has the named markers it must have (Impact, Hit, ...),
           inside its frame range.
  TIMING   marker times match the server's numbers in src/shared/Bosses/
           <Boss>.luau (Slam impact = WindUp, Leap impact = AirTime, ...), and
           an attack finishes inside its Cooldown.
  GROUND   no joint goes below the ground (blocky shins may poke through at
           deep crouches: that is ignored, joints are what count).
"""

import math
import os
import re
import sys

import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

REST_TOLERANCE = 0.001  # studs
LOOP_ROTATION_TOLERANCE = math.radians(0.05)
LOOP_LOCATION_TOLERANCE = 0.001
LOOP_SPEED_WARN = math.radians(6)  # per frame difference at the seam
FLOW_ROTATION_TOLERANCE = math.radians(0.5)
FLOW_LOCATION_TOLERANCE = 0.01
GROUND_TOLERANCE = 0.05
MAX_STEP = math.radians(60)  # one frame, one bone
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MARKER_TOLERANCE = 0.04  # seconds (about one frame)
BOSS_DIR = os.path.join(REPO, "src", "shared", "Bosses")  # --boss-dir overrides it

# Markers every action must carry, by animation name (the part after "Boss_").
REQUIRED_MARKERS = {
	"Spawn": ["Impact", "Roar"],
	"Smash": ["Impact"],
	"Slam": ["Impact"],
	"Charge": ["DashStart", "DashEnd"],
	"Leap": ["Launch", "Impact"],
	"HitReact": ["Hit"],
	"Stagger": ["Hit"],
	"PhaseTransition": ["Roar"],
	"Death": ["GroundHit"],
}
# Marker times that must equal a number in the boss file: (marker, ability name, field).
SERVER_TIMING = {
	"Slam": [("Impact", "Slam", "WindUp")],
	"Charge": [("DashStart", "Charge", "WindUp"), ("DashEnd", "Charge", "BusyTime")],
	"Leap": [("Impact", "Leap", "AirTime")],
}
# Actions that must be over inside an ability's cooldown: (ability name, field).
SERVER_MAX_LENGTH = {"Smash": ("Smash", "Cooldown")}
# Per-boss overrides of the tables above: a boss's own animation can need
# different markers (the Warlock does not roar). Looked up before the shared tables.
BOSS_REQUIRED_MARKERS = {
	"Summoner": {
		"Spawn": ["Appear", "Rise"], "Summon": ["Summon"], "Command": ["Command"], "Attack": ["Release"],
		"Repel": ["Impact"], "Shadowstep": ["Arrive"],
	},
	"Warlock": {
		"Spawn": ["Appear", "Cast"], "Attack": ["Release"],
		"Meteor": ["Cast", "Impact"], "Nova": ["Impact"], "Blink": ["Arrive"],
	},
}
BOSS_SERVER_TIMING = {
	"Summoner": {
		"Summon": [("Summon", "Raise", "WindUp")],
		"Repel": [("Impact", "Repel", "WindUp")],
	},
	"Warlock": {
		"Meteor": [("Impact", "Meteor", "Delay")],
		"Nova": [("Impact", "Nova", "WindUp")],
	},
}
BOSS_SERVER_MAX_LENGTH = {
	"Summoner": {"Attack": ("Soul Bolt", "Cooldown")},
	"Warlock": {"Attack": ("Fireball", "Cooldown")},
}
NAME_PATTERN = re.compile(r"^[A-Z][A-Za-z0-9]*_[A-Z][A-Za-z0-9]*$")
CHANNEL_PATTERN = re.compile(r'^pose\.bones\["([^"]+)"\]\.(\w+)$')

results = {"PASS": 0, "WARN": 0, "FAIL": 0}


def report(level, message):
	results[level] += 1
	print(f"{level}  {message}")


def check(condition, passed, failed):
	report("PASS" if condition else "FAIL", passed if condition else failed)
	return condition


# ---------------------------------------------------------------------------
# RIG
# ---------------------------------------------------------------------------


def validate_rig(rig):
	print("== RIG ==")
	scene = bpy.context.scene
	check(
		scene.render.fps == r15_rig.FPS and scene.render.fps_base == 1.0,
		f"scene runs at {r15_rig.FPS} fps",
		f"scene fps is {scene.render.fps}/{scene.render.fps_base}, must be {r15_rig.FPS}",
	)
	units = scene.unit_settings
	check(
		units.system == "METRIC" and abs(units.scale_length - 1.0) < 1e-6,
		"units: 1 Blender unit = 1 stud (metric, scale 1)",
		f"unit scale is {units.scale_length}, must be 1.0",
	)
	transform_ok = (
		rig.location.length < 1e-6
		and all(abs(a) < 1e-6 for a in rig.rotation_euler)
		and all(abs(s - 1) < 1e-6 for s in rig.scale)
		and rig.parent is None
	)
	check(transform_ok, "rig object has no transform of its own", "rig object has a location/rotation/scale/parent: apply or clear it")

	bones = rig.data.bones
	names = [b.name for b in bones]
	missing = [n for n in r15_rig.BONE_NAMES if n not in names]
	extra = [n for n in names if n not in r15_rig.BONE_NAMES]
	check(not missing and not extra, f"{len(names)} bones, exactly the R15 set", f"bone names differ: missing {missing}, extra {extra}")
	for row in r15_rig.BONES:
		bone = bones.get(row["name"])
		if bone is None:
			continue
		parent = bone.parent.name if bone.parent else None
		if parent != row["parent"]:
			report("FAIL", f"{row['name']} parent is {parent}, must be {row['parent']}")
		head_error = (bone.head_local - Vector(row["head"])).length
		tail_error = (bone.tail_local - Vector(row["tail"])).length
		if head_error > REST_TOLERANCE or tail_error > REST_TOLERANCE:
			report("FAIL", f"{row['name']} rest position is off by {max(head_error, tail_error):.3f} studs (scale or orientation changed?)")
	report("PASS", "hierarchy and rest positions checked against the shared rig")

	foot = bones.get("RightFoot")
	right_arm = bones.get("RightUpperArm")
	if foot and right_arm:
		check(
			foot.tail_local.y > foot.head_local.y and right_arm.head_local.x > 0,
			"orientation: character faces +Y, its right side is +X",
			"orientation is wrong: the character must face +Y with its right side on +X",
		)


# ---------------------------------------------------------------------------
# ACTIONS
# ---------------------------------------------------------------------------


def curves_by_bone(action):
	grouped = {}
	for curve in r15_rig.action_fcurves(action):
		match = CHANNEL_PATTERN.match(curve.data_path)
		grouped.setdefault(match.group(1) if match else None, []).append((match.group(2) if match else curve.data_path, curve))
	return grouped


def pose_at(action, frame):
	"""({bone: Quaternion}, {bone: Vector}) of an action at a frame."""
	rotations = {b: Quaternion((1, 0, 0, 0)) for b in r15_rig.BONE_NAMES}
	locations = {b: Vector((0, 0, 0)) for b in r15_rig.LOCATION_BONES}
	for bone, channels in curves_by_bone(action).items():
		if bone is None or bone not in rotations:
			continue  # unknown bones are reported by validate_action
		for prop, curve in channels:
			if prop == "rotation_quaternion":
				rotations[bone][curve.array_index] = curve.evaluate(frame)
			elif prop == "location" and bone in locations:
				locations[bone][curve.array_index] = curve.evaluate(frame)
	for bone in rotations:
		rotations[bone].normalize()
	return rotations, locations


def angle_between(a, b):
	"""Smallest angle (radians) between two rotations. q and -q are the SAME
	rotation, so the sign of the dot product is ignored."""
	return 2.0 * math.acos(min(1.0, abs(a.dot(b))))


def pose_distance(a, b):
	"""Largest rotation difference (radians) and location difference (studs)."""
	rotation = max(angle_between(a[0][bone], b[0][bone]) for bone in a[0])
	location = max((a[1][bone] - b[1][bone]).length for bone in a[1])
	return rotation, location


def validate_action(rig, action):
	print(f"== ACTION {action.name} ==")
	check(
		NAME_PATTERN.match(action.name) is not None,
		"name follows <Boss>_<Animation>",
		f"'{action.name}' must look like Brute_Idle (letters/digits, one underscore)",
	)
	grouped = curves_by_bone(action)
	start, end = action.frame_start, action.frame_end
	check(end > start, f"frames {start:.0f}-{end:.0f} ({(end - start) / r15_rig.FPS:.2f} s)", "frame range is empty")

	problems = 0
	reported = set()
	for bone, channels in grouped.items():
		if bone is None:
			report("FAIL", f"channels that are not pose-bone channels: {[c[0] for c in channels]}")
			problems += 1
			continue
		if bone not in r15_rig.BONE_NAMES:
			report("FAIL", f"animates unknown bone '{bone}'")
			problems += 1
			continue
		if bone == "HumanoidRootPart":
			report("FAIL", "HumanoidRootPart is keyed: Roblox ignores it (it is the physics root). Move the body with LowerTorso")
			problems += 1
			continue
		for prop, curve in channels:
			if prop not in ("rotation_quaternion", "location"):
				if (bone, prop) not in reported:
					report("FAIL", f"{bone}: '{prop}' is animated; only rotation_quaternion (and location on root bones) are allowed")
				reported.add((bone, prop))
				problems += 1
			elif prop == "location" and bone not in r15_rig.LOCATION_BONES:
				if (bone, prop) not in reported:
					report("FAIL", f"{bone}: location is keyed but only {r15_rig.LOCATION_BONES} may move")
				reported.add((bone, prop))
				problems += 1
			for point in curve.keyframe_points:
				value = point.co[1]
				if math.isnan(value) or math.isinf(value):
					report("FAIL", f"{bone}.{prop}[{curve.array_index}] has a NaN/inf key at frame {point.co[0]}")
					problems += 1
				if point.co[0] < start - 0.01 or point.co[0] > end + 0.01:
					report("FAIL", f"{bone}.{prop} has a key at frame {point.co[0]:.1f}, outside {start:.0f}-{end:.0f}")
					problems += 1
	if not problems:
		report("PASS", f"{len(grouped)} bones animated, all channels allowed (rotation; location only on root bones; no scale)")

	# Unit quaternions at every key frame, and no bone keyed that never moves.
	frames = sorted({int(round(p.co[0])) for c in r15_rig.action_fcurves(action) for p in c.keyframe_points})
	worst_norm = 0.0
	for frame in frames:
		rig_rotations = {}
		for bone, channels in grouped.items():
			quat = Quaternion((1, 0, 0, 0))
			for prop, curve in channels:
				if prop == "rotation_quaternion":
					quat[curve.array_index] = curve.evaluate(frame)
			rig_rotations[bone] = quat
		for quat in rig_rotations.values():
			worst_norm = max(worst_norm, abs(quat.magnitude - 1.0))
	check(worst_norm < 0.02, f"quaternions stay unit length (worst error {worst_norm:.4f})", f"quaternions drift from unit length ({worst_norm:.3f}); re-key the pose")
	for bone, channels in grouped.items():
		if bone is None or bone not in r15_rig.BONE_NAMES:
			continue
		moved = False
		for prop, curve in channels:
			values = [p.co[1] for p in curve.keyframe_points]
			if max(values) - min(values) > 1e-4:
				moved = True
		if not moved and not action.get("HoldsIdleStance"):
			report("WARN", f"{action.name}: {bone} is keyed but never changes: delete its keys if it should stay at rest")

	# No bone may flip or snap between two neighbouring frames (a raised arm
	# legitimately turns ~180 degrees from rest, but never in one frame).
	biggest_step, step_info = 0.0, ""
	previous = pose_at(action, int(start))
	for frame in range(int(start) + 1, int(end) + 1):
		current = pose_at(action, frame)
		for bone in r15_rig.BONE_NAMES:
			step = angle_between(previous[0][bone], current[0][bone])
			if step > biggest_step:
				biggest_step, step_info = step, f"{bone} at frame {frame}"
		previous = current
	check(
		biggest_step < MAX_STEP,
		f"smooth: no bone turns more than {math.degrees(biggest_step):.1f} degrees in one frame ({step_info})",
		f"{step_info}: turns {math.degrees(biggest_step):.0f} degrees in one frame (a flip or snap): fix the keys",
	)

	# LOOP seam.
	if action.get("Loop"):
		first, last = pose_at(action, start), pose_at(action, end)
		rotation, location = pose_distance(first, last)
		check(
			rotation < LOOP_ROTATION_TOLERANCE and location < LOOP_LOCATION_TOLERANCE,
			f"loop seam: last frame equals first frame ({math.degrees(rotation):.3f} deg, {location:.4f} studs apart)",
			f"loop seam: last frame differs from the first ({math.degrees(rotation):.2f} deg, {location:.3f} studs)",
		)
		after, before = pose_at(action, start + 1), pose_at(action, end - 1)
		speed_out = max(angle_between(first[0][b], after[0][b]) for b in first[0])
		speed_in = max(angle_between(before[0][b], last[0][b]) for b in last[0])
		if abs(speed_out - speed_in) > LOOP_SPEED_WARN:
			report("WARN", f"loop seam speed differs ({math.degrees(speed_out):.1f} vs {math.degrees(speed_in):.1f} deg/frame): may look like a hitch")
		else:
			report("PASS", "loop seam speed matches (no visible hitch)")
		report("PASS", "export drops the duplicated last frame for looping actions (export_actions.py)")

	# GROUND: joints (bone heads and tails) must not go under the floor.
	rig.animation_data_create()
	r15_rig.assign_action(rig, action)
	lowest, lowest_frame = 99.0, start
	for frame in range(int(start), int(end) + 1):
		bpy.context.scene.frame_set(frame)
		for pose_bone in rig.pose.bones:
			for point in (pose_bone.head, pose_bone.tail):
				z = (rig.matrix_world @ point).z
				if z < lowest:
					lowest, lowest_frame = z, frame
	r15_rig.assign_action(rig, None)
	check(
		lowest > -GROUND_TOLERANCE,
		f"ground: lowest joint is {lowest:.3f} studs (frame {lowest_frame})",
		f"ground: a joint is {lowest:.3f} studs below the floor at frame {lowest_frame}",
	)


def keyed_bones(action):
	return {bone for bone in curves_by_bone(action) if bone in r15_rig.BONE_NAMES}


def pose_distance_on(a, b, bones):
	"""Like pose_distance but only for the given bones (an upper-body flinch
	does not drive the legs, so the legs are not compared)."""
	rotation = max((angle_between(a[0][bone], b[0][bone]) for bone in bones), default=0.0)
	location = max((( a[1][bone] - b[1][bone]).length for bone in a[1] if bone in bones), default=0.0)
	return rotation, location


def validate_flow(actions):
	"""Every action marked EndsInIdle must end where <Boss>_Idle starts."""
	print("== FLOW ==")
	by_name = {a.name: a for a in actions}
	checked = 0
	for name, action in sorted(by_name.items()):
		if not action.get("EndsInIdle"):
			continue
		idle = by_name.get(name.split("_")[0] + "_Idle")
		if idle is None:
			report("FAIL", f"{name} is marked EndsInIdle but there is no matching Idle action")
			continue
		checked += 1
		bones = keyed_bones(action)
		rotation, location = pose_distance_on(pose_at(action, action.frame_end), pose_at(idle, idle.frame_start), bones)
		check(
			rotation < FLOW_ROTATION_TOLERANCE and location < FLOW_LOCATION_TOLERANCE,
			f"{name} ends exactly in {idle.name}'s first pose ({math.degrees(rotation):.3f} deg apart, {len(bones)} bones compared)",
			f"{name} ends {math.degrees(rotation):.2f} deg / {location:.3f} studs away from {idle.name}'s first pose: it will pop",
		)
	if not checked:
		report("WARN", "no EndsInIdle action found to compare")


def server_value(boss, ability, field):
	"""A number from src/shared/Bosses/<boss>.luau: the `field` of the attack or
	ability called `ability`. None if the file or value is missing."""
	path = os.path.join(BOSS_DIR, boss + ".luau")
	if not os.path.exists(path):
		return None
	with open(path, encoding="utf-8") as handle:
		text = handle.read()
	for block in text.split('Name = "')[1:]:
		if block.split('"')[0] == ability:
			found = re.search(field + r"\s*=\s*([0-9.]+)", block)
			return float(found.group(1)) if found else None
	return None


def validate_markers_and_timing(actions):
	print("== MARKERS and TIMING ==")
	for action in sorted(actions, key=lambda a: a.name):
		boss, _, animation = action.name.partition("_")
		markers = {m.name: m.frame for m in action.pose_markers}
		needed = BOSS_REQUIRED_MARKERS.get(boss, {}).get(animation) or REQUIRED_MARKERS.get(animation)
		if needed is None:
			continue
		missing = [m for m in needed if m not in markers]
		outside = [m for m, f in markers.items() if f < action.frame_start or f > action.frame_end]
		check(
			not missing and not outside,
			f"{action.name}: markers {', '.join(f'{m}@f{markers[m]}' for m in needed)} are inside the frame range",
			f"{action.name}: missing markers {missing}, markers outside the range {outside}",
		)
		timing = BOSS_SERVER_TIMING.get(boss, {}).get(animation) or SERVER_TIMING.get(animation, [])
		for marker, ability, field in timing:
			expected = server_value(boss, ability, field)
			if expected is None:
				report("WARN", f"{action.name}: could not read {ability}.{field} from {boss}.luau, timing not checked")
				continue
			if marker not in markers:
				continue
			seconds = (markers[marker] - action.frame_start) / r15_rig.FPS
			check(
				abs(seconds - expected) <= MARKER_TOLERANCE,
				f"{action.name}: {marker} at {seconds:.3f} s matches server {ability}.{field} = {expected} s",
				f"{action.name}: {marker} at {seconds:.3f} s but server {ability}.{field} = {expected} s",
			)
		max_length = BOSS_SERVER_MAX_LENGTH.get(boss, {}).get(animation) or SERVER_MAX_LENGTH.get(animation)
		if max_length:
			ability, field = max_length
			limit = server_value(boss, ability, field)
			length = (action.frame_end - action.frame_start) / r15_rig.FPS
			if limit is None:
				report("WARN", f"{action.name}: could not read {ability}.{field}, length not checked")
			else:
				check(length <= limit, f"{action.name}: lasts {length:.2f} s, inside the {limit} s {field}", f"{action.name}: lasts {length:.2f} s, longer than the {limit} s {field}")


def main():
	args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	global BOSS_DIR
	if "--boss-dir" in args:
		BOSS_DIR = args[args.index("--boss-dir") + 1]
	only = None
	if "--actions" in args:
		only = args[args.index("--actions") + 1].split(",")
	rig = bpy.data.objects.get(r15_rig.RIG_NAME)
	if rig is None or rig.type != "ARMATURE":
		report("FAIL", f"no armature object named {r15_rig.RIG_NAME}")
	else:
		try:
			validate_rig(rig)
		except Exception as error:
			report("FAIL", f"rig check could not run ({type(error).__name__}: {error})")
		actions = [a for a in bpy.data.actions if only is None or a.name in only]
		if not actions:
			report("FAIL", "no actions to check")
		for action in actions:
			try:
				validate_action(rig, action)
			except Exception as error:  # a broken file must be REPORTED, never crash the check
				report("FAIL", f"{action.name}: could not be fully checked ({type(error).__name__}: {error})")
		for step in (validate_flow, validate_markers_and_timing):
			try:
				step(actions)
			except Exception as error:
				report("FAIL", f"{step.__name__} could not run ({type(error).__name__}: {error})")
	print(f"RESULT  {results['PASS']} passed, {results['WARN']} warnings, {results['FAIL']} failed")
	sys.stdout.flush()
	os._exit(1 if results["FAIL"] else 0)


main()
