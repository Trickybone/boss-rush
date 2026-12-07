"""The shared R15 boss rig: one definition used by every Blender script.

Run inside Blender (never with plain Python): it imports bpy.

RIG RULES (the validator checks all of these):
  * 1 Blender unit = 1 Roblox stud. Scale 1 R15 (a Brute is scaled x2 in the
    game by Model:ScaleTo, so animate at scale 1).
  * Z is up. The character FACES +Y (its right side is +X). Blender (x, y, z)
    maps to Roblox (x, z, -y), so +Y here is Roblox's forward (-Z).
  * Bones are named after the R15 body PARTS (what Roblox's animation importer
    matches), not the Motor6D joints. Each bone's custom property
    `RobloxJoint` records the joint that moves it (Root, Waist, Neck, ...).
  * A bone's HEAD sits on its joint pivot, so rotating it pivots like the
    Motor6D does.
  * The rig object has no transform of its own (location 0, rotation 0,
    scale 1) and 30 fps is the scene frame rate.
"""

import math

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

RIG_NAME = "R15_Boss_Rig"
FPS = 30
LEG_LENGTH = 1.15  # upper leg = lower leg (studs), used to plant the feet

# Bones whose LOCATION may be animated (everything else rotates only).
# HumanoidRootPart is the PHYSICS root: Roblox plays animations on joints and
# HumanoidRootPart has none, so anything keyed on it would be ignored. The
# whole body moves (crouching, hopping, falling) through LowerTorso, whose
# joint is "Root". HumanoidRootPart is never keyed.
LOCATION_BONES = ("LowerTorso",)


def _bones():
	"""name, parent, head, tail, Roblox joint, proxy size (x, y, z), proxy centre."""
	rows = []

	def add(name, parent, head, tail, joint, size=None, centre=None):
		rows.append(
			dict(name=name, parent=parent, head=head, tail=tail, joint=joint, size=size, centre=centre)
		)

	add("HumanoidRootPart", None, (0, 0, 2.8), (0, -0.6, 2.8), "(root part)")
	add("LowerTorso", "HumanoidRootPart", (0, 0, 2.8), (0, 0, 3.0), "Root", (2, 1, 0.4), (0, 0, 2.8))
	add("UpperTorso", "LowerTorso", (0, 0, 3.0), (0, 0, 4.6), "Waist", (2, 1, 1.6), (0, 0, 3.8))
	add("Head", "UpperTorso", (0, 0, 4.6), (0, 0, 5.6), "Neck", (1, 1, 1), (0, 0, 5.1))
	for side, s in (("Right", 1), ("Left", -1)):
		ax, lx = 1.5 * s, 0.5 * s
		add(f"{side}UpperArm", "UpperTorso", (ax, 0, 4.3), (ax, 0, 3.2), f"{side}Shoulder", (1, 1, 1.1), (ax, 0, 3.75))
		add(f"{side}LowerArm", f"{side}UpperArm", (ax, 0, 3.2), (ax, 0, 2.2), f"{side}Elbow", (1, 1, 1.0), (ax, 0, 2.7))
		add(f"{side}Hand", f"{side}LowerArm", (ax, 0, 2.2), (ax, 0, 1.8), f"{side}Wrist", (1, 1, 0.4), (ax, 0, 2.0))
		add(f"{side}UpperLeg", "LowerTorso", (lx, 0, 2.6), (lx, 0, 1.45), f"{side}Hip", (1, 1, 1.15), (lx, 0, 2.025))
		add(f"{side}LowerLeg", f"{side}UpperLeg", (lx, 0, 1.45), (lx, 0, 0.3), f"{side}Knee", (1, 1, 1.15), (lx, 0, 0.875))
		add(f"{side}Foot", f"{side}LowerLeg", (lx, 0, 0.3), (lx, 0.5, 0.15), f"{side}Ankle", (1, 1.2, 0.3), (lx, 0.2, 0.15))
	return rows


BONES = _bones()
BONE_NAMES = [b["name"] for b in BONES]
PARENTS = {b["name"]: b["parent"] for b in BONES}
KEYED_BONES = [name for name in BONE_NAMES if name != "HumanoidRootPart"]  # see LOCATION_BONES


# ---------------------------------------------------------------------------
# Building the rig
# ---------------------------------------------------------------------------


def setup_scene(scene):
	"""Frame rate and units every file in this pipeline shares."""
	scene.render.fps = FPS
	scene.render.fps_base = 1.0
	scene.unit_settings.system = "METRIC"
	scene.unit_settings.scale_length = 1.0


def build_rig(collection, scene):
	"""Creates the armature object `R15_Boss_Rig` in `collection`."""
	setup_scene(scene)
	armature = bpy.data.armatures.new(RIG_NAME)
	rig = bpy.data.objects.new(RIG_NAME, armature)
	collection.objects.link(rig)
	bpy.context.view_layer.objects.active = rig
	rig.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	for row in BONES:
		bone = armature.edit_bones.new(row["name"])
		bone.head = Vector(row["head"])
		bone.tail = Vector(row["tail"])
		bone.roll = 0.0
	for row in BONES:
		if row["parent"]:
			armature.edit_bones[row["name"]].parent = armature.edit_bones[row["parent"]]
	bpy.ops.object.mode_set(mode="OBJECT")
	for row in BONES:
		armature.bones[row["name"]]["RobloxJoint"] = row["joint"]
	armature.display_type = "STICK"
	rig.show_in_front = True
	for pose_bone in rig.pose.bones:
		pose_bone.rotation_mode = "QUATERNION"
	return rig


def build_proxy(rig, collection, colour=(0.62, 0.62, 0.66, 1.0), name_prefix="Proxy_"):
	"""Blocky R15-shaped body so the animation can be judged by eye. Each block
	is skinned 100 % to one bone (rigid, like real R15 parts). Never exported."""
	import bmesh

	material = bpy.data.materials.new(f"{name_prefix}Material")
	material.diffuse_color = colour
	blocks = []
	for row in BONES:
		if not row["size"]:
			continue
		mesh = bpy.data.meshes.new(name_prefix + row["name"])
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1.0)
		for vert in bm.verts:
			vert.co.x = vert.co.x * row["size"][0] + row["centre"][0]
			vert.co.y = vert.co.y * row["size"][1] + row["centre"][1]
			vert.co.z = vert.co.z * row["size"][2] + row["centre"][2]
		bm.to_mesh(mesh)
		bm.free()
		mesh.materials.append(material)
		block = bpy.data.objects.new(name_prefix + row["name"], mesh)
		collection.objects.link(block)
		group = block.vertex_groups.new(name=row["name"])
		group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
		modifier = block.modifiers.new("Armature", "ARMATURE")
		modifier.object = rig
		block.parent = rig
		blocks.append(block)
	return blocks


# ---------------------------------------------------------------------------
# Posing helpers. Angles are authored in CHARACTER terms (lean forward, swing
# an arm, bend a knee), then converted to each bone's own local axes.
# ---------------------------------------------------------------------------


def _local_quaternion(rig, bone_name, rx, ry, rz):
	"""Armature-space rotation (degrees about +X, +Y, +Z) -> the bone's local
	quaternion (what Blender stores in pose_bone.rotation_quaternion)."""
	rest = rig.data.bones[bone_name].matrix_local.to_3x3().normalized()
	world = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix()
	return (rest.inverted() @ world @ rest).to_quaternion()


def _local_location(rig, bone_name, vector):
	rest = rig.data.bones[bone_name].matrix_local.to_3x3().normalized()
	return rest.inverted() @ Vector(vector)


# Every pose parameter and what it means. Angles in degrees, lengths in studs.
#   height        extra height of the whole body above the ground (jumps, falls)
#   plant         True = feet stay on the ground (body drops as the knees bend)
#   fwd           body slides forward (only when plant is False)
#   sway          hips slide sideways (+X = character's right)
#   root_pitch    the whole body pitches forward (+ = forward; 90 = lying face down)
#   hip, knee     thigh swing forward (world) and knee bend (shin goes back)
#   legR, legL    optional (hip, knee) for ONE leg; overrides hip/knee (running)
#   stance        each leg swings outward (wide stance)
#   foot_flat     1 = feet stay flat on the ground; 0 = feet follow the shin (lying down)
#   foot_extra    extra foot turn on top of that (-90 with foot_flat 0 = toes point back, kneeling)
#   lean_lower/upper   forward lean at the hips / waist (+ = forward)
#   twist_*       turn left (+) at the hips / waist
#   roll_*        lean right (+)
#   head_pitch    where the head points in the WORLD: + = chin down
#   head_yaw      world turn of the head: + = look left
#   head_roll     world tilt of the head: + = ear to right shoulder
#   armR / armL   (swing, out, elbow, hand): upper arm swing forward from
#                 hanging (world, + = forward, 180 = straight up), swing
#                 outward, elbow bend (forearm forward), hand bend
BASE_POSE = dict(
	height=0.0, plant=True, fwd=0.0, sway=0.0, root_pitch=0.0,
	hip=0.0, knee=0.0, legR=None, legL=None, stance=0.0, foot_flat=1.0, foot_extra=0.0,
	lean_lower=0.0, lean_upper=0.0, twist_lower=0.0, twist_upper=0.0,
	roll_lower=0.0, roll_upper=0.0,
	head_pitch=0.0, head_yaw=0.0, head_roll=0.0,
	armR=(0.0, 0.0, 0.0, 0.0), armL=(0.0, 0.0, 0.0, 0.0),
)


def pose(base, arm=None, **changes):
	"""A copy of `base` with some parameters changed. `arm=` sets both arms."""
	result = dict(base)
	if arm is not None:
		result["armR"] = result["armL"] = arm
	result.update(changes)
	return result


def solve(p):
	"""Pose parameters -> ({bone: (rx, ry, rz)}, {bone: location vector}) in
	armature space. Rotations on the spine, head and limbs cancel what the
	parent bones already turned, so the numbers mean what they say in the world.
	The whole body is moved and pitched through LowerTorso (the Root joint):
	HumanoidRootPart is never touched (Roblox ignores it)."""
	pelvis = p["lean_lower"] + p["root_pitch"]  # how far the pelvis is tipped forward
	lean = pelvis + p["lean_upper"]  # how far the chest is tipped forward
	twist = p["twist_lower"] + p["twist_upper"]
	roll = p["roll_lower"] + p["roll_upper"]
	rot = {"HumanoidRootPart": (0.0, 0.0, 0.0)}
	# Upright bones tip forward with a NEGATIVE rotation about +X.
	rot["LowerTorso"] = (-pelvis, p["roll_lower"], p["twist_lower"])
	rot["UpperTorso"] = (-p["lean_upper"], p["roll_upper"], p["twist_upper"])
	rot["Head"] = (-p["head_pitch"] + lean, p["head_roll"] - roll, p["head_yaw"] - twist)
	legs = {}
	for side, s in (("Right", 1), ("Left", -1)):
		swing, out, elbow, hand = p["arm" + side[0]]
		# Hanging bones swing forward with a POSITIVE rotation about +X.
		rot[f"{side}UpperArm"] = (swing + lean, -s * out - roll, 0.0)
		rot[f"{side}LowerArm"] = (elbow, 0.0, 0.0)
		rot[f"{side}Hand"] = (hand, 0.0, 0.0)
		hip, knee = p["leg" + side[0]] or (p["hip"], p["knee"])
		legs[side] = (hip, knee)
		rot[f"{side}UpperLeg"] = (hip + pelvis, -s * p["stance"] - p["roll_lower"], 0.0)
		rot[f"{side}LowerLeg"] = (-knee, 0.0, 0.0)
		# The foot undoes the leg so it stays flat on the ground.
		rot[f"{side}Foot"] = (p["foot_flat"] * (knee - hip) + p["foot_extra"], s * p["stance"] + p["roll_lower"], 0.0)

	# Planting: the longer (more extended) leg holds the body up; the other
	# foot hovers (a running stride's swinging leg).
	best = None
	for hip_deg, knee_deg in legs.values():
		hip, knee = math.radians(hip_deg), math.radians(knee_deg)
		reach = LEG_LENGTH * (math.cos(hip) + math.cos(hip - knee))
		forward = -LEG_LENGTH * (math.sin(hip) + math.sin(hip - knee))  # keeps the foot under the hips
		if best is None or reach > best[0]:
			best = (reach, forward)
	drop = best[0] - 2 * LEG_LENGTH  # <= 0: the body sinks as the knees bend
	if p["plant"]:
		body = Vector((p["sway"], best[1], drop + p["height"]))
	else:
		body = Vector((p["sway"], p["fwd"], p["height"]))
	return rot, {"LowerTorso": body}


# ---------------------------------------------------------------------------
# Keyframing
# ---------------------------------------------------------------------------


def action_fcurves(action):
	"""All F-curves of an action (works with Blender 5's layered actions)."""
	if hasattr(action, "fcurves"):
		return list(action.fcurves)
	curves = []
	for layer in action.layers:
		for strip in layer.strips:
			for channelbag in strip.channelbags:
				curves.extend(channelbag.fcurves)
	return curves


def assign_action(rig, action):
	"""Plays `action` on the rig. The pose is reset to rest FIRST: a bone the
	action does not key would otherwise keep whatever pose the previous action
	left on it (a flinch that doesn't key the hips would inherit a fall's
	height), and that stale pose would be baked into the FBX."""
	if action is not None:
		reset_pose(rig)
	data = rig.animation_data or rig.animation_data_create()
	data.action = action
	if action is not None and getattr(data, "action_slot", None) is None and hasattr(action, "slots") and action.slots:
		data.action_slot = action.slots[0]


def reset_pose(rig):
	for pose_bone in rig.pose.bones:
		pose_bone.rotation_mode = "QUATERNION"
		pose_bone.rotation_quaternion = Quaternion((1, 0, 0, 0))
		pose_bone.location = Vector((0, 0, 0))
		pose_bone.scale = Vector((1, 1, 1))


def author_action(rig, name, keys, loop=False, boss="", description="", markers=(), ends_in_idle=False, holds_idle_stance=False):
	"""Creates the action `name` from a list of keys.

	keys = [(frame, pose parameters), ...] or [(frame, parameters, 'LINEAR')].
	A bone gets keys only if it leaves its rest pose at some point (no
	needless channels), and only LOCATION_BONES get location keys. The
	optional third item sets the interpolation OUT of that key.
	Every bone that moves is keyed. Do not try to key only a few bones: the FBX
	exporter would still write rest-pose tracks for the rest, which override
	a lower-priority animation in Roblox (see the HitReact note in author_brute.py).
	markers = [(frame, "Impact"), ...] named markers (pose markers) saved with
	          the action: where the damage / key moment is.
	ends_in_idle = the last pose is the idle stance (checked by the validator).
	holds_idle_stance = some bones are keyed only to HOLD the idle stance (so the
	          validator doesn't warn that they never change).
	"""
	allowed = KEYED_BONES
	solved = []
	for entry in keys:
		frame, params = entry[0], entry[1]
		interp = entry[2] if len(entry) > 2 else None
		rot, loc = solve(params)
		quats = {b: _local_quaternion(rig, b, *rot[b]) for b in BONE_NAMES}
		locs = {b: _local_location(rig, b, loc[b]) for b in LOCATION_BONES}
		solved.append((frame, quats, locs, interp))

	rotating = [b for b in allowed if any(abs(q[b].angle) > math.radians(0.3) for _, q, _, _ in solved)]
	moving = [b for b in LOCATION_BONES if b in allowed and any(l[b].length > 0.001 for _, _, l, _ in solved)]

	action = bpy.data.actions.new(name)
	action.use_fake_user = True
	reset_pose(rig)
	assign_action(rig, action)
	previous = {}
	for frame, quats, locs, interp in solved:
		for bone in rotating:
			q = quats[bone].copy()
			if bone in previous and previous[bone].dot(q) < 0:
				q.negate()  # take the short way round between keys
			previous[bone] = q
			pose_bone = rig.pose.bones[bone]
			pose_bone.rotation_quaternion = q
			pose_bone.keyframe_insert("rotation_quaternion", frame=frame, group=bone)
		for bone in moving:
			pose_bone = rig.pose.bones[bone]
			pose_bone.location = locs[bone]
			pose_bone.keyframe_insert("location", frame=frame, group=bone)
		if interp:
			for curve in action_fcurves(action):
				for point in curve.keyframe_points:
					if abs(point.co[0] - frame) < 0.01:
						point.interpolation = interp
	frames = [k[0] for k in keys]
	action.use_frame_range = True
	action.frame_start, action.frame_end = float(min(frames)), float(max(frames))
	action["Loop"] = bool(loop)
	action["EndsInIdle"] = bool(ends_in_idle)
	action["HoldsIdleStance"] = bool(holds_idle_stance)
	action["Boss"] = boss
	action["FPS"] = FPS
	action["Notes"] = description
	for frame, marker_name in markers:
		marker = action.pose_markers.new(marker_name)
		marker.frame = int(frame)
	reset_pose(rig)
	assign_action(rig, None)
	return action
