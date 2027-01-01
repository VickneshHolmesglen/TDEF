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

**Slice 2 (2027-01-01)**
- **Painted props**: rocks, debris, rubble, columns, spires, campfire kit and loose props
  (`MERGED_PROP_NAMES`) become one mesh per surface texture, colours baked per vertex.
- **Build palette** (`BuildTileMarks`): faces, role badges, trap pictures, prices and NEW
  tags of all tiles are drawn kind by kind, four draws together.
- **HUD text**: no theme shadow (`MissionHud.make_theme()`). It doubled the cost of every
  label and kept neighbours from sharing a draw; on dark cards it did not show.
- Spawn portals, tower badges and route arrows use `ShapeBatch` (new: `polyline`, `arc`).

### Slice 3 (2027-01-01): late waves on river maps

Measured with wave 8 of 9 on The Mirefen and The Twinpass, 12 towers, 1280x720. Draws per
frame, water mirror included: the intermission fell from ~380 to 255-280; combat peaks per
second fell from a typical 260-400 (worst ~500) to 190-330. Still over the budget of 200.

- Ambush marker, boulder lane, loot gems, shots, drawn hit bursts and both range overlays
  draw through `ShapeBatch`. Hovering a tower cost up to 320 draws, now a handful.
- `WaveReport` paints its swatches, bars and marker discs in two batches (112 -> ~20).
- Every Control mounted by `MissionHud` uses `make_theme()` (no text shadow).
- `ShapeBatch.ellipse` reuses cached unit circles: small circles built one by one in
  GDScript had cost more CPU than the draw calls they saved. Time a visual before and
  after when batching it.
- What is left: towers and scenery ~80 with shadows, water mirror ~35, status card ~40,
  build list ~30, painted effects ~8 per emitter.

### Slice 4: the gatehouse (2027-01-01)

A gatehouse used 32 draws (16 surfaces, each again in the shadow map). `GateVisual` now goes
through `TowerMeshMerger`, whose textures it shares: 6 draws (body with banner, two door
leaves). Cracks are an `instance uniform`, so no gate needs materials of its own. Until the
merger has worked through the tower pieces (about 6 s into a session's first mission) the gate
draws its kit meshes. The Gap, 12 towers: 191 planning, 161 first wave.

### Slice 5: combat peaks (2027-01-01)

One chain lightning strike cost 48 draws, the markers round one monster up to 193 (every dash,
pip and crown point was a draw of its own). `MonsterInstance._draw()`, `ChainLightningVfx`, the
hero's bolt, supply caches and crit bursts now collect into a `ShapeBatch`. The price is script
time: up to 0.6 ms for a monster wearing every marker at once, far less for a normal one.
Wave 8 with 12 towers: The Twinpass 311 -> 263 typical, 407 -> 333 peak; The Mirefen about 250
typical, 290 peak. Breaks 280-295, mostly HUD. What is left at the peaks: painted bursts
(4 draws each), damage numbers (3 each), the HUD (about 60).

## Consequences
- After slice 1 The Gap with 12 towers took about 530 draws while planning and 330-380 in
  the first wave; after slice 2 about 175 and 155. **The river maps are still over the
  budget of 200**: 225-240 planning, 257-283 in the first wave. About 40 of those are the
  water's mirror view, the rest mostly 2D effects. Late waves were not measured.
- Merging the props adds about 57 ms to loading a mission.
- A prop that moves or hides after the build must not be in `MERGED_PROP_NAMES`, nor be an
  unnamed painted mesh.
- A new build tile must be registered with `BuildTileMarks.set_tile()`.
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
