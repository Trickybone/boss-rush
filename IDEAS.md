# boss-rush: idea list

Ideas from the Garry's Mod Players VS Boss mode (the wiki, the Steam guides
and the GitHub repo), plus some of our own.

**Licensing:** take the mechanics only. All names and looks must be our own,
because their bosses are real people or famous characters.

- ⭐ = recommended first
- S / M / L = rough size
- 🔒 = needs the game published first

## 1. New bosses

Each new boss is a file in `src/shared/Bosses/`.

| # | Boss | Mechanic | Size |
|---|---|---|---|
| 1 | ⭐ **The Plague** | Players it kills join the boss team as weak minions. Fog lowers everyone's sight. | M |
| 2 | **The Juggernaut** | Boomerang axes that explode and return. Limited ammo that refills. | M |
| 3 | **The Siege Engine** | One slow, deadly rocket (instant kill on a direct hit, splash damage around it). Only one carried at a time. | S |
| 4 | **The Duelist** | A one-shot blast that turns into a dash after use, with a 2-minute recharge. | S |
| 5 | **The Mimic** | Copies the weapon of the player it hits, for 15 s. | M |
| 6 | **The Gremlin** | Tiny and fast. Can break one player's weapon for the round. | M |
| 7 | **The Roc** | Flight plus explosive eggs. | M |
| 8 | **The Rampager** | No attack button: ramming is the attack. Very fast, big hitbox. | S |
| 9 | **Swarm round** | A multi-boss: 1 big boss plus several small bosses, for 10+ players. | L |
| 10 | **Frost Queen** | Ice shards that slow, then freeze. | S |

## 2. Player gadgets (a new "Utility" slot, bought in the shop)

| # | Gadget | What it does | Size |
|---|---|---|---|
| 11 | ⭐ **Medkit** | Heal a teammate (hold), or yourself more slowly. Gives a support role. | S |
| 12 | ⭐ **Blink device** | A ground dash in any direction (20 s cooldown). | S |
| 13 | **Jet boots** | A boosted jump, with fuel that recharges. | S |
| 14 | **Flashbang camera** | Blinds the boss's screen for 2 s. | S |
| 15 | **Decoy** | A fake player that the boss sees on its radar. | M |
| 16 | **Fake death** | Survive one lethal hit once per round, and come back at a chosen spot. | M |
| 17 | **Shield wall** | A temporary barrier that blocks projectiles. | M |

## 3. Round features

| # | Feature | What it does | Size |
|---|---|---|---|
| 18 | ⭐ **End-of-round stats** | Damage dealt, damage taken, healing and kills, with an MVP. Points are based on performance. | M |
| 19 | ⭐ **Last Human buff** | The last player alive gets +50% damage and speed, with a red glow. | S |
| 20 | **Boss enrage** | Under 25% health the boss gets faster, with new music and a screen shake. | S |
| 21 | **Callouts wheel** | Hold Q for quick messages ("Heal me", "Boss here", "Group up"). | S |
| 22 | **Boss queue** | Points that build up decide who's boss next. ⚠️ This changes your "always random" rule, so it needs your OK. | S |
| 23 | **Revive** | Hold E on a downed teammate within 10 s. | M |
| 24 | **Arena hazards** | Lava vents or falling icicles that hurt both sides. | M |
| 25 | **Supply drops** | A crate falls mid-round with ammo, health or a temporary power-up. | M |
| 26 | **Boss health bar plus damage meter** | A live top-damage list on the side. | S |

## 4. Progression

| # | Feature | What it does | Size |
|---|---|---|---|
| 27 | **EXP and levels** | EXP from rounds, with unlocks at levels (e.g. a gadget at level 7). | M |
| 28 | **Skills by use** | Move speed, regen, fire rate, reload and melee, each in small +3–10% steps. | L |
| 29 | **Weapon modifiers** | Rarity rolls a bonus stat (Uncommon +10% … Godlike +40–60%). | M |
| 30 | **Boss mastery** | Wins per boss unlock that boss's skins. | M |
| 31 | 🔒 **Daily reward and streak** | Already in TASKS.md. | S |
| 32 | 🔒 **Global leaderboard and badges** | Already in TASKS.md. | M |

## 5. Cosmetics (fits the TASKS.md cosmetics shop)

| # | Item | Size |
|---|---|---|
| 33 | Weapon skins and trails | M |
| 34 | Boss skins (recolours per boss) | M |
| 35 | Kill effects (a burst or sound when you land the final hit) | S |

## 6. Maps and polish

| # | Idea | Size |
|---|---|---|
| 36 | Third arena: lava fortress, or a city rooftop with vertical play | M |
| 37 | Map vote after N rounds, instead of every round | S |
| 38 | Spectator free-cam, and spectating the top damage player | S |
| 39 | Tutorial dummy range in the lobby | S |

## Suggested order

1. **Batch A:** #1 Plague boss, #11 + #12 gadget slot (Medkit and Blink), #18 + #19 round stats and Last Human
2. **Batch B:** #20 enrage, #26 damage meter, #2 Juggernaut, #36 third arena
3. **Batch C:** #27 levels, #29 modifiers, #33–35 cosmetics
4. **After publishing:** #31, #32, then multi-boss #9
