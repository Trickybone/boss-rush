# boss-rush

A Roblox players-vs-boss game, inspired by the Garry's Mod gamemode
[Players VS Boss](https://github.com/PHSHosting/Players-VS-Boss) (MIT).

## Layout

| Folder | Goes to | What's there |
|---|---|---|
| `src/server` | ServerScriptService | Round loop (`RoundManager`), hit detection and damage (`Combat`) |
| `src/client` | StarterPlayerScripts | HUD, tool input, spectate camera |
| `src/shared` | ReplicatedStorage.Shared | `Config`, `Weapons`, `Bosses/*` (one module per boss) |
| `src/character` | StarterCharacterScripts | Disables health regen |

## Running

```
rojo serve
```

Then in Studio: Plugins → Rojo → Connect. To test a round you need 2 players:
Test tab → Clients and Servers → 2 players → Start.

## Adding a boss

Copy `src/shared/Bosses/Brute.luau` (melee) or `Warlock.luau` (ranged),
rename it, and change the numbers. The round manager picks a random boss
from that folder each round.

Each boss has a main `Attack` (click) and up to three `Abilities` (Q/E/R or
the on-screen buttons). An ability's `Kind` picks its behavior from
`src/server/BossAbilities.luau`: `Slam`, `Charge`, `Leap`, `Blink`, `Meteor`.

## Weapons, points and the shop

Fighter weapons live in `src/shared/Weapons.luau` (kinds: `Hitscan`,
`Heal`, `Projectile`); rarity tiers and shop prices in
`src/shared/Rarities.luau`. Players earn points each round for damage,
healing, kills, playing and winning (`Config.Points` in
`src/shared/Config.luau`) and spend them in the shop (button bottom-left,
or L), where they also equip the weapon they start the next round with.

Progress (points, owned weapons, equipped weapon, wins) is saved with a
DataStore (`src/server/PlayerData.luau`). That only works once the game is
published, and in Studio only with Game Settings → Security → "Enable
Studio Access to API Services" on. Studio helpers in `Config`:
`StudioUnlockAll` (every weapon usable) and `StudioTestPoints` (starting
points when saved data can't load).

## Sounds and music

Every sound the game plays is listed in `src/shared/Sounds.luau`. Fill in
each `Id` with a Roblox audio asset (`rbxassetid://...`); empty ones are
silent. Server-side world sounds go through `Effects.sound`, local ones
(hit sounds, music, beeps) through `src/client/SoundPlayer.luau`.

## Lobby and round flow

The lobby is the `Lobby` model in the map. When the server starts,
`src/server/Lobby.luau` adds whatever it's missing: a spawn point, a weapon
shop stand, a leaderboard, neon trim, lit corner pillars, a spawn ring and
benches (in a folder named `Furnishings`). Parts you place yourself named
`Spawn` or `Leaderboard`, or a ProximityPrompt named `ShopPrompt`, are used
instead. With no `Lobby` model at all, a plain one is made at
`Config.LobbyPosition`.

The boss is picked at random each round (never the same player twice in a
row when there's a choice). Each round starts with a frozen countdown
(`Config.CountdownTime`) and fighters get a short force field
(`Config.SpawnProtection`).

## Dev mode

Devs get a **DEV** button (left side, or F2) with testing tools: start the
match now, solo mode (you're the boss vs training dummies), short timers,
pick the next boss type and player, end the round, no cooldowns, god mode,
heal, boss to 10% health, spawn a dummy, +1000 points. Everyone in a Studio
test is a dev; in the real game only the Roblox user IDs in
`Config.Dev.UserIds`. The server checks every dev command
(`src/server/DevMode.luau`), and a "DEV MODE" label shows while a gameplay
cheat is on.
