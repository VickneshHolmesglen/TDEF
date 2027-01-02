# ADR-0045: Painted-Vector Art Style for Mission Scenery

## Status

Accepted (2026-11-08). The user picked blend B and delegated the decisions: "keep going on your own. make your own decisions". This ADR amends ADR-0042 (the HD-2D look is now one of two styles per profile).

## Date

2026-11-08

## Context

The user asked to try a different art style. From a catalogue of 65 styles they liked "hand-painted, stylized" and "flat vector", and from three blends they picked **B, painted vector (balanced)**. A Blender render at the game camera with real terrain confirmed the look: `.superpowers/brainstorm/569-1794058960/content/style_B_render.png`.

The spec is `docs/superpowers/specs/2026-11-08-painted-vector-style-design.md`.

## Decision

- **`Hd2dSceneryProfile.art_style`** is `"hd2d"` (the ADR-0042 look) or `"painted"`. All 12 mission profiles are `"painted"`, each with its own palette (`painted_*` fields). The Sanctuary town stays `"hd2d"` for now. The setting is per profile, so it can be reverted per map.
- **New shaders:**
  - `painted_ground.gdshader`:
    - flat colour tiers per height level, with a soft gradient inside each tier;
    - a rim at each level's mid-height and a cool side band on slopes facing the camera;
    - warm noise patches, brush grain and the HD-2D lane mask;
    - banded sun light, smooth for point lights.
  - `painted_water.gdshader`: unshaded flat water with drifting strokes.
  - `painted_prop.gdshader`: a fill with a vertical gradient, tinted by instance colour, with the same banded light.
- **Painted mode in `Hd2dScenery`:**
  - It swaps the builders: grass cards become `tuft_mesh` tufts, lane-edge cards become taller tufts, flowers become a few soft blooms, bushes and broadleaf trees become sphere blobs, and pines become stacked cones.
  - `_paint_props()` repaints every remaining textured `StandardMaterial3D` (kit rocks, ruins, fence, spires, debris) as a painted fill in the texture's average colour. Glowing materials and tower models are left alone.
  - It skips the pixel-stepped cloud-shadow decals and the floating motes, scales haze by 0.35 and halves the miniature blur.
- **Terrain generator:** twin rivers stay centred in their own halves with a meander of at most 1.0, so their smoothed beds never merge. This was found live in The Mirefen.

## Consequences

- Terrain, lifts, picking and gameplay are unchanged; this is materials and dressing only.
- Draw calls measured live: The Gap 757, The Foothills 617, The Mirefen 577, The Duskwood 853, against 750–942 before. The scenery is still over the 200 budget (a pre-existing problem), and painted mode doesn't add to it.
- **Towers (added the same day):** in painted maps `TowerModel3D.set_painted_style(true)` re-shades every textured surface with `painted_tower.gdshader`: the tower's own texture, brightened ×1.18 and saturated ×1.2, under the same banded sun, with emission kept for glowing crowns. Flourishes added on rank-up are repainted. The Inventory preview keeps the original materials.
- 2D unit sprites keep their own look for now. Phase 2 restyles the tower textures and the kit props, and builds the queued 3D Sanctuary buildings in this style.
- **Sanctuary town (added 2026-11-08, phase 2):**
  - `sanctuary_town_scenery.tres` is now `"painted"` (debris 24 → 10).
  - The 7 Overview buildings × 5 tiers are Blender models (`tools/asset-pipeline/blender/sanctuary_buildings.py`), rendered in the painted look (banded light, brush grain, Freestyle outline) through a fixed 3/4 ortho camera. Raw renders live in `assets/source/3d/sanctuary_buildings/`.
  - `compose_sanctuary_buildings.py` fits them onto the existing tier canvases at a growing share (55 % at tier 1 up to 100 % at tier 5), so `TownBuildingView`, its hit rects and the building data are unchanged.
  - Each tier adds parts: wings, towers, crenellations, banners, yard props.
  - The contact shadow is lighter (1.9 → 0.8), because each render brings its own pad.
  - Decision: the buildings are pre-rendered 3D rather than live meshes. The Overview is a 2D Control diorama with buttons, focus and gamepad navigation, and a fixed view gains nothing from live meshes.
- MultiMesh instance transforms can't be read back headless, so tuft placement is checked live, not in unit tests.
- **Creatures: illustrated look (amendment 2026-11-30, user: "illustrated look is fine").** Creatures modelled from a reference turnaround are no longer flat painted. They take their colour from the turnaround itself:
  - `tools/asset-pipeline/blender/ref_paint.py` projects the front, right, back and left panels onto the model, bakes the result into one 1024 texture, and gives the parts an unlit material (glTF `KHR_materials_unlit`). The reference's painted lighting is baked in.
  - Sprite renders outline only the outer contour; the inner lines come from the paint.
  - First creature: the goblin runner (`assets/source/reference/goblin_runner/`).
  - For export, every part is merged into one skinned mesh, so a creature costs one draw call per material.
  - Creatures will look more illustrated than the painted-vector scenery and towers. The user accepted that.
  - **In game (2026-11-30):** `UnitModel3D` (`src/presentation/unit3d/`) loads `assets/art/units3d/<monster_id>.glb`. When a mission has scenery, `MonsterManager.scenery` hands it to each `MonsterInstance`. A monster with a model then renders in 3D: it is placed at every visual sync, turns toward its travel, and its walk cycle is driven by distance moved, so the feet keep pace under slows and hastes. Its 2D sprite and contact shadow hide; badges, rings, pips and telegraphs stay 2D. Monsters without a model keep their sprites. Hit flash and heal glow are a fading material overlay, and stealth uses `GeometryInstance3D.transparency`.
  - **Whole roster (2026-11-30, user: "make the other monsters 3d too"):** `tools/asset-pipeline/blender/bestiary.py` builds the other 13 monsters on the same rig pipeline. They have no reference turnarounds, and the old 2D art is low-resolution recolours, so each is designed from its role and its old palette:
    - **Heavy bipeds:** armored brute, forest troll, iron colossus, rift sentinel.
    - **Quadrupeds:** rift hound, bog lurker.
    - **Many-legged bugs:** spore skitterling, brood sac.
    - **Flyer:** ashwing moth.
    - **Goblin variants:** the drummer, mender, shade stalker and warlord are the runner's body and reference paint, hue-shifted on the skin only, with their own gear.
  - *(Body, default outfit and equipment rebuilt 2027-01-02: ADR-0051.)* **Hero (2026-12-01, user: "make the hero 3d too"):** `tools/asset-pipeline/blender/hero_model.py` builds the Warden-Smith on the same pipeline, from `design/art/characters/hero-visual-profile.md` and the old sprite: a 1.76 m figure in a close-wrap hood (rounded dome, low plate crest-fin), a hardened leather jerkin, hammered plate (left pauldron, bracers, shin guards), and a cord-wrapped war hammer. It is painted with `bake_lit` and exported as `assets/art/units3d/hero_warden.glb`. `MonsterModel3D` became `UnitModel3D`, shared with monsters. `Hero.set_scenery()` (called by both mission scenes next to `MonsterManager.scenery`) builds it and hides the sprite and contact shadow. `Hero._process` places it on the terrain and steps the walk by distance moved. `HeroFeedback` plays the hit flash and death fade on the model. Equipped gear was 2D-only at first; see the next bullet.
  - *(Body, default outfit and equipment rebuilt 2027-01-02: ADR-0051.)* **Hero gear (2026-12-01, user: "make the hero's gear show on the 3D model"):** `tools/asset-pipeline/blender/gear_model.py` builds a 3D piece for every item with a worn overlay (52), plus `hero_hammer`, which moved out of the body. Each piece is an archetype per slot (open or closed helm, crown, hood; cuirass, coat, mantle; gauntlets; leggings or greaves; boots; sword, fang blade, lance; round or kite shield) in the item's palette, read from its worn overlay. Garments are `shell()` cuts of the hero body, so they copy its skin weights; rigid pieces are weighted to one bone. Each glb (`assets/art/units3d/gear/<item_id>.glb`) holds the hero armature and one skinned mesh. `UnitModel3D.set_attachments()` moves its meshes onto the model's own Skeleton3D (named skin binds), so they walk, flash and fade with the body. `Hero.refresh_model_gear()` runs on `equipment_slot_changed`, wears helmet/chest/gloves/pants/boots/main_hand/offhand, and falls back to the hammer when no main-hand model is worn.
  - **Hero in the Sanctuary (2026-12-01, user: "show me the hero in the sanctuary" -> "do both"):** the Inventory paperdoll's figure is `HeroViewport3D` (own-world SubViewport, 12 degree camera, slow turntable) showing the rigged hero dressed by `Hero.model_gear_ids()`; the 2D portrait + HeroAppearance remain the fallback without a model. The town has `TownHeroWalker` (child of `Hd2dTownBackdrop`): the hero model in the town scenery's dynamic root at town scale (40/64), strolling lane cells with grass as a costlier detour, pausing between walks. The building buttons are 2D art drawn over the scenery picture, so cells where the figure would overlap a building's visible art or name label (`TownBuildingView.occupied_rect()`) are excluded; the diorama refreshes them when tiers change.
  - **Monsters in the Sanctuary (2026-12-01, user: "show me the monsters in the sanctuary too"):** Mission Select's Enemy Forces roster shows each modelled monster marching in place in a 60 px `UnitViewport3D` (three-quarter facing, frame fitted to height and width); the roster is an `HFlowContainer` so long rosters wrap. `UnitViewport3D` is the generic off-screen unit view (turntable or march); `HeroViewport3D` extends it with the gear re-dressing. Sprites remain the fallback. Monsters are not placed in the town (it's the safe haven).

    `bake_lit` (`ref_paint.py`) bakes flat part colours under a sun-plus-sky irradiance bake, banded into four soft light steps, into one texture with an unlit material. That is the same delivery as the goblin's reference paint. `make_monster(mid)` builds, paints, renders the sprite frames, exports the glb and copies it to `assets/art/units3d/`. `UnitModel3D.MODEL_SCALE` enlarges the small creatures to about the footprint of their old sprites.
  - Gotcha: The Gap `reparent()`s every spawned entity into its monster container. That fires `_exit_tree`, so the model is freed on `NOTIFICATION_PREDELETE` instead.

## ADR Dependencies

| Relation | ADR |
|---|---|
| Depends on | ADR-0042 (Hd2dScenery), ADR-0044 (terrain heightfield) |
| Amends | ADR-0042 (adds a second art style) |

## Engine Compatibility

| Field | Value |
|---|---|
| Engine | Godot 4.6.2 |
| Domain | Rendering: spatial shaders with custom `light()` (`LIGHT_IS_DIRECTIONAL`), `NODE_POSITION_WORLD`, MultiMesh instance colours via `COLOR` |
| Verification | All three shaders live-compiled on 4.6.2.stable with no errors (The Gap, The Foothills, The Mirefen, The Duskwood). |
| Gotcha | Banding the attenuation of an omni light (campfires) draws hard stepped patches, so the bands apply to directional light only. |

## GDD Requirements Addressed

- `design/gdd/grid-system.md` / spec 2026-11-07-3d-terrain §6.1: high ground readable at a glance (tier colours and rims).
- Art direction: the user's style choice (art overhaul, `design/art/codex-art-overhaul.md` §1 "visual direction not locked").
