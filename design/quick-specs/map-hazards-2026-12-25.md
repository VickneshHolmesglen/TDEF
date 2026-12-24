# Map hazards

Date: 2026-12-25. Status: **all three slices built** (rolling boulders, lava vents, rising water).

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

## Slice 2: lava vents (The Ashfields, The Rift Gate)

- Four vents lie on the lane from the moment the map loads, spread along it (two per lane with two entrances), at least 3 cells apart and never on or beside the river. They never move, so towers can be planned around them.
- First warning 8 s into the wave, then 9 to 14 s after the lava cools. Two random vents glow for 2.4 s, with a ring showing exactly how far the eruption reaches (1.1 cells).
- The eruption takes 25 % of max HP from ordinary monsters, 12 % from elites, 3 % from bosses. Flyers are hit too, burrowed monsters are not.
- The lava stays for 5 s. Each walker that touches it catches fire once: 16 / 8 / 2 % of max HP over 4 s. It is the ordinary burn, so a poisoned monster combusts and a chilled one scalds.
- The hero loses 16 % of max HP to the eruption and 3 % per half second in the lava, before fire resistance. A dodge roll avoids both.
- No stun and no shove: boulders stop a wave, lava wears it down.

Numbers: `assets/data/mission_events/lava_vent.tres`. Rules: `lava_vents.gd`. Looks: `lava_vent_visual.gd` and `lava_vent.gdshader`.

## Slice 3: rising water (The Mirefen)

- One of the map's rivers, picked at random each time, swells and floods every ground-level cell touching it, lane included. Only one rises at a time: both together drowned 13 of 21 lane cells in a live check.
- First warning 8 s into the wave, then 12 to 17 s after the water withdrew. A dashed line shows how far it will reach while the water creeps toward it for 3 s. The flood then stands for 10 s. It rounds off its outer corners a little, but the whole cell counts.
- Walkers wade at 60 % speed and the hero at 70 %, exactly as in the river. Flyers pass over. Nobody loses HP: unlike the other two hazards, this one changes how fast things move and what your towers are worth.
- Fires go out: a burning walker in the flood loses its burn (poison stays). A burn that lands there can still set off a Scald or Combust.
- Lightning leaps further: a chain that strikes a monster in the flood makes 2 extra jumps.
- Bog beasts swim: Bog Lurkers and the Mire Matriarch move at 125 % speed in the flood. Permanent fords still slow them as before.
- Building rules don't change while the water is up, and towers are never touched.

Numbers: `assets/data/mission_events/rising_water.tres` (timing) and `assets/data/terrain/terrain_tuning.tres` (what the flood does). Rules: `rising_water.gd`, which marks cells on `Grid` (`is_flooded`, `is_wading`). Looks: `rising_water_visual.gd` and `rising_water.gdshader`.

## Not measured

The effect on difficulty. The progression sim models no hazards, hero damage or crowd control.
