# ADR-0048: One-shot combat effects are painted Effekseer effects

**Status**: Accepted (2026-12-30)

## Context
Impacts, explosions, reactions and hero skills were circles, lines and square
particles drawn in code. They looked plain beside the painted maps and 3D towers.

## Decision
- 18 Effekseer effects, written as Python recipes in `tools/asset-pipeline/effekseer/`
  and shipped to `assets/vfx/effekseer/`. `PaintedVfx` plays them as `EffekseerEmitter2D`.
- They are alpha-blended with a dark rim. Additive light washes out on the bright
  ground, and `use_hdr_2d` stays forbidden.
- `effekseer/color_space` is 1 (Linear). At 0 the add-on darkens every colour in 2D.
- The drawn versions stay as the fallback for Reduce Motion, headless runs and more
  than `MAX_LIVE` effects at once.
- Still drawn in code: exact reach rings, warnings, beams, projectile bodies, small
  arrow and magic muzzle flashes, and lasting visuals. They show exact places and times.
- Area bursts are capped in size (`PaintedVfx.area_radius`) so they never hide the lane.

## Consequences
- Stress check (20 area bursts a second, 1280x720): median frame 6.6 ms against
  4.7 ms for the drawn versions, before the size cap.
- Changing an effect means editing its recipe, then the four steps in the README there.
- Headless tests cover ids, files and fallbacks. The look needs a windowed run.

## Engine Compatibility
Godot 4.6.2 with EffekseerForGodot4 1.80.5.1, desktop only.

## ADR Dependencies
ADR-0045 (painted-vector style).

## GDD Requirements Addressed
`tower.md` AoE Detonation (exact ring plus element burst), `monster.md` Death VFX and
Armored Hit Effect.
