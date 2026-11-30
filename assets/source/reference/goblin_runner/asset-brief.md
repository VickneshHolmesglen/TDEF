# goblin_runner — asset brief (blender-image-to-3d Phase 0)

```text
ASSET      goblin_runner (CR_GoblinRunner)
CATEGORY   creature, biped (squat, splay-legged)
VIEWS      sheet.png = "Goblin Rogue Turnaround Sprite Sheet" (Art Sample/). Panels cropped and
           matted (GrabCut) into front.png, right.png, back.png, left.png, iso.png, top.png.
           front/right/back/left: near-orthographic, ~8 deg elevation, subject 380 px tall,
           ground line at the panel bottom. iso: game-angle concept (silhouette/detail only).
           top: unreliable (ear direction contradicts the right view).
SCALE      topknot tip 1.10 m (goblin as tall as a short tower base); 1 px = 2.9 mm.
PROPORTIONS scalp 0.86, topknot 1.10, eye line 0.67, nose tip 0.61 (0.565 fwd), chin 0.53,
           cheeks 0.38 wide, shoulders 0.54, belt 0.39, skirt hem 0.18, fists +-0.43 @ 0.31,
           knees +-0.22 @ 0.22, feet +-0.22 turned out, ear tips +-0.39 @ 0.80.
PARTS      body (fused primitives, deforming); hair cap, vest, belt, wrist wraps, boot wraps
           (shells cut from the body, deforming); ears (ear.L/.R), eyes, brows, mouth, teeth,
           topknot band + tuft (head); pauldron (upper_arm.R); straps (chest); buckle, skirt
           flaps (hips); toenails (foot.*); knife + handle (hand.R).
SILHOUETTE big head with sideways ears, topknot tuft, splayed crouch, curved knife.
MATERIALS  painted_kit flat-painted: skin #929c3a, inner ear #b8935e, vest #4a3020,
           leather #7a4a26, hide skirt #8e5228, red wraps #a5432c, hair #5a3a22,
           metal #8c8780, blade #d9d2c2.
ARTICULATION rigged_monster.py armature (hips/spine/chest/neck/head, ears, arms, legs);
           heat weights; idle + 4-frame walk.
INFERRED   ear tip depth (right view 0.54 back vs top/iso nearly lateral; front kept, tip
           at x 0.06); back of the leaf skirt; pauldron rivets; sole shape.
TARGET     Godot 4.6 glb (assets/source/3d/units/rigged/), tilted ortho game camera,
           ~60-90 px on screen.
```

## Gate log
| pass | front IoU | right IoU | note |
|---|---|---|---|
| b1 | 0.66 | 0.55 | Skin-modifier body: forms shrank to 50-65 % of their radii |
| b3 | 0.74 | 0.59 | fused exact primitives (voxel union) |
| b6 | 0.75 | 0.55 | face, posture lean, colours; right view held back by the ear-depth conflict, skirt flare and tuft spread |
| c2 | 0.76 | 0.59 | lofted ponytail clumps (strand), shell edge relax (clean hairline), banded wrist/boot wraps with a cuff |
| d2 | 0.76 | 0.57 | muscle forms set off the limb axes, face creases (frown, forehead, nose-mouth folds, eye bags), two-layer ragged skirt. Interior muscle shading stays faint: the painted-vector material (ADR-0045) is nearly flat-lit |
