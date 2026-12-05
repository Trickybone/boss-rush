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
