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


# ---------------------------------------------------------------- lit bake
# Creatures with no reference turnaround (built from primitives with painted_kit
# colours) get the same delivery as a reference-painted one: one texture, one
# unlit material. Their colours are baked with painted light: flat albedo
# times a sun + sky irradiance bake, banded into soft steps (the painted-vector
# look of ADR-0045), so they sit beside the goblin's baked illustration.

LIT_BANDS = ((0.0, 0.34), (0.33, 0.56), (0.62, 0.88), (0.92, 1.04))  # irradiance / its 95th pct -> light (linear)


def _band(irr, bands=LIT_BANDS, soft=0.08):
    """Piecewise-flat light levels with soft steps between them."""
    out = np.full(irr.shape, bands[0][1], np.float32)
    for (t0, v0), (t1, v1) in zip(bands, bands[1:]):
        k = np.clip((irr - t1) / soft + 0.5, 0.0, 1.0)
        out = out + (v1 - v0) * k
    return out


def _source_colour(m):
    """(rgb, glowing) of a painted_kit material: its RGB node, emission or not."""
    nodes = m.node_tree.nodes if m and m.use_nodes else []
    rgb = next((n.outputs[0].default_value[:3] for n in nodes if n.type == "RGB"), (0.6, 0.6, 0.6))
    return tuple(rgb), any(n.type == "EMISSION" for n in nodes)


# kind: (broad tone, its scale, fine tone, its scale, cavity, edge, edge colour)
DETAIL = {
    "metal":   (0.14, 7.0, 0.16, 85.0, 0.62, 0.75, (0.82, 0.8, 0.72)),
    "leather": (0.2, 9.0, 0.14, 130.0, 0.7, 0.5, (0.5, 0.33, 0.17)),
    "cloth":   (0.12, 8.0, 0.1, 220.0, 0.6, 0.18, (0.6, 0.55, 0.45)),
    "skin":    (0.07, 14.0, 0.05, 160.0, 0.45, 0.0, (1, 1, 1)),
    "hair":    (0.1, 20.0, 0.35, 150.0, 0.5, 0.1, (0.5, 0.35, 0.2)),
}


def _detailed(nt, rgb, kind):
    """Colour output of `rgb` painted as `kind`: uneven tone, hammer marks or
    grain, dirt in the corners and wear on the edges."""
    broad, bs, fine, fs, cavity, edge, worn = DETAIL[kind]
    new = nt.nodes.new
    geo = new("ShaderNodeNewGeometry")
    val = None
    for amount, scale in ((broad, bs), (fine, fs)):
        if scale == fs and kind == "metal":       # dimples of the hammer
            tex = new("ShaderNodeTexVoronoi")
            tex.inputs["Scale"].default_value = scale
            out = tex.outputs["Distance"]
        else:
            tex = new("ShaderNodeTexNoise")
            tex.inputs["Scale"].default_value = scale
            tex.inputs["Detail"].default_value = 4.0
            out = tex.outputs[0]
        if scale == fs and kind == "hair":        # strands run down
            mp = new("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = (1, 1, 0.12)
            nt.links.new(geo.outputs["Position"], mp.inputs[0])
            nt.links.new(mp.outputs[0], tex.inputs["Vector"])
        else:
            nt.links.new(geo.outputs["Position"], tex.inputs["Vector"])
        mr = new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = (0.0, 0.7) if out.name == "Distance" else (0.3, 0.7)
        mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 1 - amount, 1 + amount
        nt.links.new(out, mr.inputs[0])
        val = mr.outputs[0] if val is None else _math(nt, "MULTIPLY", val, mr.outputs[0])
    ao = new("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.035
    dirt = new("ShaderNodeMapRange")
    dirt.inputs["From Min"].default_value, dirt.inputs["From Max"].default_value = 0.25, 0.9
    dirt.inputs["To Min"].default_value = 1 - cavity
    nt.links.new(ao.outputs["AO"], dirt.inputs[0])
    val = _math(nt, "MULTIPLY", val, dirt.outputs[0])
    tone = new("ShaderNodeVectorMath")
    tone.operation = "SCALE"
    tone.inputs[0].default_value = rgb
    nt.links.new(val, tone.inputs["Scale"])
    if edge <= 0.0:
        return tone.outputs[0]
    bev = new("ShaderNodeBevel")
    bev.samples = 6
    bev.inputs["Radius"].default_value = 0.006
    dot = new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs[0], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    wear = new("ShaderNodeMapRange")
    wear.inputs["From Min"].default_value, wear.inputs["From Max"].default_value = 0.985, 0.85
    wear.inputs["To Max"].default_value = edge
    nt.links.new(dot.outputs["Value"], wear.inputs[0])
    lit = _math(nt, "MULTIPLY", wear.outputs[0], dirt.outputs[0])
    mix = new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(lit, mix.inputs[0])
    nt.links.new(tone.outputs[0], mix.inputs[6])
    mix.inputs[7].default_value = (*worn, 1)
    return mix.outputs[2]


def bake_lit(mid, parts=None, collection="Rigged", size=1024, sun=(48, -10, -40), detail=False):
    """Bakes painted light over the parts' flat colours into one texture and
    gives them the unlit paint material. parts: default every mesh in the
    collection. detail: paint wear and grain by each material's "kind" (see
    stuff() in hero_kit.py). Returns the image."""
    coll = bpy.data.collections[collection]
    arm = next(o for o in coll.objects if o.type == "ARMATURE")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
    arm.location = (0, 0, 0)
    bpy.context.view_layer.update()
    parts = parts or [o for o in coll.objects if o.type == "MESH"]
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
    name = mid + "_lit"
    for n in (name, name + "_alb", name + "_irr", name + "_glow"):
        if bpy.data.images.get(n):
            bpy.data.images.remove(bpy.data.images[n])
    imgs = {k: bpy.data.images.new(name + k, size, size, alpha=False, float_buffer=True)
            for k in ("_alb", "_irr", "_glow")}
    # one joined, evaluated copy of every part (rest pose, world space), with
    # a plain diffuse (or emission) stand-in per painted_kit material
    dg = bpy.context.evaluated_depsgraph_get()
    temps = []
    for o in parts:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
        me.transform(o.matrix_world)
        t = bpy.data.objects.new("_lit_" + o.name, me)
        coll.objects.link(t)
        temps.append(t)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for t in temps:
        t.select_set(True)
    bpy.context.view_layer.objects.active = temps[0]
    bpy.ops.object.join()
    tmp = bpy.context.view_layer.objects.active
    stand = []
    for i, m in enumerate(tmp.data.materials):
        rgb, glow = _source_colour(m)
        s = bpy.data.materials.new("_lit_%d" % i)
        s.use_nodes = True
        nt = s.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
        dif.inputs["Color"].default_value = (*rgb, 1)
        if detail and m.get("kind") in DETAIL:
            nt.links.new(_detailed(nt, rgb, m["kind"]), dif.inputs["Color"])
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (*rgb, 1) if glow else (0, 0, 0, 1)
        add = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(dif.outputs[0], add.inputs[0])
        nt.links.new(em.outputs[0], add.inputs[1])
        nt.links.new(add.outputs[0], out.inputs["Surface"])
        tex = nt.nodes.new("ShaderNodeTexImage")
        nt.nodes.active = tex
        tmp.data.materials[i] = s
        stand.append((s, tex))
    # light: a sun from the painted renders' direction plus a pale sky
    sc = bpy.context.scene
    sun_d = bpy.data.lights.new("_lit_sun", "SUN")
    sun_d.energy = 4.5
    sun_d.angle = math.radians(8)
    sun_o = bpy.data.objects.new("_lit_sun", sun_d)
    coll.objects.link(sun_o)
    sun_o.rotation_euler = tuple(math.radians(a) for a in sun)
    world_prev = sc.world
    w = bpy.data.worlds.new("_lit_world")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.75, 0.8, 0.9, 1)
    bg.inputs["Strength"].default_value = 0.3
    sc.world = w
    prev = sc.render.engine
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 12
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True
    for o in bpy.context.selected_objects:
        o.select_set(False)
    tmp.select_set(True)
    bpy.context.view_layer.objects.active = tmp
    hidden = [o for o in coll.objects if o is not tmp and o is not sun_o and o.type == "MESH" and not o.hide_render]
    for o in hidden:
        o.hide_render = True  # the joined copy shades itself
    try:
        for key, kind, passes in (("_alb", "DIFFUSE", {"COLOR"}), ("_irr", "DIFFUSE", {"DIRECT", "INDIRECT"}),
                                  ("_glow", "EMIT", set())):
            for s, tex in stand:
                tex.image = imgs[key]
            if passes:
                bpy.ops.object.bake(type=kind, pass_filter=passes)
            else:
                bpy.ops.object.bake(type=kind)
    finally:
        for o in hidden:
            o.hide_render = False
        sc.render.engine = prev
        sc.world = world_prev
        bpy.data.objects.remove(sun_o, do_unlink=True)
        bpy.data.lights.remove(sun_d)
        bpy.data.worlds.remove(w)
        bpy.data.objects.remove(tmp, do_unlink=True)
        for s, _ in stand:
            bpy.data.materials.remove(s)
    px = {k: np.array(im.pixels[:], dtype=np.float32).reshape(size, size, 4) for k, im in imgs.items()}
    irr = px["_irr"][:, :, :3].mean(2)
    written = px["_alb"][:, :, :3].sum(2) > 0
    irr = irr / max(float(np.percentile(irr[written], 95)), 1e-4)
    # linear passes (painted_kit's RGB nodes hold linear colours): light in
    # linear, then encode for the sRGB paint image
    lit = px["_alb"][:, :, :3] * _band(irr)[:, :, None] + px["_glow"][:, :, :3]
    img = bpy.data.images.new(name, size, size, alpha=False)
    lit = np.clip(lit, 0, 1)
    srgb = np.where(lit <= 0.0031308, lit * 12.92, 1.055 * np.power(lit, 1 / 2.4) - 0.055)
    img.pixels[:] = np.dstack([srgb, np.ones((size, size), np.float32)]).ravel()
    for im in imgs.values():
        bpy.data.images.remove(im)
    _snap_unbaked(parts, img)
    img.pack()
    m = painted_material(mid + "_litmat", img)
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(m)
    return img
