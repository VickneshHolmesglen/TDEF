# Building reactions (2026-12-26)

**What.** Pressing a building in the Sanctuary town makes it bounce, play a
small show of its own and sound like what it is.

| Building | Show | Sound |
|---|---|---|
| Castle | confetti from both towers; the villagers cheer | brass fanfare |
| Seer's Tower | stars circling out of the top | chimes |
| Armoury | light running over the steel | rattling steel |
| Blacksmith | three bursts of sparks, chimney smoke | three anvil blows |
| Training Hall | two crossing blade sweeps, dust | sword clash |
| Menagerie | birds off the roof, leaves | chirps, wings, a small growl |
| Keep | dust and stone chips at the foot | a stone block thudding home |

**Why.** The town is where the player spends the time between missions, and its
buildings answered a click with the same tick as any menu button. The Castle
did nothing at all.

**Rules.**
- Opening a room hides the town, so the room opens 0.32 s after the press
  (`Diorama.REACTION_BEAT_S`). The sound carries on over the room.
- Pressing the same building again during the beat opens it at once. The side
  tabs stay instant, and using one drops the waiting room.
- The Castle has no room: its show plays out in full.
- Reduced motion: no bounce, no show, no beat; the sound stays.
- No effect on play.

**Where.** `town_building_reaction.gd` (the shows), `town_building_view.gd`
(bounce), `diorama.gd` (beat), `GEventBus.sanctuary_building_pressed`, cues
`town_building_<id>` from `tools/audio/synth_town_buildings.py`.
