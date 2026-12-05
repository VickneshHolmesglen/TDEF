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
| Splitting (added 2026-12-06) | on death (not breach) breaks into 2 copies of itself where it fell (`AFFIX_SPLIT_COUNT`), each with 30% of its max HP (`AFFIX_SPLIT_HP_FRACTION`), drawn at 0.7 scale and springing in from 30% of that. The brood carries the internal affix `splitling`: no ring, no tag, never splits again, each kill pays x0.25 (`SPLITLING_REWARD_MULT`) | pink, cracked into two halves |
| Vampiric (added 2026-12-06) | each wind-up hit that lands on the Hero heals it by 15% of its max HP (`AFFIX_VAMPIRIC_HEAL_FRACTION`), capped at max; whiffs heal nothing. Set against max HP rather than the hit's damage so it keeps pace with difficulty HP scaling (15% of a 280 HP Forest Troll = 42, about its 45 damage hit). Crimson drops spiral from a wide ring into the body and the body flashes crimson on each drain | crimson, thin with six inward fangs |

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
- Splitting: kill it early on the lane so the brood has far to walk; splash towers hit both copies.
- Vampiric: keep the Hero out of its reach (it only heals off the Hero; elites never attack towers), or let towers finish it.

A Splitting elite pays 1.5 + 2 x 0.25 = 2.0 elite kills in total (vs 1.5 for the other affixes) for 1.6x its HP to chew through. `tools/balance/progression_sim.py` models affix rewards since 2026-12-06 (`affix_kill_mult`, `--no-affixes`).

## Regular monsters roll too (added 2026-12-06)

- STANDARD (tier 0) wave spawns roll an affix with a chance that grows with the wave (`MonsterManager.standard_affix_chance`): 0 in waves 1-2, then +4% per wave from wave 3, capped at 25% (wave 3: 4%, wave 5: 12%, wave 8: 24%, wave 9+: 25%). Bosses and split children never roll.
- Same pool as elites, minus Vampiric (standard monsters never attack the Hero, so it would do nothing). A monster that already splits on death (`MonsterResource.is_splitter`) never rolls Splitting, elites included, so a death never releases two broods.
- Same ring, name tag ("Swift Goblin Runner") and x1.5 reward as an affixed elite.
- Balance (progression sim, Normal, 70 missions): elite affixes, which shipped before but had never been modelled, already move the hero's level 50 from mission 61 to about 58 (avg-yield column). Standard affixes add about 1.2% XP on top (XP by mission 40: 23,465 -> 23,749; level 50 at 57.7). Small next to the target (level 50 near mission 65), so nothing was retuned.

## Verification

`tests/unit/monster/elite_affixes_test.gd`: only wave-spawned elites roll, splits/standard/boss never; all four reachable; Swift/Fortified stat scaling + ring set; regen rate and cap; Vengeful hastes near, not far. Live on the_gap via `monster_spawn_requested`: 8 elites rolled all four affixes, rings visible and distinct while walking the path.
