# ADR-0050: Merged drawing and walk cycles

**Status**: Accepted (2026-12-31)

## Context
ADR-0049 left draw calls open: about 1,090 per frame on The Gap with 12 towers, against a
budget of 200. Towers were up to 31 separate surfaces and every bird, rabbit and badge
drew many small shapes. The user also asked for better motion on the hero, monsters and
animals.

## Decision
- **Towers** (`TowerMeshMerger`): each moving part of a kit piece is one mesh with one
  shared material; UV2.x picks the kit material and a texture array holds the textures.
  Meshes are read back a few per frame on the main thread, a worker only calculates, and
  the tower shows its kit meshes until the merged ones are ready.
- **Scenery**: loose props of one map are merged into one mesh.
- **2D animals and badges** (`ShapeBatch`): one draw per animal instead of one per shape.
- **Walking** (`WalkCycle`): the four authored walk poses become smooth curves, stride
  length is measured from the feet so they do not slide, and the body banks, leans into a
  sprint and settles when it stops. Birds, rabbits and frogs got their own small motions.
  Reduce Motion still turns motion off.
- **Terrain3D was tried** on The Foothills (its own textures, and tinted to our palette)
  and not adopted: hills, which change range and price, almost vanish, and it is not
  cheaper.

## Consequences
- The same scene now takes about 530 draws while planning and 380 in combat. **Still over
  the budget of 200**; most of the rest is 2D interface and effects, and shadows.
- Never call mesh or texture reads from worker threads: concurrent reads returned nothing
  or hung.
- Tests must call `TowerMeshMerger.finish_pending()` before looking at merged meshes.
- New kit textures must have the size of the others, or towers stay unmerged (a warning
  is logged).

## ADR Dependencies
ADR-0043 (3D towers), ADR-0045 (painted style), ADR-0049 (visual pipeline standards).

## Engine Compatibility
Godot 4.6.2: `ImporterMesh`, `Texture2DArray`, `WorkerThreadPool`. Checked live on Vulkan.

## GDD Requirements Addressed
None directly; supports the 60 FPS and draw call budgets in the technical preferences.
