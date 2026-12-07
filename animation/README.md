# Boss animations (Blender pipeline)

Boss animations are made in Blender, checked by script, exported as FBX, then
imported and published from Roblox Studio. The game code does not change for
this step: a published animation is just an id.

## What is in here

| File | What it is |
|---|---|
| `R15_Boss_Rig.blend` | The ONE shared rig: an R15 skeleton (16 bones) plus a blocky preview body. Every boss uses it. |
| `Brute.blend` | The Brute's actions `Brute_Spawn` and `Brute_Idle` on a copy of that rig (the preview body is Brute-red). |
| `export/` | FBX files made by the export script (ignored by git: regenerate them). |

Scripts are in `tools/blender/`: `r15_rig.py` (rig definition + keyframing
helpers), `build_rig.py`, `author_brute.py` (the Brute's poses),
`validate_rig.py`, `export_actions.py` + `verify_fbx.py`, `preview_frames.py`.

## Why one rig for every boss?

Bosses are normal R15 avatars, scaled up (the Brute is x2) and dressed with
welded costume parts. They have no custom skeleton, so an R15 animation plays
on any of them, costume included. Animate at **scale 1**; the game scales the
whole character. A boss only needs its own armature if it ever gets a
non-humanoid mesh.

## Rig rules (the validator enforces these)

- 1 Blender unit = 1 stud. Scene at **30 fps**.
- **Z is up. The character faces +Y; its right side is +X.** (Blender
  (x, y, z) becomes Roblox (x, z, -y), so +Y is Roblox's forward, -Z.)
- The rig object itself has no location, rotation, scale or parent.
- Bone names are the R15 **part** names, which is what Roblox's importer
  matches: `HumanoidRootPart`, `LowerTorso`, `UpperTorso`, `Head`,
  `Left/RightUpperArm`, `LowerArm`, `Hand`, `Left/RightUpperLeg`, `LowerLeg`,
  `Foot`. Each bone's custom property `RobloxJoint` names the Motor6D that
  moves it (`Root`, `Waist`, `Neck`, `RightShoulder`, `RightElbow`,
  `RightWrist`, `RightHip`, `RightKnee`, `RightAnkle`, and the Left ones).
- Never rename, add, delete, re-parent or move bones. Never scale bones.
- Rotate with quaternions. Only `HumanoidRootPart` and `LowerTorso` may be
  moved (location keys); everything else only rotates.
- Action names are `<Boss>_<Animation>`, for example `Brute_Idle`. A looping
  action has the custom property `Loop = True`, and its last frame must equal
  its first. A `<Boss>_Spawn` must end in the first pose of `<Boss>_Idle`.
- Only keys inside the action's frame range; a bone that never moves gets no keys.

## Daily use

All commands from the repo folder. Use `--factory-startup` so Blender doesn't
load add-ons. If `blender` is not on your PATH, use the full path to
`blender.exe`.

```powershell
# 1. Look at / edit: just double-click animation/Brute.blend, or from the script:
blender -b --factory-startup --python tools/blender/author_brute.py
# 2. Check it (exit code 1 = something failed):
blender -b --factory-startup animation/Brute.blend --python tools/blender/validate_rig.py
# 3. Export every action to animation/export/*.fbx and re-import each one to check it:
blender -b --factory-startup animation/Brute.blend --python tools/blender/export_actions.py
# Optional: a picture of some frames (side view, character faces right):
blender -b --factory-startup animation/Brute.blend --python tools/blender/preview_frames.py -- --action Brute_Spawn --frames 1,21,56,96 --out spawn.png
```

How the animation is authored: `author_brute.py` holds the poses as written-out
keyframe tables (what the body does at each key frame, with a comment on why:
anticipation, impact, follow-through, settle). It is a keyframing tool for
hand-written poses, not a motion generator. You can also open `Brute.blend`
and edit the keys by hand in the Dope Sheet or Graph Editor; run the validator
afterwards. Re-running `author_brute.py` rebuilds `Brute.blend` from the script
and replaces hand edits made in the file, so pick one place to edit.

The exporter writes rig-only FBX (never the preview body), with no extra
leaf bones, every frame baked. A looping action is exported without its
duplicate last frame so the loop doesn't stutter. Each FBX is re-imported in a
fresh Blender and the joint positions at several frames are compared with the
source animation (this catches wrong axes, scale and frame counts).

## New boss checklist

1. Copy `Brute.blend` to `<Boss>.blend`, delete the Brute actions, tint the preview body.
2. Copy `author_brute.py` to `author_<boss>.py`; write that boss's poses.
3. Keep the file/action names `<Boss>_Spawn`, `<Boss>_Idle`, ...
4. Validate, export, then follow the Roblox steps below.

## Manual steps in Roblox Studio (cannot be automated)

Only one agent or person may drive Studio at a time (see `CLAUDE.md`).

1. Put an R15 rig in Studio (Avatar tab, Rig Builder, R15). The animation is
   imported onto that rig.
2. Open the Animation Editor, select the rig, and import the FBX (the editor's
   menu has an import-from-FBX option; names vary a little between Studio
   versions). The bone names above are what it matches.
3. Look at the result in the editor. **Check these three things on the first
   import, because they were checked only inside Blender, not in Studio:**
   - the Brute faces forward (not backward or sideways);
   - the size is right: the Spawn fall should start about 14 studs above the
     ground. If it is 100 times too big or small, re-export with
     `-- --scale <factor>`;
   - the poses match the Blender preview (no twisted limbs).
4. Set the animation priority: **Action** for attacks and Spawn, **Idle** for
   Idle (stagger, phase changes and death will be Action4 or Action3 later).
   Turn on **Looping** for `Brute_Idle`.
5. **Publish to Roblox** from the Animation Editor under the account or group
   that owns the game. This is the step that gives the animation its id.
6. Copy the real `rbxassetid://<number>` it shows. Nothing in the project uses
   an animation id yet: no id has been created or published. Ids will go in
   the boss data file once the controller code exists (a later task).

## What this does not include yet

- Basic, heavy, dash, area and ultimate attacks, hit reactions, stagger,
  phase transitions and death. The Brute's Spawn and Idle come first so the
  pipeline can be proven in Studio before more is built on it.
- The Roblox-side controller (playing the animations in the game) and
  attack-marker timing against damage windows.
- Testing in Studio. Everything above is verified in Blender only.
