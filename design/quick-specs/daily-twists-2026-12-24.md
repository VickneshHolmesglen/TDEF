# Daily twists

Date: 2026-12-24, finished 2026-12-25. Status: **built**. Extends `daily-challenge-2026-11-04.md`.

## Why

The Daily Challenge fixed the map and layout but rolled two run modifiers that no system read at the time (they work since 2027-01-01), so a daily played exactly like a normal run. Twists give each day its own puzzle: a rule about the monsters and a rule about the defence, and the player builds for that pair.

## Rules

- The date rolls one **monster** twist and one **defence** twist (16 pairs). The roll has its own salt, so it never moves the map or the layout.
- Every twist but Champions and Blood Money's gold trades one thing for another within itself; Champions is harder but pays for it with more affixed monsters' loot.
- The twist ids travel in `mission_launched`'s modifiers, so a Retry keeps them. Changing the setup ends the daily and drops them.
- Twists stack additively with boons of the same effect.

| Monster twist | Effect |
|---|---|
| Champions | +30 percentage points chance for an ordinary monster to roll an affix, from wave 1 |
| Colossi | +40 % HP, -20 % speed |
| Stampede | +30 % speed, -15 % HP |
| Trollblood | regrows 2 % of max HP per second, -10 % HP. Bosses lose the HP but never regrow: 2 % of a boss's pool could outpace a weak setup and make the fight endless |

| Defence twist | Effect |
|---|---|
| Blood Money | +1 gold per kill, towers attack 10 % slower |
| Heavy Shot | towers +60 % damage, -25 % attack speed |
| Hero's Day | hero +75 % attack and +15 % move speed, towers -20 % damage |
| Long Watch | towers +2 cells of range, -15 % damage |

Numbers live in `assets/data/run_twists/run_twists.tres`. A test checks that each description states them.

## Where the player sees them

The daily card names both. The config panel spells out both rules under the objective. In the mission they lead the strip of active boons at the bottom, with the rule written out until the first boon is taken.

## Not measured

How much harder or easier each pair is. The progression sim has no daily run, no affixes and no hero damage. Rewards are unchanged (5 to 12 shards for the first clear of the day).
