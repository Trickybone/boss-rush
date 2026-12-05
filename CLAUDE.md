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
| `src/server` | ServerScriptService.Server | `RoundManager` (round loop), `Combat` (hits, damage, stats), `BossAbilities`, `Effects` (visuals + world sounds), `PlayerData` (DataStore, shop), `Lobby`, `DevMode` (dev tools, server-checked) |
| `src/client` | StarterPlayerScripts.Client | `HUD`, `WeaponInput`, `BossControls`, `Spectate`, `Movement`, `Loadout` (shop), `Feedback` (hit markers, kill feed), `Music`, `SoundPlayer`, `DevPanel` |
| `src/shared` | ReplicatedStorage.Shared | `Config`, `Weapons`, `Rarities`, `Sounds`, `Bosses/*` |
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
   (`Slam`, `Charge`, `Leap`, `Blink`, `Meteor`); add a new Kind to
   `BossAbilities.luau` only if needed.
3. **New remotes** go in `default.project.json` under
   `ReplicatedStorage.Remotes`. Never create remotes at runtime.
4. **Round state is shared through attributes** on ReplicatedStorage
   (`RoundState`, `TimeLeft`, `BossUserId`, `BossName`, `BossId`, `BossLow`)
   and on players (`Points`, `OwnedWeapons`, `EquippedWeapon`, `CD_<ability>`).
   Keep these names stable; several scripts read them.
5. **Design decisions the owner has made. Don't change these without asking:**
   - The boss is always picked at random (never the same player twice in a
     row when there's a choice). No boss volunteering or voting.
   - Weapons are bought with points earned in rounds. No random loot drops.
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

## Testing

- **Build check (any agent):** `rojo build -o "$TEMP/check.rbxl"` must succeed.
  There is no Luau type checker installed yet, so read your code carefully.
- **Playtest (the owner, or the Studio agent):** `rojo serve`, connect in
  Studio, then start a test with **2 players** (one becomes the boss). Check
  the Output window for red errors in both the server and player windows.
- **Dev panel** (DEV button or F2, automatic in Studio): solo mode lets one
  player test as the boss against training dummies; also start now, pick
  boss, no cooldowns, god mode, end round. New testing tools go in
  `src/server/DevMode.luau` and must stay server-checked.
- `Config.StudioUnlockAll` / `Config.StudioTestPoints` help test the shop in
  Studio. DataStores only work in a published game with "Enable Studio Access
  to API Services" turned on.
- When you finish a task, tell the owner exactly what to test and what they
  should see.

## Working from the backlog

Tasks live in `TASKS.md`. Before starting one, mark it
`[in progress: <your branch>]` so other agents don't take it too. When done,
mark it `[ready for review: <branch>]` and summarise what changed and how to
test it. Pick only tasks marked for your role (code or Studio).
