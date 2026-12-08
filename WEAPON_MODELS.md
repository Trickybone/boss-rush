# Ranged weapon models

How the ranged weapon models are made and put into the game. The shot
effects (tracer, muzzle flash, impact, trails) are in code:
`src/shared/WeaponVisuals.luau` (data) and `src/server/WeaponFX.luau`.
Models are optional: a weapon with no model is an invisible tool, so nothing
breaks while a model is missing.

The game is third person (over the shoulder), so models are designed to read
well from behind and to the side at arm's length.

## Quality standard (every ranged weapon)

- **A silhouette you can recognise from far away**, different from every
  other weapon (not the same gun in another colour).
- **Real meshes from Blender** (`assets/weapons/<Weapon>.blend`), shaped
  with turned (lathe) barrels and side profiles, not stacked boxes.
- **About 1,400 to 2,500 triangles** in total, **15 to 35 parts**.
- **Three materials from the weapon's `Theme`** in `WeaponVisuals.luau`:
  Body (main), Trim (metal details), Glow (Neon parts). Glow parts are
  small accents, never the whole gun.
- **Moving bits are separate parts** (hammers, spinning drums, floating
  crystals), so they can be animated later.
- **1 Blender unit = 1 stud. The barrel points along Blender +Y, and up is
  +Z.** The FBX export (forward -Z, up Y) turns that into Roblox's -Z
  forward.
- **The grip's centre is at the origin** (Roblox puts the Handle's centre in
  the hand).
- **The Muzzle is at most 3.75 studs from the Handle's centre.** Shots from a
  muzzle more than 6 studs from the body are ignored.

## Putting a model into Studio (Studio agent or owner)

Only the one agent driving Studio does this (CLAUDE.md rule 7).

1. **Import the model.** In Studio, use **File → Import 3D** and pick `assets/weapons/<Weapon>.fbx`. Set the file's scale
   unit so that **1 file metre = 1 stud**, then check the whole model is
   the size listed below. Turn off "Anchored" in the import options if
   offered.
2. **Put it in place.** Rename the imported Model to the weapon's exact name
   (e.g. `Blaster`) and move it into `ServerStorage.WeaponModels` (create the
   Folder if it's missing).
3. **Set the grip.** The grip part must be a direct child named `Handle`,
   and the Model's `PrimaryPart` must be `Handle`. Check that the Handle's
   front (-Z, the LookVector) points down the barrel. If it doesn't, rotate
   the whole model so it does.
4. **Weld the parts.** Add a `WeldConstraint` from every other part to
   `Handle` (Part0 = Handle, Part1 = the part). Leave every part
   **Unanchored**, with CanCollide, CanQuery and CanTouch off. (The code
   also forces these, but the model should be right on its own.)
5. **Add the Muzzle.** Add an `Attachment` named `Muzzle` inside `Handle`,
   at the Position listed below (the barrel's mouth).
6. **Colours and materials.** Set each part's Color and Material from the
   table below. Glow parts use **Neon**.
7. **Skins.** On the parts listed as Skinnable, add a boolean attribute
   `Skinnable = true` (weapon skins recolour only those).

## Blaster

**Look:** an arcane flintlock pistol with a dark walnut grip, a brass lock
plate with a scroll at the back, an S-shaped hammer, a dark-steel barrel with
two amber rune bands, a flared brass bell mouth, swept brass fins near the
muzzle, and an amber rune crystal held by four brass claws on top of the
breech. It fires short amber bolts with a small flash.

**Files:** `assets/weapons/Blaster.blend` (source) and
`assets/weapons/Blaster.fbx` (for import).

**Size:** about 2.35 long × 1.45 tall × 0.55 wide (studs), with 24 parts
and about 2,400 triangles.

**Muzzle position** (Attachment inside Handle): `0, 0.53, -2.01`.

| Part | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle` (grip) | 92, 58, 36 (walnut) | Wood | yes |
| `ButtCap`, `Frame`, `Hammer`, `MuzzleBell`, `FinL`, `FinR`, `TriggerGuard`, `Ramrod`, `CrystalSetting`, `Prong1`–`Prong4` | 196, 150, 70 (brass) | Metal | `Frame` only |
| `Barrel`, `Trigger`, `SidePlateL`, `SidePlateR` | 45, 45, 52 (dark steel) | Metal | `Barrel` only |
| `Crystal`, `RuneBand1`, `RuneBand2`, `SideRuneL`, `SideRuneR` | 255, 190, 70 (amber) | Neon | no |

The Hammer is its own part so a later animation can snap it forward on each
shot.

## Materials in Studio

Blender material names end in the colour's role. Use these Roblox
Materials: Gunmetal, DarkSteel, Iron, Brass, Silver, BlackSteel, Bronze,
Violet, StormGrey → **Metal**; Gold → **Foil**; Oak → **Wood**; Leather →
**Fabric**; Porcelain, Ivory, Crimson, Obsidian, BlackHole →
**SmoothPlastic**; Jade → **Marble**; every `...Glow`/`...Glass` → **Neon**.

**Skinnable:** the Medic Beam and Aegis Beam are heal weapons, so weapon
skins never change them (heal beams keep their colours so everyone can tell
them apart). Mark nothing Skinnable on those two.

Every weapon below has `assets/weapons/<Weapon>.blend` (source) and
`assets/weapons/<Weapon>.fbx` (import). The size is in studs (wide × long
× tall). The Muzzle is the Attachment's Position inside `Handle`.

## SMG: "Hornet" repeater

A compact twin-barrel gun with a ribbed shroud, a raked leather grip with
steel wraps, a skeletal stub stock, and a big **crystal drum** under the
front (a separate part, so it can spin while firing). Magenta needle shots.
It has 24 parts and about 1,700 triangles.

- **Size:** 0.31 × 2.74 × 1.21.
- **Muzzle:** `0, 0.54, -1.71`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Receiver`, `Shroud`, `Drum`, `Stock` | 55, 58, 68 | Metal | `Receiver`, `Shroud`, `Stock` |
| `Handle`, `Foregrip`, `StockPad` | 110, 70, 45 | Fabric | no |
| `GripWrap1`–`3`, `Spine`, `BarrelL`, `BarrelR`, `TriggerGuard` | 30, 30, 36 | Metal | no |
| `DrumCore`, `DrumCrystal1`–`6`, `VentL`, `VentR`, `Sight` | 255, 110, 200 | Neon | no |

## Shotgun: "Dragonmaw"

A heavy pump shotgun with a long oak stock and a brass band, an iron
receiver with brass engravings and ember runes, a wooden pump with iron
bands, and a **brass dragon's head** at the muzzle: open jaws, iron teeth,
glowing eyes and swept iron horns. Shots leave through the jaws. It has 30
parts and about 1,900 triangles.

- **Size:** 0.34 × 3.95 × 1.30.
- **Muzzle:** `0, 0.49, -2.46`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Stock`, `Pump` | 110, 70, 40 | Wood | `Stock` |
| `ButtPlate`, `Receiver`, `Barrel`, `TubeMag`, `PumpBand1`–`3`, `Tooth1L`…`Tooth4R`, `HornL`, `HornR`, `TriggerGuard` | 70, 70, 76 | Metal | `Receiver`, `Barrel` |
| `StockBand`, `EngravingL`, `EngravingR`, `UpperJaw`, `LowerJaw` | 196, 150, 70 | Metal | no |
| `EmberRuneL`, `EmberRuneR`, `EyeL`, `EyeR` | 255, 180, 90 | Neon | no |

## Rifle: "Skyline"

A long, slim lever-action rifle: a polished silver stock and receiver with
**sapphire inlays** (cheek, receiver, a line along the barrel), a dark
octagonal barrel, a silver crown with three swept blades at the muzzle, a
slim scope with a sapphire lens, and a lever loop (a separate part). Cyan
bolts. It has 19 parts and about 1,500 triangles.

- **Size:** 0.22 × 4.37 × 1.03.
- **Muzzle:** `0, 0.43, -2.84`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Stock`, `Receiver`, `Forend`, `Crown`, `CrownBlade1`–`3`, `ScopeRing1`, `ScopeRing2` | 190, 195, 205 | Metal | `Stock`, `Receiver`, `Forend` |
| `Handle`, `ButtPlate`, `Barrel`, `Scope`, `Lever` | 40, 42, 50 | Metal | no |
| `CheekInlayL`, `CheekInlayR`, `ReceiverInlay`, `BarrelInlay`, `ScopeLens` | 120, 220, 255 | Neon | no |

## Medic Beam: "Sanctum" wand

A smooth white porcelain healing emitter. It swells around a **glowing green
core window**, has jade bands, a leaf-shaped jade fin on top, and a jade cup
holding a green orb, with a **ring of five floating leaf crystals** around
the tip (separate parts, so they can orbit later). Soft green beam. It has
16 parts and about 1,400 triangles.

- **Size:** 0.65 × 1.98 × 1.20.
- **Muzzle:** `0, 0.46, -1.57`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Body` | 235, 240, 245 | SmoothPlastic | no (heal weapon) |
| `GripCap`, `JadeBand1`–`3`, `EmitterCup`, `TopFin`, `TriggerGuard` | 60, 170, 110 | Marble | no |
| `CoreWindow`, `Orb`, `Leaf1`–`5` | 90, 255, 120 | Neon | no |

## Sniper: "Crimson Longshot"

The longest gun: a black steel rifle with a thumbhole-style grip, a long
angular stock with a **crimson cheek rest** and stripe, a crimson barrel
shroud, a very long fluted barrel with **stabiliser fins** and a **slotted
muzzle brake** that glows red, and a big scope with red glass at both ends.
Unlike the Rifle, it's black and red, chunky at the back and needle-thin at
the front. It has 23 parts and about 1,600 triangles.

- **Size:** 0.38 × 5.05 × 1.17.
- **Muzzle:** `0, 0.44, -3.56`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Stock`, `Receiver`, `Barrel`, `Fin1L`…`Fin2R`, `Brake`, `Scope`, `ScopeMount1`, `ScopeMount2`, `TriggerGuard` | 30, 30, 35 | Metal | `Stock`, `Receiver`, `Barrel` |
| `CheekRest`, `StockStripe`, `Bolt`, `BoltKnob`, `Shroud`, `ScopeBand` | 150, 30, 40 | SmoothPlastic | no |
| `BrakeSlot1`, `BrakeSlot2`, `ScopeLens`, `ScopeEye` | 255, 80, 80 | Neon | no |

## Rocket Launcher: "Siege" cannon

A big bronze tube with iron bands and rivets, a flared iron exhaust bell at
the back with a fire glow inside, a leather shoulder pad and front grip, a
ring sight, and a **bronze beast head** at the front: a snout and heavy brow,
a mane of iron spikes, iron fangs, glowing eyes and a glowing mouth (the
rocket leaves through the mouth). It has 34 parts and about 1,800
triangles.

- **Size:** 0.86 × 4.07 × 1.53.
- **Muzzle:** `0, 0.62, -2.80`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Tube`, `Snout`, `Brow` | 150, 95, 50 | Metal | `Tube`, `Snout` |
| `GripMount`, `Exhaust`, `Band1`–`4`, `Rivet1`–`4`, `Mane1`–`8`, `Fang1L`…`Fang2R`, `SightPost` | 55, 55, 60 | Metal | no |
| `Handle`, `ShoulderPad`, `FrontGrip` | 90, 60, 40 | Fabric | no |
| `ExhaustGlow`, `MouthGlow`, `EyeL`, `EyeR`, `SightRing` | 255, 110, 40 | Neon | no |

## Void Cannon (Mythic)

A faceted **obsidian gauntlet** over the hand with violet bands and glowing
cracks. In front, an open violet cage holds a **black-hole core** with a
tilted glowing accretion disk and **five floating shards** (separate
parts). Three obsidian claws curl in to the firing point. It also gets the
Mythic aura (a violet light and sparkles, added by code). It has 23 parts
and about 1,400 triangles.

- **Size:** 0.89 × 3.17 × 1.43.
- **Muzzle:** `0, 0.62, -2.25`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Housing`, `FrontRing`, `Claw1`–`3` | 20, 15, 30 | SmoothPlastic | `Housing` |
| `RearCap`, `HousingBand1`, `HousingBand2`, `RailL`, `RailR`, `RailTopL`, `RailTopR` | 90, 40, 160 | Metal | no |
| `CrackL`, `CrackR`, `AccretionDisk`, `Shard1`–`5`, `FrontGlow` | 150, 60, 255 | Neon | no |
| `Core` | 5, 0, 10 | SmoothPlastic | no |

## Stormbreaker (Mythic)

A heavy storm-grey body shaped like a hammer head, with gold side plates and
**lightning-bolt inlays**, a gold zig-zag fin on top, a glowing white-blue
core rod inside a **coil of five floating gold rings** (separate parts), and
**trident prongs** at the front. It also gets the Mythic aura. It has 21
parts and about 1,900 triangles.

- **Size:** 0.40 × 3.18 × 1.54.
- **Muzzle:** `0, 0.56, -2.47`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Body`, `ProngBase` | 55, 60, 75 | Metal | `Body` |
| `GripCap`, `GoldPlateL`, `GoldPlateR`, `LightningFin`, `Ring1`–`5`, `Prong1`–`3`, `ProngSpurL`, `ProngSpurR`, `TriggerGuard` | 230, 190, 60 | Foil | no |
| `BoltInlayL`, `BoltInlayR`, `CoreRod` | 180, 210, 255 | Neon | no |

## Aegis Beam (Mythic)

A white-and-gold holy emitter with gold bands, a sun emblem with a gem on
each side, two **floating shield-shaped wings** with gold trim and gems
(separate parts), and a gold crown holding a glowing diamond inside a
**halo ring**. A wide golden beam. It also gets the Mythic aura. It has 21
parts and about 1,800 triangles.

- **Size:** 1.10 × 2.32 × 1.29.
- **Muzzle:** `0, 0.51, -1.83`.

| Parts | Colour (RGB) | Material | Skinnable |
|---|---|---|---|
| `Handle`, `Body`, `WingL`, `WingR` | 245, 240, 225 | SmoothPlastic | no (heal weapon) |
| `GoldBand1`–`4`, `EmblemL`, `EmblemR`, `WingTrimL`, `WingTrimR`, `Crown`, `TriggerGuard` | 220, 170, 50 | Foil | no |
| `Pommel`, `EmblemGemL`, `EmblemGemR`, `WingGemL`, `WingGemR`, `Diamond`, `Halo` | 255, 220, 120 | Neon | no |

## Not done yet (later tasks)

- **Import into Studio:** all 10 models need importing, with the steps
  above.
- **Animations:** the moving parts (Blaster hammer, SMG drum, Rifle lever,
  floating leaves, shards, rings and wings) are separate so they can be
  animated, but no code moves them yet. That would be a new client-side
  task.
