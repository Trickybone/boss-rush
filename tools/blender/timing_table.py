"""Prints a Markdown table of every action in the open .blend: frame count,
fps, length, whether it loops, and each marker's frame and time. Paste it in
animation/README.md so the server's timing and the animation can be lined up.

  blender -b --factory-startup animation/Brute.blend --python tools/blender/timing_table.py

Marker time = (marker frame - first frame) / fps, i.e. seconds after the
animation starts playing.
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

ORDER = ["Idle", "Spawn", "Smash", "Slam", "Charge", "Leap", "HitReact", "Stagger", "PhaseTransition", "Death"]


def sort_key(action):
	animation = action.name.partition("_")[2]
	return ORDER.index(animation) if animation in ORDER else len(ORDER)


def main():
	print("TABLE_BEGIN")
	print("| Action | Frames | fps | Length | Loops | Markers (frame, seconds from start) |")
	print("|---|---|---|---|---|---|")
	for action in sorted(bpy.data.actions, key=sort_key):
		first, last = int(action.frame_start), int(action.frame_end)
		frames = last - first + 1
		exported = frames - 1 if action.get("Loop") else frames  # a loop drops its duplicate last frame
		markers = ", ".join(
			f"**{m.name}** f{m.frame} ({(m.frame - first) / r15_rig.FPS:.3f} s)" for m in sorted(action.pose_markers, key=lambda m: m.frame)
		)
		length = f"{(last - first) / r15_rig.FPS:.2f} s"
		print(f"| `{action.name}` | {exported} | {r15_rig.FPS} | {length} | {'yes' if action.get('Loop') else 'no'} | {markers or '-'} |")
	print("TABLE_END")
	sys.stdout.flush()
	os._exit(0)


main()
