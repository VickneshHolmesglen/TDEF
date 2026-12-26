# Boss blueprints

Status: slice 1 built 2026-12-27 (system + two towers). Ten bosses to go.

## What and why
Beating a boss for the first time wins the blueprint of a tower no other way of
playing gives. The 22 older towers stay open to everyone from the start: putting
them behind bosses would take away towers players already use, so the drops are
new ones, each with a rule no other tower has.

## Rules
- One tower per boss, named by `TowerBlueprintData.dropped_by`.
- Won at the boss's first death, whether the mission is then won or lost.
- Owned when the boss has a kill on the tally (`Achievements.BOSS_KILLS`) or a map
  that boss guards is already cleared. Older saves therefore have the blueprints
  of maps they beat, without a card. Nothing new is saved.
- An unowned tower isn't in the build list. A won one that was never built sits
  at the top of the list with a "NEW" tag.
- A blue drawing with the turning tower and its rule comes out of the boss's
  chest; the victory screen waits for it and lists "New tower to build".
- The trophy of the boss (Trophy Court) says it holds, or gave, a blueprint.

## Towers
| Boss | Tower | Gold | Hit | Per s | Range | Rule |
|---|---|---|---|---|---|---|
| Goblin Warlord (The Gap) | Headsman's Axe | 24 | 20 | 0.8 | 4 | Its hit kills a monster left at 20% health or less. Never bosses. Aims first at one it can finish. |
| Cairn Ogre (The Foothills) | Ogre's Maul | 27 | 24 | 0.6 | 2 | Strikes the ground: every ground monster in range is hit. Misses flyers. |

Upgrade branches:
- Axe: Keen Edge (finishes at 30%) or Twin Axes (+40% attack speed, -10% damage).
- Maul: Aftershock (+1 range, -10% damage) or Heavy Head (+50% damage, -15% speed).

## Next slices (campaign order, one or two bosses each)
Boulderback, Hollowbark Elder, Pyrewing, Mire Matriarch, Warren Queen, Gloamhart,
Twinhead Warden, Sporemaw, Prismhorn, Rift Sentinel. Each needs its own rule, a
crown in `boss_towers.py`, two branches and a `.tres`.

## Where it lives
- Ownership: `src/core/achievements/boss_blueprints.gd`; signal `boss_blueprint_won`.
- Rules: `WeaponComponent.finish_below`, projectile type `QUAKE`, `TowerSystem`,
  `MonsterManager._try_finish`.
- Look: `tools/asset-pipeline/blender/boss_towers.py`, `tower_quake_effect.gd`,
  `finish_slash_vfx.gd`, `blueprint_reveal.gd`.
- Tests: `tests/unit/tower/boss_blueprints_test.gd`,
  `tests/integration/mission-hud/blueprint-reveal_test.gd`.
