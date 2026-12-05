# Elite affixes

Date: 2026-11-04. Status: **built** (overnight autonomy pass). Source idea: randomly rolled elite modifiers from action RPGs (Diablo, Path of Exile), which matches the "think Path of Exile" direction the user set for hero skills. Elites stop being a fixed stat block: each one asks the player to read it.

## Rules

- Every ELITE (tier 1) spawned by a wave rolls **one affix**, uniformly from four. Split children never roll. Direct `spawn_monster()` calls (tests, QA drivers) do not roll unless they pass `roll_affix = true`.

| Affix | Effect | Ring |
|---|---|---|
| Swift | `scaled_speed` x1.25 at spawn | cyan, dashed |
| Fortified | `scaled_hp` x1.4 at spawn | silver, thick |
| Regenerating | heals 1.5% of max HP per second (Pass 2c), capped at max | green, thin |
| Vengeful | on death, hastes every other monster within 2 cells x1.4 for 4 s (drummer refresh-not-stack rule) | red, double |
| Shielded (added 2026-12-06) | spawns with a one-time ward worth 35% of max HP (`AFFIX_SHIELD_FRACTION`) that soaks direct hits (tower and Hero) before HP; DoT ticks bypass it. A blue bubble round the body with a bright arc that shrinks as the ward drains; it bursts outward when broken | blue, dotted |

- The ring is a flattened ellipse at the monster's feet, drawn under the sprite like a ground aura. Each affix has its own stroke, so the cue is not colour-only.
- Not saved; no new events.
- Name tag (added 2026-12-06): an affixed elite shows "<Affix> <name>" (e.g. "Shielded Forest Troll", string `MONSTER_AFFIX_NAMEPLATE`) above it in its affix colour, 12 px with a dark outline. Bosses keep their plain name.

## Reward (added 2026-11-05)

An affixed elite is a harder kill, so it pays more: kill XP and every drop quantity x1.5 (`MonsterManager.AFFIX_REWARD_MULT`, applied through `MonsterManager.affix_reward_multiplier(MonsterDiedEvent.affix)` in Hero XP and Resource Economy drops). Drop *chance* is unchanged. Source: `design/balance/balance-check-2026-11-05.md` (affixes added risk with no return; The Hollow has 17 elites per run).

## Counters (why each is fair)

- Swift: slows and stuns (multiplicative with the affix).
- Fortified: armor-shred vulnerability, focus fire, veteran towers.
- Regenerating: burst damage and DoTs; 1.5%/s means a stalled kill, not an unkillable one.
- Vengeful: kill it away from the pack, or ahead of it (towers with long range, the Hero).
- Shielded: burning, poison and bleed go straight through the ward; burst breaks it fast.

## Verification

`tests/unit/monster/elite_affixes_test.gd`: only wave-spawned elites roll, splits/standard/boss never; all four reachable; Swift/Fortified stat scaling + ring set; regen rate and cap; Vengeful hastes near, not far. Live on the_gap via `monster_spawn_requested`: 8 elites rolled all four affixes, rings visible and distinct while walking the path.
