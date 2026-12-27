# Sanctuary Defenders | The Living Stronghold

Approved hybrid direction, 13 December 2026. The Gap is the colour reference.
Open [the review gallery](stronghold-review.html) from this checkout to see
the current game art. The four goblin studies are Blender renders.

## Reading the field

The ochre lane should be the longest unbroken light shape in The Gap.
The meadow rises from olive to dry straw. Blue shadows separate the trees
from the trail, and the darkest stone sits under the tower coping.
Reserve bright metal for a change in material, a brass fastening or a crest.
The bridge and ravine in the key painting describe the setting. Actual maps
retain the procedural generator, paths and camera.

The main menu puts the fortress above the right bend in the road.
The firs on the left carry the existing title and navigation. A warm edge
and lifted corners mark hover, a dark upper lip marks press, and a second
gold rule marks selection. Preserve transparent centres for focus rings.

At roster size the Runner carries no pack, the Mender carries three green
vials, the Drummer has a circular skin and rope lacing, and the Stalker
has a layered mantle. Inspect them together from the gameplay angle.
Keep their rig names, clip order, anchor and frame cells unchanged.

Town buttons use the detailed illustrated sources fitted to the five
existing growth steps. The Habitat and Menagerie share a paw medallion.
The previous simplified Blender town renders are still available under
assets/source/3d/sanctuary_buildings. Tower models share thirteen new
surface textures. The pennant is slate blue, the stone has staggered
courses, and the brass carries a directional grain.

## Rebuilding

Run from the repository root with Blender 5.1, Python, Pillow and NumPy.
The secondary materials pass reads the original plates from Git revision
54c6fa272b7973df44c5fffcbee976315aa895a6. Keep that history accessible.

1. Run Blender in background factory mode with tools/asset-pipeline/blender/stronghold_models.py.
   This reads the original rigged and gear GLBs, preserving the animation
   and skin tables while appending vertex colour and selected accessories.
2. Run Blender in background factory mode with tools/asset-pipeline/blender/stronghold_preview.py.
   This produces five frames for each of the four roles in the source tree.
3. Run python tools/asset-pipeline/hd2d/stronghold.py for the skin,
   profiles, menu painting, cutouts and locomotion sheets.
4. Run python tools/asset-pipeline/hd2d/stronghold_materials.py for
   the remaining illustrations, atlas plates, terrain and tower surfaces.
5. Import with Godot 4.6.2. The HTML gallery and PDF contain embedded
   previews. Refresh both when the production artwork changes.

The older pixel conversion and town composition passes overwrite some of
the same outputs. Reapply the two stronghold passes after using those tools.
Leave extracted GLB images to Godot. The source paintings remain editable.

## Verification

An isolated Godot 4.6.2 import produced 623 textures and 153 model scenes.
All PNG dimensions match the previous revision. The 76 rigged model and
gear files retain their original nodes, skins and animations. Godot also
logged a root certificate store error. The import finished with exit code 0.

The gallery is an asset review. Live combat, interface state transitions,
shader compilation on the player's GPU and frame timing remain unverified.
Review the lane at normal zoom, the town click areas at every tier, and the
hero paperdoll beside its 3D counterpart in the next gameplay session.
