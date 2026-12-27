# ADR-0046: Lighting, Surfaces and Grading of the Painted Style

## Status

Accepted (2026-12-27). Requested by the user: PBR textures, planar reflections, emissive bloom, volumetric lights, colour grading, building and terrain colours that match, buildings that do not float, a river that belongs to its map. Amends ADR-0045.

## Decision

- **PBR surfaces.** `generate_pbr_surfaces.py` writes seven tileable textures to `assets/art/hd2d/pbr/` (normal xy, roughness, cavity). Ground, rocks, leaves and towers read them through `painted_surface.gdshaderinc`; the flat painted fill stays the base colour. Metal, stone and wood tower parts take metalness and roughness from the Blender kit. `surface_relief` sets the strength per map; 0 is the old look. Characters keep their unlit painted textures.
- **Reflections.** `PlanarReflection` mirrors the camera about the water level at half resolution, on maps with water only. The sun sits on its own layer (`Hd2dScenery.SUN_LAYER`) so the mirror uses a shadowless copy and shadows are drawn once. Open sky reflects as a lighter tone of the water's own colour.
- **River.** The water takes the sun and shadows like the ground does, clears toward the banks and ends in a foam line. The ground turns to earth where it dips to the water.
- **Bloom.** On painted maps the glow threshold is 1, so only crystals, fire, lava and glints bloom. This is the 3D environment's glow; `use_hdr_2d` stays forbidden.
- **Volumetric light.** `light_shafts.gdshader` is one full-screen additive pass that walks each view ray through the beams, stopping at the depth buffer, and adds halos around lamps. Beams are not cut by shadows.
- **Grading.** `ColorGrade` builds a 17³ lookup table from each profile's shadow tint, highlight tint and vibrance. It grades the 3D picture, not the 2D buildings or HUD.
- **Town.** Ground, lanes, trees and plinths are repainted from tones measured in the building art. `BuildingGround` reads each building's lower outline and lays earth, a contact shadow, a cast shadow and grass along it.

## Rejected

- **Godot's `volumetric_fog`.** It stores density in 1/1024 steps. At 1 unit = 1 px the beams either vanished or became orange smog over the battlefield.
- **Screen-space reflections.** They need opaque water and lose everything off screen.
