# ADR-0047: The Sanctuary's buildings are 3D models

**Status**: Accepted (2026-12-28)

## Context
The town buildings were flat paintings drawn from a lower angle than the 50° town
camera, laid over a 3D ground. They looked tipped and floating. Tilting the pictures
forward only squashed them (compared in 5° steps, 2026-12-28, and dropped).

## Decision
- `tools/asset-pipeline/town_buildings.py` (with `town_kit.py`, `town_parts.py`; pure
  Python + numpy) builds 7 buildings x 5 tiers and the bounty board, after the
  paintings, into `assets/art/sanctuary/town3d/*.glb`. Run it, then reimport.
- The generator fits each model to its `footprint` through the 50° camera, front edge
  on `position`, so hit areas, names and badges keep their places.
- One mesh and one material per building: `town_building.gdshader` draws bricks, tiles,
  planks, glow and fire from a pattern number in the vertex alpha.
- `TownBuildingView` stays the button. `show_in()` stands its model in the town's
  `Hd2dScenery`, which gives it the town's sun, shadows, grading and bloom.
- `SanctuaryBuildingResource.tier_model_paths` wins over `tier_texture_paths`. The
  paintings stay as the fallback and as the reference for the models.

## Consequences
- Changing a building means editing its function, not repainting five pictures.
- Changing the town camera's pitch means changing `CAMERA_PITCH` and `MODEL_PITCH_DEG`.
- The `.glb.import` files turn off LODs and compression; keep those settings.
