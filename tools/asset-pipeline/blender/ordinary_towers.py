"""The ordinary towers (2027-01-02): one crown per blueprint, and every shape's base and shaft.

Run headless from the repo root:

    blender --background --factory-startup --python tools/asset-pipeline/blender/ordinary_towers.py -- <work_dir> [piece ...]

Name pieces (`top_round weapon_drum shaft_octagon`) to build only those. Needs the shipped kit
textures (assets/art/towers3d/textures); it adds none. Rules and node names: tower_kit.py and
boss_towers.py. Writes the models and the menu icons (assets/art/towers3d/icons).
"""
BUILD_BOSSES = False
exec(open("tools/asset-pipeline/blender/boss_towers.py").read())

ICON_DIR = f"{OUT_DIR}/icons"
# Shipped by caravan.py, gatehouse.py and the boss towers; the same numbers, so they share a material.
PALETTE.update({
    "canvas":      ((0.86, 0.78, 0.60), 0.05, 0.0, 0.9, 0.0),
    "pennant_red": ((0.62, 0.12, 0.10), 0.04, 0.0, 0.8, 0.0),
    "bramble":     ((0.24, 0.36, 0.13), 0.05, 0.0, 0.8, 0.0),
})


def _make_texture(name, rgb, amp, streak, size=256, seed=0):  # the shipped paintings, not the kit's placeholders
    return bpy.data.images.load(f"{OUT_DIR}/textures/{name}.png", check_existing=True)


# --------------------------------------------------------------- shapes ------

def solid(name, verts, faces, mat, parent, bevel=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return _finish(obj, mat, bevel, parent)


def tube(name, points, radii, mat, parent, sides=6):
    """A round bar through `points`, `radii` thick at each (one number: the same all along)."""
    points = [Vector(p) for p in points]
    radii = [radii] * len(points) if isinstance(radii, (int, float)) else radii
    verts, faces = [], []
    for i, (p, r) in enumerate(zip(points, radii)):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side = along.cross(Vector((0, 0, 1)) if abs(along.z) < 0.9 else Vector((0, 1, 0))).normalized()
        other = along.cross(side)
        verts += [p + (side * math.cos(k * math.tau / sides) + other * math.sin(k * math.tau / sides)) * max(r, 0.001) for k in range(sides)]
    for i in range(len(points) - 1):
        faces += [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for k in range(sides)]
    faces += [tuple(range(sides)), tuple(range(len(verts) - sides, len(verts)))]
    return solid(name, verts, faces, mat, parent)


def obox(name, size, loc, rot, mat, parent, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name, obj.scale = name, size
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    return _finish(obj, mat, bevel, parent)


def hoop(name, loc, radius, thick, mat, parent, rot=(0, 0, 0), seg=24):
    bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=thick, major_segments=seg, minor_segments=5,
                                     location=loc, rotation=rot)
    obj = bpy.context.active_object
    bpy.ops.object.transform_apply(rotation=True)
    _finish(obj, mat, 0, parent).name = name
    return obj


def ball(name, loc, radius, mat, parent, squash=1.0, detail=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail + 1, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.scale.z = squash
    bpy.ops.object.transform_apply(scale=True)
    _finish(obj, mat, 0, parent).name = name
    return obj


def ring_wall(name, n, outer, inner, z0, z1, mat, parent, bevel=0.0):
    """A wall round a round or many-sided deck."""
    verts = []
    for r, z in ((outer, z0), (outer, z1), (inner, z1), (inner, z0)):
        verts += [(math.cos(a) * r, math.sin(a) * r, z) for a, _ in corners(n, r)]
    faces = [(s * n + k, s * n + (k + 1) % n, (s + 1) % 4 * n + (k + 1) % n, (s + 1) % 4 * n + k) for s in range(4) for k in range(n)]
    return solid(name, verts, faces, mat, parent, bevel)


def shingles(name, parent, middle, z0, r0, z1, r1, rows, sides, mat, curve=0.0):
    """A cone roof of overlapping, toothed rows. `curve` pulls its middle in, like a witch's hat."""
    def out(t):
        return r0 + (r1 - r0) * t - curve * math.sin(math.pi * t) * r0
    verts, faces, m = [], [], sides * 2
    for k in range(rows):
        t0, t1 = k / rows, (k + 1) / rows
        rb, rt = out(t0) * 1.06 + 0.008, out(t1)
        zb, zt = z0 + (z1 - z0) * t0, z0 + (z1 - z0) * t1
        base = len(verts)
        for j in range(m):
            a = (j + k % 2) * math.tau / m
            verts.append((middle[0] + math.cos(a) * rb, middle[1] + math.sin(a) * rb, zb - (0.028 if j % 2 else -0.006)))
        for j in range(m):
            a = (j + k % 2) * math.tau / m
            verts.append((middle[0] + math.cos(a) * rt, middle[1] + math.sin(a) * rt, zt + 0.004))
        faces += [(base + j, base + (j + 1) % m, base + m + (j + 1) % m, base + m + j) for j in range(m)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, mat, 0, parent)


def around(count, radius, turn=0.0):
    """(angle, x, y) of `count` places on a circle; the first one is in front."""
    return [(a, math.cos(a) * radius, math.sin(a) * radius) for a in (-math.pi / 2 + turn + k * math.tau / count for k in range(count))]


def tongue(name, foot, tall, wide, mat, parent, lean=(0.0, 0.0), sides=6):
    """One lick of fire."""
    foot = Vector(foot)
    places = ((0.0, 0.55), (0.18, 1.0), (0.42, 0.85), (0.7, 0.42), (1.0, 0.02))
    bend = lambda t: Vector((lean[0] * t * t + 0.12 * wide * math.sin(t * 7), lean[1] * t * t, tall * t))
    return tube(name, [foot + bend(t) for t, _ in places], [wide * w for _, w in places], mat, parent, sides)


def fire(prefix, loc, size, parent, tongues=5):
    """Orange licks round a yellow heart."""
    x, y, z = loc
    for k, (a, dx, dy) in enumerate(around(tongues, size * 0.3, 0.4)):
        tongue(f"{prefix}{k}", (x + dx, y + dy, z), size * (1.0 if k % 2 else 0.72), size * 0.25, "ember", parent,
               (dx * 0.9, dy * 0.9))
    tongue(f"{prefix}_heart", (x, y - size * 0.06, z), size * 1.3, size * 0.27, "flame", parent)


def pennon(name, foot, tall, mat, parent, side=1, size=0.2):
    """A small flag on a pole, flying sideways."""
    x, y, z = foot
    tube(f"{name}_pole", [(x, y, z), (x, y, z + tall)], 0.012, "wood", parent, 5)
    ball(f"{name}_knob", (x, y, z + tall), 0.022, "gold", parent, detail=0)
    top = z + tall - 0.02
    wave = [(0.0, 0.0), (0.35, 0.03), (0.7, -0.015), (1.0, 0.02)]
    verts = []
    for t, off in wave:
        half = size * 0.3 * (1 - 0.35 * t)
        verts += [(x + side * size * t, y + off - 0.006, top - size * 0.3 + half), (x + side * size * t, y + off - 0.006, top - size * 0.3 - half)]
    tip = len(verts)
    verts += [(x + side * size * 0.78, y + 0.0, top - size * 0.3)]
    faces = [(0, 2, 3, 1), (2, 4, 5, 3), (4, 6, tip), (4, tip, 5), (tip, 7, 5)]
    flag = bpy.data.meshes.new(name)
    flag.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, flag)
    bpy.context.collection.objects.link(obj)
    obj.modifiers.new("thick", "SOLIDIFY").thickness = 0.012
    _finish(obj, mat, 0, parent)
    flutter(obj, (x, y, top), (side, 0, 0), size, 0.035, 0.9)


def barrel(name, foot, tall, wide, mat, parent):
    x, y, z = foot
    tube(name, [(x, y, z), (x, y, z + tall * 0.5), (x, y, z + tall)], [wide * 0.82, wide, wide * 0.82], mat, parent, 9)
    for k, t in enumerate((0.22, 0.74)):
        hoop(f"{name}_hoop{k}", (x, y, z + tall * t), wide * 0.95, 0.009, "iron", parent, seg=9)


def crate(name, loc, size, turn, parent):
    x, y, z = loc
    box(name, (size, size, size), (x, y, z + size / 2), turn, "wood", parent, bevel=0.005)
    for k, s in enumerate((-1, 1)):
        box(f"{name}_slat{k}", (size * 1.06, size * 1.06, size * 0.14), (x, y, z + size * (0.5 + s * 0.38)), turn, "brass", parent, bevel=0)


class Mount:
    """A weapon's own axes: x to the side, `f` forward, `u` up, tilted up by `pitch` at `at`."""

    def __init__(self, parent, at, pitch_deg=0.0):
        self.parent, self.at, self.pitch = parent, Vector(at), math.radians(pitch_deg)
        self.forward = Vector((0, -math.cos(self.pitch), math.sin(self.pitch)))
        self.up = Vector((0, math.sin(self.pitch), math.cos(self.pitch)))

    def to(self, x, f, u):
        return self.at + Vector((x, 0, 0)) + self.forward * f + self.up * u

    def box(self, name, size, at, mat, bevel=0.0):
        return obox(name, size, self.to(*at), (-self.pitch, 0, 0), mat, self.parent, bevel)

    def tube(self, name, points, radii, mat, sides=6):
        return tube(name, [self.to(*p) for p in points], radii, mat, self.parent, sides)

    def bar(self, name, radius, f0, f1, mat, x=0.0, u=0.0, sides=12, r1=None):
        return self.tube(name, [(x, f0, u), (x, f1, u)], [radius, r1 if r1 is not None else radius], mat, sides)

    def hoop(self, name, at, radius, thick, mat, seg=18):
        return hoop(name, self.to(*at), radius, thick, mat, self.parent, (math.pi / 2 - self.pitch, 0, 0), seg)


def bow(m, prefix, f, u, span, deep, thick, mat, tips="brass", nut=None):
    """Two curved arms and a drawn string."""
    for s in (-1, 1):
        pts = [(s * span * 0.5 * t, f - deep * t * t + (deep * 0.35 if t == 1.0 else 0.0), u) for t in (0.0, 0.3, 0.6, 0.85, 1.0)]
        m.tube(f"{prefix}_arm{s}", pts, [thick, thick, thick * 0.85, thick * 0.65, thick * 0.4], mat, 6)
        m.box(f"{prefix}_wrap{s}", (thick * 1.3, thick * 2.5, thick * 2.5), (s * span * 0.1, f - deep * 0.05, u), tips)
        end = pts[-2]
        m.tube(f"{prefix}_string{s}", [end, (0, nut if nut is not None else f - deep - 0.14, u)], 0.0075, "canvas", 4)


def bolt(m, prefix, f0, f1, u, x=0.0, thick=0.016, head="iron", feather="pennant_red"):
    m.bar(f"{prefix}_shaft", thick, f0, f1, "canvas", x, u, 6)
    m.tube(f"{prefix}_head", [(x, f1 - 0.02, u), (x, f1 + 0.02, u), (x, f1 + 0.13, u)], [thick * 1.2, thick * 2.8, 0.001], head, 4)
    for k, (w, h) in enumerate(((thick * 7, 0.008), (0.008, thick * 7))):
        m.box(f"{prefix}_feather{k}", (w, 0.1, h), (x, f0 + 0.05, u), feather)


def deck(crown, n, r, wall="stone", floor="wood", teeth=10, lip="stone_lite", wall_h=0.07):
    """A flared platform with a floor, a parapet and its teeth; returns the floor's height."""
    prism("flare", n, r * 0.8, -0.13, 0.13, wall, crown, bevel=0, top_radius=r)
    for k, (a, x, y) in enumerate(around(teeth, r * 0.86, math.pi / teeth)):
        obox(f"corbel{k}", (0.055, 0.14, 0.09), (x, y, -0.05), (0, 0, a + math.pi / 2), lip, crown)
    prism("floor", n, r * 0.95, 0.0, 0.035, floor, crown, bevel=0)
    if floor == "wood":  # gaps between the boards
        for k in range(-3, 4):
            x = k * r * 0.25
            deep = 2 * math.sqrt(max(0.0, (r * 0.82) ** 2 - x * x))
            box(f"gap{k}", (0.012, deep, 0.006), (x, 0, 0.036), 0, "stone_dark", crown, bevel=0)
    ring_wall("parapet", n, r, r * 0.86, -0.01, wall_h, lip, crown, 0.006)
    rng = random.Random(n * 7 + teeth)
    for k, (a, x, y) in enumerate(around(teeth, r * 0.93, math.pi / teeth)):
        tall = rng.uniform(0.075, 0.095)
        box(f"tooth{k}", (math.tau * r / teeth * 0.56, r * 0.16, tall), (x, y, wall_h + tall / 2 - 0.005), a + math.pi / 2, wall if k % 3 else lip, crown, bevel=0.01)
    return 0.036


def ranks(crown, n, r, glow="rune", wall_h=0.07, teeth=10):
    """What tiers 2, 3 and 4 add to every platform."""
    t = tier_groups(crown)
    ring_wall("t2_band", n, r * 1.03, r * 0.98, 0.0, 0.03, "iron", t[2])
    for k, (a, x, y) in enumerate(around(teeth, r * 1.035)):
        ball(f"t2_rivet{k}", (x, y, 0.016), 0.02, "brass", t[2], detail=0)
    for k, (a, x, y) in enumerate(around(teeth, r * 0.93, math.pi / teeth)):  # a brass cap on every tooth
        prism(f"t3_cap{k}", 4, 0.07, wall_h + 0.08, 0.05, "brass", t[3], bevel=0, top_radius=0.012).location += Vector((x, y, 0))
    ring_wall("t4_gold", n, r * 1.045, r * 0.97, 0.034, 0.06, "gold", t[4])
    for k, (a, x, y) in enumerate(around(teeth // 2, r * 1.04)):
        tube(f"t4_gem{k}", [(x, y, -0.07), (x, y, 0.0), (x, y, 0.07)], [0.002, 0.034, 0.002], glow, t[4], 5)
    return t


def crown_of(name):
    root = _root(name)
    return root, empty("Crown", root)


def pedestal(crown, z, tall, wide=0.11, mat="wood"):
    """What an aiming weapon turns on."""
    prism("turntable", 12, wide * 1.7, z, 0.035, "iron", crown, bevel=0)
    prism("pillar", 8, wide, z + 0.03, tall, mat, crown, bevel=0, top_radius=wide * 0.7)


# ---------------------------------------------------- crossbows and ballistas ------

def build_top_round(x=0.0):
    """Archer Tower: a strong crossbow, arrows at hand, a blue pennon."""
    root, crown = crown_of("top_round")
    r = 0.5
    z = deck(crown, 20, r)
    pedestal(crown, z, 0.13)
    m = Mount(crown, (0, 0.02, z + 0.22), 10)
    m.box("stock", (0.085, 0.66, 0.075), (0, -0.03, 0), "wood", 0.01)
    m.box("rail", (0.03, 0.5, 0.02), (0, 0.04, 0.045), "iron")
    bow(m, "bow", 0.24, 0.03, 0.84, 0.17, 0.034, "brass", "iron", nut=-0.14)
    bolt(m, "bolt", -0.14, 0.34, 0.07)
    m.box("nose", (0.12, 0.07, 0.11), (0, 0.27, 0.0), "brass", 0.008)
    m.tube("winch", [(-0.14, -0.27, 0), (0.14, -0.27, 0)], 0.028, "iron", 8)
    for s in (-1, 1):
        m.tube(f"handle{s}", [(s * 0.14, -0.33, -0.05), (s * 0.14, -0.21, 0.06)], 0.012, "brass", 5)
    barrel("quiver", (0.27, 0.2, z), 0.15, 0.075, "wood", crown)
    for k in range(5):
        a = k * 1.3
        foot = Vector((0.27 + math.cos(a) * 0.035, 0.2 + math.sin(a) * 0.035, z + 0.1))
        tip = foot + Vector((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.17))
        tube(f"arrow{k}", [foot, tip], 0.007, "canvas", crown, 4)
        tube(f"feather{k}", [tip - Vector((0, 0, 0.05)), tip], [0.02, 0.014], "pennant_red" if k % 2 else "canvas", crown, 4)
    pennon("flag", (-0.33, 0.27, z), 0.55, "pennant", crown, 1, 0.24)
    ranks(crown, 20, r)
    root.location.x = x
    return root


def build_weapon_volley(x=0.0):
    """Volley Crossbow: two bows over each other, five bolts at once, a magazine on top."""
    root, crown = crown_of("weapon_volley")
    r = 0.5
    z = deck(crown, 8, r, "stone_dark", "stone", 8, "stone")
    for s in (-1, 1):  # mantlets at the sides
        for k, y in enumerate((-0.12, 0.13)):
            obox(f"plank{s}{k}", (0.045, 0.2, 0.25), (s * 0.43, y, 0.17), (0, s * 0.16, 0), "pennant_red", crown, 0.008)
            obox(f"boss{s}{k}", (0.06, 0.07, 0.07), (s * 0.455, y, 0.18), (0, s * 0.16, 0), "brass", crown)
    pedestal(crown, z, 0.11, 0.13)
    m = Mount(crown, (0, 0.04, z + 0.2), 10)
    m.box("bed", (0.3, 0.52, 0.06), (0, 0.0, 0), "wood", 0.01)
    for k, u in enumerate((0.03, 0.15)):
        bow(m, f"bow{k}", 0.25 - k * 0.05, u, 0.86 - k * 0.16, 0.16, 0.03, "pennant_red" if k else "wood", "iron", nut=-0.12)
    for k in range(5):
        bolt(m, f"bolt{k}", -0.14, 0.33 - abs(k - 2) * 0.03, 0.055, (k - 2) * 0.06, 0.013)
    m.box("magazine", (0.3, 0.2, 0.15), (0, -0.1, 0.17), "wood", 0.012)
    for k, f in enumerate((-0.17, -0.03)):
        m.box(f"strap{k}", (0.315, 0.03, 0.165), (0, f, 0.17), "iron")
    for k in range(4):
        m.tube(f"spare{k}", [((k - 1.5) * 0.065, -0.2, 0.26), ((k - 1.5) * 0.065, 0.02, 0.26)], [0.02, 0.012], "canvas", 5)
    m.tube("lever", [(0.18, -0.16, 0.08), (0.22, -0.34, 0.25)], 0.018, "iron", 6)
    ball("grip", m.to(0.22, -0.35, 0.26), 0.035, "pennant_red", crown, detail=0)
    ranks(crown, 8, r, "flame", teeth=8)
    root.location.x = x
    return root


def build_weapon_skyhook(x=0.0):
    """Skyhook Ballista: a grapple aimed at the sky, its rope on a great reel."""
    root, crown = crown_of("weapon_skyhook")
    r = 0.5
    z = deck(crown, 20, r, "stone", "stone", 8)
    for s in (-1, 1):
        tube(f"leg{s}", [(s * 0.22, 0.2, z), (s * 0.1, 0.03, z + 0.3)], 0.032, "wood", crown, 6)
        tube(f"foreleg{s}", [(s * 0.22, -0.2, z), (s * 0.1, 0.0, z + 0.3)], 0.032, "wood", crown, 6)
        obox(f"shoe{s}", (0.1, 0.52, 0.04), (s * 0.22, 0, z + 0.02), (0, 0, 0), "iron", crown, 0.006)
    m = Mount(crown, (0, 0.0, z + 0.34), 26)
    m.box("stock", (0.1, 0.72, 0.08), (0, 0.0, 0), "wood", 0.01)
    m.box("rail", (0.035, 0.6, 0.02), (0, 0.06, 0.048), "brass")
    bow(m, "bow", 0.25, 0.03, 0.9, 0.2, 0.036, "pennant", "gold", nut=-0.16)
    m.bar("shaft", 0.022, -0.16, 0.48, "iron", 0, 0.08, 8)
    for k in range(4):  # the grapple
        a = k * math.tau / 4 + 0.78
        c, s = math.cos(a), math.sin(a)
        m.tube(f"claw{k}", [(0, 0.44, 0.08), (c * 0.07, 0.52, 0.08 + s * 0.07), (c * 0.13, 0.47, 0.08 + s * 0.13), (c * 0.14, 0.37, 0.08 + s * 0.14)],
               [0.022, 0.024, 0.018, 0.002], "stone_lite", 5)
    m.tube("spike", [(0, 0.47, 0.08), (0, 0.6, 0.08)], [0.024, 0.002], "stone_lite", 5)
    tube("reel", [(-0.15, 0.29, z + 0.15), (0.15, 0.29, z + 0.15)], 0.1, "canvas", crown, 12)
    for k in range(5):
        hoop(f"coil{k}", (-0.12 + k * 0.06, 0.29, z + 0.15), 0.103, 0.017, "canvas", crown, (0, math.pi / 2, 0), 12)
    for s in (-1, 1):
        tube(f"flange{s}", [(s * 0.15, 0.29, z + 0.15), (s * 0.185, 0.29, z + 0.15)], 0.145, "brass", crown, 12)
    tube("line", [(0, 0.24, z + 0.24), (0, 0.2, z + 0.34), m.to(0, -0.14, 0.09)], 0.012, "canvas", crown, 5)
    ranks(crown, 20, r, "rune", teeth=8)
    root.location.x = x
    return root


def build_weapon_ballista(x=0.0):
    """Piercing Ballista: two sprung drums throw an iron lance past a shield."""
    root, crown = crown_of("weapon_ballista")
    r = 0.52
    z = deck(crown, 20, r, "stone_dark", "stone", 10)
    pedestal(crown, z, 0.1, 0.15, "iron")
    m = Mount(crown, (0, 0.05, z + 0.21), 9)
    m.box("bed", (0.13, 0.86, 0.085), (0, 0.0, 0), "wood", 0.012)
    m.box("rail", (0.05, 0.78, 0.025), (0, 0.04, 0.05), "brass")
    for s in (-1, 1):
        for k, u in enumerate((-0.06, 0.21)):
            m.box(f"frame{s}{k}", (0.19, 0.17, 0.045), (s * 0.18, 0.2, u), "iron", 0.008)
        m.tube(f"skein{s}", [(s * 0.18, 0.2, -0.04), (s * 0.18, 0.2, 0.075), (s * 0.18, 0.2, 0.19)], [0.062, 0.045, 0.062], "canvas", 10)
        for k, u in enumerate((-0.09, 0.245)):
            m.tube(f"cap{s}{k}", [(s * 0.18, 0.2, u - 0.015), (s * 0.18, 0.2, u + 0.02)], 0.07, "gold", 10)
        m.tube(f"arm{s}", [(s * 0.18, 0.2, 0.08), (s * 0.36, 0.12, 0.08), (s * 0.5, -0.02, 0.08)], [0.036, 0.03, 0.018], "wood", 6)
        m.tube(f"string{s}", [(s * 0.49, 0.0, 0.08), (0, -0.24, 0.08)], 0.009, "canvas", 4)
        m.box(f"shield{s}", (0.17, 0.035, 0.28), (s * 0.19, 0.31, 0.07), "pennant", 0.01)
        m.box(f"shield_rim{s}", (0.185, 0.03, 0.03), (s * 0.19, 0.325, 0.2), "gold")
        m.box(f"shield_boss{s}", (0.07, 0.04, 0.07), (s * 0.19, 0.325, 0.07), "gold", 0.01)
    bolt(m, "lance", -0.26, 0.56, 0.085, 0.0, 0.025, "stone_lite", "pennant")
    for k, f in enumerate((0.06, 0.4)):
        m.hoop(f"lance_ring{k}", (0, f, 0.085), 0.03, 0.01, "gold", 8)
    m.tube("winch", [(-0.17, -0.36, 0), (0.17, -0.36, 0)], 0.035, "iron", 8)
    for s in (-1, 1):
        for k in range(2):
            a = k * math.pi / 2 + 0.5
            m.tube(f"spoke{s}{k}", [(s * 0.17, -0.36 - math.cos(a) * 0.09, -math.sin(a) * 0.09), (s * 0.17, -0.36 + math.cos(a) * 0.09, math.sin(a) * 0.09)], 0.012, "brass", 5)
    ranks(crown, 20, r, "rune")
    root.location.x = x
    return root


def build_top_triangle(x=0.0):
    """Longshot Sniper: a long rifle-bow with a brass scope in a lookout's nest."""
    root, crown = crown_of("top_triangle")
    r = 0.46
    prism("flare", 6, r * 0.5, -0.16, 0.16, "wood", crown, bevel=0, top_radius=r)
    prism("floor", 6, r, 0.0, 0.04, "wood", crown)
    for k in range(-2, 3):
        box(f"gap{k}", (0.012, 2 * math.sqrt((r * 0.84) ** 2 - (k * 0.14) ** 2), 0.006), (k * 0.14, 0, 0.041), 0, "stone_dark", crown, bevel=0)
    for k, (a, rad) in enumerate(corners(6, r * 0.94)):
        post = (math.cos(a) * rad, math.sin(a) * rad)
        back = post[1] > 0.1
        tube(f"post{k}", [(*post, 0.0), (*post, 0.62 if back else 0.2)], 0.025, "wood", crown, 6)
    for k, (a, ap, w) in enumerate(face_frames(6, r * 0.94)):
        if k == 0:
            continue
        for j, h in enumerate((0.1, 0.18)):
            box(f"rail{k}{j}", (w, 0.022, 0.03), (math.cos(a) * ap, math.sin(a) * ap, h), a + math.pi / 2, "wood", crown, bevel=0)
    # A lean-to of green canvas over the back half, so the rifle stays in view.
    roof = [(-0.47, 0.5, 0.52), (0.47, 0.5, 0.52), (0.4, 0.05, 0.72), (-0.4, 0.05, 0.72)]
    solid("canopy", roof + [(a, b, c - 0.025) for a, b, c in roof],
          [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "toad", crown)
    for k in range(7):  # its scalloped front edge, in two colours
        solid(f"edge{k}", [(-0.4 + k * 0.1143, 0.045, 0.725), (-0.4 + (k + 1) * 0.1143, 0.045, 0.725), (-0.4 + (k + 0.5) * 0.1143, 0.03, 0.64)],
              [(0, 1, 2)], "canvas" if k % 2 else "toad", crown)
    for s in (-1, 1):
        tube(f"prop{s}", [(s * 0.38, 0.06, 0.04), (s * 0.38, 0.06, 0.71)], 0.02, "wood", crown, 5)
    m = Mount(crown, (0, -0.08, 0.27), 8)
    m.box("stock", (0.06, 0.52, 0.065), (0, -0.05, 0), "wood", 0.01)
    m.box("butt", (0.055, 0.16, 0.12), (0, -0.35, -0.035), "wood", 0.015)
    m.bar("gun", 0.024, 0.1, 0.68, "iron", 0, 0.025, 8)
    m.bar("muzzle", 0.038, 0.62, 0.7, "brass", 0, 0.025, 8)
    bow(m, "bow", 0.2, 0.02, 0.5, 0.1, 0.022, "iron", "brass", nut=-0.1)
    m.bar("scope", 0.034, -0.2, 0.1, "brass", 0, 0.11, 10)
    m.bar("scope_front", 0.047, 0.08, 0.14, "gold", 0, 0.11, 10)
    m.bar("lens", 0.038, 0.135, 0.146, "rune", 0, 0.11, 10)
    for s in (-1, 1):
        tube(f"bipod{s}", [m.to(0, 0.28, 0.0), (s * 0.13, -0.36, 0.04)], 0.014, "iron", crown, 5)
    crate("ammo", (0.25, 0.14, 0.04), 0.13, 0.3, crown)
    pennon("flag", (-0.38, 0.06, 0.7), 0.26, "pennant_red", crown, -1, 0.17)
    t = tier_groups(crown)
    ring_wall("t2_band", 6, r * 1.04, r * 0.98, 0.0, 0.035, "iron", t[2])
    for k, (a, rad) in enumerate(corners(6, r * 0.94)):
        prism(f"t3_cap{k}", 4, 0.045, 0.62 if math.sin(a) * rad > 0.1 else 0.2, 0.05, "brass", t[3], bevel=0, top_radius=0.01).location += Vector(
            (math.cos(a) * rad, math.sin(a) * rad, 0))
    ring_wall("t4_gold", 6, r * 1.05, r * 0.98, 0.036, 0.055, "gold", t[4])
    root.location.x = x
    return root


# ------------------------------------------------------------------- guns ------

def gun(m, prefix, length, wide, mat, bands, mouth=1.35):
    """A cast barrel: swelling breech, bands, flared mouth with a dark bore."""
    m.tube(prefix, [(0, -length * 0.42, 0), (0, -length * 0.36, 0), (0, -length * 0.1, 0), (0, length * 0.42, 0), (0, length * 0.5, 0), (0, length * 0.56, 0)],
           [wide * 0.7, wide * 1.2, wide * 1.1, wide * 0.82, wide * mouth, wide * mouth * 0.94], mat, 14)
    for k, (f, w) in enumerate(((-0.3, 1.24), (-0.05, 1.12), (0.22, 1.0), (0.41, 0.95))):
        m.bar(f"{prefix}_band{k}", wide * w, f * length, f * length + wide * 0.34, bands, sides=14)
    m.bar(f"{prefix}_bore", wide * 0.78, length * 0.55, length * 0.566, "stone_dark", sides=12)
    ball(f"{prefix}_knob", m.to(0, -length * 0.48, 0), wide * 0.48, bands, m.parent, detail=0)


def wheel(prefix, parent, at, radius, wide, mat="wood", spokes=6):
    x, y, z = at
    hoop(f"{prefix}_rim", at, radius, wide, mat, parent, (0, math.pi / 2, 0), 16)
    hoop(f"{prefix}_tyre", at, radius + wide * 0.85, wide * 0.4, "iron", parent, (0, math.pi / 2, 0), 16)
    for k in range(spokes // 2):
        a = k * math.tau / spokes
        c, s = math.cos(a) * radius, math.sin(a) * radius
        tube(f"{prefix}_spoke{k}", [(x, y - c, z - s), (x, y + c, z + s)], wide * 0.55, mat, parent, 4)
    tube(f"{prefix}_hub", [(x - 0.045, y, z), (x + 0.045, y, z)], radius * 0.28, "brass", parent, 8)


def build_weapon_siege(x=0.0):
    """Siege Cannon: a great bronze-banded gun on its carriage, shot and powder beside it."""
    root, crown = crown_of("weapon_siege")
    n, r = 8, 0.55
    z = deck(crown, n, r, "wood", "wood", 8, "iron", 0.06)
    for s in (-1, 1):
        solid(f"cheek{s}", [(s * a, b, c) for a in (0.13, 0.19) for b, c in ((-0.26, z), (0.36, z), (0.36, z + 0.1), (0.06, z + 0.22), (-0.16, z + 0.3), (-0.26, z + 0.27))],
              [tuple(range(6)), tuple(range(6, 12))] + [(k, (k + 1) % 6, (k + 1) % 6 + 6, k + 6) for k in range(6)], "pennant_red", crown, 0.008)
        wheel(f"wheel{s}", crown, (s * 0.26, -0.08, z + 0.17), 0.14, 0.026)
        box(f"bracket{s}", (0.085, 0.09, 0.05), (s * 0.16, -0.14, z + 0.3), 0, "brass", crown, bevel=0.006)
    box("axle", (0.5, 0.06, 0.06), (0, -0.08, z + 0.17), 0, "iron", crown, bevel=0)
    m = Mount(crown, (0, -0.08, z + 0.33), 13)
    gun(m, "gun", 0.94, 0.115, "iron", "brass")
    m.tube("trunnion", [(-0.19, -0.02, 0), (0.19, -0.02, 0)], 0.035, "iron", 8)
    m.tube("fuse", [(0, -0.28, 0.13), (0.02, -0.3, 0.19), (0.05, -0.34, 0.22)], 0.01, "canvas", 5)
    ball("spark", m.to(0.055, -0.345, 0.225), 0.026, "ember", crown, detail=0)
    for k, (px, py, pz) in enumerate(((0.33, 0.22, 0), (0.42, 0.13, 0), (0.33, 0.1, 0), (0.37, 0.16, 0.075))):  # shot, stacked
        ball(f"shot{k}", (px, py, z + 0.05 + pz), 0.054, "iron", crown)
    barrel("powder", (-0.34, 0.2, z), 0.17, 0.08, "wood", crown)
    tube("powder_top", [(-0.34, 0.2, z + 0.168), (-0.34, 0.2, z + 0.176)], 0.055, "stone_dark", crown, 9)
    t = ranks(crown, n, r, "flame", 0.06, 8)
    m.parent = t[3]
    for k in range(8):  # a crown of teeth round the mouth
        a = k * math.tau / 8
        c, s = math.cos(a) * 0.15, math.sin(a) * 0.15
        m.tube(f"t3_tooth{k}", [(c, 0.46, s), (c * 1.35, 0.58, s * 1.35)], [0.026, 0.002], "gold", 4)
    root.location.x = x
    return root


def build_weapon_trebuchet(x=0.0):
    """Stonehurler Trebuchet: the long arm drawn down, a boulder in its sling, the weight up in the frame."""
    root, crown = crown_of("weapon_trebuchet")
    n, r = 6, 0.56
    z = deck(crown, n, r, "stone_dark", "stone", 6, "stone_lite", 0.045)
    axle = Vector((0, -0.1, z + 0.6))
    for s in (-1, 1):
        for k, y in enumerate((-0.36, 0.2)):
            tube(f"leg{s}{k}", [(s * 0.27, y, z), (s * 0.19, axle.y, axle.z + 0.04)], 0.035, "wood", crown, 6)
        tube(f"brace{s}", [(s * 0.245, -0.28, z + 0.2), (s * 0.245, 0.11, z + 0.2)], 0.024, "wood", crown, 6)
        box(f"sill{s}", (0.07, 0.72, 0.05), (s * 0.27, -0.04, z + 0.025), 0, "iron", crown, bevel=0.006)
        ball(f"joint{s}", (s * 0.19, axle.y, axle.z + 0.04), 0.055, "brass", crown, detail=0)
    tube("axle", [(-0.25, axle.y, axle.z + 0.02), (0.25, axle.y, axle.z + 0.02)], 0.028, "iron", crown, 8)
    low, high = Vector((0, 0.56, z + 0.17)), Vector((0, -0.4, z + 0.86))  # the arm, drawn down at the back
    tube("arm", [low, axle + Vector((0, 0, 0.02)), high], [0.032, 0.058, 0.062], "brass", crown, 7)
    for k, t in enumerate((0.25, 0.5, 0.78)):
        at = low.lerp(high, t)
        tube(f"bind{k}", [low.lerp(high, t - 0.02), low.lerp(high, t + 0.025)], 0.052 + k * 0.004, "canvas", crown, 7)
    # The counterweight: an iron-strapped chest of stones.
    tube("hanger", [high, high - Vector((0, 0.0, 0.16))], 0.02, "iron", crown, 5)
    cx, cy, cz = high - Vector((0, 0, 0.3))
    box("chest", (0.3, 0.22, 0.24), (cx, cy, cz), 0, "pennant_red", crown, bevel=0.012)
    for k, s in enumerate((-1, 1)):
        box(f"strap{k}", (0.04, 0.235, 0.255), (cx + s * 0.09, cy, cz), 0, "iron", crown, bevel=0)
    box("chest_rim", (0.325, 0.245, 0.04), (cx, cy, cz + 0.11), 0, "brass", crown, bevel=0.004)
    rng = random.Random(4)
    for k in range(5):
        lump(f"ballast{k}", (cx - 0.1 + k * 0.05, cy + (k % 2 - 0.5) * 0.1, cz + 0.14), 0.055, "stone", crown, rng, 0.14)
    for s in (-1, 1):
        tube(f"sling{s}", [low, (s * 0.075, 0.42, z + 0.13)], 0.009, "canvas", crown, 4)
    load = empty("Load", crown, (0, 0.38, z + 0.13))
    lump("boulder", (0, 0, 0), 0.115, "stone_lite", load, rng, 0.1)
    for k, (px, py) in enumerate(((0.34, 0.3), (0.4, 0.18), (-0.36, 0.28))):
        lump(f"spare{k}", (px, py, z + 0.06), 0.075, "stone" if k % 2 else "stone_lite", crown, rng, 0.14)
    ranks(crown, n, r, "flame", 0.045, 6)
    root.location.x = x
    return root


def build_weapon_railgun(x=0.0):
    """Railgun Emplacement: two gold rails with light running between them."""
    root, crown = crown_of("weapon_railgun")
    r = 0.5
    prism("flare", 6, r * 0.55, -0.16, 0.16, "iron", crown, bevel=0, top_radius=r)
    prism("deck", 6, r, 0.0, 0.05, "stone_dark", crown)
    ring_wall("lip", 6, r * 1.03, r * 0.88, -0.01, 0.08, "iron", crown, 0.008)
    for k, (a, rad) in enumerate(corners(6, r * 0.96)):
        prism(f"pylon{k}", 6, 0.06, 0.05, 0.13, "brass", crown, bevel=0, top_radius=0.045).location += Vector((math.cos(a) * rad, math.sin(a) * rad, 0))
        ball(f"light{k}", (math.cos(a) * rad, math.sin(a) * rad, 0.19), 0.036, "rune", crown, detail=0)
    prism("turret", 10, 0.27, 0.05, 0.12, "iron", crown, top_radius=0.21)
    hoop("turret_ring", (0, 0, 0.08), 0.28, 0.018, "gold", crown, seg=20)
    m = Mount(crown, (0, 0.06, 0.3), 9)
    m.box("housing", (0.32, 0.36, 0.2), (0, -0.14, 0), "iron", 0.03)
    m.box("housing_top", (0.2, 0.26, 0.05), (0, -0.14, 0.115), "pennant", 0.01)
    for s in (-1, 1):
        m.box(f"rail{s}", (0.055, 0.86, 0.11), (s * 0.085, 0.28, 0), "gold", 0.01)
        m.box(f"rail_edge{s}", (0.03, 0.8, 0.05), (s * 0.122, 0.28, 0), "iron", 0)
        m.tube(f"prong{s}", [(s * 0.085, 0.7, 0), (s * 0.1, 0.82, 0), (s * 0.055, 0.92, 0)], [0.05, 0.035, 0.004], "brass", 5)
        m.tube(f"cell{s}", [(s * 0.2, -0.28, 0.02), (s * 0.2, 0.0, 0.02)], 0.065, "brass", 10)
        m.tube(f"cell_glow{s}", [(s * 0.2, -0.2, 0.02), (s * 0.2, -0.08, 0.02)], 0.071, "rune", 10)
        tube(f"cable{s}", [m.to(s * 0.2, -0.28, 0), (s * 0.3, 0.38, 0.2), (s * 0.25, 0.34, 0.06)], 0.02, "stone_dark", crown, 6)
    m.box("light", (0.045, 0.8, 0.04), (0, 0.27, 0), "rune")
    for k in range(4):
        m.box(f"clamp{k}", (0.27 - k * 0.014, 0.05, 0.16), (0, 0.06 + k * 0.17, 0), "iron", 0.012)
        m.box(f"clamp_gold{k}", (0.1, 0.055, 0.17), (0, 0.06 + k * 0.17, 0), "gold", 0.006)
    t = tier_groups(crown)
    ring_wall("t2_band", 6, r * 1.06, r * 1.0, 0.01, 0.04, "brass", t[2])
    m.parent = t[3]
    for s in (-1, 1):
        m.box(f"t3_fin{s}", (0.02, 0.24, 0.17), (s * 0.13, -0.18, 0.15), "gold")
    ring_wall("t4_gold", 6, r * 1.06, r * 0.86, 0.078, 0.095, "gold", t[4])
    m.parent = t[4]
    for k in range(2):
        m.hoop(f"t4_ring{k}", (0, 0.32 + k * 0.28, 0), 0.19 - k * 0.03, 0.014, "rune", 20)
    root.location.x = x
    return root


def build_top_square(x=0.0):
    """Bulwark: a small keep with great shields on its walls and a squat mortar inside."""
    root, crown = crown_of("top_square")
    keep(root, crown, "pennant", False)
    root.location.x = x
    return root


def build_weapon_warbreaker(x=0.0):
    """Warbreaker: the same keep armed for war: spikes, red shields and a spiked iron ram."""
    root, crown = crown_of("weapon_warbreaker")
    keep(root, crown, "pennant_red", True)
    root.location.x = x
    return root


def keep(walls, crown, colour, war):
    """Walls that stand still and, in the Crown, the gun that turns inside them."""
    half = 0.43
    r = half * math.sqrt(2)
    wall, lite = ("stone_dark", "stone") if war else ("stone", "stone_lite")
    prism("flare", 4, r * 0.84, -0.12, 0.12, wall, walls, bevel=0, top_radius=r)
    prism("floor", 4, r * 0.95, 0.0, 0.035, "stone_dark" if not war else "wood", walls, bevel=0)
    for k, (a, ap, w) in enumerate(face_frames(4, r)):
        c, s, turn = math.cos(a), math.sin(a), a + math.pi / 2
        box(f"wall{k}", (w, 0.08, 0.11), (c * (ap - 0.03), s * (ap - 0.03), 0.055), turn, lite, walls, bevel=0.008)
        side = Vector((-s, c, 0))
        for j in (-1, 1):
            p = Vector((c * (ap - 0.03), s * (ap - 0.03), 0.145)) + side * j * 0.17
            box(f"tooth{k}{j}", (0.13, 0.085, 0.09), tuple(p), turn, wall if war else lite, walls, bevel=0.01)
        # A kite shield on every wall.
        out = ap + 0.03
        shape = [(-0.12, 0.13), (0.0, 0.16), (0.12, 0.13), (0.11, -0.02), (0.0, -0.16), (-0.11, -0.02)]
        for name, grow, off, mat in (("rim", 1.18, 0.0, "iron" if war else "brass"), ("face", 1.0, 0.018, colour), ("boss", 0.34, 0.034, "gold")):
            ring = [Vector((c, s, 0)) * (out + off + d) + side * u * grow + Vector((0, 0, 0.05 + v * grow)) for d in (0.0, 0.025) for u, v in shape]
            solid(f"shield_{name}{k}", ring, [tuple(range(6)), tuple(range(6, 12))] + [(i, (i + 1) % 6, (i + 1) % 6 + 6, i + 6) for i in range(6)], mat, walls)
    for k, (a, rad) in enumerate(corners(4, r * 0.93)):
        px, py = math.cos(a) * rad, math.sin(a) * rad
        prism(f"turret{k}", 8, 0.1, -0.06, 0.28, wall, walls, top_radius=0.1).location += Vector((px, py, 0))
        prism(f"turret_lip{k}", 8, 0.12, 0.2, 0.04, lite, walls, bevel=0).location += Vector((px, py, 0))
        if war:
            tube(f"spike{k}", [(px, py, 0.24), (px, py, 0.3), (px * 1.05, py * 1.05, 0.47)], [0.075, 0.06, 0.002], "iron", walls, 6)
        else:
            shingles(f"hat{k}", walls, (px, py), 0.24, 0.13, 0.43, 0.01, 3, 8, colour)
            ball(f"hat_knob{k}", (px, py, 0.44), 0.024, "gold", walls, detail=0)
    prism("turntable", 12, 0.23, 0.035, 0.035, "iron", crown, bevel=0)
    for s in (-1, 1):
        box(f"cheek{s}", (0.06, 0.3, 0.17), (s * 0.16, 0.03, 0.14), 0, "wood", crown, bevel=0.01)
    if war:
        m = Mount(crown, (0, 0.05, 0.27), 12)
        m.box("bed", (0.24, 0.5, 0.08), (0, 0, -0.06), "wood", 0.012)
        m.bar("ram", 0.085, -0.3, 0.26, "wood", sides=10)
        for k, f in enumerate((-0.22, -0.02, 0.18)):
            m.bar(f"ram_band{k}", 0.095, f, f + 0.045, "iron", sides=10)
        rng = random.Random(2)
        lump("head", tuple(m.to(0, 0.37, 0)), 0.17, "iron", crown, rng, 0.02)
        for k, d in enumerate(((0, 1, 0), (0.75, 0.55, 0.2), (-0.75, 0.55, 0.2), (0.3, 0.5, 0.8), (-0.3, 0.5, 0.8), (0.9, -0.2, 0.3), (-0.9, -0.2, 0.3), (0, -0.1, 1), (0, 0.6, -0.8))):
            d = Vector(d).normalized()
            m.tube(f"thorn{k}", [tuple(Vector((0, 0.37, 0)) + d * 0.14), tuple(Vector((0, 0.37, 0)) + d * 0.27)], [0.045, 0.002], "stone_lite", 5)
        horn("horn_l", -1, (-0.16, 0.16, 0.24), "bone", crown, 0.9)
        horn("horn_r", 1, (0.16, 0.16, 0.24), "bone", crown, 0.9)
    else:
        m = Mount(crown, (0, 0.03, 0.25), 38)
        gun(m, "mortar", 0.42, 0.13, "iron", "brass", 1.25)
        ball("shot", (0.27, 0.22, 0.09), 0.06, "stone_lite", crown)
        ball("shot2", (0.2, 0.29, 0.09), 0.06, "stone_lite", crown)
    t = tier_groups(walls)
    ring_wall("t2_band", 4, r * 1.03, r * 0.99, -0.02, 0.015, "iron", t[2])
    for k, (a, rad) in enumerate(corners(4, r * 0.93)):
        hoop(f"t3_ring{k}", (math.cos(a) * rad, math.sin(a) * rad, 0.13), 0.1, 0.018, "brass", t[3], seg=8)
    ring_wall("t4_gold", 4, r * 1.04, r * 0.98, 0.1, 0.12, "gold", t[4])


# --------------------------------------------------------------- elements ------

def build_weapon_firebolt(x=0.0):
    """Firebolt Turret: a red-tiled hearth with a fire in its iron basket and a dragon's mouth in front."""
    root, crown = crown_of("weapon_firebolt")
    r = 0.5
    deck(crown, 16, r, "stone_dark", "stone_dark", 8, "stone", 0.05)
    shingles("roof", crown, (0, 0), 0.03, 0.43, 0.24, 0.2, 3, 12, "pennant_red")
    for k, (a, x0, y0) in enumerate(around(6, 0.43, math.pi / 6)):
        tube(f"rib{k}", [(x0, y0, 0.05), (x0 * 0.5, y0 * 0.5, 0.26)], 0.02, "brass", crown, 5)
    prism("neck", 10, 0.19, 0.22, 0.07, "stone_dark", crown, bevel=0, top_radius=0.16)
    prism("bowl", 10, 0.15, 0.28, 0.1, "iron", crown, bevel=0, top_radius=0.24)
    hoop("bowl_rim", (0, 0, 0.38), 0.24, 0.02, "brass", crown, seg=12)
    for k, (a, x0, y0) in enumerate(around(5, 0.24, 0.63)):
        tube(f"claw{k}", [(x0, y0, 0.3), (x0 * 1.25, y0 * 1.25, 0.42), (x0 * 1.0, y0 * 1.0, 0.56)], [0.026, 0.022, 0.003], "iron", crown, 5)
    ball("coals", (0, 0, 0.36), 0.2, "ember", crown, 0.3)
    fire("fire", (0, 0, 0.38), 0.4, crown)
    # The mouth the bolts come from.
    m = Mount(crown, (0, -0.2, 0.25), 6)
    m.box("jaw_up", (0.17, 0.24, 0.06), (0, 0.16, 0.06), "iron", 0.015)
    m.box("jaw_low", (0.15, 0.2, 0.045), (0, 0.13, -0.055), "iron", 0.012)
    m.tube("throat", [(0, 0.06, 0), (0, 0.2, 0)], [0.05, 0.055], "ember", 8)
    for s in (-1, 1):
        m.tube(f"ear{s}", [(s * 0.07, 0.05, 0.07), (s * 0.14, -0.08, 0.16)], [0.03, 0.002], "brass", 5)
        ball(f"eye{s}", m.to(s * 0.06, 0.18, 0.1), 0.021, "flame", crown, detail=0)
        for k in range(2):
            m.tube(f"fang{s}{k}", [(s * 0.055, 0.25 - k * 0.07, 0.04), (s * 0.055, 0.25 - k * 0.07, -0.025)], [0.014, 0.002], "bone", 4)
    ranks(crown, 16, r, "ember", 0.05, 8)
    root.location.x = x
    return root


def build_weapon_firestorm(x=0.0):
    """Firestorm Spire: black claws hold a small sun over a ring of fires."""
    root, crown = crown_of("weapon_firestorm")
    r = 0.53
    deck(crown, 16, r, "stone_dark", "stone_dark", 8, "brass", 0.05)
    shingles("skirt", crown, (0, 0), 0.02, 0.45, 0.17, 0.27, 2, 14, "pennant_red")
    prism("altar", 8, 0.28, 0.12, 0.12, "stone_dark", crown, top_radius=0.2)
    hoop("lava", (0, 0, 0.24), 0.18, 0.03, "ember", crown, seg=16)
    for k, (a, x0, y0) in enumerate(around(5, 1.0, math.pi / 5)):
        pts = [(x0 * out, y0 * out, z) for out, z in ((0.25, 0.12), (0.4, 0.32), (0.4, 0.58), (0.27, 0.8), (0.12, 0.86))]
        tube(f"claw{k}", pts, [0.06, 0.055, 0.045, 0.028, 0.003], "iron", crown, 6)
        hoop(f"claw_band{k}", pts[1], 0.056, 0.014, "gold", crown, seg=8)
    sun = empty("Spin", crown, (0, 0, 0.56))
    ball("sun", (0, 0, 0), 0.17, "flame", sun)
    for k in range(9):  # licks that fly round it
        a = k * math.tau / 3 + k * 0.23
        z = -0.1 + 0.025 * k
        out = math.sqrt(max(0.01, 0.19 ** 2 - z * z))
        pts = [(math.cos(a + j * 0.3) * (out + j * 0.018), math.sin(a + j * 0.3) * (out + j * 0.018), z + j * 0.03) for j in range(4)]
        tube(f"lick{k}", pts, [0.045, 0.05, 0.03, 0.002], "ember", sun, 5)
    tongue("plume", (0, 0, 0.66), 0.34, 0.1, "ember", crown)
    for k, (a, x0, y0) in enumerate(around(8, 0.455)):
        tongue(f"torch{k}", (x0, y0, 0.05), 0.16 if k % 2 else 0.2, 0.038, "ember" if k % 2 else "flame", crown)
    ranks(crown, 16, r, "ember", 0.05, 8)
    root.location.x = x
    return root


def build_weapon_frost(x=0.0):
    """Frostbolt Turret: a snowed-in blue roof, icicles round its edge, a great crystal on top."""
    root, crown = crown_of("weapon_frost")
    r = 0.5
    deck(crown, 12, r, "stone", "stone_dark", 8, "stone_lite", 0.04)
    shingles("roof", crown, (0, 0), 0.05, 0.5, 0.34, 0.15, 4, 12, "warden", 0.1)
    for k, (a, x0, y0) in enumerate(around(8, 0.49, 0.2)):
        tube(f"icicle{k}", [(x0 * 1.05, y0 * 1.05, 0.05), (x0 * 1.05, y0 * 1.05, -0.1 - 0.05 * (k % 3))], [0.034, 0.002], "prism_hot", crown, 5)
    rng = random.Random(12)
    for k, (a, x0, y0) in enumerate(around(6, 0.3, 0.35)):  # snow lying on the tiles
        lump(f"snow{k}", (x0, y0, 0.17), 0.1, "gill", crown, rng, 0.06, 0.35)
    prism("collar", 8, 0.17, 0.32, 0.05, "brass", crown, bevel=0)
    for k, (a, x0, y0) in enumerate(around(6, 0.11, 0.5)):
        shard(f"small{k}", (x0, y0, 0.34), (x0 * 2.5, y0 * 2.5, 0.56 + 0.06 * (k % 2)), 0.05, "prism", crown)
    gem = empty("Gem0", crown, (0, 0, 0.72))
    _crystal("heart", gem, (0, 0, -0.27), 0.58, 0.115, "ice")
    # The spout: an ice lance laid along the front.
    shard("lance", (0, -0.25, 0.22), (0, -0.74, 0.31), 0.07, "ice", crown)
    hoop("lance_ring", (0, -0.36, 0.24), 0.075, 0.02, "brass", crown, (math.radians(80), 0, 0), 10)
    ranks(crown, 12, r, "prism", 0.04, 8)
    root.location.x = x
    return root


def build_weapon_storm(x=0.0):
    """Storm Turret: copper rings up to a charged ball, four rods round it, sparks between them."""
    root, crown = crown_of("weapon_storm")
    r = 0.5
    deck(crown, 16, r, "stone", "stone_dark", 8, "iron", 0.05)
    shingles("skirt", crown, (0, 0), 0.03, 0.42, 0.18, 0.2, 2, 12, "prism_deep")
    tube("core", [(0, 0, 0.1), (0, 0, 0.66)], [0.12, 0.05], "iron", crown, 10)
    for k in range(5):
        hoop(f"coil{k}", (0, 0, 0.2 + k * 0.095), 0.165 - k * 0.018, 0.034 - k * 0.002, "brass", crown, seg=18)
    ball("ball", (0, 0, 0.77), 0.125, "rune", crown)
    hoop("ball_ring", (0, 0, 0.77), 0.155, 0.018, "gold", crown, (0.5, 0.2, 0), 20)
    for k, (a, x0, y0) in enumerate(around(4, 0.4, math.pi / 4)):
        tube(f"rod{k}", [(x0, y0, 0.04), (x0, y0, 0.32), (x0 * 0.92, y0 * 0.92, 0.46)], [0.03, 0.022, 0.014], "brass", crown, 6)
        tip = Vector((x0 * 0.92, y0 * 0.92, 0.47))
        ball(f"tip{k}", tip, 0.045, "rune", crown, detail=0)
        end = Vector((x0 * 0.3, y0 * 0.3, 0.74))  # a spark jumping across
        across = Vector((-y0, x0, 0)).normalized()
        pts = [tip, tip.lerp(end, 0.3) + across * 0.05, tip.lerp(end, 0.42) - across * 0.035, tip.lerp(end, 0.72) + across * 0.035, end]
        tube(f"spark{k}", pts, [0.014, 0.02, 0.016, 0.018, 0.004], "rune", crown, 4)
    ranks(crown, 16, r, "rune", 0.05, 8)
    root.location.x = x
    return root


def build_weapon_arcane(x=0.0):
    """Arcane Lance: a violet crystal lance in golden rings, three small stones hovering round it."""
    root, crown = crown_of("weapon_arcane")
    r = 0.5
    z = deck(crown, 8, r, "stone", "geode", 8, "stone_lite", 0.05)
    hoop("circle", (0, 0, z + 0.004), 0.33, 0.014, "rune", crown, seg=24)
    prism("dais", 8, 0.22, z, 0.07, "brass", crown, top_radius=0.17)
    for s in (-1, 1):  # the fork that carries the lance
        tube(f"fork{s}", [(s * 0.08, 0.03, z + 0.05), (s * 0.24, 0.03, z + 0.14), (s * 0.24, 0.03, z + 0.36), (s * 0.17, 0.03, z + 0.5)],
             [0.045, 0.04, 0.032, 0.004], "gold", crown, 6)
    m = Mount(crown, (0, 0.03, z + 0.3), 12)
    m.tube("lance", [(0, -0.3, 0), (0, -0.16, 0), (0, 0.18, 0), (0, 0.78, 0)], [0.004, 0.1, 0.105, 0.003], "prism_deep", 6)
    m.tube("glow", [(0, 0.5, 0), (0, 0.84, 0)], [0.05, 0.002], "rift", 6)
    for k, (f, w) in enumerate(((-0.1, 0.125), (0.06, 0.15), (0.24, 0.125))):
        m.hoop(f"ring{k}", (0, f, 0), w, 0.022, "gold", 16)
    m.tube("pin", [(-0.25, 0.06, 0), (0.25, 0.06, 0)], 0.022, "brass", 6)
    for s in (-1, 1):
        m.tube(f"wing{s}", [(s * 0.1, 0.2, 0.03), (s * 0.26, 0.1, 0.12), (s * 0.34, -0.14, 0.22)], [0.03, 0.032, 0.002], "gold", 4)
    for k, (px, py, pz) in enumerate(((0.0, 0.28, 0.62), (-0.33, 0.14, 0.5), (0.33, 0.14, 0.5))):
        _gem(k, crown, (px, py, pz), 0.24 if k else 0.32, 0.055 if k else 0.075, "rift" if k else "prism_deep")
    ranks(crown, 8, r, "rift", 0.05, 8)
    root.location.x = x
    return root


def build_weapon_venomdart(x=0.0):
    """Venom Dart Turret: three blowpipes under a bubbling cauldron, all overgrown."""
    root, crown = crown_of("weapon_venomdart")
    r = 0.49
    z = deck(crown, 12, r, "stone_dark", "wood", 8, "toad", 0.05)
    rng = random.Random(6)
    for k, (a, x0, y0) in enumerate(around(3, 0.2, 0.6)):
        tube(f"leg{k}", [(x0 * 1.15, y0 * 1.15 + 0.08, z), (x0 * 0.9, y0 * 0.9 + 0.08, z + 0.2)], 0.03, "iron", crown, 5)
    tube("cauldron", [(0, 0.08, h) for h in (0.1, 0.16, 0.27, 0.38, 0.42)], [0.13, 0.22, 0.27, 0.23, 0.25], "iron", crown, 14)
    hoop("cauldron_rim", (0, 0.08, 0.42), 0.245, 0.025, "brass", crown, seg=14)
    tube("brew", [(0, 0.08, 0.415), (0, 0.08, 0.435)], 0.225, "slime", crown, 14)
    for k, (px, py, s) in enumerate(((0.06, 0.02, 0.07), (-0.08, 0.1, 0.055), (0.03, 0.19, 0.06), (-0.04, -0.03, 0.035), (0.13, 0.12, 0.035))):
        ball(f"bubble{k}", (px, py, 0.44), s, "spore", crown)
    for k, a in enumerate((-2.2, -0.8, 0.7)):  # it boils over
        px, py = math.cos(a) * 0.265, 0.08 + math.sin(a) * 0.265
        tube(f"drip{k}", [(px * 0.9, py * 0.95, 0.44), (px, py, 0.38), (px * 1.03, py * 1.02, 0.24 + 0.05 * (k % 2))], [0.03, 0.036, 0.02], "slime_lite", crown, 6)
    for k in range(3):
        side = k - 1
        m = Mount(crown, (side * 0.13, -0.15, 0.15 + (0.08 if k == 1 else 0.0)), 8)
        m.tube(f"pipe{k}", [(0, 0, 0), (side * 0.03, 0.42, 0)], [0.045, 0.04], "wood", 8)
        for j, f in enumerate((0.1, 0.24, 0.39)):
            m.hoop(f"node{k}{j}", (side * 0.03 * f / 0.42, f, 0), 0.044, 0.012, "slime", 8)
        m.tube(f"dart{k}", [(side * 0.03, 0.4, 0), (side * 0.035, 0.54, 0)], [0.024, 0.001], "spore", 5)
    for k, (a, x0, y0) in enumerate(around(7, 0.44, 0.3)):  # thorny vines over the wall
        pts = [(x0 * 1.1, y0 * 1.1, -0.1), (x0 * 1.14, y0 * 1.14, 0.06), (x0 * 0.98, y0 * 0.98, 0.17), (x0 * 0.72, y0 * 0.72, 0.14)]
        tube(f"vine{k}", pts, [0.014, 0.022, 0.02, 0.006], "bramble", crown, 5)
        tube(f"leaf{k}", [pts[2], Vector(pts[2]) + Vector((-y0 * 0.16, x0 * 0.16, 0.05)), Vector(pts[2]) + Vector((-y0 * 0.34, x0 * 0.34, 0.02))], [0.008, 0.045, 0.002], "slime", crown, 4)
    for k, (px, py) in enumerate(((-0.33, 0.2), (0.34, 0.16))):
        toadstool(crown, (px, py, z), 0.13, 0.085, "prism_deep", rng, (0.02, 0.0))
    ranks(crown, 12, r, "spore", 0.05, 8)
    root.location.x = x
    return root


# ---------------------------------------------------------------- support ------

def sewn(name, parent, at, size, mat, swing, height, drop):
    """A badge on a hanging cloth, `drop` below the edge it hangs from: a sun of eight rays."""
    sheet = cloth(name, [(-size * 0.25, size, size * 0.25, size), (-size, size * 0.3, size, size * 0.3), (-size * 0.55, 0, size * 0.55, 0),
                         (-size, -size * 0.3, size, -size * 0.3), (-size * 0.25, -size, size * 0.25, -size)], mat, parent, at)
    return flutter(sheet, (0, 0, drop), (0, 0, -1), height, swing, 0.8)


def standard(prefix, parent, foot, tall, wide, drop, mat, trim="gold", badge="gold"):
    """A pole with a crossbar and a long flag facing the player."""
    x, y, z = foot
    tube(f"{prefix}_pole", [(x, y, z), (x, y, z + tall + 0.06)], 0.026, "wood", parent, 7)
    tube(f"{prefix}_tip", [(x, y, z + tall + 0.05), (x, y, z + tall + 0.1), (x, y, z + tall + 0.22)], [0.02, 0.05, 0.002], trim, parent, 5)
    tube(f"{prefix}_bar", [(x - wide * 0.62, y - 0.03, z + tall), (x + wide * 0.62, y - 0.03, z + tall)], 0.02, trim, parent, 6)
    for s in (-1, 1):
        ball(f"{prefix}_end{s}", (x + s * wide * 0.63, y - 0.03, z + tall), 0.034, trim, parent, detail=0)
    top = z + tall - 0.01
    banner(f"{prefix}_edge", wide * 1.1, drop, trim, parent, (x, y - 0.042, top), swing=0.05)
    banner(f"{prefix}_cloth", wide * 0.94, drop * 0.96, mat, parent, (x, y - 0.056, top), swing=0.05)
    tail = cloth(f"{prefix}_tail", [(-wide * 0.47, 0, wide * 0.47, 0), (-wide * 0.47, -drop * 0.1, wide * 0.47, -drop * 0.1), (-0.005, -drop * 0.3, 0.005, -drop * 0.3)],
                 mat, parent, (x, y - 0.056, top - drop * 0.95))
    flutter(tail, (0, 0, drop * 0.95), (0, 0, -1), drop, 0.05, 0.8)
    if badge:
        sewn(f"{prefix}_badge", parent, (x, y - 0.078, top - drop * 0.45), wide * 0.27, badge, 0.05, drop, drop * 0.45)


def palisade(crown, r, count=14, front_gap=0.5):
    """Sharpened logs round a wooden floor."""
    prism("flare", 10, r * 0.8, -0.13, 0.13, "wood", crown, bevel=0, top_radius=r)
    prism("floor", 10, r, 0.0, 0.035, "wood", crown, bevel=0)
    rng = random.Random(count)
    for k, (a, x, y) in enumerate(around(count, r * 0.97, math.pi / count)):
        tall = (0.1 if y < -r * front_gap else 0.19) + rng.uniform(-0.02, 0.025)
        tube(f"log{k}", [(x, y, -0.08), (x, y, tall), (x, y, tall + 0.07)], [0.052, 0.05, 0.004], "wood", crown, 7)
    ring_wall("rope", 20, r * 1.09, r * 1.02, 0.02, 0.055, "canvas", crown)


def palisade_ranks(crown, r, glow):
    t = tier_groups(crown)
    ring_wall("t2_band", 20, r * 1.1, r * 1.02, -0.05, -0.01, "iron", t[2])
    for k, (a, x, y) in enumerate(around(6, r * 1.09, math.pi / 6)):
        tube(f"t3_spike{k}", [(x, y, 0.06), (x * 1.14, y * 1.14, 0.17)], [0.03, 0.002], "brass", t[3], 5)
    ring_wall("t4_gold", 20, r * 1.12, r * 1.02, 0.062, 0.085, "gold", t[4])
    for k, (a, x, y) in enumerate(around(6, r * 1.11)):
        ball(f"t4_gem{k}", (x, y, 0.04), 0.032, glow, t[4], detail=0)
    return t


def build_top_stump(x=0.0):
    """Rally Banner: the blue and gold colours flying from a palisade, horn and drum at the foot."""
    root, crown = crown_of("top_stump")
    r = 0.44
    palisade(crown, r)
    standard("main", crown, (0, 0.12, 0.03), 0.84, 0.4, 0.52, "pennant")
    for s in (-1, 1):
        standard(f"side{s}", crown, (s * 0.33, 0.1, 0.03), 0.5, 0.17, 0.26, "pennant_red", "gold", None)
    tube("horn", [(-0.24, -0.22, 0.12), (-0.14, -0.25, 0.08), (-0.03, -0.25, 0.1), (0.05, -0.26, 0.17)], [0.012, 0.025, 0.04, 0.07], "bone", crown, 8)
    hoop("horn_band", (-0.1, -0.25, 0.09), 0.033, 0.01, "gold", crown, (0, math.pi / 2, 0), 8)
    tube("drum", [(0.22, -0.2, 0.035), (0.22, -0.2, 0.16)], 0.095, "pennant", crown, 12)
    tube("drum_skin", [(0.22, -0.2, 0.155), (0.22, -0.2, 0.17)], 0.1, "gill", crown, 12)
    palisade_ranks(crown, r, "rune")
    root.location.x = x
    return root


def build_weapon_drum(x=0.0):
    """War Drum: one great drum tilted at the player, two beaters, smaller drums beside it."""
    root, crown = crown_of("weapon_drum")
    r = 0.45
    palisade(crown, r, 14, 0.2)
    m = Mount(crown, (0, 0.05, 0.42), 48)  # the drum's forward is the way its skin looks
    m.tube("shell", [(0, -0.22, 0), (0, -0.05, 0), (0, 0.13, 0)], [0.27, 0.33, 0.31], "pennant_red", 18)
    m.bar("skin", 0.29, 0.12, 0.155, "gill", sides=18)
    m.bar("mark", 0.13, 0.155, 0.163, "pennant_red", sides=8)
    m.bar("mark_in", 0.07, 0.163, 0.17, "gold", sides=8)
    m.hoop("rim", (0, 0.135, 0), 0.31, 0.03, "gold", 24)
    m.hoop("rim_back", (0, -0.2, 0), 0.275, 0.026, "brass", 20)
    for k in range(12):  # the cords
        a, b = k * math.tau / 12, (k + 0.5) * math.tau / 12
        for j, (p, q) in enumerate(((a, b), (b, a + math.tau / 12))):
            lo, hi = (0.325, 0.11), (0.29, -0.17)
            s, e = (lo, hi) if j == 0 else (hi, lo)
            m.tube(f"cord{k}{j}", [(math.cos(p) * s[0], s[1], math.sin(p) * s[0]), (math.cos((p + q) / 2) * 0.345, -0.04, math.sin((p + q) / 2) * 0.345),
                                  (math.cos(q) * e[0], e[1], math.sin(q) * e[0])], 0.009, "canvas", 4)
    for s in (-1, 1):
        tube(f"stand{s}", [(s * 0.36, 0.14, 0.03), (s * 0.36, 0.06, 0.5)], 0.04, "wood", crown, 6)
        tube(f"stand_tip{s}", [(s * 0.36, 0.06, 0.48), (s * 0.4, 0.04, 0.6), (s * 0.36, 0.03, 0.7)], [0.045, 0.035, 0.002], "bone", crown, 6)
        tube(f"small{s}", [(s * 0.3, -0.24, 0.03), (s * 0.3, -0.25, 0.17)], [0.085, 0.105], "pennant", crown, 12)
        tube(f"small_skin{s}", [(s * 0.3, -0.25, 0.165), (s * 0.3, -0.25, 0.18)], 0.1, "gill", crown, 12)
        hoop(f"small_rim{s}", (s * 0.3, -0.25, 0.165), 0.105, 0.014, "brass", crown, seg=12)
        head = m.to(s * 0.1, 0.24, -0.06)  # beaters, about to strike
        tube(f"beater{s}", [head, m.to(s * 0.33, 0.36, -0.26)], [0.015, 0.02], "wood", crown, 5)
        ball(f"beater_head{s}", head, 0.055, "canvas", crown)
    palisade_ranks(crown, r, "flame")
    root.location.x = x
    return root


def build_weapon_lantern(x=0.0):
    """Seer's Lantern: a great golden lamp under a violet roof, charts and candles at its foot."""
    root, crown = crown_of("weapon_lantern")
    r = 0.44
    palisade(crown, r, 14, 0.1)
    prism("dais", 8, 0.26, 0.03, 0.07, "stone_lite", crown)
    prism("foot", 8, 0.19, 0.1, 0.06, "brass", crown, bevel=0, top_radius=0.13)
    tube("light", [(0, 0, 0.16), (0, 0, 0.26), (0, 0, 0.42), (0, 0, 0.52)], [0.1, 0.17, 0.17, 0.1], "flame", crown, 8)
    for k, (a, rad) in enumerate(corners(8, 1.0)):
        c, s = math.cos(a), math.sin(a)
        tube(f"cage{k}", [(c * 0.12, s * 0.12, 0.15), (c * 0.19, s * 0.19, 0.26), (c * 0.19, s * 0.19, 0.42), (c * 0.13, s * 0.13, 0.54)], 0.015, "brass", crown, 5)
    for k, h in enumerate((0.26, 0.42)):
        hoop(f"cage_ring{k}", (0, 0, h), 0.187, 0.016, "gold", crown, seg=8)
    shingles("roof", crown, (0, 0), 0.52, 0.28, 0.78, 0.02, 4, 8, "prism_deep", 0.14)
    hoop("roof_rim", (0, 0, 0.515), 0.27, 0.018, "gold", crown, seg=16)
    eye = Vector((0, 0, 0.88))
    hoop("moon", tuple(eye), 0.07, 0.02, "gold", crown, (math.pi / 2 - 0.5, 0, 0), 14)
    ball("star", eye, 0.032, "rune", crown, detail=0)
    for k, (px, py, h) in enumerate(((-0.32, -0.16, 0.1), (-0.26, -0.25, 0.14), (-0.35, -0.06, 0.16), (0.34, 0.1, 0.13))):
        tube(f"candle{k}", [(px, py, 0.03), (px, py, 0.03 + h)], 0.03, "gill", crown, 7)
        tongue(f"wick{k}", (px, py, 0.03 + h), 0.075, 0.02, "flame", crown, sides=5)
    obox("chart", (0.2, 0.15, 0.01), (0.25, -0.24, 0.07), (0.25, 0, 0.35), "canvas", crown)
    hoop("chart_ring", (0.25, -0.245, 0.08), 0.045, 0.006, "pennant", crown, (0.25, 0, 0), 12)
    for s in (-1, 1):
        tube(f"scroll{s}", [(0.25 + s * 0.1, -0.31 + s * 0.035, 0.06), (0.25 + s * 0.07, -0.17 + s * 0.035, 0.1)], 0.017, "canvas", crown, 6)
    palisade_ranks(crown, r, "rift")
    root.location.x = x
    return root


def steps(crown, r, mats=("stone_lite", "stone", "stone_lite"), shrink=0.17):
    """A round temple terrace; returns its top."""
    prism("flare", 20, r * 0.8, -0.13, 0.13, "stone", crown, bevel=0, top_radius=r)
    for k, mat in enumerate(mats):
        prism(f"step{k}", 20, r * (1 - shrink * k), k * 0.05, 0.05, mat, crown, bevel=0.008)
    return 0.05 * len(mats)


def step_ranks(crown, r, glow):
    t = tier_groups(crown)
    ring_wall("t2_band", 20, r * 1.03, r * 0.98, 0.008, 0.04, "brass", t[2])
    for k, (a, x, y) in enumerate(around(6, r * 0.93, math.pi / 6)):
        prism(f"t3_post{k}", 6, 0.045, 0.05, 0.1, "stone_lite", t[3], bevel=0).location += Vector((x, y, 0))
        ball(f"t3_light{k}", (x, y, 0.17), 0.033, glow, t[3], detail=0)
    ring_wall("t4_gold", 20, r * 1.04, r * 0.96, 0.042, 0.062, "gold", t[4])
    hoop("t4_halo", (0, 0, 0.155), r * 0.62, 0.014, glow, t[4], seg=28)
    return t


def build_top_tiered(x=0.0):
    """Barrier Ward: four rune stones round a hovering blue heart inside a golden ring."""
    root, crown = crown_of("top_tiered")
    r = 0.5
    z = steps(crown, r)
    for k, (a, x0, y0) in enumerate(around(4, 0.36, math.pi / 4)):
        foot, top = Vector((x0, y0, 0.05)), Vector((x0 * 0.86, y0 * 0.86, 0.52))
        tube(f"stone{k}", [foot, foot.lerp(top, 0.75), top], [0.085, 0.07, 0.03], "stone_lite", crown, 5)
        out = Vector((x0, y0, 0)).normalized()
        for j in range(3):
            at = foot.lerp(top, 0.25 + j * 0.2) + out * (0.078 - j * 0.004)
            obox(f"rune{k}{j}", (0.045 if j % 2 else 0.065, 0.02, 0.03), at, (0, 0, a + math.pi / 2), "rune", crown)
        hoop(f"collar{k}", tuple(foot.lerp(top, 0.06)), 0.088, 0.016, "gold", crown, seg=8)
    prism("bowl", 12, 0.1, z, 0.06, "brass", crown, bevel=0, top_radius=0.16)
    hoop("bowl_light", (0, 0, z + 0.06), 0.13, 0.018, "rune", crown, seg=16)
    gem = empty("Gem0", crown, (0, 0, 0.5))
    _crystal("heart", gem, (0, 0, -0.2), 0.42, 0.11, "prism")
    hoop("ring", (0, 0, 0.47), 0.245, 0.024, "gold", crown, (0.35, 0, 0), 28)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        p = Vector((math.cos(a) * 0.245, math.sin(a) * 0.245 * math.cos(0.35), 0.47 + math.sin(a) * 0.245 * math.sin(0.35)))
        ball(f"stud{k}", p, 0.04, "warden", crown, detail=0)
    step_ranks(crown, r, "rune")
    root.location.x = x
    return root


def build_weapon_standard(x=0.0):
    """Sanctified Standard: a white and gold holy flag under a sun, candles on the steps."""
    root, crown = crown_of("weapon_standard")
    r = 0.5
    z = steps(crown, r, ("stone_dark", "stone", "pennant_red"))
    standard("holy", crown, (0, 0.08, z), 0.78, 0.44, 0.5, "gill", "gold", "pennant_red")
    sun = Vector((0, 0.1, z + 1.0))
    m = Mount(crown, sun, 40)
    m.bar("sun", 0.1, -0.015, 0.015, "amber", sides=16)
    m.hoop("sun_rim", (0, 0, 0), 0.105, 0.02, "gold", 20)
    for k in range(12):
        a = k * math.tau / 12
        long = 0.25 if k % 2 == 0 else 0.19
        m.tube(f"ray{k}", [(math.cos(a) * 0.11, 0, math.sin(a) * 0.11), (math.cos(a) * long, 0, math.sin(a) * long)], [0.026, 0.002], "gold", 4)
    for s in (-1, 1):  # kneeling-height angels' wings of gold, left and right of the pole
        for k in range(4):
            tube(f"feather{s}{k}", [(s * 0.1, 0.16, z + 0.05 + k * 0.03), (s * (0.27 - k * 0.02), 0.2, z + 0.14 + k * 0.075), (s * (0.38 - k * 0.045), 0.2, z + 0.3 + k * 0.09)],
                 [0.02, 0.034, 0.003], "gill" if k % 2 else "gold", crown, 4)
    for k, (a, x0, y0) in enumerate(around(7, 0.42, math.pi / 7)):
        tall = 0.1 + 0.05 * (k % 3)
        if y0 > 0.3:
            continue
        tube(f"candle{k}", [(x0, y0, 0.05), (x0, y0, 0.05 + tall)], 0.03, "gill", crown, 7)
        tongue(f"wick{k}", (x0, y0, 0.05 + tall), 0.09, 0.022, "flame", crown, sides=5)
    step_ranks(crown, r, "flame")
    root.location.x = x
    return root


def build_weapon_grandrally(x=0.0):
    """Grand Rally Spire: a golden pavilion with a great bell, a tall blue roof and flags on four sides."""
    root, crown = crown_of("weapon_grandrally")
    r = 0.52
    z = steps(crown, r, ("stone_lite", "stone_lite"), 0.14)
    for k, (a, x0, y0) in enumerate(around(6, 0.33, math.pi / 6)):
        tube(f"pillar{k}", [(x0, y0, z), (x0, y0, z + 0.36)], 0.036, "stone_lite", crown, 8)
        for j, h in enumerate((0.015, 0.345)):
            tube(f"pillar_ring{k}{j}", [(x0, y0, z + h - 0.015), (x0, y0, z + h + 0.02)], 0.052, "gold", crown, 8)
    tube("bell", [(0, 0, z + h) for h in (0.06, 0.1, 0.2, 0.28, 0.32)], [0.17, 0.145, 0.105, 0.085, 0.03], "gold", crown, 14)
    ball("clapper", (0, 0, z + 0.06), 0.045, "iron", crown, detail=0)
    top = z + 0.36
    prism("eaves", 12, 0.44, top, 0.04, "gold", crown, bevel=0.006)
    shingles("roof", crown, (0, 0), top + 0.04, 0.43, top + 0.56, 0.03, 6, 12, "pennant", 0.12)
    for k, (a, x0, y0) in enumerate(around(6, 1.0, math.pi / 6)):
        pts = []
        for t in (0.0, 0.25, 0.5, 0.75, 1.0):
            out = (0.43 + (0.03 - 0.43) * t - 0.12 * math.sin(math.pi * t) * 0.43) * 1.06 + 0.012
            pts.append((x0 * out, y0 * out, top + 0.05 + 0.52 * t))
        tube(f"rib{k}", pts, [0.02, 0.018, 0.016, 0.014, 0.01], "gold", crown, 5)
        ball(f"rib_end{k}", pts[0], 0.034, "amber", crown, detail=0)
    for k, (a, x0, y0) in enumerate(around(8, 0.0)):
        c, s = math.cos(a), math.sin(a)
        tube(f"star{k}", [(0, 0, top + 0.66), (c * (0.13 if k % 2 == 0 else 0.07), 0.0, top + 0.66 + s * (0.13 if k % 2 == 0 else 0.07))], [0.03, 0.002], "gold", crown, 4)
    for s in (-1, 1):
        standard(f"flag{s}", crown, (s * 0.42, -0.2, 0.05), 0.48, 0.17, 0.3, "pennant_red", "gold", "gold")
    step_ranks(crown, r, "flame")
    root.location.x = x
    return root


# ----------------------------------------------------------------- bodies ------

def lit_window(prefix, a, out, z, parent, size=1.0):
    """An arched window with a warm light behind it."""
    d, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
    arch = lambda w, h: [(-w, -h), (w, -h), (w, h * 0.35), (w * 0.6, h * 0.85), (0, h * 1.05), (-w * 0.6, h * 0.85), (-w, h * 0.35)]
    for name, w, h, off, mat in (("frame", 0.062, 0.115, 0.016, "stone_lite"), ("light", 0.04, 0.09, 0.022, "amber")):
        ring = [d * (out + e) + side * u * size + Vector((0, 0, z + v * size)) for e in (-0.03, off) for u, v in arch(w, h)]
        solid(f"{prefix}_{name}", ring, [tuple(range(7)), tuple(range(7, 14))] + [(i, (i + 1) % 7, (i + 1) % 7 + 7, i + 7) for i in range(7)], mat, parent)
    at = d * (out + 0.026) + Vector((0, 0, z))
    obox(f"{prefix}_bar", (0.01, 0.012, 0.18 * size), at, (0, 0, a + math.pi / 2), "iron", parent)
    obox(f"{prefix}_cross", (0.08 * size, 0.012, 0.01), at, (0, 0, a + math.pi / 2), "iron", parent)
    obox(f"{prefix}_sill", (0.16 * size, 0.06, 0.025), d * (out + 0.02) + Vector((0, 0, z - 0.125 * size)), (0, 0, a + math.pi / 2), "stone_lite", parent)


def door(parent, out, z, size=1.0, a=-math.pi / 2):
    """An arched, iron-bound door in a stone frame."""
    d, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
    arch = lambda w, h: [(-w, 0), (w, 0), (w, h * 0.62), (w * 0.72, h * 0.86), (0, h), (-w * 0.72, h * 0.86), (-w, h * 0.62)]
    for name, w, h, off, mat in (("frame", 0.115, 0.33, 0.02, "stone_lite"), ("leaf", 0.082, 0.285, 0.03, "wood")):
        ring = [d * (out + e) + side * u * size + Vector((0, 0, z + v * size)) for e in (-0.05, off) for u, v in arch(w, h)]
        solid(f"door_{name}", ring, [tuple(range(7)), tuple(range(7, 14))] + [(i, (i + 1) % 7, (i + 1) % 7 + 7, i + 7) for i in range(7)], mat, parent)
    for k, h in enumerate((0.07, 0.18)):
        obox(f"door_hinge{k}", (0.16 * size, 0.012, 0.022), d * (out + 0.035) + Vector((0, 0, z + h * size)), (0, 0, a + math.pi / 2), "iron", parent)
    ball("door_ring", d * (out + 0.045) + side * 0.045 * size + Vector((0, 0, z + 0.125 * size)), 0.016, "gold", parent, detail=0)
    obox("door_step", (0.27 * size, 0.1, 0.035), d * (out + 0.03) + Vector((0, 0, z - 0.005)), (0, 0, a + math.pi / 2), "stone_lite", parent)


def courses(prefix, out_at, z0, z1, rows, per_row, parent, seed, keep=0.5, skip=()):
    """Single stones standing proud of a round wall, in staggered courses."""
    rng = random.Random(seed)
    for row in range(rows):
        z = z0 + (z1 - z0) * (row + 0.5) / rows
        for k in range(per_row):
            a = -math.pi / 2 + (k + 0.5 * (row % 2)) * math.tau / per_row
            if rng.random() > keep or any(abs((a - b + math.pi) % math.tau - math.pi) < w for b, w in skip):
                continue
            wide = math.tau * out_at(z) / per_row * rng.uniform(0.72, 0.92)
            obox(f"{prefix}{row}_{k}", (wide, 0.045, (z1 - z0) / rows * rng.uniform(0.66, 0.82)),
                 (math.cos(a) * (out_at(z) - 0.004), math.sin(a) * (out_at(z) - 0.004), z), (0, 0, a + math.pi / 2),
                 rng.choice(("stone_lite", "stone_lite", "stone", "stone_dark")), parent, 0.0)


def ivy(prefix, a, out_at, z0, z1, parent, seed, mat="toad"):
    """A climbing plant: a stem and its leaves."""
    rng = random.Random(seed)
    pts = []
    for k in range(6):
        t = k / 5
        b, z = a + 0.16 * math.sin(t * 6 + seed), z0 + (z1 - z0) * t
        pts.append(Vector((math.cos(b) * (out_at(z) + 0.02), math.sin(b) * (out_at(z) + 0.02), z)))
    tube(f"{prefix}_stem", pts, [0.016, 0.014, 0.012, 0.01, 0.008, 0.004], "bramble", parent, 4)
    for k in range(11):
        p = pts[min(k // 2, 4)].lerp(pts[min(k // 2, 4) + 1], k % 2 * 0.5)
        across = Vector((-math.sin(a), math.cos(a), 0)) * rng.uniform(-0.075, 0.075)
        ball(f"{prefix}_leaf{k}", p + across + Vector((math.cos(a), math.sin(a), 0)) * 0.012, rng.uniform(0.026, 0.046), mat if k % 3 else "slime", parent, 0.75, 0)


def corbels(parent, out, z, count, mat="stone_lite"):
    for k, (a, x, y) in enumerate(around(count, out + 0.03, math.pi / count)):
        obox(f"corbel_hi{k}", (0.05, 0.085, 0.05), (x, y, z), (0, 0, a + math.pi / 2), mat, parent)
        obox(f"corbel_lo{k}", (0.042, 0.05, 0.05), (x * 0.965, y * 0.965, z - 0.048), (0, 0, a + math.pi / 2), mat, parent)


def body(kind, family):
    """A base or shaft of tower_kit.py with what people built, hung and left on it."""
    builder = {"base": build_octagon_base, "shaft": build_octagon_shaft}[kind] if family == "octagon" else _family_builder(kind, family)
    spec = FAMILY_SPECS.get(family, dict(sides=8, apothem=0.5 * math.cos(math.pi / 8)))

    def build(x=0.0):
        root = builder(0.0)
        taper = spec.get("taper", 1.0)
        rng = random.Random(sum(map(ord, family + kind)))
        if kind == "base":
            dress_base(root, family, spec["apothem"], taper, rng)
        else:
            h = spec.get("shaft_h", SHAFT_H)
            bottom = spec["apothem"] * SHAFT_SCALE if family != "octagon" else 0.40 * math.cos(math.pi / 8)
            dress_shaft(root, family, lambda z: bottom * (1 - (1 - taper) * (z - 0.06) / (h - 0.12)), h)
        root.location.x = x
        return root
    build.__name__ = f"build_{kind}_{family}"
    return build


def dress_base(root, family, ap, taper, rng):
    foot = ap * 1.13
    count = 7
    for k in range(count):  # field stones and grass where it meets the ground
        a = k * math.tau / count + 0.35 + rng.uniform(-0.15, 0.15)
        reach = foot * (1.0 if family not in ("square", "triangle") else 1.0 / max(abs(math.cos(a)), abs(math.sin(a))) if family == "square" else 1.25)
        px, py = math.cos(a) * reach, math.sin(a) * reach
        lump(f"field{k}", (px, py, 0.02), rng.uniform(0.045, 0.075), "stone" if k % 2 else "stone_lite", root, rng, 0.14, 0.75)
        for j in range(3):
            b = a + 0.14 + j * 0.06
            gx, gy = math.cos(b) * reach * 1.01, math.sin(b) * reach * 1.01
            tube(f"grass{k}{j}", [(gx, gy, 0.0), (gx * 1.05, gy * 1.05, 0.08 + 0.03 * (j % 2))], [0.016, 0.002], "slime" if j % 2 else "toad", root, 4)
    top = ap * taper * 0.97
    if family in ("round", "octagon", "scalloped", "tiered"):
        out = lambda z: ap * (1.0 if family != "tiered" else 1.0)
        if family == "round":
            courses("brick", out, 0.07, 0.25, 2, 14, root, 5, 0.55)
    if family in ("hexplank", "stump", "square", "round"):  # supplies on the ledge, beside the shaft
        barrel("barrel", (top * 0.86, -top * 0.42, BASE_H - 0.01), 0.15, 0.062, "wood", root)
    if family in ("hexplank", "square"):
        crate("crate", (-top * 0.84, -top * 0.55, BASE_H - 0.01), 0.115, 0.3, root)
    if family in ("stonemound", "stump", "scalloped"):
        for k in range(5):
            a = 0.5 + k * 1.3
            ball(f"moss{k}", (math.cos(a) * top * 1.02, math.sin(a) * top * 1.02, BASE_H - 0.02), 0.07, "toad" if k % 2 else "slime", root, 0.4)


def dress_shaft(root, family, out_at, h):
    front = -math.pi / 2
    if family in ("round", "tiered", "stonemound"):
        skip = [(front, 0.42), (front + 1.05, 0.25), (front - 1.05, 0.25)]
        if family != "stonemound":
            courses("brick", out_at, 0.07, h - 0.1, 7, 13, root, len(family), 0.42, skip)
        door(root, out_at(0.15) + 0.01, 0.06, 1.05)
        for k, s in enumerate((-1, 1)):
            lit_window(f"window{k}", front + s * 1.05, out_at(0.48) + 0.012, 0.48, root)
        corbels(root, out_at(h - 0.09), h - 0.085, 14)
        ivy("ivy", front + 0.62, out_at, 0.02, 0.52, root, 3)
    elif family in ("octagon", "scalloped"):
        door(root, out_at(0.15) + 0.03, 0.06, 1.0)
        for k, s in enumerate((-1, 1)):
            lit_window(f"window{k}", front + s * math.pi / 4, out_at(0.45) + 0.03, 0.47, root)
        corbels(root, out_at(h - 0.09), h - 0.085, 16)
        ivy("ivy", front - math.pi / 4 - 0.35, lambda z: out_at(z) + 0.05, 0.02, 0.46, root, 5)
    elif family == "square":
        door(root, out_at(0.15) + 0.04, 0.06, 1.15)
        for s in (-1, 1):
            lit_window(f"window{s}", front + s * math.pi / 2, out_at(0.45) + 0.03, 0.47, root, 1.1)
            d = out_at(0.5) + 0.05
            # A long cloth on either side of the door.
            x = s * 0.235
            solid(f"drape{s}", [(x - 0.06, -d, 0.66), (x + 0.06, -d, 0.66), (x + 0.06, -d - 0.02, 0.3), (x, -d - 0.02, 0.23), (x - 0.06, -d - 0.02, 0.3),
                                (x - 0.06, -d + 0.03, 0.66), (x + 0.06, -d + 0.03, 0.66), (x + 0.06, -d, 0.3), (x, -d, 0.23), (x - 0.06, -d, 0.3)],
                  [(0, 1, 2, 3, 4), (5, 6, 7, 8, 9)] + [(k, (k + 1) % 5, (k + 1) % 5 + 5, k + 5) for k in range(5)], "pennant", root)
            tube(f"drape_rod{s}", [(x - 0.085, -d, 0.665), (x + 0.085, -d, 0.665)], 0.014, "gold", root, 6)
        for s in (-1, 1):
            for k in range(5):
                for axis in (0, 1):
                    p = (-0.28 + k * 0.14, s * (out_at(h) + 0.045))
                    obox(f"corbel{s}{k}{axis}", (0.055, 0.09, 0.07) if axis == 0 else (0.09, 0.055, 0.07), (*(p if axis == 0 else p[::-1]), h - 0.09), (0, 0, 0), "stone_lite", root)
    elif family == "stump":
        for k in range(6):  # a ladder up the front
            obox(f"rung{k}", (0.15, 0.022, 0.024), (0, -out_at(0) - 0.09 + k * 0.006, 0.08 + k * 0.12), (0, 0, 0), "wood", root)
        for s in (-1, 1):
            tube(f"ladder{s}", [(s * 0.08, -out_at(0) - 0.1, 0.0), (s * 0.08, -out_at(0) - 0.055, h - 0.02)], 0.018, "wood", root, 5)
        for k, (a, x, y) in enumerate(around(6, out_at(0) * 1.16, math.pi / 6)):
            hoop(f"lash{k}", (x * 0.985, y * 0.985, h * 0.8), 0.048, 0.016, "canvas", root, seg=8)
            hoop(f"lash_lo{k}", (x * 0.985, y * 0.985, h * 0.2), 0.048, 0.016, "canvas", root, seg=8)
        ball("lamp", (0.2, -out_at(0) - 0.06, h * 0.62), 0.045, "amber", root, 1.2)
        tube("lamp_arm", [(0.2, -out_at(0) + 0.05, h * 0.74), (0.2, -out_at(0) - 0.06, h * 0.74), (0.2, -out_at(0) - 0.06, h * 0.67)], 0.012, "iron", root, 5)
        ivy("ivy", front - 1.1, lambda z: out_at(0) + 0.08, 0.02, 0.5, root, 8)
    elif family == "hexplank":
        door(root, out_at(0.1) + 0.03, 0.05, 0.95)
        for s in (-1, 1):
            a = front + s * math.pi / 3
            lit_window(f"window{s}", a, out_at(0.3) + 0.03, 0.3, root, 0.95)
        for k, (a, x, y) in enumerate(around(6, out_at(0) + 0.1, math.pi / 6)):  # raking struts under the wide deck
            tube(f"strut{k}", [(x * 0.98, y * 0.98, h * 0.5), (x * 1.16, y * 1.16, h - 0.02)], 0.03, "wood", root, 5)
    elif family == "triangle":
        for k, (a, x, y) in enumerate(around(3, 1.0)):  # struts that open out under the nest
            out = out_at(h * 0.55) * 1.0
            for s in (-1, 1):
                turn = a + s * 0.42
                tube(f"strut{k}{s}", [(x * out, y * out, h * 0.5), (math.cos(turn) * 0.34, math.sin(turn) * 0.34, h + 0.0)], 0.024, "wood", root, 5)
            tube(f"plate{k}", [(x * (out - 0.02), y * (out - 0.02), h * 0.5), (x * (out + 0.03), y * (out + 0.03), h * 0.5)], 0.06, "iron", root, 6)
        door(root, out_at(0.1) + 0.0, 0.06, 0.95)
        for s in (-1, 1):
            a = front + s * math.tau / 3
            lit_window(f"window{s}", a, out_at(0.35) + 0.01, 0.36, root, 0.9)


# ----------------------------------------------------------------- output ------

CROWNS = (build_top_round, build_weapon_volley, build_weapon_skyhook, build_weapon_ballista, build_top_triangle, build_weapon_siege,
          build_weapon_trebuchet, build_weapon_railgun, build_top_square, build_weapon_warbreaker, build_weapon_firebolt,
          build_weapon_firestorm, build_weapon_frost, build_weapon_storm, build_weapon_arcane, build_weapon_venomdart, build_top_stump,
          build_weapon_drum, build_weapon_lantern, build_top_tiered, build_weapon_standard, build_weapon_grandrally)
BODIES = tuple(body(kind, family) for family in ("octagon", *FAMILY_SPECS) for kind in ("base", "shaft"))


def ship(root):
    name = root.name
    for group in root.children_recursive:
        if group.name in ("Tier2", "Tier3", "Tier4"):
            for c in group.children_recursive:
                c.hide_render = True
    bpy.context.scene.render.resolution_percentage = 50
    render_piece(root, f"{ICON_DIR}/{name}.png", yaw_deg=-25.0 if name.startswith(("weapon_", "top_")) else 0.0)
    for c in root.children_recursive:
        c.hide_render = False
    bake_piece(root)
    path = f"{PREVIEW_DIR}/{name}.gltf"
    export_gltf_shared(root, path)
    doc = json.load(open(path))
    for image in doc.get("images", []):
        assert os.path.exists(f"{OUT_DIR}/{image['uri']}"), image["uri"]
    shutil.copyfile(path, f"{OUT_DIR}/{name}.gltf")
    shutil.copyfile(f"{PREVIEW_DIR}/{name}.bin", f"{OUT_DIR}/{name}.bin")
    count = sum(doc["accessors"][p["indices"]]["count"] // 3 for m in doc["meshes"] for p in m["primitives"])
    print("SHIPPED", name, count, "triangles")


for builder in CROWNS + BODIES:
    if ARGS[1:] and builder.__name__.removeprefix("build_") not in ARGS[1:]:
        continue
    clear_scene_objects()
    ship(builder())
