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
- **About 2,000 to 4,000 triangles** in total, **15 to 30 parts**.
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
- **The Muzzle is at most 3.5 studs from the Handle's centre.** Shots from a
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

## Blaster (Stage 2: the example weapon)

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

## Remaining weapons (Stage 4, after the Blaster passes in Studio)

These are the approved directions. Each one gets its own section like the
Blaster's, plus a `WeaponVisuals.luau` entry, once the Blaster has been
tested in Studio.

| Weapon | Silhouette and materials | Effects |
|---|---|---|
| SMG | Short twin-barrel repeater: steel, leather wraps, a drum of magenta crystals that spins while firing | Thin needle-like shots, tiny flashes |
| Shotgun | Wide flared muzzle shaped like a dragon's jaw, wooden stock with iron bands, brass engravings | Wide flame-and-ember flash, short pellet streaks |
| Rifle | Long, slim lever-action: polished silver and dark steel, a sapphire inlay along the barrel | Cyan bolts, crisp impact spark |
| Medic Beam | White-and-jade wand-gun with a ring of leaf-shaped crystals circling the tip | Soft green beam, sparkles where it heals |
| Sniper | Very long thin finned barrel, black steel, red glass scope | Red beam that lingers, large impact |
| Rocket Launcher | Bronze shoulder cannon with a carved beast head and reinforced bands | Finned shell, fire and smoke trail |
| Void Cannon (Mythic) | Obsidian arm-cannon with shards floating around a black-hole core | Purple-black trail, aura |
| Stormbreaker (Mythic) | Storm-grey and gold, lightning prongs, floating rings | Jagged lightning, aura |
| Aegis Beam (Mythic) | White-gold emitter with floating shield-shaped wings | Wide golden beam, aura |
