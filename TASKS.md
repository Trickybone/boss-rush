# Backlog

One task = one branch. Claim a task by pushing its branch to GitHub before
you start; mark it `[ready for review: <branch>]` when done (see "Working
alongside other sessions" in `CLAUDE.md`). **Role** says
who should take it: **Code** (any agent, works in `src/`), **Studio** (the one
agent connected to Roblox Studio through MCP), or **You** (the owner).

## Now: test what's built

- [ ] **Playtest the uncommitted game-feel update** (You)
  Lobby, shop stand, leaderboard, countdown, spawn protection, hit markers,
  damage numbers, kill feed, boss-low alert. Then commit and push it.
- [ ] **Playtest boss abilities and the weapon shop** (You)
  Both bosses' Q/E/R, all 7 weapons, buying with points, the round points popup.
  Report anything broken or badly balanced.

## Next

- [ ] **Fill in sound and music IDs** (Studio) [ready for review: sounds-music]
  Use `search_asset` to find free, public audio for every empty `Id` in
  `src/shared/Sounds.luau` (weapons, boss abilities, hits, countdown, lobby and
  fight music, win/lose stings). Done when every entry has a working Id and a
  playtest shows no "failed to load sound" warnings.
- [ ] **Third boss: a summoner** (Code) [ready for review: summoner-boss]
  New file in `src/shared/Bosses/`. Needs a new ability Kind `Summon` in
  `src/server/BossAbilities.luau` that spawns a few weak NPC minions chasing
  the nearest fighter (minions die when the round ends). Done when it shows up
  in random boss selection and builds cleanly.
- [ ] **Second arena and a map vote** (Code + Studio) [ready for review: map-vote] (code part; Studio still to build the arenas)
  Code: arenas as Models in a `Workspace.Arenas` folder, each with its own
  `Spawns`; during intermission players vote; the round uses the winner.
  Studio: build the second arena.
- [ ] **Mobile check** (Studio, then You)
  Use Studio's device emulator (phone) and check that the shop, ability
  buttons, shooting and HUD all fit and work by touch. Fix overlaps.
- [ ] **Custom lobby** (Studio)
  The owner's `Lobby` model is kept and furnished at runtime by
  `src/server/Lobby.luau` (shop, leaderboard, lights, decorations). Optional:
  build those permanently in Studio with the names `Spawn`, `Leaderboard` and
  a ProximityPrompt `ShopPrompt`, so they can be arranged by hand.

## Before publishing

- [ ] **Automated tests** (Code) [ready for review: automated-tests]
  Set up a Luau test framework so agents can check pure logic (points maths,
  shop rules, data sanitising) without a playtest.
- [ ] **Automatic checks on GitHub** (Code) [ready for review: github-ci]
  GitHub Actions runs the build check and `lune run tests` on every push and
  pull request; Rojo pinned in `rokit.toml` next to Lune.
- [ ] **Badges** (Code + You)
  First win, defeating the boss, owning a Legendary. You create the badges on
  the Creator Dashboard; code awards them.
- [ ] **Game name, icon, thumbnail and description** (You)
- [ ] **Publish publicly and test DataStore saving on a real server** (You)

## Later

- [ ] **Global leaderboard** (Code): top wins across all servers (OrderedDataStore).
- [ ] **Daily login reward** (Code): bonus points once per day.
- [ ] **Cosmetics shop** (Code): boss skins / trails to spend points on once
  players own every weapon.
- [ ] **Game Pass: double points** (Code + You).
