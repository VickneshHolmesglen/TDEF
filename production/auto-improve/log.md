# Auto-improve log

One entry per `game-improver` run, newest last.

## 2026-12-02 18:35 done — Aurora stag as a rigged 3D model (Menagerie 3D, slice a)
- Item: Queue #1 "Menagerie creatures in 3D", slice (a) aurora_stag
- Change: new tools/asset-pipeline/blender/menagerie_model.py (stag spec on top of bestiary.py: slender cream body, brown saddle, glowing cyan/violet crystal antlers, high-stepping walk; writes to the checkout it lives in). Ran headless Blender 5.1 and exported assets/art/units3d/aurora_stag.glb (+ baked lit texture) and assets/source/3d/units/rigged/aurora_stag.glb. New test tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: looked at the Blender still and the walk frames (outlined like the other monsters). creature_model_3d_test: 2/2 passed. Live: the stag in UnitViewport3D (marching and turning) shows its baked paint, glowing antlers and walk pose, with no errors. Saves untouched (no game screen loaded).
- Commit: see branch head
- Follow-ups: none new. Slices left: (b) the other four species, (c) Menagerie screen, (d) town roaming. Note: this worktree had no addons/gdUnit4/bin (bin/ is gitignored); I copied it from G:/TDef so the tests could run. The copy stays untracked.
