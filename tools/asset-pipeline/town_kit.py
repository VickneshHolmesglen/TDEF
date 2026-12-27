"""Mesh kit of the Sanctuary's 3D buildings (ADR-0047), used by town_buildings.py.

Pure Python + numpy: no Blender. A Mesh collects triangles with a colour, a paint
pattern and metric UVs, and is written as a one-material .glb. The pattern number
sits in the vertex colour's alpha; src/shaders/town_building.gdshader draws the
bricks, tiles, planks and glow it stands for, so keep both lists in step.

Axes as in Godot: X right, Y up, +Z toward the viewer. Angles in degrees about Y;
0 faces the viewer, 90 faces right.
"""
import json
import math
import struct

import numpy as np

PLAIN, MASONRY, TILES, PLANKS, THATCH, COBBLE, CLOTH, METAL, WINDOW, MAGIC, LEAF, FIRE, GLASS = range(13)


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def shade(h, k):
    return np.clip(rgb(h) if isinstance(h, str) else h, 0, 1) * k


class Mesh:
    def __init__(self, seed=1):
        self.pos, self.nor, self.uv, self.col = [], [], [], []
        self.stack = [np.eye(4)]
        self.rng = np.random.default_rng(seed)

    # -- placement ---------------------------------------------------------
    def at(self, x=0.0, y=0.0, z=0.0, turn=0.0, scale=1.0, pitch=0.0, roll=0.0):
        """Context manager: everything inside is placed in this local frame."""
        a, p, r = (math.radians(v) for v in (turn, pitch, roll))
        ry = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
        rx = np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
        rz = np.array([[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]])
        m = np.eye(4)
        m[:3, :3] = ry @ rx @ rz * scale
        m[:3, 3] = (x, y, z)
        return _Frame(self, m)

    # -- primitives --------------------------------------------------------
    def poly(self, pts, color, kind=PLAIN, uvs=None, normals=None, shades=None):
        """Convex polygon, counter-clockwise seen from outside."""
        p = np.array(pts, float)
        n = np.zeros(3)
        for i in range(len(p)):  # Newell: safe for slivers
            n += np.cross(p[i], p[(i + 1) % len(p)])
        if np.linalg.norm(n) < 1e-9:
            return
        n /= np.linalg.norm(n)
        if uvs is None:
            t = np.array([1.0, 0, 0]) if abs(n[1]) > 0.98 else np.cross([0, 1.0, 0], n)
            t /= np.linalg.norm(t)
            uvs = np.stack([p @ t, p @ np.cross(n, t)], 1)
        base = shade(color, 1.0)
        m = self.stack[-1]
        rot = m[:3, :3] / np.cbrt(np.linalg.det(m[:3, :3]))
        w = p @ m[:3, :3].T + m[:3, 3]
        nn = (np.array(normals, float) if normals is not None else np.repeat(n[None], len(p), 0)) @ rot.T
        for i in range(1, len(p) - 1):
            for k in (0, i, i + 1):
                self.pos.append(w[k])
                self.nor.append(nn[k])
                self.uv.append(uvs[k])
                s = shades[k] if shades is not None else 1.0
                self.col.append((*np.clip(base * s, 0, 1), (kind + 0.5) / 16.0))

    def box(self, x, y, z, w, h, d, color, kind=PLAIN, turn=0.0, foot=1.0, top=(1.0, 1.0), skip=""):
        """Box standing on (x, y, z). `foot`: shade of its bottom edge. `top`: size of
        the top face as a share of the bottom's. `skip`: faces left out (b, t)."""
        with self.at(x, y, z, turn):
            a, b = w / 2, d / 2
            c, e = a * top[0], b * top[1]
            lo = [(-a, 0, b), (a, 0, b), (a, 0, -b), (-a, 0, -b)]
            hi = [(-c, h, e), (c, h, e), (c, h, -e), (-c, h, -e)]
            for i in range(4):
                j = (i + 1) % 4
                self.poly([lo[i], lo[j], hi[j], hi[i]], color, kind, shades=(foot, foot, 1, 1))
            if "t" not in skip and c > 1e-6 and e > 1e-6:
                self.poly([hi[0], hi[1], hi[2], hi[3]], color, PLAIN if kind in (MASONRY, TILES) else kind)

    def cyl(self, x, y, z, r0, r1, h, color, kind=PLAIN, n=12, foot=1.0, cap=True, smooth=True, start=0.0, sweep=360.0):
        """Upright frustum; a cone for r1 = 0. Open arcs with `sweep` < 360."""
        with self.at(x, y, z):
            steps = max(2, round(n * sweep / 360.0))
            slope = (r0 - r1) / math.hypot(h, r0 - r1)
            flat = h / math.hypot(h, r0 - r1)
            ring = [math.radians(start + sweep * i / steps) for i in range(steps + 1)]
            length = math.hypot(h, r0 - r1)
            for i in range(steps):
                a, b = ring[i], ring[i + 1]
                pt = lambda ang, r, yy: (math.sin(ang) * r, yy, math.cos(ang) * r)
                nr = lambda ang: (math.sin(ang) * flat, slope, math.cos(ang) * flat)
                mid = (a + b) / 2
                ns = [nr(a), nr(b), nr(b), nr(a)] if smooth else [nr(mid)] * 4
                rr = max(r0, r1)
                uv = [(a * rr, 0), (b * rr, 0), (b * rr, length), (a * rr, length)]
                if r1 < 1e-6:
                    self.poly([pt(a, r0, 0), pt(b, r0, 0), (0, h, 0)], color, kind,
                              uvs=[uv[0], uv[1], ((a + b) / 2 * rr, length)], normals=[ns[0], ns[1], nr(mid)],
                              shades=(foot, foot, 1))
                else:
                    self.poly([pt(a, r0, 0), pt(b, r0, 0), pt(b, r1, h), pt(a, r1, h)], color, kind,
                              uvs=uv, normals=ns, shades=(foot, foot, 1, 1))
            if cap and r1 > 1e-6 and sweep >= 360.0:
                self.poly([(math.sin(a) * r1, h, math.cos(a) * r1) for a in ring[:-1]], color,
                          PLAIN if kind in (MASONRY, TILES) else kind)

    def ball(self, x, y, z, r, color, kind=PLAIN, n=12, rows=6, half=False, squash=1.0, bumps=0.0):
        """Sphere, or a dome for `half`."""
        lo = 0.0 if half else -math.pi / 2
        bump = self.rng.uniform(1 - bumps, 1 + bumps, (rows + 1, n))
        with self.at(x, y, z):
            def pt(j, i):
                t = lo + (math.pi / 2 - lo) * j / rows
                a = math.tau * i / n
                k = np.array([math.cos(t) * math.sin(a), math.sin(t) * squash, math.cos(t) * math.cos(a)])
                return k * r * (bump[j, i % n] if 0 < j < rows else 1.0), k / np.linalg.norm(k), (a * r, t * r)
            for j in range(rows):
                for i in range(n):
                    q = [pt(j, i), pt(j, i + 1), pt(j + 1, i + 1), pt(j + 1, i)]
                    if j == rows - 1:
                        q = q[:3]
                    if j == 0 and not half:
                        q = [q[0], q[2], q[3]] if len(q) == 4 else q
                    self.poly([v[0] for v in q], color, kind, uvs=[v[2] for v in q], normals=[v[1] for v in q],
                              shades=[0.78 + 0.22 * (v[1][1] * 0.5 + 0.5) for v in q])

    def ring(self, x, y, z, r, thick, color, kind=METAL, n=20, pitch=0.0, roll=0.0, turn=0.0):
        """Thin hoop lying flat, or standing after `pitch`."""
        with self.at(x, y, z, turn, pitch=pitch, roll=roll):
            for i in range(n):
                a, b = math.tau * i / n, math.tau * (i + 1) / n
                p = lambda ang, rr, yy: (math.sin(ang) * rr, yy, math.cos(ang) * rr)
                o, k, h = r + thick, r - thick, thick
                self.poly([p(a, o, -h), p(b, o, -h), p(b, o, h), p(a, o, h)], color, kind)
                self.poly([p(b, k, -h), p(a, k, -h), p(a, k, h), p(b, k, h)], color, kind)
                self.poly([p(a, k, h), p(a, o, h), p(b, o, h), p(b, k, h)], color, kind)
                self.poly([p(b, k, -h), p(b, o, -h), p(a, o, -h), p(a, k, -h)], color, kind)

    def beam(self, a, b, w, color, kind=PLAIN):
        """Square bar between two points."""
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        length = np.linalg.norm(d)
        d /= length
        side = np.cross(d, [0, 1.0, 0] if abs(d[1]) < 0.95 else [1.0, 0, 0])
        side /= np.linalg.norm(side)
        up = np.cross(side, d)
        off = [(-side - up), (side - up), (side + up), (-side + up)]
        lo = [a + o * w / 2 for o in off]
        hi = [b + o * w / 2 for o in off]
        for i in range(4):
            j = (i + 1) % 4
            self.poly([lo[i], lo[j], hi[j], hi[i]], color, kind,
                      uvs=[(i * w, 0), (i * w + w, 0), (i * w + w, length), (i * w, length)])
        self.poly(lo[::-1], color, kind)
        self.poly(hi, color, kind)

    # -- output ------------------------------------------------------------
    def arrays(self):
        return (np.array(self.pos, np.float32), np.array(self.nor, np.float32),
                np.array(self.uv, np.float32), np.array(self.col, np.float32))

    def write(self, path, name, scale, offset):
        pos, nor, uv, col = self.arrays()
        pos = (pos * scale + np.array(offset)).astype("<f4")
        uv = (uv * scale).astype("<f4")  # patterns are sized in town px
        packed = np.concatenate([pos, nor, uv, col], 1).round(4)
        unique, index = np.unique(packed, axis=0, return_inverse=True)
        blobs = [unique[:, 0:3].astype("<f4"), unique[:, 3:6].astype("<f4"), unique[:, 6:8].astype("<f4"),
                 np.round(unique[:, 8:12] * 255).astype("u1"), index.reshape(-1).astype("<u4")]
        views, accessors, data = [], [], b""
        for i, (blob, kind, ctype) in enumerate(zip(blobs, ("VEC3", "VEC3", "VEC2", "VEC4", "SCALAR"),
                                                    (5126, 5126, 5126, 5121, 5125))):
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": blob.nbytes, "target": 34963 if i == 4 else 34962})
            acc = {"bufferView": i, "componentType": ctype, "count": len(blob), "type": kind}
            if i == 0:
                acc |= {"min": blob.min(0).tolist(), "max": blob.max(0).tolist()}
            if i == 3:
                acc["normalized"] = True
            accessors.append(acc)
            data += blob.tobytes()
        doc = {"asset": {"version": "2.0", "generator": "town_buildings.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
               "nodes": [{"name": name, "mesh": 0}], "materials": [{"name": "town_paint"}],
               "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3},
                                                          "indices": 4, "material": 0}]}],
               "buffers": [{"byteLength": len(data)}], "bufferViews": views, "accessors": accessors}
        head = json.dumps(doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(head) + len(data), len(head), 0x4E4F534A) + head +
                    struct.pack("<II", len(data), 0x004E4942) + data)
        return len(unique), len(index) // 3


class _Frame:
    def __init__(self, mesh, m):
        self.mesh, self.m = mesh, m

    def __enter__(self):
        self.mesh.stack.append(self.mesh.stack[-1] @ self.m)

    def __exit__(self, *_):
        self.mesh.stack.pop()
