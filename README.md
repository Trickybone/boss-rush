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
