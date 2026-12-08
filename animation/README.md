# Boss animations (Blender pipeline)

Boss animations are made in Blender, checked by script, exported as FBX, then
imported and published from Roblox Studio. The game code does not change for
this step: a published animation is just an id.

## What is in here

| File | What it is |
|---|---|
| `R15_Boss_Rig.blend` | The ONE shared rig: an R15 skeleton (16 bones) plus a blocky preview body. Every boss uses it. |
| `Brute.blend` | The Brute's 10 actions (below) on a copy of that rig (the preview body is Brute-red). |
| `export/` | FBX files and `*.markers.json` made by the export script (ignored by git: regenerate them). |

Scripts are in `tools/blender/`: `r15_rig.py` (rig definition + keyframing
helpers), `build_rig.py`, `author_brute.py` (the Brute's poses), `validate_rig.py`,
`export_actions.py` + `verify_fbx.py`, `timing_table.py`, `preview_frames.py`.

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
- Rotate with quaternions. **`HumanoidRootPart` is never keyed**: it is the
  physics root and has no joint, so Roblox ignores anything on it. The whole
  body (crouching, hopping, falling, lying down) moves through **`LowerTorso`**,
  the only bone that may have location keys. The exporter still writes a
  constant track for `HumanoidRootPart`; that is expected and harmless.
- Animations never travel or gain height on their own, except as a visual
  pose: the game's physics moves the boss (dash, leap). (Spawn's fall from 14
  studs up and Death's lying pose are body offsets, not physics.)
- Action names are `<Boss>_<Animation>`, for example `Brute_Idle`. A looping
  action has the custom property `Loop = True`, and its last frame equals its
  first. Every action except Death ends in the first pose of `<Boss>_Idle`.
- Every action keys all 15 non-root bones. (A clip that keyed only some bones
  would still export rest-pose tracks for the rest, which would override a
  lower-priority animation in Roblox.) Hit React therefore keys the legs too,
  holding the idle stance.
- Only keys inside the action's frame range; each action has the named
  markers listed below.

## The Brute's actions, timing and markers

Time is measured from the animation's first frame at 30 fps: a marker on frame
`f` is `(f - first frame) / 30` seconds after the animation starts playing.
"Frames" is what the FBX contains (a looping action drops its duplicate last
frame). Regenerate this table with `timing_table.py`.

| Action | Frames | fps | Length | Loops | Markers (frame, seconds from start) |
|---|---|---|---|---|---|
| `Brute_Idle` | 96 | 30 | 3.20 s | yes | - |
| `Brute_Spawn` | 96 | 30 | 3.17 s | no | **Impact** f21 (0.667 s), **Roar** f56 (1.833 s) |
| `Brute_Smash` | 28 | 30 | 0.90 s | no | **Impact** f8 (0.233 s) |
| `Brute_Slam` | 64 | 30 | 2.10 s | no | **Impact** f19 (0.600 s) |
| `Brute_Charge` | 61 | 30 | 2.00 s | no | **DashStart** f11 (0.333 s), **DashEnd** f37 (1.200 s) |
| `Brute_Leap` | 66 | 30 | 2.17 s | no | **Launch** f5 (0.133 s), **Impact** f28 (0.900 s) |
| `Brute_HitReact` | 18 | 30 | 0.57 s | no | **Hit** f3 (0.067 s) |
| `Brute_Stagger` | 48 | 30 | 1.57 s | no | **Hit** f4 (0.100 s) |
| `Brute_PhaseTransition` | 66 | 30 | 2.17 s | no | **Roar** f20 (0.633 s) |
| `Brute_Death` | 96 | 30 | 3.17 s | no | **GroundHit** f67 (2.200 s) |

How each action lines up with the server (`src/shared/Bosses/Brute.luau`
and `BossAbilities.luau`). The validator checks the first four rows against the boss file:

| Action | Ability | Marker means | Checked against the server |
|---|---|---|---|
| `Brute_Smash` | main attack, `Cooldown` 1.0 | `Impact` = the hammer blow | lasts 0.90 s, inside the 1.0 s `Cooldown` |
| `Brute_Slam` | Q, `WindUp` 0.6 | `Impact` = fists hit the ground | `Impact` at 0.600 s = `WindUp` |
| `Brute_Charge` | E, `WindUp` 0.35, `Duration` 0.85, `BusyTime` 1.2 | `DashStart` = the sprint begins; `DashEnd` = it stops | `DashStart` 0.333 s ~ `WindUp` (within one frame); `DashEnd` 1.200 s = `BusyTime` |
| `Brute_Leap` | R, `AirTime` 0.9 | `Launch` = leaves the ground; `Impact` = crash landing | `Impact` at 0.900 s = `AirTime` |
| `Brute_HitReact`, `Brute_Stagger` | when damaged | `Hit` = the blow | none (no server number) |
| `Brute_PhaseTransition` | enrage | `Roar` = the eruption | none |
| `Brute_Death` | dying | `GroundHit` = the body lands | none |
| `Brute_Spawn` | round start | `Impact` = lands; `Roar` = chest bursts out | none |

Things to know when the game plays these (all for the later controller work):

- **Smash has no `WindUp`: the server hits on the click.** `fireMelee` in
  `Combat.luau` damages immediately, but the animation's blow lands 0.233 s
  after it starts. Until the server gets a small hit delay (game code, not part
  of this task) the damage arrives about 0.23 s before the visible blow. The
  windup is already as short as it can read (7 frames).
- **Charge:** the server starts the dash after `WindUp` (0.35 s); the animation
  reaches its first sprint pose at 0.333 s. Frames 11-37 are two full strides
  whose last pose equals the first, so they can be looped if a dash lasts
  longer (set the loop region in Studio). Frames 37-61 are a visual skid after
  `BusyTime` (1.2 s) ends; the boss may act again while it finishes.
- **Leap:** the server throws the boss up at once and he lands at 0.9 s, so the
  animation starts its (very short) crouch immediately and its tuck and
  unfold follow the arc; no height is keyed.
- **Hit React / Stagger** flinch from the idle stance and return to it.
  **Death** ends lying face down and is meant to be held (do not loop; stop on
  the last frame). The Humanoid state will also change on death, so how the
  body behaves after the animation is controller work.
- Each exported FBX has a `<Action>.markers.json` next to it with the marker
  names, frames and seconds. Studio does not read Blender markers: add the
  same names as animation events (keyframe markers) by hand in the Animation
  Editor if the controller will use them.
- The animations were authored against the numbers on the `playtest` branch
  (Charge `Duration` 0.85, `BusyTime` 1.2; Smash `Reach` 8), which come from the
  larger-arena retune (`claude/scale-numbers-bbe2ff`). `main` still has the
  older Charge numbers (0.6 / 0.95), so on `main` the validator reports the
  Charge `DashEnd` check as a mismatch until that retune lands. To check against
  another copy of the boss file: `-- --boss-dir <path to src/shared/Bosses>`.

## Warlock and Summoner: data and animation mapping

Read from `src/shared/Bosses/*.luau` and `BossAbilities.luau`. Only Scale, WalkSpeed,
Range and Radius differ between `main` and `playtest` (Warlock Scale 1.3 vs 1.6,
WalkSpeed 18 vs 23); every WindUp, Delay, BusyTime and Cooldown below is the same on
both, so the animation timings do not depend on which branch is merged.

**Warlock** (Scale 1.6, dark and deliberate)

| Requested animation | Game ability | Server timing | Status |
|---|---|---|---|
| Spawn, Idle | none (client-side visuals) | none | **batch 1, done** |
| Attack (basic projectile) | `Fireball` (Projectile, fired **on click**, Cooldown 0.8, no WindUp) | Release must be early; clip must fit 0.8 s | **batch 1, done** |
| Heavy magical attack | `Meteor` (R): Kind Meteor, BusyTime 0.3, Delay 1.6 before the rock lands | cast ends ~0.3 s, impact at the Delay | **batch 2, done** |
| AoE magical attack | `Nova` (Q): Kind Slam, WindUp 0.7 | impact at 0.7 s | **batch 2, done** |
| Teleport | `Blink` (E): Kind Blink, instant | vanish pose must be at the very start | **batch 2, done** |
| Hit reaction, stagger, death | none (reuse the Brute's markers) | none | **batch 2, done** |

**Summoner** (Scale 1.6, strategic controller)

| Requested animation | Game ability | Server timing | Status |
|---|---|---|---|
| Summon minions | `Raise` (Q): Kind Summon, WindUp 0.8, Count 3 | minions appear at 0.8 s | **batch 3, done:** `Summoner_Summon` |
| Command minions | **no matching ability** (minions follow fixed AI) | none | **batch 3, done:** `Summoner_Command`, a gesture not tied to any ability |
| Projectile attack | `Soul Bolt` (Projectile, on click, Cooldown 0.7) | Release early, clip within 0.7 s | **batch 3, done:** `Summoner_Attack` |
| AoE summoning attack | `Repel` (R): Kind Slam, WindUp 0.6 (a push, not a summon) | impact at 0.6 s | **batch 3, done:** `Summoner_Repel` |
| Teleport | `Shadowstep` (E): Kind Blink | instant | **batch 3, done:** `Summoner_Shadowstep` |
| Portals | no ability; leave a marker only | none | no clip (no ability, no VFX) |

### Warlock batch 1 timing

| Animation | Frames | Length | Markers | Matches server? |
|---|---|---|---|---|
| Warlock_Idle | 120 loop | 4.0 s | none | n/a |
| Warlock_Spawn | 96 | 3.17 s | Appear 0.233 s, Cast 1.833 s | n/a (no server spawn timing) |
| Warlock_Attack | 24 | 0.77 s | Release 0.133 s | length inside the 0.8 s Fireball Cooldown (checked). **The server spawns the Fireball on the click itself**, so the ball leaves ~0.13 s before the hand does; same kind of gap as the Brute's Smash. |

### Warlock batch 2 timing

| Animation | Frames | Length | Markers | Matches server? |
|---|---|---|---|---|
| Warlock_Meteor | 72 | 2.37 s | Cast 0.200 s, Impact 1.600 s | Impact = Meteor `Delay` 1.6 (checked). The server is busy only `BusyTime` 0.3 s, so the hands stay up while he can already move: play it at Action priority, or stop it early if he walks. |
| Warlock_Nova | 60 | 1.97 s | Impact 0.700 s | = Nova (Slam) `WindUp` 0.7 (checked) |
| Warlock_Blink | 20 | 0.63 s | Arrive 0.000 s | the server teleports on the click, so the clip is the arrival; put a vanish effect at the old spot, not in this clip |
| Warlock_HitReact | 18 | 0.57 s | Hit 0.067 s | no server timing |
| Warlock_Stagger | 46 | 1.50 s | Hit 0.100 s | no server timing |
| Warlock_Death | 96 | 3.17 s | GroundHit 2.200 s | no server timing; hold the last frame |

Files: `animation/Warlock.blend` (made by `tools/blender/author_warlock.py`),
exports in `animation/export/Warlock/` (gitignored, regenerate with
`export_actions.py -- --out animation/export/Warlock`).

## Known import pitfalls

**The first Studio import (Animation Editor > Import > From File) of `Brute_Spawn`
and `Brute_Charge` showed three faults that Blender's own re-import hid.** Roblox
reads the FBX's raw numbers; Blender silently corrects units and axes when it
re-imports, so the old verify step passed a file Roblox saw as broken:

1. **100x scale.** Blender writes "1 unit = 1 m" as centimetres and scales the
   armature node by 100; Roblox applied that 100 as is (Spawn's 14 stud fall
   became about 1400).
2. **An extra top-level pose named `R15_Boss_Rig`** turned (90, 0, 180), with
   `LowerTorso` hanging under it. Blender's Z-up to Y-up conversion turns the
   armature node by -90 degrees about X.
3. **Limbs about 170-180 degrees off.** Blender bones point along their length,
   so every hanging limb has a 180 degree rest rotation in the file, and
   Roblox read the raw rotations as the joint rotations.

**The fix (in `export_actions.py`):** every action is copied onto a temporary
*export rig* (`build_export_rig`, `bake_export_action`) before it is exported.
It has the same bone names and hierarchy, but sits in Roblox's frame: Y up, -Z
forward, every bone pointing the same way (so every rest rotation is zero) and
the armature object turned +90 degrees so Blender's own -90 cancels out and the
armature node in the file is the identity. The motion is copied frame by frame
(one key per frame, rotations converted to Roblox axes); the authored rig and
the `.blend` files are never changed. Scale: the scene is switched to "1 unit =
1 cm" during the export so the file holds plain stud values with scale 1 on every
node and a unit factor of 1 (the old file had factor 1 too, which Roblox clearly
ignored). Settings that changed: the export object, `apply_unit_scale` /
`FBX_SCALE_NONE` now run with `scale_length = 0.01`, and the animation comes from
the export rig. Unchanged: `axis_forward -Z`, `axis_up Y`, no leaf bones, bake
every frame, armature only.

**What `verify_fbx.py` now checks in the raw file** (new reader: `fbx_raw.py`,
no Blender needed): unit factor, up axis Y, exactly one node above the skeleton
(the armature node) and it is neutral (no move, turn or scale), `HumanoidRootPart`
under it and the R15 tree below, every node has scale 1, every bone's raw rotation
at the first frame equals the authored pose, and `LowerTorso`'s biggest raw
displacement equals the animation's (within 0.05 studs, and never over 20).
Run it on an old file to see it fail: it reports the -90 degree / scale 100 node.

**Not checkable without Studio, so re-import `Brute_Spawn` first and look at:**
`LowerTorso` position at frame 1 (should be about 14 studs up), no pose called
`R15_Boss_Rig`, `LowerTorso` directly under `HumanoidRootPart`, and limb
rotations small (not 170-180). Two things could still differ:

- The rest offsets between bones are stored as translations in the file
  (for example `UpperTorso` 0.2 studs above `LowerTorso`). If Studio shows those
  as pose positions on joints other than `LowerTorso`, tell me: that would need a
  different export.
- If positions are still wrong by a constant factor, export with `--fbx-units`
  (Roblox's documented "FBX Unit Scale": the file then says 100 cm per unit) and
  compare.

### Summoner batch 3 timing

Personality: a calm battlefield controller. Upright, one hand always raised as if
conducting, the head scanning the field, weight on one leg; gestures start in the
hands and forearms, the body follows. (The Warlock is heavy and dark; the Brute
hunched.) Preview body is green.

| Animation | Frames | Length | Markers | Matches server? |
|---|---|---|---|---|
| Summoner_Idle | 108 loop | 3.60 s | none | n/a |
| Summoner_Spawn | 90 | 2.97 s | Appear 0.233 s, Rise 1.633 s | n/a (no server spawn timing) |
| Summoner_Summon (Q, Raise) | 64 | 2.10 s | Summon 0.800 s | = Raise `WindUp` 0.8 (checked) |
| Summoner_Command | 54 | 1.77 s | Command 0.367 s | **no ability: a gesture only**, play it from your own code if wanted |
| Summoner_Attack (Soul Bolt) | 20 | 0.63 s | Release 0.133 s | inside the 0.7 s Cooldown (checked); the bolt spawns on the click, about 0.13 s before the hand releases |
| Summoner_Repel (R, Slam) | 54 | 1.77 s | Impact 0.600 s | = Repel `WindUp` 0.6 (checked). Repel is a push (Slam), not a summon |
| Summoner_Shadowstep (E, Blink) | 22 | 0.70 s | Arrive 0.000 s | the server teleports on the click; the clip is the arrival |
| Summoner_HitReact | 18 | 0.57 s | Hit 0.067 s | none |
| Summoner_Stagger | 44 | 1.43 s | Hit 0.100 s | none |
| Summoner_Death | 96 | 3.17 s | GroundHit 2.200 s | none; hold the last frame |

Files: `animation/Summoner.blend` (from `tools/blender/author_summoner.py`), exports in
`animation/export/Summoner/` (not committed, made by the fixed export path).

## Daily use

All commands from the repo folder. Use `--factory-startup` so Blender doesn't
load add-ons. If `blender` is not on your PATH, use the full path to
`blender.exe`.

```powershell
# 1. Look at / edit: double-click animation/Brute.blend, or rebuild it from the script:
blender -b --factory-startup --python tools/blender/author_brute.py
# 2. Check it (exit code 1 = something failed):
blender -b --factory-startup animation/Brute.blend --python tools/blender/validate_rig.py
# 3. Export every action to animation/export/*.fbx and re-import each one to check it:
blender -b --factory-startup animation/Brute.blend --python tools/blender/export_actions.py
# Optional: the timing table, or a picture of some frames (side view, character faces right):
blender -b --factory-startup animation/Brute.blend --python tools/blender/timing_table.py
blender -b --factory-startup animation/Brute.blend --python tools/blender/preview_frames.py -- --action Brute_Slam --frames 1,6,16,19,21 --out slam.png --height 9.5 --centre-z 4
```

How the animation is authored: `author_brute.py` holds the poses as written-out
keyframe tables (what the body does at each key frame, with a comment on why:
anticipation, windup, impact, follow-through, recovery). It is a keyframing
tool for hand-written poses, not a motion generator: Blender's curves ease
between the keys. You can also open `Brute.blend` and edit the keys by hand in
the Dope Sheet or Graph Editor; run the validator afterwards. Re-running
`author_brute.py` rebuilds `Brute.blend` from the script and replaces hand
edits made in the file, so pick one place to edit. Markers are Blender pose
markers (Dope Sheet > Action Editor > Marker menu).

The exporter writes rig-only FBX (never the preview body), with no extra leaf
bones and every frame baked. Each FBX is re-imported in a fresh Blender and
checked: the 16 R15 bone names, exactly the expected animated tracks, the
frame count, and that the joint positions at several frames match the source
(this catches wrong axes, scale, missing frames and stray tracks).

## New boss checklist

1. Copy `Brute.blend` to `<Boss>.blend`, delete the Brute actions, tint the preview body.
2. Copy `author_brute.py` to `author_<boss>.py`; write that boss's poses and markers.
3. Keep the action names `<Boss>_Spawn`, `<Boss>_Idle`, ... and add the boss's
   ability timings to `SERVER_TIMING` in `validate_rig.py` if they differ.
4. Validate, export, then follow the Roblox steps below.

## Manual steps in Roblox Studio (cannot be automated)

Only one agent or person may drive Studio at a time (see `CLAUDE.md`).

1. Put an R15 rig in Studio (Avatar tab, Rig Builder, R15). The animation is
   imported onto that rig.
2. Open the Animation Editor, select the rig, and import each FBX (the editor's
   menu has an import-from-FBX option; names vary a little between Studio
   versions). The bone names above are what it matches.
3. Look at the result in the editor. **Check these on the first import,
   because everything so far was checked inside Blender only, never in Studio:**
   - the Brute faces forward (not backward or sideways);
   - the size is right: the Spawn fall should start about 14 studs above the
     ground. If it is 100 times too big or small, re-export with
     `-- --scale <factor>`;
   - the poses match the Blender previews (no twisted limbs), and moving
     `LowerTorso` really moves the whole body (crouches visibly lower it);
   - there is no track you didn't expect (Roblox ignores `HumanoidRootPart`).
4. Set the priority (suggested): **Idle** for `Brute_Idle` (turn on Looping);
   **Action** for `Spawn`, `Smash`, `Slam`, `Charge`, `Leap`; **Action2** for
   `HitReact`; **Action3** for `Stagger` and `PhaseTransition`; **Action4** for
   `Death`. Higher priorities win over lower ones on the same joint.
5. Optionally add keyframe markers named like the Blender markers.
6. **Publish to Roblox** from the Animation Editor under the account or group
   that owns the game. This is the step that gives each animation its id.
7. Copy the real `rbxassetid://<number>` each one shows. Nothing in the
   project uses an animation id yet: no id has been created or published.
   Ids will go in the boss data file once the controller code exists (a later task).

## What this does not include yet

- The Roblox-side controller: playing these animations in the game, switching
  between idle, attacks, stagger and death, and tying markers to the damage
  windows and hitboxes (including a server hit delay for Smash).
- Other bosses' animations, an enraged idle, and extra dash variants.
- Testing in Studio. Everything above is verified in Blender only.
