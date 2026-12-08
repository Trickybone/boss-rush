# Backlog

One task = one branch. Claim a task by pushing its branch to GitHub before
you start; mark it `[ready for review: <branch>]` when done (see "Working
alongside other sessions" in `CLAUDE.md`). **Role** says
who should take it: **Code** (any agent, works in `src/`), **Studio** (the one
agent connected to Roblox Studio through MCP), or **You** (the owner).

## Now: test what's built

- [x] **Playtest the uncommitted game-feel update** (You) (merged)
  Lobby, shop stand, leaderboard, countdown, spawn protection, hit markers,
  damage numbers, kill feed, boss-low alert. Then commit and push it.
- [ ] **Playtest boss abilities and the weapon shop** (You)
  Both bosses' Q/E/R, all 7 weapons, buying with points, the round points popup.
  Report anything broken or badly balanced.

## Next

- [x] **Fill in sound and music IDs** (Studio) (done, merged into main)
  Use `search_asset` to find free, public audio for every empty `Id` in
  `src/shared/Sounds.luau` (weapons, boss abilities, hits, countdown, lobby and
  fight music, win/lose stings). Done when every entry has a working Id and a
  playtest shows no "failed to load sound" warnings.
- [x] **Third boss: a summoner** (Code) (done, merged into main)
  New file in `src/shared/Bosses/`. Needs a new ability Kind `Summon` in
  `src/server/BossAbilities.luau` that spawns a few weak NPC minions chasing
  the nearest fighter (minions die when the round ends). Done when it shows up
  in random boss selection and builds cleanly.
- [x] **Second arena and a map vote** (Code + Studio) (done, merged into main)
  Code: arenas as Models in a `Workspace.Arenas` folder, each with its own
  `Spawns`; during intermission players vote; the round uses the winner.
  Studio: build the second arena.
- [x] **How to play screen** (Code) (done, merged into main)
  `src/client/HowToPlay.luau`: short pages (goal, fighter, boss, between
  rounds), opens once on join, "?" button on the left reopens it.
- [x] **Volume settings** (Code) (done, merged into main)
  `src/client/Settings.luau`: gear button, Music and Sound effects 0-100%
  (client SoundGroups made in `SoundPlayer.luau`; world sounds the server
  plays are put in the effects group on each player's computer). Per visit
  only, not saved.
- [x] **Boss intro** (Code) (done, merged into main)
  During the frozen countdown, a banner shows the boss's name in its color,
  who is playing it and a one-line `Description` (new field in each boss
  file); the boss player also sees their Q/E/R abilities.
  `src/client/BossIntro.luau`.
- [x] **Mobile check** (Studio, then You) (done, merged into main)
  Code side done on `phone-check` (layouts, tap sizes, touch hints); still
  needs the emulator check below.
  Use Studio's device emulator (phone) and check that the shop, ability
  buttons, shooting and HUD all fit and work by touch. Fix overlaps.
- [x] **Custom lobby** (Studio) (done: the owner's lobby is furnished at runtime)
  The owner's `Lobby` model is kept and furnished at runtime by
  `src/server/Lobby.luau` (shop, leaderboard, lights, decorations). Optional:
  build those permanently in Studio with the names `Spawn`, `Leaderboard` and
  a ProximityPrompt `ShopPrompt`, so they can be arranged by hand.

- [ ] **Ranged weapon redesign: import and test the 10 models** (Studio, then You)
  Import every `assets/weapons/<Weapon>.fbx` into `ServerStorage.WeaponModels`,
  following `WEAPON_MODELS.md` (sizes, Muzzle positions, colours, Skinnable
  parts). Then playtest each weapon in third person: the model in hand, the
  new shot effects (bolts, beams, lightning, rocket trail, muzzle flash,
  impact sparks), the Mythic aura, and a weapon skin. The code and models
  are on branch `ranged-weapon-reskin`.

## Before publishing

- [x] **Automated tests** (Code) (done, merged into main)
  Set up a Luau test framework so agents can check pure logic (points maths,
  shop rules, data sanitising) without a playtest.
- [x] **Automatic checks on GitHub** (Code) (done, merged into main)
  GitHub Actions runs the build check and `lune run tests` on every push and
  pull request; Rojo pinned in `rokit.toml` next to Lune.
- [x] **Security review** (Code) (done, merged into main)
  Branch `claude/security-fixes-624b64`. Ran the security-reviewer on the
  whole game and fixed its findings: lobby players can no longer be killed
  for points; a light movement check (teleports moved back, leaving the
  arena kills); short rounds pay no participation/win bonus; rate limits on
  EquipWeapon and UseAbility; save retries. Tests in
  `tests/security.spec.luau`.
- [ ] **Badges** (Code + You)
  First win, defeating the boss, owning a Legendary. You create the badges on
  the Creator Dashboard; code awards them.
- [ ] **Game name, icon, thumbnail and description** (You)
- [ ] **Publish publicly and test DataStore saving on a real server** (You)

## Later

- [ ] **Utility slot gadgets** (Code) [ready for review: claude/gadgets-9303a1]
  Seven gadgets bought in the shop's Utility section and used with G: Medkit,
  Blink Device, Jet Boots, Flash Camera, Decoy, Fake Death, Shield Wall.

- [ ] **Global leaderboard** (Code): top wins across all servers (OrderedDataStore).
- [x] **Daily login reward** (Code): bonus points once per day, with a
  streak. [ready for review: claude/progression-972725]. Needs a check in
  the published game (DataStores).
- [ ] **Player progression** (Code) [ready for review: claude/progression-972725]
  EXP and levels (HUD, leaderboard), skills that grow with use, weapon bonus
  stats rolled by rarity, boss mastery titles, Profile panel (★ / P).
- [ ] **Cosmetics shop** (Code): boss skins / trails to spend points on once
  players own every weapon. [ready for review: claude/cosmetics-e90df5]
- [ ] **Game Pass: double points** (Code + You).
