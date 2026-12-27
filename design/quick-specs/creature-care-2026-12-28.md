# Feeding and petting creatures (2026-12-28)

The Menagerie's promise is that a creature notices whether you came back. Until now tending was one button that added 20 to a number. Now the player feeds and strokes the creature itself, and it answers.

## Rules

- Only creatures in the Habitat can be cared for. Everything is free.
- **Feeding** is the old Tend rule (+20 happiness, no cooldown) with a choice of three treats: wild berries, honeycomb, a glowcap. Each creature has one favourite, fixed for its life and found out by trying. Once found, its button wears a heart.
- **Petting:** the Pet button, or stroking the 3D figure with the mouse button held.
- **Bond** is new. It only grows once between two missions, so it rewards coming back and not clicking: 1 for any treat, 2 for the favourite (trying another treat first costs nothing), 1 for petting. At most 3 per mission. It never drops; a rehomed creature's successor starts at 0.

| Bond | Rank | Companion's ability recharges |
|---|---|---|
| 0 | Shy | as before |
| 6 | Friendly | 8% faster |
| 18 | Trusting | 16% faster |
| 40 | Devoted | 24% faster |

That is about 2, 6 and 14 missions of full care. Difficulty effect: not measured (the progression sim has no companion).

## Reactions

The treat flies to the mouth and goes in three bites. After its favourite, each species celebrates in its own way: the hare spins in the air, the toad leaps and lands flat, the fox chases its tail, the moth turns a circle, the stag rears and bows. Petted, it leans into the glove. Each has its own voice. The figure breathes and looks around while it stands. A new rank rises over it in hearts. Reduce Motion keeps the body still.

## Where it lives

- Rules: `Menagerie.feed_creature`, `pet_creature`, `bond_rank`; numbers in `assets/data/menagerie/creature_care.tres`. Saved per creature as optional keys (`bond`, `favourite_known`, `fed_bond`, `petted`); older saves start at 0.
- Recharge: `MissionCompanion.bring`.
- Looks: `creature_care_view.gd`, `treat_icon.gd`, `bond_hearts.gd` (menagerie_screen), `creature_motions.gd` (unit3d). Sounds: `tools/audio/synth_creature_care.py`.

## Slices

1. The Menagerie room: everything above. Done 2026-12-28.
2. The town. Done 2026-12-28.
   - A creature wandering near the Menagerie stops and looks up when you point at it, and a click pets it by the same rule. It works with keyboard and gamepad focus too.
   - A small heart floats over a creature that has not been petted since the last mission, so a glance at the town shows who is waiting. Petted then, it also does its species' joy.
   - The line at the bottom of the town gives its name, its rank and whether it is waiting.
   - Code: `town_creature_touch.gd`, `town_creature_care_view.gd` (sanctuary_ui); `TownCreatureRoamer` now follows creatures by id.
