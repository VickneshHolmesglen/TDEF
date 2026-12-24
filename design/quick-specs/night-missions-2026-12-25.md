# Night missions

Date: 2026-12-25. Status: **built**. Queue item: "Night missions: light only around towers and the hero".

## Why

By day a tower's range is the only thing that decides what it shoots. At night a tower also needs light on the target, so where the lights stand, where the hero walks and what burns all matter. It gives cleared maps a second way to be played.

## Rules

- A "Night" button under Endless on Mission Select. It opens per map and difficulty once that difficulty is cleared, and combines with Endless. Choosing another mission turns it off. Changing a Daily Challenge this way ends the daily, like any other change.
- Towers can't target a monster in the dark. Chain lightning doesn't jump to one either. Shots already in the air still land, and splash still hurts whoever it reaches.
- What gives light (`night_lights.tres`, in cells, as WorldRange circles):

| Light | Cells |
|---|---|
| Hero's lantern (living hero) | 2 |
| Any placed tower | 1.25 |
| Support tower | 3 |
| Tower that detects stealth | at least its detection circle |
| Gate | 1 |
| Burning monster | 0.75 |

- A jammed tower goes dark until the jam ends. Bosses are always visible. The hero, bombs, traps and the companion don't need light.
- Stealthed monsters keep their own rule on top: light alone doesn't reveal them.
- A night mission pays 20 % more hero XP and material drops. It counts as an ordinary clear.

## The choice

Attack range runs from 3 to 7 cells and a tower only lights the lane beside it. Long-range towers therefore need a lamp: a Support tower, a cheap tower further up the lane, fire, or the hero standing there. Sabotaging the right tower blinds its neighbours.

## Looks

Dusk between waves so the map stays readable, full night during a wave. The edge of a light pool is the edge of what towers see. Monsters in the dark show only their eyes, larger and red for elites; stealthed and burrowed ones show nothing. While placing a tower its light shows too. Reduce Motion stops the flicker, the blinking and the fade.

## Where

Rules `night_lights.gd`, hook `TowerSystem.monster_in_dark_source`, looks `night_overlay.gd` and `night.gdshader`. The launch modifier is `night`. Nothing is saved.

## Numbers

- First version: towers 2 cells, Support 4, hero 3. Live, five towers lit nearly the whole lane, so all were cut.
- `progression_sim.py --missions 70 --tier-reward 1.2,1.3,1.7` (every mission played at night, which can't happen before a first clear, so an upper bound): level 28 becomes 30 at mission 12, 44 becomes 47 at mission 40.
- How much harder night is has not been measured; the sim knows no positions.

## Sources

Lit-only turrets and lamp posts are known ideas in small tower defense games: [They Come at Night](https://relei2004.itch.io/they-come-at-night), [Night Wave](https://ficticious.itch.io/night-wave).
