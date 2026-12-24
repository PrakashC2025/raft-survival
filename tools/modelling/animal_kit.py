"""Skinned wildlife meshes: smooth SDF bodies and lofted fins, baked textures.

A Model has bones (rest pose with identity rotation, so the game poses them in
model axes) and pieces. A piece is one closed surface: either a smooth union of
round cones and ellipsoids (skin weights follow the nearest primitives) or a
lofted shape (fins, wings, scutes, teeth). build() joins the pieces into one
mesh, unwraps it, bakes colour, roughness (alpha) and a tangent-space normal
map by sampling 3D paint and bump functions, and writes a .glb plus two PNGs.

Units are metres, Godot axes: X right, Y up, -Z forward, ground at y=0.
Needs numpy, scipy, scikit-image, pillow and bpy (decimate and unwrap only).
"""
import json
import struct
import numpy as np
from scipy.spatial import cKDTree
from skimage import measure
from PIL import Image
import bpy
import bmesh


def V(*a):
    return np.array(a, dtype=np.float64)


def srgb(*c):
    return np.array(c, dtype=np.float64) / 255.0


# ---------------------------------------------------------------- noise

def _hash(ix, iy, iz, seed=0):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1274126177) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ^ (h >> 16)) & 0xffffff).astype(np.float64) / 0xffffff


def noise(p, seed=0):
    """Smooth value noise in 0..1; p is (n,3) already scaled to cells."""
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out = out + w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm(p, seed=0, octaves=3):
    total, amp, scale = 0, .5, 1.0
    for k in range(octaves):
        total = total + noise(p * scale, seed + k) * amp
        amp *= .5
        scale *= 2.07
    return total / (1 - .5 ** octaves)


def worley(p, seed=0):
    """(distance to nearest, distance to second, random id of nearest)."""
    i = np.floor(p).astype(np.int64)
    f1 = np.full(len(p), 9.0)
    f2 = np.full(len(p), 9.0)
    ident = np.zeros(len(p))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = i + (dx, dy, dz)
                jitter = np.stack([_hash(c[:, 0], c[:, 1], c[:, 2], seed + k) for k in (1, 2, 3)], 1)
                d = np.linalg.norm(c + .15 + jitter * .7 - p, axis=1)
                near = d < f1
                f2 = np.where(near, f1, np.minimum(f2, d))
                ident = np.where(near, _hash(c[:, 0], c[:, 1], c[:, 2], seed + 9), ident)
                f1 = np.where(near, d, f1)
    return f1, f2, ident


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t)
    if t.ndim == 1:
        t = t[:, None]
    return a * (1 - t) + b * t


# ---------------------------------------------------------------- primitives

class Cone:
    """Round cone (capsule with two radii). `flat` squashes it: (x, y, z) scale."""

    def __init__(self, bone, a, b, ra, rb=None, flat=(1, 1, 1)):
        self.bone, self.a, self.b = bone, V(*a), V(*b)
        self.ra, self.rb = ra, ra if rb is None else rb
        self.flat = V(*flat)

    def dist(self, p):
        c = (self.a + self.b) * .5
        q = (p - c) / self.flat
        a, b = (self.a - c) / self.flat, (self.b - c) / self.flat
        ab = b - a
        t = np.clip((q - a) @ ab / max(ab @ ab, 1e-12), 0, 1)
        d = np.linalg.norm(q - a - t[:, None] * ab, axis=1) - (self.ra + (self.rb - self.ra) * t)
        return d * self.flat.min()

    def box(self):
        r = max(self.ra, self.rb) * self.flat
        return np.minimum(self.a, self.b) - r, np.maximum(self.a, self.b) + r


class Ball:
    """Ellipsoid."""

    def __init__(self, bone, c, r):
        self.bone, self.c, self.r = bone, V(*c), V(*r)

    def dist(self, p):
        q = (p - self.c) / self.r
        k0 = np.linalg.norm(q, axis=1)
        k1 = np.linalg.norm(q / self.r, axis=1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-9)

    def box(self):
        return self.c - self.r, self.c + self.r


def _smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


class Piece:
    def __init__(self, tag, verts, faces, weights):
        self.tag, self.verts, self.faces, self.weights = tag, verts, faces, weights


# ---------------------------------------------------------------- model

class Model:
    def __init__(self, name):
        self.name = name
        self.bones = {}  # name -> (parent, position)
        self.pieces = []
        self.tags = []

    def bone(self, name, parent, at):
        self.bones[name] = (parent, V(*at))
        return name

    def blob(self, tag, prims, voxel=.012, k=.04, tris=1000, sigma=.035, cuts=()):
        """Smooth union of primitives, meshed and reduced to `tris` triangles.
        `cuts` are primitives subtracted (mouth lines, eye sockets)."""
        lo = np.min([p.box()[0] for p in prims], axis=0) - voxel * 4
        hi = np.max([p.box()[1] for p in prims], axis=0) + voxel * 4
        n = np.ceil((hi - lo) / voxel).astype(int) + 1
        axes = [lo[i] + np.arange(n[i]) * voxel for i in range(3)]
        grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)

        def field(p):
            d = prims[0].dist(p)
            for prim in prims[1:]:
                d = _smin(d, prim.dist(p), k)
            for c in cuts:
                d = -_smin(-d, c.dist(p), k * .25)
            return d

        vol = field(grid).reshape(n)
        verts, faces, _, _ = measure.marching_cubes(vol, 0.0, spacing=(voxel,) * 3)
        verts = verts + lo
        faces = faces[:, [0, 2, 1]]
        verts, faces = _reduce(verts, faces, tris)
        faces = _outward(verts, faces)
        dist = np.stack([p.dist(verts) for p in prims], 1)
        weight = np.exp(-(dist - dist.min(1, keepdims=True)) / sigma)
        weight[weight < .05] = 0
        weights = [{} for _ in verts]
        for j, prim in enumerate(prims):
            for i in np.nonzero(weight[:, j])[0]:
                w = weights[i]
                w[prim.bone] = max(w.get(prim.bone, 0), weight[i, j])
        self._add(Piece(tag, verts, faces, weights))
        return field

    def loft(self, tag, rings, weights, caps=True):
        """Skin a list of rings (each (m,3)); `weights` gives one {bone:w} per ring
        or per vertex."""
        m = len(rings[0])
        verts = np.concatenate(rings)
        if len(weights) == len(rings):
            weights = [dict(w) for w in weights for _ in range(m)]
        faces = []
        for r in range(len(rings) - 1):
            for j in range(m):
                a, b = r * m + j, r * m + (j + 1) % m
                faces += [(a, a + m, b), (b, a + m, b + m)]
        if caps:
            for r, flip in ((0, False), (len(rings) - 1, True)):
                centre = len(verts)
                verts = np.concatenate([verts, rings[r].mean(0, keepdims=True)])
                weights = weights + [dict(weights[r * m])]
                for j in range(m):
                    a, b = r * m + j, r * m + (j + 1) % m
                    faces.append((centre, b, a) if flip else (centre, a, b))
        faces = np.array(faces)
        faces = _outward(verts, faces)
        self._add(Piece(tag, verts, faces, weights))

    def cone(self, tag, bone, a, b, radius, sides=5, tip=.0006, bend=(0, 0, 0)):
        """A tooth, claw, tusk or spine: a pointed, optionally curved cone."""
        a, b, bend = V(*a), V(*b), V(*bend)
        rings = []
        for i in range(4):
            t = i / 3
            at = a + (b - a) * t + bend * np.sin(t * np.pi)
            rings.append(_ring(at, b - a, radius * (1 - t) + tip, radius * (1 - t) + tip, sides))
        self.loft(tag, rings, [{bone: 1}] * 4)

    def ball(self, tag, bone, c, r, seg=8):
        c, r = V(*c), V(*r)
        rings = []
        for i in range(1, seg - 1):
            a = np.pi * i / (seg - 1)
            ang = np.linspace(0, 2 * np.pi, seg, endpoint=False)
            rings.append(c + np.stack([np.cos(ang) * np.sin(a) * r[0], np.sin(ang) * np.sin(a) * r[1],
                                       np.full(seg, -np.cos(a) * r[2])], 1))
        self.loft(tag, rings, [{bone: 1}] * len(rings))

    def _add(self, piece):
        self.pieces.append(piece)

    def mirror_bones(self):
        pass

    # ------------------------------------------------------------ baking

    def build(self, folder, size, paint, rough, bump, ao=None):
        """paint(pos, normal, tag) -> (n,3) colour; bump(pos, normal, tag) ->
        height in metres; rough likewise returns roughness 0..1."""
        verts, faces, weights, ftag = [], [], [], []
        offset = 0
        for i, piece in enumerate(self.pieces):
            verts.append(piece.verts)
            faces.append(piece.faces + offset)
            weights += piece.weights
            ftag += [i] * len(piece.faces)
            offset += len(piece.verts)
        verts = np.concatenate(verts)
        faces = np.concatenate(faces)
        tags = [p.tag for p in self.pieces]
        ftag = np.array(ftag)
        normals = _vertex_normals(verts, faces)
        uv = _unwrap(verts, faces)  # per corner, (f,3,2), v up
        # Split vertices where the UV differs.
        key = np.concatenate([faces.reshape(-1, 1), np.round(uv.reshape(-1, 2) * 8192).astype(np.int64)], 1)
        _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
        source = faces.reshape(-1)[first]
        tri = inverse.reshape(-1, 3)
        pos, nrm, tex = verts[source], normals[source], uv.reshape(-1, 2)[first]
        # Tangents: direction of +u, handedness so that +v (up) is the bitangent.
        e1, e2 = pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]
        d1, d2 = tex[tri[:, 1]] - tex[tri[:, 0]], tex[tri[:, 2]] - tex[tri[:, 0]]
        det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
        det = np.where(np.abs(det) < 1e-12, 1e-12, det)
        tu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det[:, None]
        tv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det[:, None]
        tu /= np.maximum(np.linalg.norm(tu, axis=1, keepdims=True), 1e-12)
        tv /= np.maximum(np.linalg.norm(tv, axis=1, keepdims=True), 1e-12)
        vt, vb = np.zeros_like(pos), np.zeros_like(pos)
        for k in range(3):
            np.add.at(vt, tri[:, k], tu)
            np.add.at(vb, tri[:, k], tv)
        vt -= nrm * np.sum(vt * nrm, 1, keepdims=True)
        length = np.linalg.norm(vt, axis=1)
        bad = length < 1e-6
        vt[bad] = np.cross(nrm[bad], (0, 1, 0)) + (1e-6, 0, 0)
        vt /= np.linalg.norm(vt, axis=1, keepdims=True)
        sign = np.where(np.sum(np.cross(nrm, vt) * vb, 1) < 0, -1.0, 1.0)

        # ---- rasterise into UV space
        px = tex * size
        px[:, 1] = size - px[:, 1]
        owner = np.full((size, size), -1)
        bary = np.zeros((size, size, 3))
        for margin in (1.6, 0.0):  # gutter first, true coverage on top
            for f, (a, b, c) in enumerate(tri):
                p = px[[a, b, c]]
                lo = np.maximum(np.floor(p.min(0) - margin).astype(int), 0)
                hi = np.minimum(np.ceil(p.max(0) + margin).astype(int), size - 1)
                if np.any(hi < lo):
                    continue
                x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + .5, np.arange(lo[1], hi[1] + 1) + .5)
                d = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (p[1, 1] - p[0, 1])
                if abs(d) < 1e-9:
                    continue
                w1 = ((x - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (y - p[0, 1])) / d
                w2 = ((p[1, 0] - p[0, 0]) * (y - p[0, 1]) - (x - p[0, 0]) * (p[1, 1] - p[0, 1])) / d
                w0 = 1 - w1 - w2
                edge = np.array([np.linalg.norm(p[2] - p[1]), np.linalg.norm(p[0] - p[2]), np.linalg.norm(p[1] - p[0])])
                slack = margin * edge / abs(d)
                inside = (w0 >= -slack[0]) & (w1 >= -slack[1]) & (w2 >= -slack[2])
                if margin > 0:
                    inside &= owner[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1] < 0
                ys, xs = np.nonzero(inside)
                w = np.clip(np.stack([w0[ys, xs], w1[ys, xs], w2[ys, xs]], 1), 0, 1)
                w /= w.sum(1, keepdims=True)
                owner[ys + lo[1], xs + lo[0]] = f
                bary[ys + lo[1], xs + lo[0]] = w
        ys, xs = np.nonzero(owner >= 0)
        f = owner[ys, xs]
        w = bary[ys, xs][:, :, None]
        tp = np.sum(pos[tri[f]] * w, 1)
        tn = np.sum(nrm[tri[f]] * w, 1)
        tn /= np.linalg.norm(tn, axis=1, keepdims=True)
        tt = np.sum(vt[tri[f]] * w, 1)
        tt -= tn * np.sum(tt * tn, 1, keepdims=True)
        tt /= np.maximum(np.linalg.norm(tt, axis=1, keepdims=True), 1e-12)
        tb = np.cross(tn, tt) * sign[tri[f, 0]][:, None]

        colour = np.zeros((len(f), 3))
        roughness = np.zeros(len(f))
        grad_t, grad_b = np.zeros(len(f)), np.zeros(len(f))
        piece_of = ftag[f]
        eps = .0015
        # Soft occlusion from the other surfaces close above each point.
        tree = cKDTree(verts)
        occlusion = np.zeros(len(f))
        for reach in (.02, .045, .09):
            occlusion += 1 - np.clip(tree.query(tp + tn * reach, workers=2)[0] / reach, 0, 1)
        for tag in sorted(set(tags)):
            m = np.isin(piece_of, [i for i, t in enumerate(tags) if t == tag])
            if not m.any():
                continue
            colour[m] = paint(tp[m], tn[m], tag)
            roughness[m] = rough(tp[m], tn[m], tag)
            h = bump(tp[m], tn[m], tag)
            grad_t[m] = (bump(tp[m] + tt[m] * eps, tn[m], tag) - h) / eps
            grad_b[m] = (bump(tp[m] + tb[m] * eps, tn[m], tag) - h) / eps
        colour *= (1 - np.clip(occlusion * .22, 0, .5))[:, None]
        detail = np.stack([-grad_t, -grad_b, np.ones(len(f))], 1)
        detail /= np.linalg.norm(detail, axis=1, keepdims=True)

        albedo = np.zeros((size, size, 4))
        albedo[...] = (*colour.mean(0), .8)
        albedo[ys, xs, :3] = colour
        albedo[ys, xs, 3] = roughness
        normal = np.zeros((size, size, 3))
        normal[...] = (.5, .5, 1)
        normal[ys, xs] = detail * .5 + .5
        for image, mode, suffix in ((albedo, "RGBA", "albedo"), (normal, "RGB", "normal")):
            Image.fromarray((np.clip(image, 0, 1) * 255 + .5).astype(np.uint8), mode).save(
                "%s/%s_%s.png" % (folder, self.name, suffix), optimize=True)

        tri_weights = [weights[i] for i in source]
        self._write_glb("%s/%s.glb" % (folder, self.name), pos, nrm,
                        np.concatenate([vt, sign[:, None]], 1),
                        np.stack([tex[:, 0], 1 - tex[:, 1]], 1), tri_weights, tri)
        volume = np.sum(np.einsum("ij,ij->i", verts[faces[:, 0]], np.cross(verts[faces[:, 1]], verts[faces[:, 2]]))) / 6
        print("%s: %d triangles, %d vertices, %d bones, volume %.3f m3, bounds %s %s" % (
            self.name, len(faces), len(pos), len(self.bones), volume,
            np.round(verts.min(0), 2), np.round(verts.max(0), 2)))
        assert len(faces) < 9000 and volume > 0

    def _write_glb(self, path, pos, nrm, tan, uv, weights, tri):
        names = list(self.bones)
        joints = np.zeros((len(pos), 4), np.uint8)
        w4 = np.zeros((len(pos), 4), np.float32)
        for i, w in enumerate(weights):
            best = sorted(w.items(), key=lambda kv: -kv[1])[:4]
            total = sum(v for _, v in best)
            for k, (bone, v) in enumerate(best):
                joints[i, k] = names.index(bone)
                w4[i, k] = v / total
        blobs, views, accessors = [], [], []

        def add(data, kind, ctype, target=None, bounds=False):
            raw = data.tobytes()
            start = sum(len(b) for b in blobs)
            blobs.append(raw + b"\0" * (-len(raw) % 4))
            view = {"buffer": 0, "byteOffset": start, "byteLength": len(raw)}
            if target:
                view["target"] = target
            views.append(view)
            acc = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(data), "type": kind}
            if bounds:
                acc["min"], acc["max"] = data.min(0).tolist(), data.max(0).tolist()
            accessors.append(acc)
            return len(accessors) - 1

        attributes = {
            "POSITION": add(pos.astype(np.float32), "VEC3", 5126, 34962, True),
            "NORMAL": add(nrm.astype(np.float32), "VEC3", 5126, 34962),
            "TANGENT": add(tan.astype(np.float32), "VEC4", 5126, 34962),
            "TEXCOORD_0": add(uv.astype(np.float32), "VEC2", 5126, 34962),
            "JOINTS_0": add(joints, "VEC4", 5121, 34962),
            "WEIGHTS_0": add(w4, "VEC4", 5126, 34962),
        }
        indices = add(tri.astype(np.uint16).reshape(-1), "SCALAR", 5123, 34963)
        inverse = []
        for name in names:
            m = np.eye(4, dtype=np.float32)
            m[3, :3] = -self.bones[name][1]  # column-major
            inverse.append(m.reshape(-1))
        ibm = add(np.array(inverse, np.float32), "MAT4", 5126)
        nodes = []
        for name in names:
            parent, at = self.bones[name]
            local = at - (self.bones[parent][1] if parent else 0)
            node = {"name": name, "translation": local.tolist()}
            children = [j for j, n in enumerate(names) if self.bones[n][0] == name]
            if children:
                node["children"] = children
            nodes.append(node)
        nodes.append({"name": "Body", "mesh": 0, "skin": 0})
        roots = [j for j, n in enumerate(names) if not self.bones[n][0]]
        gltf = {"asset": {"version": "2.0"}, "scene": 0,
                "scenes": [{"nodes": roots + [len(names)]}], "nodes": nodes,
                "meshes": [{"name": self.name, "primitives": [{"attributes": attributes, "indices": indices, "material": 0}]}],
                "materials": [{"name": self.name, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .8}}],
                "skins": [{"name": "Skeleton", "joints": list(range(len(names))), "inverseBindMatrices": ibm}],
                "accessors": accessors, "bufferViews": views,
                "buffers": [{"byteLength": sum(len(b) for b in blobs)}]}
        text = json.dumps(gltf, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        data = b"".join(blobs)
        with open(path, "wb") as out:
            out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(data)))
            out.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
            out.write(struct.pack("<II", len(data), 0x004E4942) + data)


def _ring(at, direction, rx, ry, sides):
    d = direction / max(np.linalg.norm(direction), 1e-9)
    right = np.cross(d, (0, 1, 0) if abs(d[1]) < .95 else (0, 0, 1))
    right /= np.linalg.norm(right)
    up = np.cross(right, d)
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    return at + np.cos(a)[:, None] * right * rx + np.sin(a)[:, None] * up * ry


def _outward(verts, faces):
    volume = np.sum(np.einsum("ij,ij->i", verts[faces[:, 0]], np.cross(verts[faces[:, 1]], verts[faces[:, 2]])))
    return faces[:, [0, 2, 1]] if volume < 0 else faces


def _vertex_normals(verts, faces):
    fn = np.cross(verts[faces[:, 1]] - verts[faces[:, 0]], verts[faces[:, 2]] - verts[faces[:, 0]])
    out = np.zeros_like(verts)
    for k in range(3):
        np.add.at(out, faces[:, k], fn)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def _object(verts, faces):
    mesh = bpy.data.meshes.new("m")
    mesh.from_pydata([tuple(v) for v in verts], [], [tuple(int(i) for i in f) for f in faces])
    mesh.update()
    obj = bpy.data.objects.new("o", mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    return obj


def _drop(obj):
    mesh = obj.data
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)


def _reduce(verts, faces, tris):
    if len(faces) <= tris:
        return verts, faces
    obj = _object(verts, faces)
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = tris / len(faces)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="d")
    out_v = np.array([v.co for v in obj.data.vertices])
    out_f = np.array([[obj.data.loops[i].vertex_index for i in p.loop_indices] for p in obj.data.polygons])
    _drop(obj)
    return out_v, out_f


def _unwrap(verts, faces):
    obj = _object(verts, faces)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.004, area_weight=0)
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = obj.data.uv_layers.active.data
    uv = np.array([[layer[i].uv[:] for i in p.loop_indices] for p in obj.data.polygons])
    assert len(uv) == len(faces)
    _drop(obj)
    return uv
