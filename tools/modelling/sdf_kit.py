"""Hard-surface modelling with signed distance fields, baked to game assets.

Each Piece is a set of Solids. A Solid is a distance function plus a material.
Pieces are meshed at high detail with marching cubes, reduced to a phone-sized
mesh, and the lost detail (rounded edges, seams, bolts, wear, scratches) is
baked into colour, normal and occlusion/roughness/metal textures in Blender.

Units are metres. Axes are Godot's: X right, Y up, -Z forward.
Run with a Python that has bpy, numpy, scipy and scikit-image.
"""
import math
import os
import numpy as np
from skimage import measure
import bpy, bmesh
from mathutils import Matrix

# name: colour (linear), metal, roughness, worn colour, worn metal, edge wear, grain kind, glow
MATERIALS = {
    "gunmetal": ((.035, .037, .041), .92, .40, (.30, .31, .33), 1.0, .55, "brushed", 0),
    "steel":    ((.27, .28, .30), 1.0, .30, (.55, .56, .58), 1.0, .5, "brushed", 0),
    "blued":    ((.017, .020, .028), .95, .30, (.33, .33, .34), 1.0, .65, "brushed", 0),
    "polymer":  ((.016, .017, .018), .0, .62, (.055, .055, .055), .0, .5, "stipple", 0),
    "rubber":   ((.010, .010, .010), .0, .86, (.03, .03, .03), .0, .3, "stipple", 0),
    "wood":     ((.17, .070, .028), .0, .46, (.30, .16, .075), .0, .6, "wood", 0),
    "brass":    ((.62, .42, .15), 1.0, .30, (.80, .62, .30), 1.0, .4, "brushed", 0),
    "copper":   ((.52, .21, .10), 1.0, .34, (.80, .42, .26), 1.0, .4, "brushed", 0),
    "cloth":    ((.20, .16, .10), .0, .92, (.30, .25, .17), .0, .3, "weave", 0),
    "armour":   ((.50, .51, .50), .15, .42, (.16, .15, .14), .85, .75, "paint", 0),
    "plate":    ((.12, .13, .14), .55, .45, (.36, .36, .37), .95, .6, "paint", 0),
    "dark":     ((.022, .024, .027), .65, .50, (.20, .20, .21), .9, .5, "paint", 0),
    "orange":   ((.58, .135, .012), .1, .44, (.16, .15, .14), .85, .8, "paint", 0),
    "red":      ((.30, .008, .008), .72, .24, (.42, .42, .43), 1.0, .5, "carpaint", 0),
    "gold":     ((.60, .33, .070), 1.0, .25, (.85, .68, .38), 1.0, .4, "carpaint", 0),
    "pearl":    ((.56, .61, .64), .35, .27, (.13, .14, .15), .9, .38, "carpaint", 0),
    "navy":     ((.010, .040, .080), .80, .25, (.36, .39, .42), 1.0, .45, "carpaint", 0),
    "amber":    ((.78, .24, .012), .35, .30, (.20, .18, .16), .9, .40, "carpaint", 0),
    "undersuit":((.020, .022, .026), .25, .62, (.07, .07, .075), .4, .3, "mesh", 0),
    "olive":    ((.085, .095, .045), .1, .60, (.20, .19, .17), .8, .7, "paint", 0),
    "glass":    ((.010, .020, .035), .0, .05, (.02, .03, .05), .0, .0, "clean", 0),
    "red_glow": ((1.0, .045, .015), .0, .30, (1.0, .045, .015), .0, .0, "clean", 1),
    "rock":     ((.235, .225, .210), .0, .86, (.42, .405, .375), .0, .8, "rock", 0),
    "rockdark": ((.105, .098, .092), .0, .90, (.25, .235, .215), .0, .7, "rock", 0),
    "bronze":   ((.26, .150, .050), 1.0, .40, (.72, .50, .22), 1.0, .7, "brushed", 0),
    "lava":     ((1.0, .24, .035), .0, .60, (1.0, .24, .035), .0, .0, "clean", 1),
    "cyan_glow":((.10, .62, 1.0), .0, .30, (.10, .62, 1.0), .0, .0, "clean", 1),
}

# ------------------------------------------------------------------- math
def rot(x=0.0, y=0.0, z=0.0):
    """Euler rotation, same order as Godot (YXZ)."""
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return ry @ rx @ rz

def frame(a, b, front=(0, 0, 1)):
    """Matrix whose Y column runs from a to b; Z stays close to `front`."""
    y = np.subtract(b, a).astype(float); y /= np.linalg.norm(y)
    z = np.array(front, float); z -= y * z.dot(y); z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)

def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)

def _poly(points, px, py):
    pts = np.asarray(points, np.float32)
    d = np.full(px.shape, 1e9, np.float32)
    sign = np.ones(px.shape, np.float32)
    for i in range(len(pts)):
        a, b = pts[i], pts[i - 1]
        ex, ey = b - a
        wx, wy = px - a[0], py - a[1]
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey + 1e-12), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        c1, c2, c3 = py >= a[1], py < b[1], ex * wy > ey * wx
        flip = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3)
        sign[flip] *= -1
    return sign * np.sqrt(d)

def _extrude(d2, w, r):
    a, b = d2 + r, w + r
    return np.minimum(np.maximum(a, b), 0) + np.sqrt(np.maximum(a, 0) ** 2 + np.maximum(b, 0) ** 2) - r

# -------------------------------------------------------------- primitives
class Solid:
    """fn(P) -> distance, with P an (..., 3) array in the solid's own frame."""
    def __init__(self, fn, low, high, mat="gunmetal", at=(0, 0, 0), basis=None):
        self.fn, self.mat = fn, mat
        self.at = np.array(at, float)
        self.basis = np.eye(3) if basis is None else np.asarray(basis, float)
        self.low, self.high = np.array(low, float), np.array(high, float)
        self.cuts, self.blend, self.keep = [], 0.0, []
    def bounds(self):
        corners = np.array([[x, y, z] for x in (self.low[0], self.high[0]) for y in (self.low[1], self.high[1]) for z in (self.low[2], self.high[2])])
        world = corners @ self.basis.T + self.at
        return world.min(0), world.max(0)
    def raw(self, P): return self.fn((P - self.at.astype(np.float32)) @ self.basis.astype(np.float32))
    def dist(self, P):
        d = self.raw(P)
        for other, k in self.keep: d = smax(d, other.dist(P), k) if k else np.maximum(d, other.dist(P))
        for other, k in self.cuts: d = smax(d, -other.dist(P), k) if k else np.maximum(d, -other.dist(P))
        return d
    def cut(self, *others, soft=.0008):
        self.cuts += [(o, soft) for o in others]; return self
    def within(self, *others, soft=.0008):
        self.keep += [(o, soft) for o in others]; return self
    def of(self, mat): self.mat = mat; return self

def _basis(turn):
    if turn is None: return None
    return rot(*turn) if np.ndim(turn) == 1 else turn

def box(size, at=(0, 0, 0), mat="gunmetal", r=.002, turn=None, taper=1.0):
    h = np.array(size, np.float32) / 2
    def fn(P):
        s = 1.0 + (taper - 1.0) * np.clip(P[..., 1] / (2 * h[1]) + .5, 0, 1)
        q = np.stack([np.abs(P[..., 0]) - h[0] * s, np.abs(P[..., 1]) - h[1], np.abs(P[..., 2]) - h[2] * s], -1) + r
        return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
    grow = h * [max(1, taper), 1, max(1, taper)]
    return Solid(fn, -grow, grow, mat, at, _basis(turn))

def side(points, half, at=(0, 0, 0), mat="gunmetal", r=.002, turn=None):
    """Side silhouette given as (z, y) points, extruded to +-half in X."""
    pts = np.array(points, float)
    def fn(P): return _extrude(_poly(pts, P[..., 2], P[..., 1]), np.abs(P[..., 0]) - half, r)
    return Solid(fn, (-half, pts[:, 1].min(), pts[:, 0].min()), (half, pts[:, 1].max(), pts[:, 0].max()), mat, at, _basis(turn))

def plan(points, half, at=(0, 0, 0), mat="gunmetal", r=.002, turn=None):
    """Front silhouette given as (x, y) points, extruded to +-half in Z."""
    pts = np.array(points, float)
    def fn(P): return _extrude(_poly(pts, P[..., 0], P[..., 1]), np.abs(P[..., 2]) - half, r)
    return Solid(fn, (pts[:, 0].min(), pts[:, 1].min(), -half), (pts[:, 0].max(), pts[:, 1].max(), half), mat, at, _basis(turn))

def lathe(profile, at=(0, 0, 0), mat="steel", axis="y", r=.0, turn=None, squash=(1, 1)):
    """(radius, height) outline turned round Y (or along -Z / X)."""
    pts = [tuple(p) for p in profile]
    if pts[0][0] > 0: pts.insert(0, (0, pts[0][1]))
    if pts[-1][0] > 0: pts.append((0, pts[-1][1]))
    pts = np.array([(-.02 if p[0] == 0 else p[0], p[1]) for p in pts], float)
    def fn(P): return _poly(pts, np.hypot(P[..., 0] / squash[0], P[..., 2] / squash[1]), P[..., 1]) - r
    m, s = pts[:, 0].max() + r, max(squash)
    basis = {"y": np.eye(3), "z": rot(-math.pi / 2), "x": rot(0, 0, -math.pi / 2)}[axis]
    if turn is not None: basis = _basis(turn) @ basis
    return Solid(fn, (-m * s, pts[:, 1].min() - r, -m * s), (m * s, pts[:, 1].max() + r, m * s), mat, at, basis)

def ringed(outline, at=(0, 0, 0), mat="steel", axis="y", turn=None):
    """Closed (radius, height) outline with a hole: tubes, hoops, ducts."""
    pts = np.array(outline, float)
    def fn(P): return _poly(pts, np.hypot(P[..., 0], P[..., 2]), P[..., 1])
    m = pts[:, 0].max()
    basis = {"y": np.eye(3), "z": rot(-math.pi / 2), "x": rot(0, 0, -math.pi / 2)}[axis]
    if turn is not None: basis = _basis(turn) @ basis
    return Solid(fn, (-m, pts[:, 1].min(), -m), (m, pts[:, 1].max(), m), mat, at, basis)

def tube(outer, inner, length, at=(0, 0, 0), mat="steel", axis="z", turn=None, r=.0008):
    c = r
    return ringed([(inner + c, 0), (outer - c, 0), (outer, c), (outer, length - c), (outer - c, length), (inner + c, length), (inner, length - c), (inner, c)], at, mat, axis, turn)

def rod(a, b, ra, rb=None, mat="steel", flat=False):
    a, b = np.array(a, float), np.array(b, float)
    rb = ra if rb is None else rb
    length = np.linalg.norm(b - a)
    seed = (0, 0, 1) if abs((b - a)[2]) < .9 * length else (0, 1, 0)
    def fn(P):
        y = P[..., 1]; t = np.clip(y / length, 0, 1)
        radial = np.hypot(P[..., 0], P[..., 2]) - (ra + (rb - ra) * t)
        if flat: return _extrude(radial, np.abs(y - length / 2) - length / 2, min(ra, rb) * .15)
        over = y - np.clip(y, 0, length)
        return np.sqrt((radial + ra + (rb - ra) * t) ** 2 + over ** 2) - (ra + (rb - ra) * t)
    m = max(ra, rb)
    return Solid(fn, (-m, -m, -m), (m, length + m, m), mat, a, frame(a, b, seed))

def ball(radius, at=(0, 0, 0), mat="steel", squash=(1, 1, 1), turn=None):
    s = np.array(squash, np.float32)
    def fn(P): return (np.linalg.norm(P / s, axis=-1) - radius) * s.min()
    return Solid(fn, -radius * s, radius * s, mat, at, _basis(turn))

def torus(radius, thick, at=(0, 0, 0), mat="steel", axis="y", turn=None):
    def fn(P): return np.hypot(np.hypot(P[..., 0], P[..., 2]) - radius, P[..., 1]) - thick
    m = radius + thick
    basis = {"y": np.eye(3), "z": rot(-math.pi / 2), "x": rot(0, 0, -math.pi / 2)}[axis]
    if turn is not None: basis = _basis(turn) @ basis
    return Solid(fn, (-m, -thick, -m), (m, thick, m), mat, at, basis)

def pipe(points, radius, mat="rubber"):
    """Smooth hose through the points."""
    from scipy.interpolate import CubicSpline
    pts = np.array(points, float)
    s = CubicSpline(np.linspace(0, 1, len(pts)), pts)(np.linspace(0, 1, 9 * len(pts))).astype(np.float32)
    def fn(P):
        best = np.full(P.shape[:-1], 1e9, np.float32)
        for a, b in zip(s[:-1], s[1:]):
            ab = b - a; ap = P - a
            t = np.clip((ap @ ab) / (ab @ ab), 0, 1)[..., None]
            best = np.minimum(best, ((ap - ab * t) ** 2).sum(-1))
        return np.sqrt(best) - radius
    return Solid(fn, s.min(0) - radius, s.max(0) + radius, mat)

def field(fn, low, high, mat): return Solid(fn, low, high, mat)

def screw(at, radius, facing=(1, 0, 0), mat="steel", hexed=False):
    """Bolt head with a hex socket (or a hex head), pointing along `facing`."""
    up = np.array(facing, float)
    basis = frame((0, 0, 0), up, (0, 0, 1) if abs(up[2]) < .9 else (0, 1, 0))
    def hexagon(P, s):
        a = np.arctan2(P[..., 2], P[..., 0]); q = np.hypot(P[..., 0], P[..., 2])
        k = math.pi / 3
        return q * np.cos((a + k / 2) % k - k / 2) - s
    def fn(P):
        h = np.abs(P[..., 1]) - radius * .55
        if hexed: return _extrude(hexagon(P, radius * .9), h, radius * .12)
        d = _extrude(np.hypot(P[..., 0], P[..., 2]) - radius, h, radius * .22)
        return np.maximum(d, -np.maximum(hexagon(P, radius * .48), radius * .05 - P[..., 1]))
    m = radius
    return Solid(fn, (-m, -m * .55, -m), (m, m * .55, m), mat, at, basis)

# ------------------------------------------------------------------ meshing
class Piece:
    def __init__(self, name, solids, at=(0, 0, 0), step=.001, faces=2000, weights=None):
        self.name, self.solids, self.at = name, solids, at
        self.step, self.faces, self.weights = step, faces, weights

def _surface(solid, step):
    low, high = solid.bounds()
    for other, _ in solid.keep:
        l, h = other.bounds(); low, high = np.maximum(low, l), np.minimum(high, h)
    low, high = low - step * 2.5, high + step * 2.5
    count = np.maximum(((high - low) / step).astype(int) + 1, 4)
    axes = [np.linspace(low[i], low[i] + step * (count[i] - 1), count[i], dtype=np.float32) for i in range(3)]
    volume = np.empty(count, np.float32)
    # Only blocks the surface can pass through are sampled finely.
    size = 14
    marks = [np.arange(0, n, size) for n in count]
    centre = [np.minimum(m + size / 2, n - 1) * step + low[i] for i, (m, n) in enumerate(zip(marks, count))]
    X, Y, Z = np.meshgrid(*[c.astype(np.float32) for c in centre], indexing="ij")
    rough = solid.dist(np.stack([X, Y, Z], -1))
    reach = size * step * .5 * 1.7321 * 2.2
    for i, x in enumerate(marks[0]):
        for j, y in enumerate(marks[1]):
            for k, z in enumerate(marks[2]):
                here = (slice(x, x + size), slice(y, y + size), slice(z, z + size))
                if abs(rough[i, j, k]) > reach: volume[here] = rough[i, j, k]; continue
                G = np.meshgrid(*[axes[a][here[a]] for a in range(3)], indexing="ij")
                volume[here] = solid.dist(np.stack(G, -1))
    if volume.min() >= 0 or volume.max() <= 0: return None
    verts, faces, _, _ = measure.marching_cubes(volume, 0.0, spacing=(step,) * 3)
    return verts + low, faces

def _hidden(solids, index, verts, slack):
    """Vertices buried in another solid never show: drop those faces."""
    buried = np.zeros(len(verts), bool)
    P = verts.astype(np.float32)
    for j, other in enumerate(solids):
        if j == index: continue
        low, high = other.bounds()
        near = ((P > low) & (P < high)).all(1) & ~buried
        if near.any():
            hits = np.zeros(len(P), bool); hits[near] = other.dist(P[near]) < -slack
            buried |= hits
    return buried

def to_blender(v):
    v = np.asarray(v); return np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1)

def _object(name, verts, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(to_blender(verts).tolist(), [], faces.tolist())
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj

# ---------------------------------------------------------------- materials
def _node_material(name):
    base, metal, rough, worn, worn_metal, wear, grain, glow = MATERIALS[name]
    mat = bpy.data.materials.new("hi_" + name)
    mat.use_nodes = True
    t = mat.node_tree; t.nodes.clear(); L = t.links
    def N(kind, **props):
        n = t.nodes.new(kind)
        for key, value in props.items(): setattr(n, key, value)
        return n
    def mathn(op, a, b, clamp=True):
        n = N("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: L.new(v, n.inputs[i])
        return n.outputs[0]
    def noise(scale, detail=6, rough_=.6, stretch=None, distortion=0.0):
        n = N("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail; n.inputs["Roughness"].default_value = rough_; n.inputs["Distortion"].default_value = distortion
        source = coord.outputs["Object"]
        if stretch:
            m = N("ShaderNodeMapping"); m.inputs["Scale"].default_value = stretch; L.new(source, m.inputs["Vector"]); source = m.outputs[0]
        L.new(source, n.inputs["Vector"]); return n.outputs[0]
    def ramp(value, a, b):
        n = N("ShaderNodeMapRange", clamp=True); L.new(value, n.inputs[0]); n.inputs[1].default_value = a; n.inputs[2].default_value = b; return n.outputs[0]
    def mix(f, a, b):
        n = N("ShaderNodeMix", data_type="RGBA")
        if isinstance(f, (int, float)): n.inputs[0].default_value = f
        else: L.new(f, n.inputs[0])
        for slot, v in ((6, a), (7, b)):
            if isinstance(v, tuple): n.inputs[slot].default_value = (*v[:3], 1)
            else: L.new(v, n.inputs[slot])
        return n.outputs[2]
    coord = N("ShaderNodeTexCoord")
    size = SCALE[0]
    # Edge wear: a bevelled normal differs from the true one only near edges.
    geo = N("ShaderNodeNewGeometry")
    bevel = N("ShaderNodeBevel", samples=8); bevel.inputs["Radius"].default_value = .0042 * size
    dot = N("ShaderNodeVectorMath", operation="DOT_PRODUCT"); L.new(geo.outputs["Normal"], dot.inputs[0]); L.new(bevel.outputs[0], dot.inputs[1])
    edge = ramp(dot.outputs["Value"], .995, .86)
    ao = N("ShaderNodeAmbientOcclusion", samples=12); ao.inputs["Distance"].default_value = (.010 if grain == "rock" else .022) * size
    open_ = ramp(ao.outputs["AO"], .55, .97)
    patchy = noise(42 / size, 7, .68)
    edge = mathn("MULTIPLY", mathn("MULTIPLY", edge, open_), ramp(patchy, .60 - .25 * wear, .74 - .25 * wear))
    # Long fine scratches and rare chips on open surfaces.
    scratch = N("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE"); m = N("ShaderNodeMapping")
    m.inputs["Rotation"].default_value = (.5, .7, .3); m.inputs["Scale"].default_value = (5 / size, 90 / size, 26 / size)
    wob = N("ShaderNodeVectorMath", operation="ADD"); L.new(coord.outputs["Object"], m.inputs["Vector"]); L.new(m.outputs[0], wob.inputs[0]); L.new(noise(12 / size, 2), wob.inputs[1])
    L.new(wob.outputs[0], scratch.inputs["Vector"])
    lines = mathn("MULTIPLY", ramp(scratch.outputs[0], .020, .0), ramp(noise(16 / size, 4), .56, .66))
    chips = ramp(noise(75 / size, 5, .7), .735 - .03 * wear, .76 - .03 * wear)
    worn_mask = edge
    if wear > 0: worn_mask = mathn("MAXIMUM", edge, mathn("MULTIPLY", mathn("MAXIMUM", mathn("MULTIPLY", lines, .55), chips if grain in ("paint", "carpaint") else 0.0), min(1.0, wear * 1.1)))
    tone = noise(7 / size, 6, .62)
    fine = noise(420 / size, 3, .6)
    height = mathn("MULTIPLY", fine, .25)
    colour = base
    rough_extra = 0.0
    if grain == "wood":
        rings = noise(26 / size, 8, .62, (9, 1.0, 9), 1.6)       # grain runs along the gun (Blender Y)
        streak = noise(120 / size, 5, .7, (6, .35, 6))
        dark = tuple(c * .33 for c in base); light = tuple(min(1, c * 1.75) for c in base)
        colour = mix(ramp(rings, .30, .70), dark, light)
        colour = mix(mathn("MULTIPLY", ramp(streak, .52, .72), .55), colour, tuple(c * .25 for c in base))
        height = mathn("ADD", mathn("MULTIPLY", streak, .8), mathn("MULTIPLY", rings, .4), False)
    elif grain == "stipple":
        dots = N("ShaderNodeTexVoronoi"); dots.inputs["Scale"].default_value = 620 / size; L.new(coord.outputs["Object"], dots.inputs["Vector"])
        height = mathn("MULTIPLY", dots.outputs["Distance"], 1.2, False)
        colour = mix(ramp(tone, .3, .7), tuple(c * .8 for c in base), tuple(c * 1.35 for c in base))
    elif grain in ("weave", "mesh"):
        cells = N("ShaderNodeTexVoronoi" if grain == "mesh" else "ShaderNodeTexBrick")
        if grain == "mesh": cells.inputs["Scale"].default_value = 210; cells.feature = "DISTANCE_TO_EDGE"; L.new(coord.outputs["Object"], cells.inputs["Vector"]); k = ramp(cells.outputs[0], .0, .16)
        else:
            k = ramp(noise(300 / size, 2, .5, (1, 3, 1)), .35, .65)
        height = mathn("MULTIPLY", k, 1.6, False)
        colour = mix(k, tuple(c * .45 for c in base), tuple(c * 1.35 for c in base))
    elif grain == "brushed":
        brush = noise(300 / size, 3, .7, (1, .06, 1))
        height = mathn("MULTIPLY", brush, .5)
        colour = mix(ramp(tone, .32, .70), tuple(c * .78 for c in base), tuple(min(1, c * 1.22) for c in base))
        rough_extra = mathn("MULTIPLY", ramp(brush, .3, .7), .12)
    elif grain in ("paint", "carpaint"):
        colour = mix(ramp(tone, .32, .70), tuple(c * .82 for c in base), tuple(min(1, c * 1.10) for c in base))
        if grain == "carpaint": height = mathn("MULTIPLY", fine, .06)
    lava = None
    if grain == "rock":
        # Weathered stone: blotches, pits, strata, and cracks that glow where
        # the heat of the core reaches them.
        blot = noise(1.1, 8, .66); pits = noise(16, 6, .75); strata = noise(2.2, 5, .6, (.5, .5, 4.5), .6)
        colour = mix(ramp(blot, .34, .68), tuple(c * .55 for c in base), tuple(min(1, c * 1.45) for c in base))
        colour = mix(mathn("MULTIPLY", ramp(strata, .50, .66), .45), colour, (base[0] * 1.25, base[1] * 1.08, base[2] * .82))
        colour = mix(mathn("MULTIPLY", ramp(pits, .50, .34), .55), colour, tuple(c * .30 for c in base))
        def cracks(scale, width, seed):
            v = N("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE"); v.inputs["Scale"].default_value = scale
            add = N("ShaderNodeVectorMath", operation="ADD"); L.new(coord.outputs["Object"], add.inputs[0])
            warp = N("ShaderNodeTexNoise"); warp.inputs["Scale"].default_value = scale * 2.4; warp.inputs["Detail"].default_value = 5; L.new(coord.outputs["Object"], warp.inputs["Vector"])
            scaled = N("ShaderNodeVectorMath", operation="SCALE"); L.new(warp.outputs["Color"], scaled.inputs[0]); scaled.inputs["Scale"].default_value = .55 / scale
            L.new(scaled.outputs[0], add.inputs[1]); shift = N("ShaderNodeVectorMath", operation="ADD"); L.new(add.outputs[0], shift.inputs[0]); shift.inputs[1].default_value = (seed, seed * 1.7, 0)
            L.new(shift.outputs[0], v.inputs["Vector"]); return ramp(v.outputs[0], width, width * .25)
        wide = cracks(.62, .021, 3.1); thin = cracks(1.9, .018, 9.4)
        gate = ramp(noise(.42, 3, .5), .53, .61)
        split = mathn("MAXIMUM", wide, mathn("MULTIPLY", thin, .7))
        colour = mix(mathn("MULTIPLY", split, .85), colour, (.020, .016, .014))
        lava = mathn("MULTIPLY", mathn("MAXIMUM", wide, mathn("MULTIPLY", thin, ramp(noise(.9, 2), .56, .62))), gate)
        height = mathn("SUBTRACT", mathn("ADD", mathn("MULTIPLY", pits, .5), mathn("MULTIPLY", noise(5, 7, .7), .9), False), mathn("MULTIPLY", split, 1.1), False)
    # Grime gathers in seams and corners, streaks lightly on open faces.
    crevice = ramp(ao.outputs["AO"], .92, .42)
    grime_amount = 0.0 if glow or grain == "clean" else mathn("MAXIMUM", mathn("MULTIPLY", crevice, .55 if grain == "rock" else .80), mathn("MULTIPLY", ramp(noise(11 / size, 8, .72), .54, .80), .15 if grain in ("carpaint", "rock") else .34))
    colour = mix(worn_mask, colour, worn)
    colour = mix(grime_amount, colour, (.022, .017, .012))
    def scalar(a, b, f):
        n = N("ShaderNodeMix", data_type="FLOAT")
        for i, v in ((0, f), (2, a), (3, b)):
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: L.new(v, n.inputs[i])
        return n.outputs[0]
    met = scalar(scalar(metal, worn_metal, worn_mask), 0.0, mathn("MULTIPLY", grime_amount, .8) if not isinstance(grime_amount, float) else 0.0)
    smudge = mathn("MULTIPLY", ramp(noise(19 / size, 7, .65), .36, .72), .20 if grain != "clean" else 0.0)
    ro = mathn("ADD", mathn("ADD", scalar(rough, max(.22, rough - .10), worn_mask), smudge), rough_extra)
    ro = scalar(ro, .88, grime_amount)
    if grain in ("paint", "carpaint"): height = mathn("SUBTRACT", height, mathn("MULTIPLY", worn_mask, .9), False)
    bump = N("ShaderNodeBump"); bump.inputs["Strength"].default_value = .0 if grain == "clean" else .8 if grain == "rock" else .35; bump.inputs["Distance"].default_value = .05 if grain == "rock" else .0006 * size ** .5
    L.new(height, bump.inputs["Height"])
    out = N("ShaderNodeOutputMaterial"); emit = N("ShaderNodeEmission")
    bsdf = N("ShaderNodeBsdfDiffuse"); L.new(bump.outputs[0], bsdf.inputs["Normal"])
    cav = N("ShaderNodeAmbientOcclusion", samples=24); cav.inputs["Distance"].default_value = (.022 if grain == "rock" else .06) * size
    orm = N("ShaderNodeCombineColor")
    for i, v in ((0, cav.outputs["AO"]), (1, ro), (2, met)):
        if isinstance(v, (int, float)): orm.inputs[i].default_value = v
        else: L.new(v, orm.inputs[i])
    glowing = N("ShaderNodeRGB"); glowing.outputs[0].default_value = (*(base if glow else (0, 0, 0)), 1)
    if lava is not None: glowing = N("ShaderNodeVectorMath", operation="SCALE"); glowing.inputs[0].default_value = MATERIALS["lava"][0]; L.new(lava, glowing.inputs["Scale"])
    rgb = N("ShaderNodeRGB")
    if isinstance(colour, tuple): rgb.outputs[0].default_value = (*colour, 1); colour = rgb.outputs[0]
    def use(which):
        if which == "normal": L.new(bsdf.outputs[0], out.inputs["Surface"]); return
        L.new({"albedo": colour, "orm": orm.outputs[0], "glow": glowing.outputs[0]}[which], emit.inputs["Color"])
        L.new(emit.outputs[0], out.inputs["Surface"])
    return mat, use

SCALE = [1.0]
GROW = 100.0

# -------------------------------------------------------------------- build
def chart_unwrap(low):
    """Broad charts for weathered stone. Smart projection splits a bumpy surface
    into thousands of scraps; here each face follows the smoothed shape instead."""
    bm = bmesh.new(); bm.from_mesh(low.data); bm.faces.ensure_lookup_table()
    n = len(bm.faces)
    pairs = np.array([(e.link_faces[0].index, e.link_faces[1].index) for e in bm.edges if len(e.link_faces) == 2])
    own = np.array([f.normal[:] for f in bm.faces]); area = np.array([f.calc_area() for f in bm.faces])[:, None]
    soft = own * area
    for _ in range(14):
        total = soft.copy(); np.add.at(total, pairs[:, 0], soft[pairs[:, 1]]); np.add.at(total, pairs[:, 1], soft[pairs[:, 0]])
        soft = total / np.maximum(np.linalg.norm(total, axis=1, keepdims=True), 1e-9) * area
    soft /= np.maximum(np.linalg.norm(soft, axis=1, keepdims=True), 1e-9)
    axes = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float)
    label = (soft @ axes.T).argmax(1)
    for _ in range(6):                          # neighbours out-vote stray faces
        votes = np.zeros((n, 6)); votes[np.arange(n), label] = 1.1
        np.add.at(votes, (pairs[:, 0], label[pairs[:, 1]]), 1); np.add.at(votes, (pairs[:, 1], label[pairs[:, 0]]), 1)
        votes[(own @ axes.T) < .10] = -1        # never a chart that sees the face edge-on
        label = votes.argmax(1)
    uv = bm.loops.layers.uv.verify()
    plane = [(1, 2, 1), (1, 2, -1), (0, 2, -1), (0, 2, 1), (0, 1, 1), (0, 1, -1)]
    seen = np.full(n, -1); island = 0
    for start in range(n):
        if seen[start] >= 0: continue
        seen[start] = island; queue = [bm.faces[start]]
        while queue:
            face = queue.pop()
            for edge in face.edges:
                for other in edge.link_faces:
                    if seen[other.index] < 0 and label[other.index] == label[start]: seen[other.index] = island; queue.append(other)
        island += 1
    for face in bm.faces:
        u, v, way = plane[label[face.index]]
        for loop in face.loops: loop[uv].uv = (loop.vert.co[u] * way + seen[face.index] * 40.0, loop.vert.co[v])
    bm.to_mesh(low.data); bm.free()
    print(low.name, "charts", island, flush=True)

def build(asset, pieces, out_dir, size=2048, scale=1.0, glow=False, charts=False, reach=None, share=None):
    """Meshes, unwraps, bakes and returns {piece name: low object}."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SCALE[0] = scale
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"; scene.cycles.device = "CPU"; scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    materials, users = {}, {}
    highs, lows = [], {}
    offset = 0.0
    for piece in pieces:
        joined, faces_all, ids, base = [], [], [], 0
        for index, solid in enumerate(piece.solids):
            made = _surface(solid, piece.step)
            if made is None: print("EMPTY", piece.name, index); continue
            verts, faces = made
            gone = _hidden(piece.solids, index, verts, piece.step * 2.2)
            faces = faces[~gone[faces].all(1)]
            if len(faces) == 0: continue
            joined.append(verts); faces_all.append(faces + base); base += len(verts)
            ids.append(np.full(len(faces), index))
        verts, faces, ids = np.concatenate(joined), np.concatenate(faces_all), np.concatenate(ids)
        # Pieces are baked far apart so they never shade each other.
        spread = np.array([offset, 0, 0]); offset += np.ptp(verts[:, 0]) + 1.0 * scale
        high = _object(piece.name + "_high", verts, faces)
        names = [s.mat for s in piece.solids]
        for name in dict.fromkeys(names):
            if name not in materials: materials[name], users[name] = _node_material(name)
            high.data.materials.append(materials[name])
        slot = {name: i for i, name in enumerate(dict.fromkeys(names))}
        # Bolts, letters and the like (`fine`) live only in the baked maps.
        lean = faces[~np.array([getattr(s, "fine", False) for s in piece.solids])[ids]]
        high.data.polygons.foreach_set("material_index", np.array([slot[names[i]] for i in ids], np.int32))
        high.data.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
        # Marching cubes leaves faint steps: a little smoothing removes them.
        smooth = high.modifiers.new("s", "SMOOTH"); smooth.factor = .5; smooth.iterations = 2
        # The reducer loses precision on centimetre-sized parts, so it works on
        # an enlarged copy. Unused vertices left by culling are dropped first.
        used, compact = np.unique(lean, return_inverse=True)
        low = _object(piece.name, verts[used] * GROW, compact.reshape(lean.shape))
        weld = low.modifiers.new("w", "WELD"); weld.merge_threshold = piece.step * GROW * .02
        dec = low.modifiers.new("d", "DECIMATE"); dec.ratio = min(1.0, piece.faces / len(lean))
        for obj in (high, low):
            bpy.ops.object.select_all(action="DESELECT"); obj.select_set(True); bpy.context.view_layer.objects.active = obj
            for modifier in list(obj.modifiers): bpy.ops.object.modifier_apply(modifier=modifier.name)
            if obj is low: obj.data.transform(Matrix.Scale(1.0 / GROW, 4))
            obj.location = to_blender(spread)
        low["home"] = [float(v) for v in piece.at]
        highs.append(high); lows[piece.name] = low
        print(asset, piece.name, "high", len(faces), "low", len(low.data.polygons), flush=True)
    # One shared atlas.
    for low in lows.values(): low.data.validate()
    if os.environ.get("SHAPE"):
        for high in highs: bpy.data.objects.remove(high)
        return lows
    bpy.ops.object.select_all(action="DESELECT")
    for low in lows.values():
        low.select_set(True); bpy.context.view_layer.objects.active = low
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
    if charts:
        for low in lows.values(): chart_unwrap(low)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    if charts: bpy.ops.uv.select_all(action="SELECT")
    else: bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.0025, area_weight=.3)
    bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.0025, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    baked = bpy.data.materials.new(asset); baked.use_nodes = True
    slot = baked.node_tree.nodes.new("ShaderNodeTexImage"); baked.node_tree.nodes.active = slot
    for low in lows.values(): low.data.materials.clear(); low.data.materials.append(baked)
    os.makedirs(out_dir, exist_ok=True)
    reach = reach or max(p.step for p in pieces) * 5
    bake = scene.render.bake; bake.use_selected_to_active = True; bake.cage_extrusion = reach; bake.max_ray_distance = reach * 2.4; bake.margin = 10
    for which in ["albedo", "orm", "normal"] + (["glow"] if glow else []):
        wide = int(size * (share or {}).get(which, 1))      # some maps need less detail
        image = bpy.data.images.new(which, wide, wide, float_buffer=False)
        image.colorspace_settings.name = "sRGB" if which in ("albedo", "glow") else "Non-Color"
        slot.image = image
        for use in users.values(): use(which)
        scene.cycles.samples = 3      # the shadow and bevel nodes take many samples themselves
        for index, (high, low) in enumerate(zip(highs, lows.values())):
            # Only this pair is in the scene: far less memory, and much faster.
            for other in highs + list(lows.values()): other.hide_render = other is not high and other is not low
            bpy.ops.object.select_all(action="DESELECT"); high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
            bake.use_clear = index == 0
            bpy.ops.object.bake(type="NORMAL" if which == "normal" else "EMIT", use_clear=index == 0)
        image.filepath_raw = os.path.join(out_dir, "%s_%s.png" % (asset, which)); image.file_format = "PNG"; image.save()
        print(asset, "baked", which, flush=True)
    for high in highs: bpy.data.objects.remove(high)
    return lows

def export(asset, lows, out_dir):
    """Writes the reduced meshes; textures are assigned in Godot."""
    for low in lows.values(): low.location = (0, 0, 0); low.data.materials.clear()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, asset + ".glb"), use_selection=True, export_materials="NONE", export_tangents=True, export_apply=False, export_animations=False)
