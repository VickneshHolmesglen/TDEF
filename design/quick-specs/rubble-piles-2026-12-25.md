# Rubble piles

Date: 2026-12-25. Status: **built**. Queue item: "Destructible scenery that opens new build spots".

## Why

Building spots are all open from the first second, so where to build is settled before wave 1. Rubble keeps the best spots shut and asks the hero to earn them while the monsters walk.

## Rules

- The maps without a hazard get rubble: The Narrows, The Broodwarrens, The Duskwood, The Coilmarsh and The Shardplain, up to three piles each (`MissionEntry.rubble_piles`). The Gap stays plain for first-time players.
- A pile covers one flat, dry build cell right beside the lane: the cells with the most lane within 2.5 cells come first, at least 3.5 cells apart (2 when a small map has no room, and fewer piles when even that fails) and 2.5 cells from any gate or portal. The layout alone decides, so a retry finds them in the same place.
- No tower fits on a pile. Paths, range and monsters ignore it.
- The hero clears it by hand with the repair key (E, D-pad Up): 10 blows of 0.6 s, standing within 1.25 cells. As for repairs, only while a wave runs, standing still, without basic attacks, and damage stops the work for a second. Blows already landed stay. A damaged tower in reach comes first.
- A bomb clears every pile whose centre is in its blast at once.
- What is left is an old foundation: any tower whose square rounds to that cell costs 30 % less. A hill's surcharge would multiply with it, but piles only lie on flat ground. Selling pays back a share of the lower price, so there is nothing to farm.
- Nothing is saved: a mission's grid never is.

## Why only during a wave

Before a wave there is no clock, so clearing would be a chore with no choice in it. During a wave it costs the hero's fighting time, or a bomb.

## Where

Rules: `rubble_piles.gd`, numbers in `assets/data/mission_events/rubble.tres`, price in `terrain_tuning.tres` (`old_foundation_cost_mult`). `Grid` holds the blocked cells and foundations. Hammering: `hero_repair.gd`. Looks: `rubble_pile_visual.gd`, models from `tools/asset-pipeline/blender/rubble.py`.

## Not measured

The effect on difficulty. Three good spots are missing in the first waves, and cheaper later. The progression sim models neither positions nor the hero's time.
