"""Reference-projected paint for rigged creatures (illustrated look, 2026-11-30).

A creature modelled against an orthographic turnaround (rigged_monster.py)
takes its colour from the turnaround itself: every surface samples the
front/right/back/left panels along their view axes, weighted by how squarely
it faces each view and by the panel's alpha. Panel colour is bled outward
past the silhouette, so geometry that sticks out of a painted outline picks
up neighbouring paint instead of a flat fallback. The projection is baked at
rest pose into one shared texture (all parts UV-packed together), and every
painted part then uses one unlit material with that texture: it deforms with
the rig and exports in the glb.

    paint_rigged("goblin_runner")   # after build_rigged; before render/export

spec["paint"] (SPECS in rigged_monster.py):
    dir      reference folder holding front/right/back/left .png mattes
    k        metres per reference pixel
    views    {name: (file, ground_px, axis 'x'|'y', sign, offset_px, facing[, k[, boost]])}
             u_px = offset + sign * coord / k, v_px = ground - z / k; a view's
             own k overrides the shared one (a turnaround drawn smaller);
             boost multiplies the view's weight inside its silhouette (a
             close-up that should win over the full-body view it overlaps)
    sharp    exponent on how squarely a surface faces a view (default 2;
             higher lets the best view win instead of averaging views that
             do not register exactly)
    floor    weight every view keeps on surfaces facing none (default 0.02)
    erode    px the silhouette shrinks before bleeding (default 6, for a
             reference with a thick black outline; 2 for one without)
    skip     predicate(obj) -> keep the object's own material (e.g. a blade)
    drop     predicate(obj) -> delete before painting (parts the paint shows)
    size     texture size (default 1024: units are ~90 px on screen)
"""
import bpy
import numpy as np


def _bled_image(path, name, passes=400, erode=6):
    """The panel with its colour spread outward past the alpha edge, so
    out-of-silhouette surfaces get neighbouring paint. The silhouette is
    first eroded by `erode` px: the reference's own thick black outline would
    otherwise bake in as black patches wherever the model's edges meet it
    (the render draws its own contour). Alpha is the eroded mask."""
    src = bpy.data.images.load(path, check_existing=True)
    w, h = src.size
    px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb, alpha = px[:, :, :3].copy(), px[:, :, 3].copy()
    filled = alpha > 0.5
    for _ in range(erode):
        keep = filled.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            keep &= np.roll(filled, (dy, dx), axis=(0, 1))
        filled = keep
    alpha = filled.astype(np.float32)
    for _ in range(passes):
        if filled.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh_f = np.roll(filled, (dy, dx), axis=(0, 1))
            sh_c = np.roll(rgb, (dy, dx), axis=(0, 1))
            acc += sh_c * sh_f[:, :, None]
            cnt += sh_f
        grow = (~filled) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    out = bpy.data.images.get(name)
    if out is not None and tuple(out.size) != (w, h):  # a reference swapped for another
        bpy.data.images.remove(out)
        out = None
    out = out or bpy.data.images.new(name, w, h, alpha=True)
    out.pixels[:] = np.dstack([rgb, alpha]).ravel()
    # colour and mask are independent: Cycles stores straight-alpha images
    # premultiplied, which zeroes the bled colour wherever alpha is 0 (the
    # bake then wrote black on every surface outside all silhouettes)
    out.alpha_mode = "CHANNEL_PACKED"
    out.pack()
    return out, w, h


def _math(nt, op, a, b=None, c=None):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    for i, v in enumerate((a, b, c)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            nt.links.new(v, m.inputs[i])
    return m.outputs[0]


def _vmath(nt, op, a, b=None, scale=None):
    m = nt.nodes.new("ShaderNodeVectorMath")
    m.operation = op
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (tuple, list)):
            m.inputs[i].default_value = v
        else:
            nt.links.new(v, m.inputs[i])
    if scale is not None:
        if isinstance(scale, (int, float)):
            m.inputs[3].default_value = scale
        else:
            nt.links.new(scale, m.inputs[3])
    return m.outputs["Value"] if op == "DOT_PRODUCT" else m.outputs["Vector"]


def projection_material(mid, paint, target):
    """Emission material projecting the panels; `target` is the image node
    the bake writes into (left unconnected)."""
    m = bpy.data.materials.new(mid + "_project")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    sum_c = sum_w = None
    for name, view in paint["views"].items():
        fn, ground, axis, sign, off, facing = view[:6]
        k = view[6] if len(view) > 6 else paint["k"]
        boost = view[7] if len(view) > 7 else 1.0
        img, W, H = _bled_image(paint["dir"] + fn, "%s_ref_%s" % (mid, name), erode=paint.get("erode", 6))
        h = sep.outputs["Y"] if axis == "y" else sep.outputs["X"]
        u = _math(nt, "MULTIPLY_ADD", h, sign / (k * W), off / W)
        v = _math(nt, "MULTIPLY_ADD", sep.outputs["Z"], 1.0 / (k * H), (H - ground) / H)
        uv = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(u, uv.inputs[0])
        nt.links.new(v, uv.inputs[1])
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.extension = "EXTEND"
        nt.links.new(uv.outputs[0], tex.inputs["Vector"])
        d = _vmath(nt, "DOT_PRODUCT", geo.outputs["Normal"], facing)
        w = _math(nt, "POWER", _math(nt, "MAXIMUM", d, 0.0), paint.get("sharp", 2.0))
        w = _math(nt, "ADD", w, paint.get("floor", 0.02))
        # inside the silhouette a view counts fully; its bled colour outside
        # still counts a little, so uncovered surfaces get nearby paint
        w = _math(nt, "MULTIPLY", w, _math(nt, "MULTIPLY_ADD", tex.outputs["Alpha"], 0.97 * boost, 0.03))
        c = _vmath(nt, "SCALE", tex.outputs["Color"], scale=w)
        sum_c = c if sum_c is None else _vmath(nt, "ADD", sum_c, c)
        sum_w = w if sum_w is None else _math(nt, "ADD", sum_w, w)
    col = _vmath(nt, "SCALE", sum_c, scale=_math(nt, "DIVIDE", 1.0, _math(nt, "MAXIMUM", sum_w, 1e-5)))
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(col, em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = target
    nt.nodes.active = node
    return m


def painted_material(mid, image):
    """Unlit material showing the baked paint. A Background shader is what
    the glTF exporter writes as KHR_materials_unlit (Emission exports as a
    lit emissive material)."""
    m = bpy.data.materials.get(mid + "_paint") or bpy.data.materials.new(mid + "_paint")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(tex.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs[0], out.inputs["Surface"])
    return m


def _snap_unbaked(parts, img, passes=3):
    """Faces the bake never wrote: sliver faces from the voxel remesh whose
    UV island is under one texel get no pixel (and no margin seed), so they
    render black. Each takes the UV centre of a painted neighbour (sharing a
    vertex); repeated for clusters of slivers. Returns faces fixed."""
    w, h = img.size
    lum = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3].sum(2)

    def black(u, v):
        return lum[min(h - 1, max(0, int(v * h))), min(w - 1, max(0, int(u * w)))] < 0.02
    fixed = 0
    for o in parts:
        me = o.data
        uv = me.uv_layers.active.data
        centre = []
        for p in me.polygons:
            us = [uv[i].uv for i in p.loop_indices]
            centre.append((sum(x.x for x in us) / len(us), sum(x.y for x in us) / len(us)))
        bad = {p.index for p in me.polygons if black(*centre[p.index])}
        if not bad:
            continue
        by_vert = {}
        for p in me.polygons:
            for vi in p.vertices:
                by_vert.setdefault(vi, []).append(p.index)
        for _ in range(passes):
            done = set()
            for fi in bad:
                for vi in me.polygons[fi].vertices:
                    good = next((n for n in by_vert[vi] if n not in bad), None)
                    if good is not None:
                        for li in me.polygons[fi].loop_indices:
                            uv[li].uv = centre[good]
                        centre[fi] = centre[good]
                        done.add(fi)
                        break
            bad -= done
            fixed += len(done)
            if not bad:
                break
    return fixed


def paint_rigged(mid, collection="Rigged", save_dir=None):
    """Bakes the reference projection into one shared texture and gives every
    painted part the unlit paint material. Returns (parts painted, image)."""
    import os
    spec = SPECS[mid]
    paint = spec["paint"]
    coll = bpy.data.collections[collection]
    arm = next(o for o in coll.objects if o.type == "ARMATURE")
    # rest pose: the projection is in world space
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
    arm.location = (0, 0, 0)
    bpy.context.view_layer.update()
    for o in [o for o in coll.objects if o.type == "MESH" and paint["drop"](o)]:
        bpy.data.objects.remove(o, do_unlink=True)
    parts = [o for o in coll.objects if o.type == "MESH" and not paint["skip"](o)]
    # one UV space packed across every part
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in parts:
        o.data = o.data.copy() if o.data.users > 1 else o.data
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    size = paint.get("size", 1024)
    img = bpy.data.images.get(mid + "_paint")
    if img is not None:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(mid + "_paint", size, size, alpha=False)
    proj = projection_material(mid, paint, img)
    # bake one merged copy of every part (same UVs, rest pose, world space):
    # baking 100+ objects into one shared image left whole islands unwritten
    import bmesh
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in parts:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.transform(o.matrix_world)
        bm.from_mesh(me)
        ev.to_mesh_clear()
    merged = bpy.data.meshes.new("_paint_bake")
    bm.to_mesh(merged)
    bm.free()
    merged.materials.append(proj)
    for p in merged.polygons:
        p.material_index = 0
    tmp = bpy.data.objects.new("_paint_bake", merged)
    coll.objects.link(tmp)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    tmp.select_set(True)
    bpy.context.view_layer.objects.active = tmp
    sc = bpy.context.scene
    prev = sc.render.engine
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 1
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True
    bpy.ops.object.bake(type="EMIT")
    sc.render.engine = prev
    bpy.data.objects.remove(tmp, do_unlink=True)
    bpy.data.meshes.remove(merged)
    _snap_unbaked(parts, img)
    if save_dir:
        os.makedirs(save_dir, exist_ok=True)
        img.filepath_raw = save_dir + mid + "_paint.png"
        img.file_format = "PNG"
        img.save()
    img.pack()
    mat_paint = painted_material(mid, img)
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(mat_paint)
    bpy.data.materials.remove(proj)
    return len(parts), img
