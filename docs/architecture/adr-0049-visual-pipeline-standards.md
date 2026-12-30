# ADR-0049: Visual pipeline standards: quality levels and asset budgets

**Status**: Accepted (2026-12-30)

## Context
The user asked for AAA visual pipeline standards. Lighting, grading, bloom, reflections
and surfaces were already in place (ADR-0046). Measured gaps: 3D edges had no
anti-aliasing, players had no graphics setting, the 40 tower textures had no mipmaps and
shimmered, and nothing stopped an oversized or wrongly imported asset.

## Decision
- **Graphics levels.** `GraphicsQuality` applies Low, Medium (default) or High from
  Settings. The art direction is the same at every level.

| | Low | Medium | High |
|---|---|---|---|
| 3D resolution | 75 % (FSR) | 100 % | 100 % |
| Edges | SMAA | SMAA | SMAA + 4x MSAA |
| Shadow map / filter | 2048 / very low | 4096 / low | 8192 / high |
| SSAO | very low | medium | high |
| Anisotropic filtering | 4x | 4x | 16x |

- **No 2x MSAA.** It corrupts the depth the light shafts read (see `VERSION.md`).
- **Asset gate.** `tests/unit/visual_presentation/asset_budget_test.gd` checks every
  model and texture in `assets/art`: triangles, surfaces, LODs, mipmaps, size. The
  budgets are in that file. They sit just above today's largest asset of each kind, so
  they stop growth; they are not a claim that today's numbers are ideal.
- A new 3D asset folder gets a row in that file.

## Consequences
- Frame at 1920x1080 with 12 towers, RX 6800 XT, GPU ms: Low 0.99, Medium 1.36, High
  1.74. Video memory: 338, 374 and 537 MB.
- **Draw calls (reduced in ADR-0050, still over budget).** About 400 in 3D (half of them shadows) and 450 to 600 in
  2D, against the project's budget of 200. The frame is far inside 16.7 ms on the test
  PC. Low-end hardware has not been measured. Towers of up to 31 surfaces are the first
  thing to merge.

## Engine Compatibility
Godot 4.6.2, Forward+. SMAA needs 4.5 or later.

## ADR Dependencies
ADR-0042, ADR-0046, ADR-0047.

## GDD Requirements Addressed
None directly; serves the performance budgets in `technical-preferences.md`.
