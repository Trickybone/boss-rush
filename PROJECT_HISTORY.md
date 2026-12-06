# boss-rush: project history

How the game got to where it is. For how to run and extend it, see
`README.md`; for rules agents must follow, `CLAUDE.md`; for the backlog,
`TASKS.md`. Dates are commit dates on `main` (all work so far happened on
2026-12-05 and 2026-12-06).

## Project overview

boss-rush is a Roblox players-vs-boss game written in Luau and synced into
Studio with Rojo. Each round one random player becomes a boss with special
abilities and everyone else fights it. Players earn points each round and
spend them on weapons, gadgets and cosmetics. It is inspired by the Garry's
Mod gamemode Players VS Boss (MIT); only mechanics are borrowed, all names
and looks are original.

## Development timeline

Work was done by AI sessions on their own branches, merged into a
`playtest` branch, then merged into `main` with the owner's OK.

### Phase 1: foundation (2026-12-05)

- `6cc74b1` Round loop (`RoundManager`), server-side combat (`Combat`), the
  first two bosses (`Brute`, melee; `Warlock`, ranged) with ability Kinds
  `Slam`, `Charge`, `Leap`, `Blink`, `Meteor` in `BossAbilities`, HUD,
  spectate camera.
- `e21a71d` First arena with spawns in the map.
- `919c167` Weapons and economy: 7 fighter weapons in 4 rarity tiers,
  points per round (damage, healing, kills, winning), weapon shop, DataStore
  saving of points, weapons and wins.
- `c82b170` Game feel: sounds/music system, hit markers, damage numbers,
  kill feed, boss-low alert, a separate lobby with shop stand and
  leaderboard, frozen countdown, spawn protection. `CLAUDE.md` and
  `TASKS.md` added.

### Phase 2: multi-session workflow and content (2026-12-05)

- `59e4168` Session-start hook and branch-claiming rules so parallel AI
  sessions can see each other's work.
- `5436795` Dev panel (F2), server-checked through the `DevCommand` remote.
- `f1fc234` Third boss, the Summoner, with a new `Summon` ability Kind
  (NPC minions; later made to path around cover, `434a47c`).
- `d90000d` Every sound and music ID filled from Roblox's licensed
  libraries.
- `a28e01f` The owner's lobby is kept and furnished at runtime
  (`Lobby.luau`) instead of being replaced.
- `4168384` Automated tests with Lune; pure rules moved into
  `src/shared/Rules.luau` so they can run outside Roblox.
- `6f6b225` `luau-reviewer` and `security-reviewer` agents.
- Merged to `main` in `8d0daee`.

### Phase 3: arenas, CI and the map vote (2026-12-05)

- `e161bdf` GitHub Actions runs the build and tests on every push and pull
  request (`.github/workflows/checks.yml`; tools pinned in `rokit.toml`).
- `9fb3c33`, `b554cd1` Map vote: arenas as Models in `Workspace.Arenas`,
  vote screen, `VoteArena` remote.
- `3de893e` Map: the first arena became `StoneArena`; second arena
  `FrozenRuins` built at x=450.
- Merged to `main` in `bdf9b31` / `f58f546`.

### Phase 4: onboarding, security and phone support (2026-12-05)

- `647635d` Boss intro banner during the countdown (`BossIntro.luau`;
  boss files gained a `Description`).
- `aec2f68` How to play screen and volume settings (client only).
- `d9d5c3c` Security review fixes: lobby players can't be killed for
  points, `MovementCheck` (teleports moved back, leaving the arena kills),
  no participation/win bonus for very short rounds, rate limits, save
  retries; `tests/security.spec.luau`.
- `654f0f1` … `f25387c` Phone and tablet layouts (`Responsive.luau`, tap
  sizes, touch-only hints), checked in Studio's emulator.
- Merged to `main` in `4d2167f`.

### Phase 5: batch 1 from the idea list (2026-12-05 to 2026-12-06)

Six parallel branches, merged into `playtest`, then into `main` in
`51ae305`:

- **Arena loading** (`a7f5c77`; map change `1bebd00`): arenas stored in
  `ServerStorage.Arenas`; only the voted one is cloned into
  `Workspace.LoadedArena` for the round. Merged to `main` first, on its
  own (`0935836`).
- **Cosmetics** (`b6a498f`): weapon skins, trails, boss skins, kill
  effects, bought with points, no stat changes.
- **Progression** (`287073c`, `f030a4a`): EXP and levels, skills that grow
  with use, a rolled bonus stat per bought weapon, boss mastery titles,
  daily reward and streak, Profile panel.
- **Gadgets** (`1d08034`): a Utility slot with 7 gadgets (Medkit, Blink
  Device, Jet Boots, Flash Camera, Decoy, Fake Death, Shield Wall).
- **Round features** (`9e75429`): end-of-round stats and MVP, Last Human
  buff, boss enrage, live damage meter, callouts wheel, revives, arena
  hazards, supply drops, optional boss queue.
- **Polish** (`aeaf32d`): spectator free cam and "top damage" button, lobby
  practice range. Its "vote every N rounds" setting was removed again at
  the owner's request (`3af15a0`): the vote now happens every Intermission.
- Each branch got a review-fixes commit (Luau and security reviewers)
  before merging.

## Major systems

| System | Main files | Notes |
|---|---|---|
| Round loop | `server/RoundManager` | Intermission (with the arena vote) → countdown → fight → results. State shared through ReplicatedStorage attributes. |
| Arenas | `server/Arenas`, `server/ArenaVote`, `client/ArenaVote` | Models in `ServerStorage.Arenas`, cloned per round. |
| Combat | `server/Combat`, `client/WeaponInput`, `shared/Weapons` | Clients send "used X at Y"; server checks and applies damage. `Combat.lethalHitHandlers` lets Fake Death and Revive catch lethal hits. |
| Bosses | `shared/Bosses/*`, `server/BossAbilities`, `client/BossControls` | One data file per boss; behaviour comes from ability Kinds. |
| Economy and saving | `server/PlayerData`, `shared/Rules`, `client/Loadout` | Points, shop, ownership, DataStore. |
| Progression | `shared/Progression`, `shared/ProgressionRules`, `server/Skills`, `client/Profile` | Data and pure maths separated from game code. |
| Gadgets | `shared/Gadgets`, `server/Gadgets`, `client/GadgetInput`, `client/GadgetShop` | |
| Cosmetics | `shared/Cosmetics`, `server/CosmeticEffects` | Visual only. |
| Round features | `server/RoundStats`, `Buffs`, `LastHuman`, `Revive`, `Callouts`, `Hazards`, `SupplyDrops` | |
| Anti-cheat | `server/MovementCheck`, rate limits in `Rules` | Light checks only. |
| Dev tools | `server/DevMode`, `client/DevPanel` | Every command checked on the server. |
| Lobby | `server/Lobby` | Furnishes the owner's lobby at runtime. |

## Important architectural decisions

- **Server authority.** The server decides damage, cooldowns, purchases
  and ownership; client values are validated (`CLAUDE.md` rule 1). The
  security review (`d9d5c3c`, `6d668e5`) tightened this.
- **Data-driven content.** Bosses, weapons, sounds, gadgets, cosmetics and
  progression numbers live in `src/shared` data files, so new content is a
  data entry rather than a new code path.
- **Pure rule modules for testing.** Logic was moved into pure modules
  (`Rules`, `ProgressionRules`) because Lune tests can't load Roblox
  services (`4168384`).
- **Remotes declared in `default.project.json`**, never created at runtime.
- **The map lives only in `boss-rush.rbxl`;** Rojo never touches it, and
  `rojo build` must not write to that file (it would erase the map).
  `CLAUDE.md` holds the list of names scripts look for in the map, as the
  agreement between code and Studio work.
- **Arenas stored out of the world** (`a7f5c77`): only the voted arena is
  loaded, so arena positions don't clash with each other (`CLAUDE.md`).
  `Workspace.Arenas` stays as a fallback.
- **Owner design rules:** the boss is always random (the boss queue exists
  but `Config.BossQueue = false`); weapons only come from points (no loot
  drops); cosmetics never change stats.
- **Workflow:** one task per branch and worktree, merged into `playtest`
  for testing before `main`; review agents run before every merge; CI on
  every push.

## Current project status (as of 2026-12-06)

- **Implemented and on `main`:** everything in the timeline above. The
  build and all 229 tests pass.
- **Awaiting playtest:** all of phase 5 (gadgets, round features,
  progression, cosmetics, polish, arena loading, vote every round). The
  `TASKS.md` item "Playtest boss abilities and the weapon shop" is also
  still open.
- **Partly done / switched off:** the boss queue is built but off by owner
  decision. Arena hazards only run in an arena whose Model has a `Hazards`
  attribute; it's unclear whether the current map sets one (not verified).
- **Awaiting the published game:** DataStore saving and the daily reward
  can only be fully tested in a published game.
- **Not started:** badges, global leaderboard, double-points Game Pass.
  Each needs work outside the code (Creator Dashboard, publishing).

## Future development

From `TASKS.md` and the owner's (local) idea list:

1. Playtest phase 5, then fix what's found.
2. More bosses using the existing ability Kinds, and a third arena (Studio).
3. Before publishing: badges, game name/icon/thumbnail/description,
   publish and test saving on a real server.
4. Later: global leaderboard, double-points Game Pass, a multi-boss round.
