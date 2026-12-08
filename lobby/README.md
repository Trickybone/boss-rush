# New lobby island (branch `lobby-rebuild`)

A rebuild of the lobby as a fantasy floating island, following the owner's
reference picture: a circular plaza with a statue fountain, a stone fortress
with a glowing portal, and areas around them for the shop village, the
character showcase, the training ground, the leaderboard and the reward shrine.

The new island sits **next to** the old lobby; the old lobby is untouched and
still the one the game uses. It's built in milestones:

| # | Milestone | State |
|---|---|---|
| 1 | Island terrain, cliffs, stream, waterfalls, small floating islands | done (this branch) |
| 2 | Plaza, fountain, statue, fortress, portal + `QueueZone`, stairs, bridges, paths, empty build pads | done (this branch) |
| 3 | Shop village (timber houses, market stalls) on `BuildPad_ShopVillage` | to do |
| 4 | Showcase rotunda, training ground, leaderboard monument, reward shrine on their pads | to do |
| 5 | Swap: make the island the real `Workspace.Lobby` (Spawn, Leaderboard, ShopPrompt, barriers, lobby lighting) | to do |
| 6 | Polish: trees, flowers, better clouds and waterfalls, performance pass | to do |

## Where it is

Everything lives in `boss-rush.rbxl` (Studio), centred at **x = -1000, y = 0,
z = 0**, about 840 studs from the nearest arena (arenas span x = -160 to 1060)
and 670 from the old lobby (x = -330). Facing the fortress means looking toward
**-Z**; the shop village is on the left (-X), the training ground on the right (+X).

| Instance | What it is |
|---|---|
| `Workspace.LobbyIsland` (Model) | Everything you can walk on. Will become `Workspace.Lobby` in milestone 5. Children: `Plaza`, `Fortress`, `Paths`, `BuildPads`. |
| `Workspace.LobbyIsland.Plaza` | Floor (y top 0.6) and curb, gold inlay rings, star rays, rune medallions, `Fountain` + `Statue` (with `SwordGlow` light), `Pool`, `Jets` (water particles), `Lamps` (12 lamp posts with lights). |
| `Workspace.LobbyIsland.Fortress` | `Deck` (y top 24.5), `RetainingWall`s, `GrandStairs` + invisible `StairsRamp`, `PortalGate`, towers, gatehouses, spires, `Braziers` (fire + lights), `Banners`, `DeckRail` (balustrade), `GateCollision`, and `Portal`. |
| `Workspace.LobbyIsland.Fortress.Portal.QueueZone` | The Queue Box volume (18 x 8 x 16, invisible, non-colliding) on the floor in the portal's archway, marked by the glowing `QueueRing`. **Inert today**: `Queue.luau` only looks inside `Workspace.Lobby`, so it starts working at the swap. `PortalBlocker` stops players walking into the gate. |
| `Workspace.LobbyIsland.Paths` | Five walkable `Bridge_<angle>` meshes over the stream ring, `StairsShop` / `StairsTraining` (mesh + invisible `Ramp`), `Walkways` (flagstone path slabs). |
| `Workspace.LobbyIsland.BuildPads` | Flat collidable pads (attribute `BuildPad = true`) for the next milestones: `BuildPad_ShopVillage` and `BuildPad_TrainingGround` (top y 6.5), `BuildPad_Showcase`, `BuildPad_Leaderboard`, `BuildPad_RewardShrine`, `BuildPad_SpawnPlaza` (top y 2.5). |
| `Workspace.LobbyScenery` (Folder) | Things far away or decorative that must stay **outside** the lobby model (the anti-cheat and `Lobby.luau` size walls from every part in the lobby model): waterfall sheets and their particle sources. |
| Terrain | The island body, the mountain behind the fortress, the side plateaus, the stream ring and two outflows, eight small floating islands, and a white "cloud bed" far below. |
| `ServerStorage.LobbyKit` | One master copy of every kit piece (see below), plus `LightingPreset`. Clone from here; never edit in place. |
| `MaterialService.AssistantMaterials` | Two generated materials: `LobbyFlagstone` (base Slate) and `LobbyCastleStone` (base Brick). Only parts that name them use them. |

## The kit (MeshParts)

The Blender MCP connection timed out in this session, so no Blender pieces
were made yet and there are no `.blend`/`.fbx` sources. The kit was made with
**Studio's AI mesh generator** instead (Assistant `generate_mesh`): the meshes
and textures are already uploaded assets, so **there is nothing to import by
hand**. They're in `ServerStorage.LobbyKit` at their generated size and scaled
with `Model:ScaleTo` where placed.

| Piece | MeshId | Size at scale 1 | Texture |
|---|---|---|---|
| Banner | rbxassetid://137885249742651 | 2.8 x 6.8 x 2.0 | rbxassetid://92702967729791 |
| CurtainWall (gatehouse) | rbxassetid://127465208032343 | 18.9 x 23.3 x 12.0 | rbxassetid://132325575851224 |
| LampPost | rbxassetid://83604560082146 | 2.9 x 9.0 x 2.5 | rbxassetid://114535949598076 |
| PortalGate | rbxassetid://81493832222304 | 37.6 x 47.7 x 14.0 | rbxassetid://113325909741410 |
| Tower | rbxassetid://76830667497378 | 24.0 x 34.3 x 24.0 | rbxassetid://97640032592929 |
| KnightStatue | rbxassetid://89913285200366 | 10.0 x 19.4 x 10.0 | rbxassetid://92310986879069 |
| Fountain | rbxassetid://100237476898718 | 10.5 x 8.0 x 10.5 | rbxassetid://109943919898060 |
| Brazier | rbxassetid://93388259495319 | 4.2 x 7.0 x 3.8 | rbxassetid://91550635133222 |
| Spire | rbxassetid://132089951281837 | 17.2 x 80.0 x 17.5 | rbxassetid://73015624089094 |
| Balustrade | rbxassetid://114995060777771 | 8.4 x 3.4 x 1.6 | rbxassetid://115759241806760 |
| Bridge | rbxassetid://97363333385126 | 14.0 x 4.5 x 8.1 | rbxassetid://82664712343219 |
| Stairs | rbxassetid://135727009760671 | 22.1 x 24.0 x 24.6 | rbxassetid://77081169295394 |

Collision rules used:
- Decoration that you walk past (statue, stairs meshes, the gate, inlays,
  portal glow) has **CanCollide off**; an invisible Part or WedgePart does the
  walking surface or the blocking (`StairsRamp`, `Ramp`, `GateCollision`,
  `PortalBlocker`).
- Small props (lamps, braziers, banners, balustrades) use **Box** collision.
- The fountain uses **Hull**; the bridges keep their **Default** collision,
  which was walked on in a playtest.

If Blender pieces are wanted later (sharper silhouettes, modular walls), put
the sources in this folder (`lobby/*.blend`, exported `lobby/*.fbx`) and import
with **File → Import 3D** in Studio, then move the
result into `ServerStorage.LobbyKit`.

## Lighting

`Lighting` is shared with the arenas, so it is **not changed** on this branch
(it was put back to the original values before saving: ClockTime 14,
Brightness 2, no Atmosphere). The warm sunrise look is stored, unapplied, in
`ServerStorage.LobbyKit.LightingPreset`: a Folder with Atmosphere,
ColorCorrection, Bloom (threshold 1.6, so only neon glows), SunRays, and
attributes for `ClockTime` 7.2, `Brightness` 2.6, ambient colours. Milestone 5
should apply it on the client while the player is in the lobby and restore the
arena values when a round starts (or the owner can decide to use it everywhere).

## How it was tested (milestones 1 and 2)

In a Studio play session the test character was moved onto the island and
walked, with `Humanoid:MoveTo`, along every route: front bridge → plaza →
grand stairs → portal (stops at the portal face, standing inside `QueueZone`);
plaza → each of the five bridges → spawn pad, front overlook, showcase pad,
leaderboard pad → shrine pad; plaza → side stairs → shop and training pads.
No route got stuck or dropped the character. No new errors in Output.
