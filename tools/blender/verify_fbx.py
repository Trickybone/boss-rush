"""Re-imports one exported FBX into an empty Blender and checks it. Started by
export_actions.py (you can also run it by hand):

  blender -b --factory-startup --python tools/blender/verify_fbx.py -- file.fbx <frames> <samples.json> <scale>

Checks: exactly one armature with exactly the R15 bone names (no extra bones,
no mesh); only the bones the source animates have tracks (no extra rest-pose
tracks that would override a lower-priority animation); the animation has the
expected number of frames; and, end to end,
that the JOINT POSITIONS at several frames match the source animation (this
catches wrong axes, wrong scale, missing or shifted frames). Prints
VERIFY_OK / VERIFY_FAIL.
"""

import json
import os
import sys

import bpy
import math

from mathutils import Euler, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fbx_raw  # noqa: E402
import r15_rig  # noqa: E402

TOLERANCE = 0.03  # studs


def check_raw_numbers(path, meta, problems):
	"""What Roblox's importer sees: the file's RAW numbers, with none of the
	corrections Blender makes when it re-imports. The first real import into
	Studio showed three faults a Blender re-import hides: positions 100x too big
	(the armature node carried a scale of 100), an extra top-level pose named
	after the armature with a 90 degree turn, and 180 degree rotations on limbs
	(Blender bones point along their length, so hanging limbs were 'upside
	down')."""
	summary = fbx_raw.summarise(fbx_raw.read_fbx(path))
	models, parents = summary["models"], summary["parents"]
	by_name = {m["name"]: i for i, m in models.items()}
	near = lambda values, target: all(abs(v - t) < 0.01 for v, t in zip(values, target))

	if summary["unit_scale"] is None or abs(summary["unit_scale"] - meta.get("unit_scale", 1.0)) > 1e-6:
		problems.append(f"file unit scale is {summary['unit_scale']}, expected {meta.get('unit_scale', 1.0)}")
	if summary["up_axis"] != 1:
		problems.append(f"file up axis is {summary['up_axis']}, Roblox expects 1 (Y up)")
	# Exactly one node above the skeleton: the armature node, doing nothing.
	tops = [models[i]["name"] for i in models if parents.get(i, 0) == 0]
	if tops != [r15_rig.RIG_NAME]:
		problems.append(f"top-level nodes are {tops}, expected only ['{r15_rig.RIG_NAME}']")
	node = models.get(by_name.get(r15_rig.RIG_NAME))
	if node and not (near(node["translation"], (0, 0, 0)) and near(node["rotation"], (0, 0, 0)) and near(node["pre_rotation"], (0, 0, 0)) and near(node["scaling"], (1, 1, 1))):
		problems.append(
			f"armature node is not neutral: rotation {tuple(round(v, 2) for v in node['rotation'])}, scale {tuple(round(v, 2) for v in node['scaling'])} (Roblox shows it as an extra pose)"
		)
	# The skeleton: HumanoidRootPart under the armature node, then the R15 tree.
	for bone, parent in r15_rig.PARENTS.items():
		child_id = by_name.get(bone)
		if child_id is None:
			continue
		want = parent or r15_rig.RIG_NAME
		have = models.get(parents.get(child_id, 0), {}).get("name")
		if have != want:
			problems.append(f"{bone} hangs under {have}, expected {want}")
	# The file's rotations are the authored joint rotations: at the first frame
	# every bone's raw rotation equals the pose that was baked (a bone that
	# still carried Blender's bone-axis rotation, like the old 180 degree limbs,
	# would be far off). Every node has scale 1.
	for bone, wanted in meta.get("first_pose", {}).items():
		model = models.get(by_name.get(bone))
		if model is None:
			continue
		if not near(model["scaling"], (1, 1, 1)):
			problems.append(f"{bone} has scale {tuple(round(v, 2) for v in model['scaling'])}")
			break
		seen = Euler([math.radians(a) for a in model["rotation"]], "XYZ").to_quaternion()
		off = math.degrees(2 * math.acos(min(1.0, abs(seen.dot(Quaternion(wanted))))))
		if off > 0.5:
			problems.append(f"{bone} raw rotation {tuple(round(v, 1) for v in model['rotation'])} is {off:.1f} degrees from the authored pose")
			break
	# Scale sanity: the biggest LowerTorso displacement in the file is the
	# source animation's (studs), and nothing is anywhere near 100x.
	peak = summary["translation_peak"].get("LowerTorso", 0.0)
	want_peak = meta.get("lower_torso_peak", 0.0)
	if peak > 20 or abs(peak - want_peak) > 0.05:
		problems.append(f"LowerTorso moves up to {peak:.3f} in the raw file, the animation moves {want_peak:.3f} studs")
	return peak


def main():
	path, expected_frames, samples_file, scale = sys.argv[sys.argv.index("--") + 1 :][:4]
	expected_frames, scale = int(expected_frames), float(scale)
	name = os.path.basename(path)
	problems = []
	with open(samples_file) as handle:
		meta = json.load(handle)
	samples, animated = meta["samples"], set(meta["animated"])

	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False)
	armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
	others = [o.name for o in bpy.data.objects if o.type not in ("ARMATURE", "EMPTY")]
	if len(armatures) != 1:
		problems.append(f"{len(armatures)} armatures (need 1)")
	if others:
		problems.append(f"unexpected objects exported: {others}")
	worst, worst_where = 0.0, ""
	if armatures:
		rig = armatures[0]
		# Blender's importer "connects" a bone to its parent when it happens to
		# start where the parent's tail points (e.g. Brute_Spawn, which starts 14
		# studs up); a connected bone ignores its location keys. That is a quirk of
		# this check, not of the file, so undo it before sampling.
		bpy.context.view_layer.objects.active = rig
		bpy.ops.object.mode_set(mode="EDIT")
		for edit_bone in rig.data.edit_bones:
			edit_bone.use_connect = False
		bpy.ops.object.mode_set(mode="OBJECT")
		names = sorted(b.name for b in rig.data.bones)
		if names != sorted(r15_rig.BONE_NAMES):
			problems.append(
				f"bone names differ: missing {sorted(set(r15_rig.BONE_NAMES) - set(names))}, extra {sorted(set(names) - set(r15_rig.BONE_NAMES))}"
			)
		action = rig.animation_data.action if rig.animation_data else None
		if action is None:
			problems.append("no animation in the file")
		else:
			curves = []
			for layer in getattr(action, "layers", []):
				for strip in layer.strips:
					for channelbag in strip.channelbags:
						curves.extend(channelbag.fcurves)
			if not curves and hasattr(action, "fcurves"):
				curves = list(action.fcurves)
			tracks = {c.data_path.split('"')[1] for c in curves if c.data_path.startswith("pose.bones[")}
			if tracks != animated:
				problems.append(f"animated bones differ: extra tracks {sorted(tracks - animated)}, missing tracks {sorted(animated - tracks)}")
			start = action.frame_range[0]
			frames = int(round(action.frame_range[1] - action.frame_range[0])) + 1
			if frames != expected_frames:
				problems.append(f"{frames} frames, expected {expected_frames}")
			for offset, joints in samples.items():
				bpy.context.scene.frame_set(int(round(start)) + int(offset))
				for bone_name, expected in joints.items():
					pose_bone = rig.pose.bones.get(bone_name)
					if pose_bone is None:
						continue
					# Blender reads a file in "cm" (unit factor 1) as 0.01 m per number: undo that.
					actual = (rig.matrix_world @ pose_bone.head) / (scale * meta.get("unit_scale", 1.0) / 100.0)
					error = (actual - Vector(expected)).length
					if error > worst:
						worst, worst_where = error, f"{bone_name} at export frame {offset}"
			if worst > TOLERANCE:
				problems.append(f"joint positions differ from the source by up to {worst:.3f} studs ({worst_where})")
	try:
		raw_peak = check_raw_numbers(path, meta, problems)
	except Exception as error:  # a broken or unreadable file is a failure too
		raw_peak = 0.0
		problems.append(f"could not read the raw FBX numbers: {error}")
	if problems:
		print(f"VERIFY_FAIL {name}: " + "; ".join(problems))
	else:
		print(f"VERIFY_OK {name}: 16 R15 bones, {expected_frames} frames, {len(animated)} animated bones, {len(samples)} sampled frames match the source (worst joint error {worst:.4f} studs); raw file: studs scale, neutral armature node, zero rest rotations, LowerTorso peak {raw_peak:.2f})")
	sys.stdout.flush()
	os._exit(0)


main()
