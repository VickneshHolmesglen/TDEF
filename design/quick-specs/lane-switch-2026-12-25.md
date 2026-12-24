# Forked lanes and the lane switch

Date: 2026-12-25. Status: **built**. Queue item: "Branching paths on later maps with a lane switch the player can flip".

## Why

Every lane had one route, so one good cluster of towers answered every wave. A fork gives the player the monsters' route to decide, and brambles give a reason to keep deciding it.

## Rules

- The Broodwarrens, The Duskwood and The Coilmarsh (`MissionEntry.lane_fork`). Only maps with one entrance can have it.
- `LaneFork` splits the generated lane in two for a stretch. Both lanes are at least 5 cells long, neither more than 1.6 times the other, and one cell of ground always separates them. A lane without room is walked again, so on these maps the layouts lean toward ones with a fork.
- One lane is open at a time. X, D-pad Right or a click on the signpost flips the switch: at will between waves, every 12 s during a wave.
- The closed lane isn't a wall. Monsters short of the fork take the open lane, monsters past it walk on. Flyers and fleeing thieves ignore it, ambush packs follow it.
- Brambles: a lane that was closed for a whole wave is overgrown. Ground monsters walk it at 80 % speed. The brambles last to the end of the first wave the lane is open in. The side lane starts overgrown.
- A retry starts with the main lane open. Nothing is saved.

## The choice

Resting the lanes in turn keeps every wave wading through brambles, but then both lanes need towers, or the ground between them does. Staying on one lane needs half the towers and gives up the slow. Flipping in the middle of a wave splits it in two and tramples both lanes. Flipping never makes a monster faster or turns one back, so it can't trap a wave.

## Where

Rules: `lane_switch.gd`, numbers in `lane_switch.tres` and `terrain_tuning.tres` (`bramble_speed_mult`). `Grid` holds the open lane and the brambles. `PathfindingSystem.rebuild_routes()` rebuilds at once, also mid-wave; closed cells cost 20, so no route takes them. Looks: `lane_fork_visual.gd`, models from `tools/asset-pipeline/blender/lane_fork.py`.

## Not measured

The effect on difficulty. The longer route and the brambles help the player; the progression sim knows neither positions nor routes.
