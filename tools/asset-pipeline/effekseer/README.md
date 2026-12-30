# Painted Effekseer effects

The game's one-shot combat effects. `vfx/src/` holds the recipes, `make_textures.py` the textures made for this game,
and `ship.py` copies the built files to `assets/vfx/effekseer/`. `PaintedVfx` (`src/scenes/painted_vfx.gd`) plays them.

To rebuild, with the `effekseer-vfx` skill installed (`vfx` below is its `scripts/vfx --project <this folder>`):

1. `vfx init` once, for the starter textures (not in git).
2. `python make_textures.py`
3. `vfx build`
4. `python ship.py`, then `Godot --headless --editor --path . --quit` to reimport.

Rules that keep them readable on bright sand and grass:

- Alpha-blend everything (`blend='Blend'`). Additive light washes out, and `use_hdr_2d` is forbidden here.
- Dark rim, saturated body, small hot core. The skill's linter asks for a white additive flash; ignore that warning.
- One unit is the effect's radius. The game scales the emitter to the radius in px.
- `effekseer/color_space` is 1 in the game and must be 1 in `vfx/godot/project.godot`, or colours come out too dark.

The starter textures come from effekseer-vfx (MIT, see `assets/vfx/effekseer/LICENSE`).
