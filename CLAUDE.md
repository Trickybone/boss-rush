# boss-rush: briefing for AI agents

A Roblox players-vs-boss game (working title "boss-rush"), inspired by the
Garry's Mod gamemode [Players VS Boss](https://github.com/PHSHosting/Players-VS-Boss)
(MIT). One random player becomes a boss with special abilities; everyone else
fights it. Players earn points each round and spend them on weapons.

The owner is new to Roblox development. Explain Studio steps simply, one at a
time, and ask for a screenshot when unsure where something is in Studio's UI
(they use the newer Studio layout: testing is under Test → Start Test Session).

## How the project works

- Code is Luau in `src/`, synced into Roblox Studio by **Rojo** (`rojo serve`,
  then Plugins → Rojo → Connect in Studio). `default.project.json` maps folders
  into the game and defines every RemoteEvent/RemoteFunction.
- The map (arena, terrain, parts) lives only in **`boss-rush.rbxl`**, edited in
  Studio. Rojo never touches it.
- Progress is on GitHub: `Trickybone/boss-rush` (private), branch `main`.

| Folder | Goes to | Contents |
|---|---|---|
| `src/server` | ServerScriptService.Server | `RoundManager` (round loop), `Arenas` + `ArenaVote` (arenas, map vote), `Combat` (hits, damage, stats), `BossAbilities`, `Effects` (visuals + world sounds), `Gadgets` (Utility slot gadgets), `PlayerData` (DataStore, weapon and cosmetics shop, progression: EXP, skills, weapon bonuses, mastery, daily reward), `Skills` (Move Speed and Health Regen skills), `CosmeticEffects` (shows equipped cosmetics), `Lobby`, `Queue` (Queue Box: who is standing in the map's `QueueZone`, so only they play the next round), `MovementCheck` (light anti-cheat: teleports, leaving the arena), `Sprint` (fighter sprint: stamina, server-checked), `DevMode` (dev tools, server-checked), `DevNpc` (dev solo NPC boss / attacking dummy and their AI). Round features: `RoundStats` (damage meter, end-of-round stats, MVP, points), `Buffs` (damage/speed boosts), `LastHuman`, `Revive` (downed players), `Callouts`, `Hazards` (arena hazards), `SupplyDrops` |
| `src/client` | StarterPlayerScripts.Client | `HUD`, `WeaponInput`, `GadgetInput` (gadget button, G key, blind flash), `GadgetShop` (shop's Utility rows), `BossControls`, `Spectate`, `Movement`, `Sprint` (Shift/L3/phone button, eases speed, stamina bar), `Loadout` (shop), `MenuTiles` (lobby tile menu + points counter, lobby only), `MenuPads` (lobby pads open the same screens), `MenuActions` (screens register how to open), `UI/` (Theme, Components, MenuIcons), `Profile` (level, skills, mastery, titles; progress notes), `ArenaVote` (vote screen), `Feedback` (hit markers, kill feed), `Music`, `SoundPlayer`, `DevPanel`, `DamageMeter`, `RoundStatsScreen`, `CalloutWheel` (hold Q), `ReviveUI`, `Enrage` (screen shake), `QueueBoard` (sign above the Queue Box), `MeleeVisuals` (melee swing visuals: animation or placeholder slash, plus a `listeners` hook for weapon models) |
| `src/shared` | ReplicatedStorage.Shared | `Config`, `Weapons`, `Gadgets`, `Rarities`, `Cosmetics`, `Sounds`, `Bosses/*`, `Progression` (levels, skills, bonus stats, daily rewards: data), `Rules` + `ProgressionRules` + `MenuRules` (pure maths), `Callouts`, `Hazards`, `SupplyDrops` (round-feature data), `QueueRules` (pure Queue Box maths), `MeleeRules` (pure melee combo and hit-zone maths), `MeleeAnimations` (animation id slots per melee weapon and combo step; empty = placeholder) |
| `src/character` | StarterCharacterScripts | disables health regen |

Each `init.*.luau` is the entry point; sibling files are ModuleScripts with a
`start()` function, required from it.

## Rules

1. **The server decides everything.** Clients only send "I used X, aiming at
   Y". Damage, cooldowns, purchases and ownership are checked on the server.
   Never trust a value from a client without validating it (type, range, NaN).
2. **Data-driven content.** New bosses, weapons, sounds and tuning go in
   `src/shared` data files, not new code paths, wherever possible. A new boss
   is a new file in `src/shared/Bosses/` using the existing ability `Kind`s
   (`Slam`, `Charge`, `Leap`, `Blink`, `Meteor`, `Summon`); add a new Kind to
   `BossAbilities.luau` only if needed.
3. **New remotes** go in `default.project.json` under
   `ReplicatedStorage.Remotes`. Never create remotes at runtime.
4. **Round state is shared through attributes** on ReplicatedStorage
   (`RoundState`, `TimeLeft`, `BossUserId`, `BossName`, `BossId`, `BossLow`,
   `ArenaVoting`, `ArenaId`, `ArenaName`, and `BossIsNpc` in a dev solo NPC round: the boss is a model in `workspace.DevNpcBoss`, `BossUserId` is `Config.Dev.NpcBossUserId`), the `ReplicatedStorage.ArenaVote`
   folder (one IntValue of votes per arena) and on players (`Points`,
   `OwnedWeapons`, `EquippedWeapon`, `OwnedGadgets`, `EquippedGadget`,
   `OwnedCosmetics`, `EquippedCosmetics`,
   `CD_<ability>`, `VotedArena`, `RoundDamage` (damage dealt this round,
   read by the spectator's "Top damage" button), and during a round
   `ActiveGadget`, `GadgetReadyAt`, `GadgetFuel`, `FakeDeathReady`,
   `BlindedUntil`; for progression `Level`, `LevelExp`, `LevelExpNeeded`,
   `TotalExp`, `Title`, `DailyStreak`, `Skill_<id>` (uses), `WeaponBonuses`
   and `BossMastery` (JSON strings); for round features `Downed`,
   `BleedOutAt`, `LastHuman`, `DamageBoost`, `SpeedBoost`, `PowerUp`,
   `PowerUpEndsAt`, `BossQueuePoints`, `SprintStamina` 0..1, `Queued` and `InQueueBox` (Queue Box, lobby only); ReplicatedStorage `QueueActive`, `QueueCount`, `QueueMax`, `QueueNeeded`). `Downed` is also set on a downed
   fighter's character, and Buffs saves `BaseWalkSpeed` on humanoids. Sprint sets `Sprinting` (bool) on a fighter's character and `TargetSpeed` (the server's WalkSpeed, which the client eases toward) on every humanoid; the client asks with the `SetSprint` remote, and sprint speed goes through `Buffs.refresh` (the one WalkSpeed writer), tuned in `Config.Movement`.
   `BossLow` also means the boss is enraged (faster).
   Other modules that need to catch a hit that would kill a player add a
   function to `Combat.lethalHitHandlers` (Fake Death and Revive use it; Gadgets must start before Revive).
   Keep these names stable; several scripts read them.
5. **Design decisions the owner has made. Don't change these without asking:**
   - The boss is always picked at random (never the same player twice in a
     row when there's a choice). No boss volunteering or voting.
     (`Config.BossQueue`, off by default, is an optional queue the owner
     can try; leave it off unless the owner turns it on.)
   - Weapons are bought with points earned in rounds. No random loot drops.
   - Mythic weapons (`DropOnly = true` in `Weapons.luau`) are never sold or saved:
     a rare supply crate gives one to the first fighter who grabs it, for that
     round only. `Config.FightMusicOn` (false) keeps the fight music off.
   - Cosmetics (`src/shared/Cosmetics.luau`: weapon skins, trails, boss
     skins, kill effects) are also bought with points and **never change
     stats**: only colours, materials and sounds. A new one is a new entry
     in that file (the tests check its fields); kill-effect sounds must be
     names from `Sounds.luau` (licensed audio only).
6. **Never run `rojo build` with the output `boss-rush.rbxl`.** It would erase
   the map. To check the project builds, use a temporary file:
   `rojo build -o "$TEMP/check.rbxl"`, then delete it.
7. **Only one agent drives Roblox Studio at a time** (through the
   Roblox_Studio MCP tools). Only that agent edits the map or saves the place.
   Code agents don't touch `boss-rush.rbxl`.
8. **Git:** work on your own branch (one task = one branch, ideally in its own
   worktree). Commit with clear messages. **Never push to `main` or merge
   without the owner's OK.**
9. **Keep files readable for a beginner.** Short comments explaining *why*,
   matching the existing style: tabs, Luau types where helpful, string
   interpolation with backticks.

## Review agents

Two reusable agents live in `.claude/agents/`. Any session can call them
(Agent tool, `subagent_type` = the name). They only report; they never edit.

- **`luau-reviewer`:** run it on every finished task branch before asking
  for a merge. It checks Luau and Roblox bugs and these rules, and runs the
  build and the tests.
- **`security-reviewer`:** run it after any change to remotes, the shop,
  points, saving or dev mode, and before publishing. It audits what a
  cheating client could abuse.

## Testing

- **Build check (any agent):** `rojo build -o "$TEMP/check.rbxl"` must succeed.
  There is no Luau type checker installed yet, so read your code carefully.
- **Automated tests (any agent):** from the repo folder run `lune run tests`
  (if `lune` isn't found, use `~/.rokit/bin/lune.exe run tests`). It must end
  with `ALL TESTS PASSED` (exit code 0). Lune is pinned in `rokit.toml`; a
  fresh computer gets it with `rokit install`.
  - `tests/rules.spec.luau` tests `src/shared/Rules.luau`: prices, saved-data
    sanitising, shop checks, round points, position validation.
  - `tests/round.spec.luau` tests the round-feature rules (MVP, damage
    meter, Last Human, buffs, callouts, supply drops, hazards, boss queue).
  - `tests/progression.spec.luau` tests `src/shared/ProgressionRules.luau`:
    EXP curve, skill levels, weapon bonus rolls, mastery titles, daily
    streak, saved-progress sanitising, plus the `Progression.luau` data.
  - `tests/sprint.spec.luau` tests the sprint rules (stamina, speed, easing, anti-cheat fit).
  - `tests/devnpc.spec.luau` tests the dev solo NPC rules (opponent choice, when the AI attacks, moves and uses abilities) and `Config.Dev.AttackDummy`.
  - `tests/auditfixes.spec.luau` tests the movement check (sustained speed,
    bounded excuse windows from `Combat.excuseMovement(player, seconds,
    distance)`), the per-round points/EXP cap (`Config.Points.MaxPerRound`)
    and the DataStore session lock rules (`Rules.lockedByOther`).
  - `tests/queue.spec.luau` tests `src/shared/QueueRules.luau` (inside-box maths, who plays, messages) and `Config.Queue`.
  - `tests/data.spec.luau` checks every weapon, rarity, boss and sound data
    file has the fields the scripts need (a new boss is checked automatically;
    ability Kinds are read from `BossAbilities.luau`).
  - `tests/melee.spec.luau` tests `src/shared/MeleeRules.luau`: combo
    step advance and reset, swing timing, the hit-zone maths, and that
    every melee weapon's combo cycles. `data.spec` checks each melee
    weapon's Combo numbers and its `MeleeAnimations` slots.
  - `tests/cosmetics.spec.luau` checks every cosmetic in `Cosmetics.luau`
    (fields, no stat fields, known boss and sound) and the cosmetic rules
    (saving, buying, equipping).
  - Tests can only load **pure** modules (no services, Instances or `task`).
    To test new logic, put it in a pure module like `Rules.luau` and have the
    game script call it. Add tests as `tests/<name>.spec.luau` (found
    automatically). `tests/` is not synced into the game.
- **Automatic checks (GitHub):** on every push to any branch, and on every
  pull request, GitHub runs the build check and the automated tests
  (`.github/workflows/checks.yml`, tools from `rokit.toml`). A green ✓ means
  they passed; **a red ✗ on a branch means don't merge it** until it's fixed.
  See the results in the repo's **Actions** tab on GitHub, or click the ✓/✗
  next to a commit (on the branch's commit list or a pull request).
- **Playtest (the owner, or the Studio agent):** `rojo serve`, connect in
  Studio, then start a test with **2 players** (one becomes the boss). Check
  the Output window for red errors in both the server and player windows.
- **Dev panel** (DEV button or F2, automatic in Studio): solo mode lets one
  player test as the boss against training dummies; also start now, pick
  boss, no cooldowns, god mode, end round. **Solo opponent** (cycles None →
  NPC boss → Attacking dummy; an NPC choice turns solo on) makes the dev a
  normal FIGHTER against a server-driven NPC boss (`DevNpc.luau`): "NPC boss"
  is the boss picked in "Next boss" (random by default) with its real health,
  Scale, WalkSpeed, main attack and Q/E/R abilities, using them through
  `Combat.npcAttack` and `BossAbilities.use`; "Attacking dummy" is a plain
  melee chaser (`Config.Dev.AttackDummy`). The NPC is an "actor" table that
  stands in for the boss Player in `Combat.bossPlayer` (check
  `Combat.isRealPlayer` before sending anything to its client); the models
  live in `workspace.DevNpcBoss` and are removed at round end. These rounds
  pay no wins, mastery, points, EXP or daily reward (`RoundStats.finish`
  `devNpc` flag) and grow no skills (`PlayerData.skillsPaused`). **Drop a
  Mythic crate** (`DevMode.actions.DropMythic` in `SupplyDrops.luau`) drops a
  Mythic crate near you during a fight; normal crate odds and timing are
  untouched, so they never change a save. New testing tools go in
  `src/server/DevMode.luau` and must stay server-checked.
- `Config.StudioUnlockAll` / `Config.StudioTestPoints` help test the shop in
  Studio. DataStores only work in a published game with "Enable Studio
  Access to API Services" turned on. The dev panel's PROGRESSION section adds EXP, a boss win, or
  pretends a day passed (daily reward streak); they refuse when the
  session saves for real (Studio API access on), so test values never
  reach a real save. Wins and boss mastery only count for fights of at
  least `Config.Points.MinRoundTime`.
- **Melee weapons** (Kind `MeleeCombo` in `Weapons.luau`): every number
  is in the weapon's `Combo` list. The client fires `SwingWeapon` (weapon
  name, flat aim direction) once per click; Combat picks the combo step on
  its own clock (`MeleeRules`), lands the hit after `WindUp`, checks the arc
  every frame for `Active` seconds, and sends `MeleeSwing` to all clients
  (visual only). Melee swings use `FireWeapon`'s rules (equipped tool,
  alive, not downed, round or lobby practice) and count as Fire Rate uses.
  A swing's lunge is not excused for MovementCheck: keep `Lunge * Active`
  under `MeleeRules.MAX_LUNGE_DISTANCE` (the data tests check it).
- **Progression** (saved in `Data.Progress`): EXP = round points, levels
  pay `Progression.LevelRewards`; skills (Move Speed, Health Regen, Fire
  Rate, Reload = boss ability recharge, Melee = boss close-range damage)
  grow from use, counted and applied only on the server, capped per round;
  each bought weapon rolls one bonus stat sized by `Rarities` `BonusMin`/
  `BonusMax`; boss wins unlock titles from each boss file's `Mastery` list.
  The daily login reward is checked on join and at round end; it only runs
  when the save loaded (or in Studio), so it can only be fully tested in
  the published game. A new skill or bonus stat needs code where it
  applies; new levels, rewards, titles and numbers are data only.
- When you finish a task, tell the owner exactly what to test and what they
  should see.

## Names the scripts look for in the map

Scripts find these by name in `boss-rush.rbxl`. The map and the code are
edited by different agents, so **this list is the agreement between them**.
Studio agents: don't create anything with these names unless it has
everything listed. Code agents: when your code starts looking for a new
name in Workspace, add it here.

| Name in Workspace | What it must contain | Used by |
|---|---|---|
| `ServerStorage.Arenas` (Folder, optional; **not in Workspace**) | One **Model** per arena, stored out of the world. Only the arena that wins the vote is cloned into Workspace (inside a `LoadedArena` folder) when the round starts, and the clone is destroyed when the round ends; the stored Model is never moved or changed. Each Model: a string attribute `DisplayName` (shown in the vote; the Model's name is used if missing), optionally an `Image` attribute (`rbxassetid://…` string or a bare asset id number) for the vote card, and a child **Folder `Spawns`** with **anchored** parts `Boss` and `Players` (same rule as below). Model names must be unique; they're the arena ids. The clone appears exactly where the stored Model is, so keep each arena away from the lobby (its position doesn't clash with other arenas, since only one is loaded at a time). Make sure every part of it has `Archivable` on (the default), or it won't be cloned. An arena missing its Spawns parts is skipped with a warning. With 2+ arenas players vote during Intermission (every Intermission); with 1 it's always used (no vote). The Model's bounding box is the play area: during a round, anyone more than `Config.AntiCheat.BoundsMargin` studs outside it (or `BoundsHeight` above its highest Spawns part) for 3 s dies, so keep every walkable part of an arena inside its Model and nothing far away in it. | `Arenas`, `ArenaVote`, `RoundManager`, `DevMode`, `MovementCheck` |
| `Arenas` (Folder in Workspace, optional, **old layout**) | Same Models as `ServerStorage.Arenas`, but left in the world and never cloned. Used only when `ServerStorage.Arenas` has no valid arena (if both have arenas, Workspace's are ignored, with a warning). | `Arenas` |
| `Spawns` (Folder) | Parts `Boss` and `Players` (characters appear 5 studs above each part's centre). Used for rounds only when there's no valid arena in `ServerStorage.Arenas` or `Workspace.Arenas`. A `Lobby` part here is only used if the lobby has no `Spawn`. | `RoundManager` |
| `Lobby` (Model, optional) | `Spawn` part, `Leaderboard` part, a ProximityPrompt named `ShopPrompt`. The owner's lobby is kept. At runtime `Lobby.luau` adds any of these that are missing, plus decorations and a practice range (`Furnishings.PracticeRange`: dummies along the -X wall with a `PracticeTarget` attribute; skipped if the floor is under ~66×30 studs), in a `Furnishings` folder placed relative to the biggest flat part (the floor). With no `Lobby` model at all, a plain walled floor is made at `Config.LobbyPosition`. Keep the -X side of the lobby floor clear for the range. | `Lobby`  The map's lobby is now a 130x100 garden meadow (centre x=-330, grass floor, flowered hedge walls, flower arches, a pond, blossom trees) with a fountain, a stall (`Shop` + `ShopPrompt`), a wooden quest board (`Leaderboard`), planters, trees and lamps in a `Decor` folder; its invisible tall barriers are in `Workspace.LobbyBarriers`, outside the Lobby model on purpose (Lobby.luau sizes pillars and signs from the highest part of the model). |
| `Arenas.StoneArena`, `Arenas.FrozenRuins`, `Arenas.MagmaFortress` (Models) | The three arenas in the map today (DisplayNames "Stone Arena", "Frozen Ruins" and "Magma Fortress"), stored in `ServerStorage.Arenas`. Each floor is about 320x320 studs (the first two were rebuilt 1.55x larger than the old 208x208; spawn pads are 30x30 and 232 studs apart). Stone Arena sits at the origin, Frozen Ruins at x=450, Magma Fortress at x=900, the lobby at x=-330. Magma Fortress has the `Hazards = "LavaVent"` attribute (the other two have none); its lava pools and floor cracks are decoration only. Keep arenas ~130+ studs from each other and the lobby. | `Arenas` |
| `LoadedArena` (Folder) | Made and destroyed by code: holds the clone of this round's arena. Don't put anything in the map with this name. | `Arenas` |
| `PracticeTarget` (attribute) | Made by code on the lobby practice dummies. Combat lets only Lobby-team players hit a model with it, and never pays points for it. Don't put it on anything in the map. | `Lobby`, `Combat` |
| `GadgetDecoys`, `GadgetWalls` (Folders) | Made and emptied by code: fighters' Decoys (models with `Decoy` and `DummyTeam = "Players"` attributes) and Shield Walls. Fighters' shots pass through `GadgetWalls`; the boss's shots hit them. Don't put anything in the map with these names. | `Gadgets`, `Combat`, `Effects`, `BossAbilities` |
| `BossMinions` (Folder) | Made and emptied by code: the Summoner's minions. Don't put anything in the map with this name. | `BossAbilities`, `RoundManager` |
| `Hazards` attribute on an arena Model (in `ServerStorage.Arenas`) | Optional string: hazard names from `Shared/Hazards.luau`, separated by commas (e.g. `"LavaVent"`, `"Icicles, LavaVent"`). Turns those hazards on in that arena; no attribute = no hazards. | `Hazards` |
| `HazardEffects`, `SupplyDrops` (Folders) | Made and emptied by code (hazard effects, supply crates). Don't put anything in the map with these names. | `Hazards`, `SupplyDrops` |
| `ServerStorage.WeaponModels` (Folder, optional; **not in Workspace**) | One **Model** per fighter weapon, named exactly like the weapon in `Weapons.luau` (Blaster, SMG, Shotgun, Rifle, Medic Beam, Sniper, Rocket Launcher, Void Cannon, Stormbreaker, Aegis Beam). `PrimaryPart` = a part named `Handle` (the grip); the other parts are welded to it, unanchored, CanCollide off, Massless. The barrel points along the Handle's front (-Z) so the default `Tool.Grip` holds it forward in the right hand. Optional `Attachment` named `Muzzle` inside `Handle` at the barrel tip (shots are drawn from it, looks only). Parts with the attribute `Skinnable = true` take weapon-skin colours/materials (others keep their look). `Combat.makeWeaponTool` clones the model into the weapon's Tool each time one is given; a weapon with no model is an invisible tool as before. Boss attack tools never use models. | `Combat`, `CosmeticEffects` |
| `ServerStorage.BossModels` (Folder, optional; **not in Workspace**) | One **Model** per boss, named exactly like the boss file in `src/shared/Bosses/` (Brute, Warlock, Summoner: the `BossId`). Its direct children are **BaseParts** forming the costume at normal (scale 1) R15 size (the code forces anchored off, CanCollide off, Massless). Each has a string attribute `Limb` (an R15 part name: Head, UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm, LeftLowerArm, RightLowerArm, LeftHand, RightHand, LeftUpperLeg, RightUpperLeg, LeftLowerLeg, RightLowerLeg, LeftFoot, RightFoot, or `HumanoidRootPart` for a cape on the back) and a CFrame attribute `Offset` (the part's CFrame relative to that limb's CFrame; missing = on the limb). Optional Model attributes: `StripAvatar` (bool: removes the avatar's hair, hats and clothes) and `SkinColor`, `ShirtColor`, `PantsColor` (Color3: paint the body when stripped). Parts with `Skinnable = true` take the boss skin's colour (others keep their look). `BossCostume.dress` clones the parts into the boss's character and welds them before `ScaleTo`, for real rounds and the dev solo NPC boss; max 40 parts. No model = the plain avatar as before. Offsets assume default R15 proportions (a boss with custom body scales fits less well). | `BossCostume`, `RoundManager`, `DevNpc`, `CosmeticEffects` |
| `DevNpcBoss` (Folder) | Made and emptied by code: the dev solo NPC boss / attacking dummy model. Don't put anything in the map with this name. | `DevNpc`, `HUD` |
| `Pad_Weapons`, `Pad_Gadgets`, `Pad_Cosmetics`, `Pad_Profile`, `Pad_Daily` (Parts, optional; anywhere inside `Workspace.Lobby`) | Flat, **anchored**, glowing pads. When the local player's root part stands on one (inside its footprint, within a few studs above it) in the lobby, the client opens the matching screen (Weapons shop, Gadget rows, Cosmetics tab, Profile, Daily = Profile), with a 2 s cooldown. UI only: nothing is sent to the server. No pads = nothing happens. | `MenuPads` |
| `QueueZone` (Part, anywhere inside `Workspace.Lobby`, optional) | An **anchored, non-colliding** Part (CanCollide off, CanQuery/CanTouch irrelevant, can be transparent) shaped like a box covering the floor inside the Queue Box building; its size and rotation are used as is. When it exists, only players standing in it (root part inside the box) take part in the next round, at most `Config.Queue.MaxPlayers`, and a round starts only with `Config.Queue.MinPlayers` queued (1 in Studio). In the last `Config.Queue.LockSeconds` of the Intermission the queue is locked (walking out no longer cancels the round). The boss is still picked at random from them. Make the zone about 8 studs tall (a standing character's root is ~3 studs above the floor) and no bigger than the room, because `Lobby.luau` sizes walls from every part in the Lobby model. No `QueueZone` = everyone plays as before; dev solo mode ignores the box. The client puts a sign above it (`QueueBoard`). | `Queue`, `RoundManager`, `QueueBoard` |
| `RevivePrompt` (ProximityPrompt) | Made by code on downed fighters. Don't use this name in the map. | `Revive`, `ReviveUI` |

## Working alongside other sessions

Several Claude sessions may work on this project at once, each on its own
branch and usually in its own folder (a git worktree). They can't see each
other's uncommitted work, so:

1. **Read the startup report.** When a session starts, a hook
   (`.claude/hooks/session-start.sh`) lists the branches other sessions have
   claimed, any open pull requests, and the other folders on this computer.
   Don't start a task that's already claimed there.
2. **Claim before you start.** Create your branch from the latest
   `origin/main`, then push it right away so others can see it:
   `git push -u origin <branch>`. Use a branch name that says what the task
   is, such as `third-boss` or `studio/second-arena`. Push again whenever
   you commit. (Once `gh` is installed, also open a draft pull request.)
   Marking a task in `TASKS.md` only changes your branch's copy, which
   other sessions can't see until it's merged.
3. **Message before touching shared things.** Before you edit
   `boss-rush.rbxl`, `default.project.json` or `src/shared/Config.luau`, list
   the other sessions running on this computer (ListAgents) and tell them,
   with SendMessage, what you're about to change. Wait for a reply if one of
   them is working on the same thing.
4. **Do only the task.** Don't add extras nobody asked for, especially in
   the map: an unrequested object can quietly change what a script does.

## Working from the backlog

Tasks live in `TASKS.md`. Claim a task by pushing your branch (see above).
When done, summarise what changed and how to test it, and mark the task
`[ready for review: <branch>]` in `TASKS.md` on your branch. Pick only
tasks marked for your role (code or Studio).
