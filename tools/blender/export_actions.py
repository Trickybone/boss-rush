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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def parse():
	args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	options = {"out": os.path.join(REPO, "animation", "export"), "actions": None, "scale": 1.0}
	for flag, key in (("--out", "out"), ("--actions", "actions"), ("--scale", "scale")):
		if flag in args:
			value = args[args.index(flag) + 1]
			options[key] = float(value) if key == "scale" else value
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


def main():
	options = parse()
	scene = bpy.context.scene
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	os.makedirs(options["out"], exist_ok=True)
	failures = 0
	exported = []

	for action in sorted(bpy.data.actions, key=lambda a: a.name):
		if options["actions"] and action.name not in options["actions"]:
			continue
		looping = bool(action.get("Loop"))
		first = int(action.frame_start)
		last = int(action.frame_end) - (1 if looping else 0)
		r15_rig.assign_action(rig, action)
		scene.frame_start, scene.frame_end = first, last
		scene.frame_set(first)

		bpy.ops.object.select_all(action="DESELECT")
		rig.select_set(True)
		bpy.context.view_layer.objects.active = rig
		path = os.path.join(options["out"], f"{action.name}.fbx")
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
			apply_unit_scale=True,
			apply_scale_options="FBX_SCALE_NONE",
			primary_bone_axis="Y",
			secondary_bone_axis="X",
			armature_nodetype="NULL",
		)
		frames = last - first + 1
		print(f"EXPORTED {path} frames={frames} loop={looping}")
		# Where the key moments are (seconds after the animation starts), for
		# adding Studio markers by hand and for lining up the server's timing.
		with open(os.path.join(options["out"], f"{action.name}.markers.json"), "w") as handle:
			json.dump(
				{
					"action": action.name, "fps": r15_rig.FPS, "frames": frames, "loop": looping,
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
		exported.append((path, frames, {"samples": sample_joints(rig, action, first, last), "animated": animated}))
	r15_rig.assign_action(rig, None)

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
