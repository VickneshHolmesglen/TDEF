# Escort missions

Date: 2026-12-25. Status: **built**. Queue item: "Escort mission: protect a caravan walking the lane".

## Why

In a normal mission the best place to defend is chosen once. A caravan that moves up the lane makes that place move too, and gives the hero something to stand beside.

## Rules

- An "Escort" button under Night on Mission Select. It opens per map and difficulty once that difficulty is cleared, and combines with Night. It excludes Endless, which has no last camp: turning one on turns the other off.
- A wagon drawn by a stag sets out from the gate and travels toward the portal, one leg per wave, from 6 % to 70 % of the lane. It rests at the end of each leg. If a wave ends early it finishes the leg at three times the speed. A dotted line and a flag show the next camp, also while building.
- Ground monsters within 0.9 cells strike it every 1.2 s: 1 strength (standard), 3 (elite), 4 (boss), out of 40. It stands still while anything is beside it. Stunned, taunted, burrowed and flying monsters leave it alone. Hazards don't hurt it.
- It mends 20 % after every wave. The hero hammers it with the repair key (1 per blow); it comes before towers and rubble.
- Losing it loses the mission. The defeat screen says so.
- Night: its lantern lights 1.5 cells.
- Forked maps: it takes the open lane, and the switch is blocked while it stands in the fork.
- Two entrances: it takes the first entrance's lane.
- Pays 25 % more hero XP and material drops. It counts as an ordinary clear.

## The choice

Towers near the gate protect the early legs and are of little use later. The player decides how early to build forward, and whether the hero fights ahead, taunts monsters off the wagon or stays to hammer.

## Where

Rules `escort_caravan.gd`, numbers `escort_caravan.tres`, defeat in `WaveManager._on_caravan_lost`, repair in `hero_repair.gd`, block in `LaneSwitch.blocked_source`, looks `escort_caravan_visual.gd`, model `caravan.py`. The HUD line is Endless's gate line. The launch modifier is `escort`. Nothing is saved.

## Numbers

- Live on The Foothills, level 1 hero without gear, two basic towers per wave from normal gold and the hammer used only a few times: boss blows of 6 and 15 % mending left 8 strength after wave 7; with 4 and 20 % it was 17. Both runs lost it on the last (boss) wave. A driver played, not a person.
- `progression_sim.py --missions 70 --tier-reward 1.25,1.3,1.7` (every mission an escort, an upper bound): level 28 becomes 31 at mission 12, 44 becomes 48 at mission 40. With Night on top the bonus is 50 %; that was not simulated.
