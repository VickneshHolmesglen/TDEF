"""Copies the built effects that have a recipe, and only the textures they use, into assets/vfx/effekseer/.

Run after `vfx build`, then reimport: Godot --headless --editor --path . --quit
"""
import re
import shutil
from pathlib import Path

HERE = Path(__file__).parent
BUILT = HERE / "vfx/effects"
OUT = HERE.parents[2] / "assets/vfx/effekseer"

(OUT / "resources").mkdir(parents=True, exist_ok=True)
textures = set()
for recipe in sorted((HERE / "vfx/src").glob("VFX_*.py")):
    effect = BUILT / f"{recipe.stem}.efkefc"
    shutil.copy(effect, OUT)
    # Resource paths are stored as UTF-16 inside the effect file.
    textures |= {m.decode("utf-16-le") for m in re.findall(rb"(?:T\x00_\x00(?:\w\x00)+)(?=\.\x00p\x00n\x00g\x00)", effect.read_bytes())}
for name in sorted(textures):
    shutil.copy(BUILT / "resources" / f"{name}.png", OUT / "resources")
print(len(textures), "textures:", *sorted(textures))
