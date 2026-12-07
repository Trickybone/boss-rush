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
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

TOLERANCE = 0.03  # studs


def main():
	path, expected_frames, samples_file, scale = sys.argv[sys.argv.index("--") + 1 :][:4]
	expected_frames, scale = int(expected_frames), float(scale)
	name = os.path.basename(path)
	problems = []
	with open(samples_file) as handle:
		expected = json.load(handle)
	samples, animated = expected["samples"], set(expected["animated"])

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
					actual = (rig.matrix_world @ pose_bone.head) / scale
					error = (actual - Vector(expected)).length
					if error > worst:
						worst, worst_where = error, f"{bone_name} at export frame {offset}"
			if worst > TOLERANCE:
				problems.append(f"joint positions differ from the source by up to {worst:.3f} studs ({worst_where})")
	if problems:
		print(f"VERIFY_FAIL {name}: " + "; ".join(problems))
	else:
		print(f"VERIFY_OK {name}: 16 R15 bones, {expected_frames} frames, {len(animated)} animated bones, {len(samples)} sampled frames match the source (worst joint error {worst:.4f} studs)")
	sys.stdout.flush()
	os._exit(0)


main()
