"""Exports each action of a boss .blend as its own FBX (rig only, no preview
body), then re-imports every FBX in a second Blender to check it.

  blender -b --factory-startup animation/Brute.blend --python tools/blender/export_actions.py -- \
      [--out animation/export] [--actions Brute_Idle,Brute_Spawn] [--scale 1.0]

Output: <out>/<ActionName>.fbx. Run validate_rig.py first.
Looping actions (custom property Loop = True) are exported WITHOUT their last
frame: it duplicates the first, and keeping it would make the loop stutter.
Exit code 1 if any export or re-import check failed.
"""

import json
import os
import subprocess
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def parse():
	args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	options = {"out": os.path.join(REPO, "animation", "export"), "actions": None, "scale": 1.0, "fbx_units": False}
	for flag, key in (("--out", "out"), ("--actions", "actions"), ("--scale", "scale")):
		if flag in args:
			value = args[args.index(flag) + 1]
			options[key] = float(value) if key == "scale" else value
	if "--fbx-units" in args:
		options["fbx_units"] = True  # Roblox docs' "FBX Unit Scale" (file says 100 cm per unit); see README
	if options["actions"]:
		options["actions"] = options["actions"].split(",")
	return options


def sample_joints(rig, action, first, last):
	"""Joint (bone head) positions of the SOURCE animation at several frames:
	what the re-imported FBX has to reproduce. {offset from first frame: {bone: [x, y, z]}}"""
	r15_rig.assign_action(rig, action)
	picks = sorted({0, last - first, (last - first) // 4, (last - first) // 2, 3 * (last - first) // 4})
	picks += [i for i in range(0, last - first + 1, 7) if i not in picks]
	samples = {}
	for offset in picks:
		bpy.context.scene.frame_set(first + offset)
		samples[offset] = {pb.name: list(pb.head) for pb in rig.pose.bones}
	return samples


# ---------------------------------------------------------------------------
# The EXPORT RIG. Roblox's importer reads the FBX's raw numbers: it does not
# undo Blender's axis conversion, and it ignores a bone's rest orientation. So
# the file must already be in Roblox's frame: Y up, -Z forward, every bone's
# rest rotation zero, the armature node doing nothing. Blender's own bones
# point along their length (a hanging arm points down), which makes every
# limb "rotated 180 degrees" in the file. So for each export we build a plain
# copy of the rig in Roblox coordinates, with every bone oriented the same,
# and copy the animation onto it (bake_export_action). The authored rig and
# its Blender animation never change.
# ---------------------------------------------------------------------------

# Blender (x, y, z) -> Roblox (x, z, -y), as a rotation.
TO_ROBLOX = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
EXPORT_SUFFIX = "_src"


def build_export_rig(scene):
	"""A rig named RIG_NAME in Roblox coordinates; its object is turned +90 degrees
	about X so that Blender's own Z-up -> Y-up export rotation cancels out and the
	armature node in the file is the identity."""
	data = bpy.data.armatures.new(r15_rig.RIG_NAME + "_export")
	obj = bpy.data.objects.new(r15_rig.RIG_NAME, data)
	scene.collection.objects.link(obj)
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	for row in r15_rig.BONES:
		bone = data.edit_bones.new(row["name"])
		bone.head = TO_ROBLOX @ Vector(row["head"])
		bone.tail = bone.head + Vector((0, 0.2, 0))  # every bone points the same way: rest rotation = zero
		bone.roll = 0.0
	for row in r15_rig.BONES:
		if row["parent"]:
			data.edit_bones[row["name"]].parent = data.edit_bones[row["parent"]]
	bpy.ops.object.mode_set(mode="OBJECT")
	obj.rotation_euler = (1.5707963267948966, 0.0, 0.0)
	for pose_bone in obj.pose.bones:
		pose_bone.rotation_mode = "QUATERNION"
	return obj


def bake_export_action(scene, source, export, action, first, last, name):
	"""Plays `action` on the source rig and writes the same motion, in Roblox
	axes, as one key per frame on the export rig. Returns the peak LowerTorso
	displacement in studs and the first frame's rotations (what verify_fbx checks
	the raw file against)."""
	r15_rig.assign_action(source, action)
	data = bpy.data.actions.new(name)
	data.use_fake_user = False
	export.animation_data_create()
	export.animation_data.action = data
	previous = {}
	peak = 0.0
	first_pose = {}
	for frame in range(first, last + 1):
		scene.frame_set(frame)
		# Rotation of each bone relative to its rest, in armature space, in Roblox axes.
		delta = {}
		for pose_bone in source.pose.bones:
			rest = pose_bone.bone.matrix_local.to_3x3()
			moved = pose_bone.matrix.to_3x3() @ rest.inverted()
			delta[pose_bone.name] = TO_ROBLOX @ moved @ TO_ROBLOX.inverted()
		for row in r15_rig.BONES:
			name = row["name"]
			if name == "HumanoidRootPart":
				continue  # never animated (Roblox ignores it)
			parent = delta[row["parent"]]
			quaternion = (parent.inverted() @ delta[name]).to_quaternion()
			if name in previous and previous[name].dot(quaternion) < 0:
				quaternion.negate()  # shortest way round between frames
			previous[name] = quaternion.copy()
			if frame == first:
				first_pose[name] = list(quaternion)
			target = export.pose.bones[name]
			target.rotation_quaternion = quaternion
			target.keyframe_insert("rotation_quaternion", frame=frame)
			if name in r15_rig.LOCATION_BONES:
				pose_bone = source.pose.bones[name]
				move = TO_ROBLOX @ (pose_bone.head - pose_bone.bone.head_local)
				target.location = move
				target.keyframe_insert("location", frame=frame)
				peak = max(peak, max(abs(move.x), abs(move.y), abs(move.z)))
	return peak, first_pose


def main():
	options = parse()
	scene = bpy.context.scene
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	os.makedirs(options["out"], exist_ok=True)
	failures = 0
	exported = []
	# The file's armature node must be called R15_Boss_Rig, so the authored rig
	# steps aside while the export rig (see build_export_rig) carries that name.
	rig.name = r15_rig.RIG_NAME + EXPORT_SUFFIX
	export_rig = build_export_rig(scene)
	# Blender writes 1 unit = 1 m as 100 cm and scales the armature node by 100 to
	# do it. Roblox applied that 100 as is. Telling Blender "1 unit = 1 cm" while
	# exporting makes every number in the file a plain stud value with scale 1.
	saved_scale_length = scene.unit_settings.scale_length
	if not options["fbx_units"]:
		scene.unit_settings.scale_length = 0.01

	for action in sorted(bpy.data.actions, key=lambda a: a.name):
		if options["actions"] and action.name not in options["actions"]:
			continue
		name = action.name
		looping = bool(action.get("Loop"))
		first = int(action.frame_start)
		last = int(action.frame_end) - (1 if looping else 0)
		scene.frame_start, scene.frame_end = first, last
		samples = sample_joints(rig, action, first, last)
		action.name = name + "_src"  # the export action takes the real name (it becomes the FBX take)
		peak, first_pose = bake_export_action(scene, rig, export_rig, action, first, last, name)
		scene.frame_set(first)

		bpy.ops.object.select_all(action="DESELECT")
		export_rig.select_set(True)
		bpy.context.view_layer.objects.active = export_rig
		path = os.path.join(options["out"], f"{name}.fbx")
		bpy.ops.export_scene.fbx(
			filepath=path,
			use_selection=True,
			object_types={"ARMATURE"},  # never the preview body
			use_armature_deform_only=False,
			add_leaf_bones=False,  # no extra *_end bones
			bake_anim=True,
			bake_anim_use_all_bones=True,
			bake_anim_use_nla_strips=False,
			bake_anim_use_all_actions=False,
			bake_anim_force_startend_keying=True,
			bake_anim_step=1.0,
			bake_anim_simplify_factor=0.0,  # keep every frame exactly
			axis_forward="-Z",
			axis_up="Y",
			global_scale=options["scale"],
			# Scale: the numbers in the file are studs, node scale 1 (scale_length
			# trick above). --fbx-units writes Roblox's documented "FBX Unit Scale"
			# variant instead (file unit factor 100, see README).
			apply_unit_scale=True,
			apply_scale_options="FBX_SCALE_UNITS" if options["fbx_units"] else "FBX_SCALE_NONE",
			primary_bone_axis="Y",
			secondary_bone_axis="X",
			armature_nodetype="NULL",
		)
		frames = last - first + 1
		print(f"EXPORTED {path} frames={frames} loop={looping}")
		# Where the key moments are (seconds after the animation starts), for
		# adding Studio markers by hand and for lining up the server's timing.
		with open(os.path.join(options["out"], f"{name}.markers.json"), "w") as handle:
			json.dump(
				{
					"action": name, "fps": r15_rig.FPS, "frames": frames, "loop": looping,
					"markers": [
						{"name": m.name, "frame": m.frame, "seconds": round((m.frame - first) / r15_rig.FPS, 4)}
						for m in sorted(action.pose_markers, key=lambda m: m.frame)
					],
				},
				handle, indent="	",
			)
		# The exporter always writes a (constant) track for the root bone; Roblox
		# has no joint for it and ignores it.
		animated = sorted({c.data_path.split('"')[1] for c in r15_rig.action_fcurves(action) if c.data_path.startswith('pose.bones[')} | {"HumanoidRootPart"})
		exported.append((path, frames, {
			"samples": samples, "animated": animated, "lower_torso_peak": peak, "first_pose": first_pose,
			"unit_scale": 100.0 if options["fbx_units"] else 1.0,
		}))
		# The export action has done its job; the next one starts clean.
		made = export_rig.animation_data.action
		export_rig.animation_data.action = None
		bpy.data.actions.remove(made)
		action.name = name
	r15_rig.assign_action(rig, None)
	rig.name = r15_rig.RIG_NAME
	scene.unit_settings.scale_length = saved_scale_length

	verifier = os.path.join(os.path.dirname(os.path.abspath(__file__)), "verify_fbx.py")
	for path, frames, expected in exported:
		samples_file = os.path.join(tempfile.gettempdir(), "boss_rush_fbx_samples.json")
		with open(samples_file, "w") as handle:
			json.dump(expected, handle)
		result = subprocess.run(
			[bpy.app.binary_path, "-b", "--factory-startup", "--python", verifier, "--", path, str(frames), samples_file, str(options["scale"])],
			capture_output=True, text=True,
		)
		lines = [l for l in result.stdout.splitlines() if l.startswith(("VERIFY_OK", "VERIFY_FAIL"))]
		for line in lines:
			print(line)
		if not lines or any(l.startswith("VERIFY_FAIL") for l in lines):
			failures += 1
			if not lines:
				print(f"VERIFY_FAIL {path}: the check did not run\n{result.stdout[-800:]}{result.stderr[-400:]}")
	print(f"EXPORT_RESULT {len(exported)} exported, {failures} failed re-import check")
	sys.stdout.flush()
	os._exit(1 if failures or not exported else 0)


main()
