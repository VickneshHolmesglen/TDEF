# Trophy Court (2026-12-27)

Beating a boss paid loot and then left no trace. The town had buildings and people, but nothing that showed what the player had overcome. The Trophy Court does, and its empty plinths show who is still out there.

## Rules

- Twelve plinths stand in the meadow left of the Castle, one per boss, in campaign order.
- A beaten boss stands on its plinth as a metal statue: **bronze** after 1 defeat, **silver** after 3, **gold** after 8. The plan is 5 to 8 replays of a map in a campaign, so silver comes along the way and gold is for a favourite map, Endless or bounties.
- Any defeat counts, in any mission, won or lost, by tower, trap or hero.
- A statue never gets worse or goes away.
- Statues are for show and give no bonus.

## What the player sees

- The first time he is back in the town after earning a statue, it drops onto its plinth with dust and a ring, and the villagers cheer. Several come down one after the other.
- Pointing at a plinth (mouse, keyboard or gamepad focus) fills the info strip: name, metal, defeats and the next mark. An empty plinth names only the map, so the boss stays a surprise.
- Pressing a statue brings it to life: it takes on its own colours, strikes as in battle, roars and hardens again.
- Reduce Motion: statues are simply there, and a pressed one only changes colour.

## Older saves

Defeats per boss are counted since the Records tab (2026-12-27). A map cleared before that stands for one defeat of its boss, so those statues start at bronze.

## Where it lives

- `boss_trophies.gd`: who earned what. Defeats are the Achievements' `foe_kills:<boss>` tally. The metal last seen is a tally too (`trophy_shown:<boss>`), so the save format is unchanged. Bosses and their maps come from the bounty catalog's Wanted notices: a new boss needs one there, and a test says so.
- `town_trophies.gd`: plinths and statues in the 3D town. The statues are the bosses' mission models, fitted to one size, under `statue.gdshader`. The plinth comes from `trophy_plinth.py`.
- `trophy_court.gd`: the buttons over them and the order in which new statues come down.
- Sounds `town_trophy_raised` and `town_trophy_woken` come from `synth_town_buildings.py`.

The old Watchtower and Habitat pictures, which appear when those are built, moved up 68 px to make room.
