# Boss blueprints

Status: slices 1 to 3 built 2026-12-27 (system + six towers). Six bosses to go.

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
| Boulderback (The Narrows) | Rockslide Ramp | 30 | 26 | 0.5 | 4 | Its boulder lands on the target and rolls 5 cells back up the road it came by. Every ground monster it touches takes the full hit, once. |
| Hollowbark Elder (The Hollow) | Wraithwood | 27 | 12 | 0.9 | 4 | A monster that falls in its range, to anyone, joins it as a spirit (up to 4) until the wave ends. Each spirit throws a wisp of half its damage with every shot, at other monsters first. Reaches flyers. |
| Pyrewing (The Ashfields) | Emberwing Roost | 30 | 11 | 0.8 | 5 | An ember moth hunts from monster to monster. A lone monster is bitten at attack speed, in a crowd it bites up to every 0.35 s. 35% of bites set alight (6% over 3 s). Reaches flyers. |
| Mire Matriarch (The Mirefen) | Mire Maw | 30 | 34 | 0.5 | 3 | Swallows a ground monster for about 2 s, then spits it 3 cells back up the road and the hit lands. Once per monster. Bosses and monsters it has had only get the hit. Misses flyers. |

Upgrade branches:
- Axe: Keen Edge (finishes at 30%) or Twin Axes (+40% attack speed, -10% damage).
- Maul: Aftershock (+1 range, -10% damage) or Heavy Head (+50% damage, -15% speed).
- Ramp: Long Slide (rolls 3 cells farther) or Spiked Stone (+20% damage, ignores half of armour).
- Wraithwood: Deep Hollow (holds 2 more spirits) or Restless Dead (+30% attack speed).
- Roost: Second Moth (two moths, -30% damage each) or Wide Wings (+2 range, +20% damage).
- Maw: Second Stomach (two monsters at once) or Strong Acid (+50% damage, ignores half of armour).

Why these two: the ramp is the answer to a long column and wants a spot where the
road behind the target is straight and full. The Wraithwood starts weak (17 damage
a second) and triples with four spirits, so it wants company that kills early.

The roost is the tower for a dense wave and is poor against one big monster. The maw
buys time instead of damage: it takes one runner out of the line and makes it walk
past the other towers again.

## Next slices (campaign order, one or two bosses each)
Warren Queen, Gloamhart,
Twinhead Warden, Sporemaw, Prismhorn, Rift Sentinel. Each needs its own rule, a
crown in `boss_towers.py`, two branches and a `.tres`.

## Where it lives
- Ownership: `src/core/achievements/boss_blueprints.gd`; signal `boss_blueprint_won`.
- Rules: `WeaponComponent.finish_below`, projectile type `QUAKE`, `TowerSystem`,
  `MonsterManager._try_finish`.
- Rockslide: projectile type `ROLL`, `WeaponComponent.roll_cells`, `TowerBoulder` (moved
  by `TowerSystem`, read by the visual), `MonsterManager.get_monster_trail`.
- Spirits: `WeaponComponent.spirit_cap`, `TowerMissionState.spirits`, `TowerSystem._gather_spirit`
  and `_loose_spirits`.
- Moth: projectile type `HUNT`, `WeaponComponent.moth_count`, `TowerMoth` (moved by
  `TowerSystem`, read by `tower_moth_visual.gd`).
- Swallowing: projectile type `SWALLOW`, `WeaponComponent.belly_size`,
  `MonsterManager.swallow`, `tower_tongue_visual.gd`.
- Look: `tools/asset-pipeline/blender/boss_towers.py`, `tower_quake_effect.gd`,
  `finish_slash_vfx.gd`, `tower_boulder_visual.gd`, `tower_spirits.gd`, `blueprint_reveal.gd`.
- Tests: `tests/unit/tower/boss_blueprints_test.gd`,
  `tests/integration/mission-hud/blueprint-reveal_test.gd`.
