"""Builds animation/R15_Boss_Rig.blend: the one shared R15 rig (plus a blocky
preview body that is never exported). Re-running it replaces the file.

  blender -b --factory-startup --python tools/blender/build_rig.py
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r15_rig  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(REPO, "animation", "R15_Boss_Rig.blend")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "R15_Boss_Rig"
rig_collection = bpy.data.collections.new("Rig")
proxy_collection = bpy.data.collections.new("Preview_Body (never exported)")
scene.collection.children.link(rig_collection)
scene.collection.children.link(proxy_collection)

rig = r15_rig.build_rig(rig_collection, scene)
r15_rig.build_proxy(rig, proxy_collection)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print(f"R15_RIG_SAVED {OUT} bones={len(r15_rig.BONE_NAMES)}")
