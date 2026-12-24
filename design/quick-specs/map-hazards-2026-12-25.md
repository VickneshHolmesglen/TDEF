# Map hazards

Date: 2026-12-25. Status: **slice 1 (rolling boulders) built**; lava vents and rising water to come.

## Why

Maps differ in shape and monsters, but the ground itself never does anything. A hazard gives a map its own event to watch for, and it hits both sides, so the player can turn it on the monsters.

## Rules for every hazard

- A map names at most one (`MissionEntry.hazard`). Mission Select shows it under the objective.
- It is always marked before it hits, and what is marked is what hurts.
- It hits monsters and the hero. It never touches towers: they can't move away.
- It only happens during waves, from wave 2 on.

## Slice 1: rolling boulders (The Foothills, The Hollow, The Twinpass)

- The longest straight stretch of the lane (3 to 8 cells, never the first or last lane cell) is marked for 2.6 s. A boulder drops in at the gate's end and rolls up it toward the portal at 4.5 cells per second, then breaks up.
- First warning 9 s into the wave, then 14 to 20 s after the last boulder broke up. It waits while no monster is on the map, and the wave's end breaks it up.
- Everything on the ground within 0.7 cells of it is hit once: ordinary monsters lose 35 % of max HP, elites 15 %, bosses 3 %. All but bosses are stunned for 0.7 s and shoved back a cell. Flyers and burrowed monsters are safe.
- The hero loses 18 % of max HP (before armour). A dodge roll passes through it.
- The stretch stays the same all mission, so it is worth holding monsters there: a taunt, a snare or a barricade in the marked lane pays off. With two entrances each boulder picks one of the two lanes.

Numbers: `assets/data/mission_events/rolling_boulder.tres`. Rules: `rolling_boulders.gd`. Looks: `rolling_boulder_visual.gd`, model from `tools/asset-pipeline/blender/boulder.py`.

## Next slices

2. Lava vents (The Ashfields, The Rift Gate): cracks on the lane that glow, then erupt and leave burning ground.
3. Rising water (The Mirefen): the river swells for part of a wave and slows whatever wades through it.

## Not measured

The effect on difficulty. The progression sim models no hazards, hero damage or crowd control.
