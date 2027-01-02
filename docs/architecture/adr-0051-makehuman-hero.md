# ADR-0051: The hero on a MakeHuman body

**Status**: Accepted (2027-01-02)

## Context
The 3D hero (ADR-0045, hero amendment) was a fusion of ellipsoids and tubes. Up close, and
in the Inventory, it did not read as a person. The user asked for a remake with MakeHuman
that "doesn't look like AI slop". Equipment, swings and the walk all depend on the hero's
bones and joint positions.

## Decision
- **Body**: MPFB 2.0.18, MakeHuman's Blender add-on, generates a parametric man
  (`HERO_MACRO`, `HERO_TARGETS` in `hero_model.py`). `hero_kit.py` `human_body()` poses him
  onto the hero's joints (`HERO_JOINTS`), closes the hands to fists and renames MPFB's skin
  weights to the existing bone names. The bones are the same ones, so animations carry over.
- **Clothes and armour**: `wrap()` measures the body outward from an axis, evens the
  measurements out and lays a clean grid at a given clearance. Garments bend with the skin,
  plates ride on one bone.
- **Default outfit**: the body model wears only tunic, trousers, soft boots and a belt. The
  smith's helm, leather cuirass with tabard and tools, gauntlets, greaves, boots and hammer
  are gear models (`Hero.MODEL_DEFAULT_GEAR`), worn in every slot without an equipped item.
  Equipment replaces them, so nothing pokes through.
- **All equipment** in `gear_model.py` was rebuilt with the same builders and quieter colours.
- **Swings**: the swing poses were written for a weapon standing up out of the fist, but
  swords hang low, and so does the new hammer, so blows landed behind the hero.
  `UnitModel3D.set_held_weapon()` measures the weapon and turns the wrist to match.
- **Paint**: `bake_lit(detail=True)` adds uneven tone, hammer marks, grain, dirt in corners
  and worn edges, by each material's `kind` (`stuff()`).

## Consequences
- Rebuilding the hero or its gear needs the MPFB extension in Blender 5.1. The game does not.
- MPFB's code is GPL, its base body and targets are CC0. Only exported models ship.
- A hero with nothing equipped draws five more meshes than before; a fully equipped hero
  draws as many as it did.
- Moving a joint in `HERO_JOINTS` means re-exporting every gear piece (about 8 minutes with
  five Blender processes).

- Picture of eight outfits: `docs/images/hero_outfits.png`.
- Rebuild, in Blender: exec `hero_model.py`, then `make_monster("hero_warden")`. For gear: exec
  `gear_model.py`, `build_gear_base()`, then `make_gear(id)` for each id in `GEAR`. Reimport in Godot.

## ADR Dependencies
ADR-0045 (painted style, rigged units), ADR-0049 (budgets), ADR-0050 (draw calls).

## Engine Compatibility
Godot 4.6.2. Plain glTF skins; no new engine API.

## GDD Requirements Addressed
`design/art/characters/hero-visual-profile.md`: Warden-Smith silhouette, domed helm with a
centred crest, leather / hammered plate / cord, minimal skin, no cape.
