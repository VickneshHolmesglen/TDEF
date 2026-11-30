# goblin_runner — asset brief (blender-image-to-3d Phase 0)

```text
ASSET      goblin_runner (CR_GoblinRunner)
CATEGORY   creature, biped (squat, splay-legged)
VIEWS      v2 (2026-11-30, primary): "Goblin Runner Character Reference Sheet" (Art Sample/),
           matted by tools/asset-pipeline/reference_mattes.py into v2/: front + right =
           true-scale orthographic pair (topknot 1.10 m = 233 px, ground row 236, centre
           columns 120 / 77.4), face_front/face_right close-ups, t000..t315 8-angle
           turnaround (1.34x smaller; back t180 col 84, left t270 col 116). No black
           outline (paint erode 2). Less chibi than v1: smaller head, longer jaw (chin
           0.47), deeper hunch (hips back to x -0.06), topknot band back on the crown.
           v1: sheet.png = "Goblin Rogue Turnaround Sprite Sheet" (Art Sample/). Panels cropped and
           matted (GrabCut) into front.png, right.png, back.png, left.png, iso.png, top.png.
           front/right/back/left: near-orthographic, ~8 deg elevation, subject 380 px tall,
           ground line at the panel bottom. iso: game-angle concept (silhouette/detail only).
           top: unreliable (ear direction contradicts the right view).
SCALE      topknot tip 1.10 m (goblin as tall as a short tower base); 1 px = 2.9 mm.
PROPORTIONS scalp 0.86, topknot 1.10, eye line 0.68, nose tip 0.60 (0.545 fwd), chin 0.53,
           face half-widths (outline, front view): 0.146 temples, 0.138 cheekbones,
           0.13 at 0.63, 0.11 mouth corners, 0.065 chin (the earlier "cheeks 0.38"
           included the ear roots: the face was ~50 % too wide below the eyes),
           eyes +-0.078 @ 0.68, hairline 0.745 peak / 0.79 temples, shoulders 0.54, belt 0.39, skirt hem 0.18, fists +-0.43 @ 0.31,
           knees +-0.22 @ 0.22, feet +-0.22 turned out, ear tips +-0.39 @ 0.80.
PARTS      body (fused primitives, deforming); hair cap, vest, belt, wrist wraps, boot wraps
           (shells cut from the body, deforming); ears (ear.L/.R), eyes, brows, mouth, teeth,
           topknot band + tuft (head); pauldron (upper_arm.R); straps (chest); buckle, skirt
           flaps (hips); toenails (foot.*); knife + handle (hand.R).
SILHOUETTE big head with sideways ears, topknot tuft, splayed crouch, curved knife.
MATERIALS  2026-11-30: reference-projected paint (ref_paint.py): panels projected along their
           axes, bled past an eroded silhouette, baked to one 1024 unlit texture; the
           knife keeps its own colours; modelled eyes/brows/mouth/teeth are dropped.
           Before that, painted_kit flat-painted: skin #929c3a, inner ear #b8935e, vest #4a3020,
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
| p (bake) | 0.76 | 0.55 | reference paint baked (user approved the illustrated look). Gotcha: Cycles stores straight-alpha images premultiplied, so bled colour under alpha 0 baked as black; bled images are CHANNEL_PACKED. Export: one skinned mesh, 3 material slots, unlit paint, 4.9 MB glb |
| e3 | 0.76 | 0.55 | face pass (user: "the face is too fat"): heart-shaped face from the measured outline, high hairline, bigger hooked nose, brow shelf. Face checked 1:1 against crops of the front/right panels (same world window). Note: right-view x readings carried a constant +67 px offset; relative X distances unaffected |
| d2 | 0.76 | 0.57 | muscle forms set off the limb axes, face creases (frown, forehead, nose-mouth folds, eye bags), two-layer ragged skirt. Interior muscle shading stays faint: the painted-vector material (ADR-0045) is nearly flat-lit |
| v2-n4 | 0.79 | 0.72 | re-proportioned to the v2 sheet (gated against v2/front, v2/right; back t180 0.68, left t270 0.70 after column fit). Hunched torso, longer jaw, nose to 0.60, ears swept back to x -0.07, thinner arms with fists at 0.25, feet turned out, big pauldron, lower belt/skirt, topknot on the crown |
| v2-p2 | 0.79 | 0.72 | paint from v2 (front/right ortho + turnaround back/left), view blend sharpened (exponent 5, floor 0.004) so one view wins instead of averaging misregistered views |
| v2-f | 0.78 | 0.75 | face close-ups (reference_mattes.py register: fitted to the ortho pair by masked template match, the side close-up is the LEFT profile so it is mirrored; re-sampled into the ortho frame at 1/f, trimmed to the head) projected with boost 8 over the body views on front, right and left. Head profile fitted to the close-up: forehead, muzzle and chin forward, thinner hair cap, drooping back ponytail tips. Bake fix: ~680 sliver faces with sub-texel UV islands baked black (no pixel, no margin seed); they now take a painted neighbour's UV |
