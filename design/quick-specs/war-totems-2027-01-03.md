# War totems (2027-01-03)

## Why

During a wave the hero mostly stands by the towers. Supply caches, repairs and rubble are bonuses, so nothing the enemy did on the map had to be answered by walking somewhere. A totem rises inside the player's own killing ground and makes the monsters there stronger, so the hero has to choose: leave the fight and break it, or let it stand. Sources:

- [Optimizing Tower Defense for Focus and Thinking](https://gamedeveloper.com/design/optimizing-tower-defense-for-focus-and-thinking---defender-s-quest): test decisions, and show plainly what each effect does.
- [Siege of Centauri dev journal](https://www.stardock.com/games/article/495177/): "should I do this now?" is where the tension of a wave comes from.
- [Tower defense as a genre](https://www.stardock.com/games/article/494035/tower-defense-as-a-genre): no single answer should hold all game.

## Rules

- In waves 4, 6, 8, ... (dares take the odd ones), 2 s into the wave, one totem breaks out of the ground. It takes 2 s to rise, then works. Not on The Gap (`MissionEntry.mission_events`), as with caches and ambushes.
- It rises on open ground within 2 cells of the middle part of the lane (25 to 80 %), at one of the four cells with the most towers within 3.5 cells. No open cell there means no totem. Never the same kind twice running.
- While it stands, every monster within 2.75 cells but a boss is stronger:

| Totem | Effect |
|---|---|
| Fury (red) | 40 % faster (the drummer's haste: the larger counts, they never add up) |
| Mending (green) | 3 % of max health back per second |
| Stone (blue) | 35 % less tower damage (joins the Shieldbearer's guard: the larger counts) |

- Towers can't hit it. The hero breaks it with the repair key: 7 blows, 4.2 s, also while it still rises. Damage interrupts the work as with repairs. The key goes to the caravan first, then the totem, then towers and rubble. A bomb whose blast covers it breaks it at once.
- Breaking it pays 8 + 2 x wave gold. What still stands when the wave ends crumbles and pays nothing.

### Bound pairs (waves 8, 10, ..., Endless too)

- Two totems of different kinds rise together, 3.5 to 5.5 cells apart, and a chain of light joins them. No open cell at that distance means a single totem.
- One that falls while its twin stands topples and loses its power, but after 10 s it rises again, whole (2 s to rise). A ring around it runs down. Fell the twin in time and both are gone.
- A broken pair pays for both (wave 8: 48 gold) when the second falls; half a pair pays nothing. One bomb that covers both breaks both.
- Why 10 s: the second totem takes 4.2 s of hammering and a walk of a few seconds, so one interruption is affordable, two are not. Hammering both nearly down first is a fair plan, and so is silencing one for 10 s.

### Totems of the land

- Nine maps add a fourth kind of their own (`MissionEntry.land_totem`). It is always the first to rise in a mission there; after that all four kinds take turns at random. The Foothills and The Narrows have only the common three, The Gap has none.

| Totem | Maps | Effect |
|---|---|---|
| Ember (orange) | The Ashfields, The Twinpass, The Rift Gate | The tower nearest to it, in reach, loses 4 % of its full health per second; once it has fallen, the next one burns |
| Frost (white) | The Hollow, The Duskwood, The Shardplain | Towers in reach attack 30 % slower |
| Mire (teal) | The Mirefen, The Broodwarrens, The Coilmarsh | A monster that falls in reach leaves 2 Bog Slimelets with 20 % of its health each |

- Ember needs 25 s for a tower, so an ignored one costs about one tower per wave. The hero can also repair the tower instead, and heal it faster than it burns. A line of fire shows which tower it has.
- Slimelets pay a quarter of a kill each, like the Splitting affix's brood. Bosses, captains, the risen, swarm members, thieves on the run, necromancers and whatever already breaks into a brood leave none.
- Changed from the first plan (Ember slows towers, Frost slows the hero): a slowed hero alone is no reason to go and break anything.

Numbers: `assets/data/mission_events/war_totem.tres`. Code: `WarTotems`, `WarTotemVisual`, `MonsterManager.haste_around / mend_around / shield_around / mire_around`, `TowerSystem.chill_towers / nearest_tower`. Models: `tools/asset-pipeline/blender/war_totems.py`; sounds: `tools/audio/synth_war_totems.py`.

Balance: up to three totems in an 8-wave mission pay about 54 gold, of which 25 % and up is banked. `progression_sim.py --objective-gold 20` (an upper bound) moves purchases by at most two at any checkpoint; level pace is unchanged. How much harder totems make a wave is unmeasured: the sim has no lanes. With bound pairs the totems of an 8-wave mission pay 84 gold at most. `--objective-gold 40` banked moves purchases by at most three at any checkpoint; levels do not change.

### Remembered

- Every totem the player breaks counts once, by hammer or bomb; a bound pair counts as two when its second falls, and half a pair counts nothing. One that crumbles with the wave does not count.
- **Totem Breaker** (Hall of Deeds, Hero): 5, 40 and 150 totems. An 8-wave mission raises up to four.
- **Down with the Idols** (bounty, a feat): break 5 for 70 gold and 10 Warlord Iron, offered once The Foothills is open, the first map with totems.
- The Records tab shows totems broken. Totems broken before this existed were not recorded.

`progression_sim.py --missions 70` with 8 more gold a mission than the last check (173 instead of 165) gives the same gear and purchases at every checkpoint.

## Slices

1. The mechanic, three totems, models, sounds, tip. Done 2027-01-03.
2. Bound pairs: from wave 8, and in Endless, two totems at once; the second must fall within a few seconds of the first or the first rises again. Done 2027-01-03.
3. Totems of the land: a fourth kind per group of maps (Ember, Frost, Mire). Done 2027-01-03.
4. Totems broken in the Records, an achievement and a bounty. Done 2027-01-03.
