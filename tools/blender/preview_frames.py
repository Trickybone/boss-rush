"""Renders chosen frames of an action into one contact-sheet PNG, so a pose can
be judged without opening Blender. Nothing in the .blend is changed or saved.

  blender -b animation/Brute.blend --python tools/blender/preview_frames.py -- \
      --action Brute_Spawn --frames 1,9,15,19,21,23 --out sheet.png [--view side|front]
      [--height 22] [--cols 6]

Side view: the character faces the RIGHT of the image.
"""

import argparse
import math
import os
import sys

import bpy
import numpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402


def parse():
	args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	parser = argparse.ArgumentParser()
	parser.add_argument("--action", required=True)
	parser.add_argument("--frames", required=True)
	parser.add_argument("--out", required=True)
	parser.add_argument("--view", default="side")
	parser.add_argument("--height", type=float, default=8.0, help="visible height in studs")
	parser.add_argument("--centre-z", type=float, default=3.0)
	parser.add_argument("--cols", type=int, default=6)
	parser.add_argument("--tile", default="300x380")
	return parser.parse_args(args)


def main():
	options = parse()
	scene = bpy.context.scene
	rig = bpy.data.objects[r15_rig.RIG_NAME]
	r15_rig.assign_action(rig, bpy.data.actions[options.action])
	tile_w, tile_h = (int(v) for v in options.tile.split("x"))

	scene.render.engine = "BLENDER_WORKBENCH"
	scene.render.resolution_x, scene.render.resolution_y = tile_w, tile_h
	scene.render.film_transparent = False
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_cavity = False
	scene.view_settings.view_transform = "Standard"
	world = bpy.data.worlds.new("PreviewWorld") if not scene.world else scene.world
	scene.world = world
	world.color = (0.72, 0.78, 0.86)

	# Ground slab so feet-planting and ground contact can be judged.
	import bmesh

	mesh = bpy.data.meshes.new("PreviewGround")
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	for vert in bm.verts:
		vert.co = Vector((vert.co.x * 40, vert.co.y * 40, vert.co.z * 0.1 - 0.05))
	bm.to_mesh(mesh)
	bm.free()
	ground_material = bpy.data.materials.new("PreviewGroundMat")
	ground_material.diffuse_color = (0.35, 0.40, 0.33, 1)
	mesh.materials.append(ground_material)
	ground = bpy.data.objects.new("PreviewGround", mesh)
	scene.collection.objects.link(ground)

	camera_data = bpy.data.cameras.new("PreviewCam")
	camera_data.type = "ORTHO"
	camera_data.ortho_scale = options.height * tile_h / tile_w if tile_h > tile_w else options.height
	camera_data.ortho_scale = options.height * max(tile_w, tile_h) / tile_h
	camera = bpy.data.objects.new("PreviewCam", camera_data)
	scene.collection.objects.link(camera)
	scene.camera = camera
	if options.view == "side":
		camera.location = (30, 0, options.centre_z)
		camera.rotation_euler = (math.radians(90), 0, math.radians(90))
	else:
		camera.location = (0, -30, options.centre_z)
		camera.rotation_euler = (math.radians(90), 0, 0)

	frames = [int(f) for f in options.frames.split(",")]
	tiles = []
	temp = os.path.join(os.path.dirname(os.path.abspath(options.out)), "_tile.png")
	for frame in frames:
		scene.frame_set(frame)
		scene.render.filepath = temp
		bpy.ops.render.render(write_still=True)
		image = bpy.data.images.load(temp, check_existing=False)
		pixels = numpy.empty(len(image.pixels), dtype=numpy.float32)
		image.pixels.foreach_get(pixels)
		tiles.append(pixels.reshape(tile_h, tile_w, 4))
		bpy.data.images.remove(image)
	os.remove(temp)

	cols = min(options.cols, len(tiles))
	rows = math.ceil(len(tiles) / cols)
	sheet = numpy.ones((rows * tile_h, cols * tile_w, 4), dtype=numpy.float32)
	for index, tile in enumerate(tiles):
		row, col = divmod(index, cols)
		top = (rows - 1 - row) * tile_h  # image rows count from the bottom
		sheet[top : top + tile_h, col * tile_w : (col + 1) * tile_w] = tile
	out = bpy.data.images.new("sheet", cols * tile_w, rows * tile_h)
	out.pixels.foreach_set(sheet.reshape(-1))
	out.filepath_raw = options.out
	out.file_format = "PNG"
	out.save()
	print(f"PREVIEW_SAVED {options.out} frames={frames}")


main()
