"""Corals, sponges and reef heads: solid shapes grown in code, polygonised,
thinned and coloured per vertex (models/reef/reef.glb, one mesh per kind).

    <python with bpy, scikit-image and scipy> tools/modelling/reef.py [out.glb] [kind ...]
"""
import sys, math
import numpy as np, bpy
from scipy.spatial import cKDTree
from skimage import measure

OUT = "models/reef/reef.glb"
V = lambda *a: np.array(a, float)
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
def capsule(P, a, b, r0, r1):
    d = b - a; t = np.clip(((P - a) @ d) / max(d @ d, 1e-9), 0, 1); return np.linalg.norm(P - a - t[:, None] * d, axis=1) - (r0 + (r1 - r0) * t)
def noise(P, f, seed):
    """Cheap smooth noise: a few rotated sine products."""
    rng = np.random.default_rng(seed); out = 0
    for i in range(4):
        d = rng.normal(size=(3, 3)); d /= np.linalg.norm(d, axis=1)[:, None]; q = P @ d.T * f * (1 + .37 * i) + rng.uniform(0, 6, 3)
        out = out + np.sin(q[:, 0]) * np.sin(q[:, 1] + np.sin(q[:, 2]))
    return out / 4
def cells(P, pts): d, i = cKDTree(pts).query(P, k=2); return d, i

def mesh(field, lo, hi, step):
    n = np.ceil((np.array(hi) - lo) / step).astype(int) + 1
    ax = [lo[i] + np.arange(n[i]) * step for i in range(3)]; vol = np.empty(n, np.float32)
    yy, zz = np.meshgrid(ax[1], ax[2], indexing="ij"); yz = np.c_[yy.ravel(), zz.ravel()]
    for i, x in enumerate(ax[0]): vol[i] = field(np.c_[np.full(len(yz), x), yz]).reshape(n[1], n[2])
    v, f, _, _ = measure.marching_cubes(vol, 0, spacing=(step,) * 3); v += lo
    return v, f

def finish(name, field, v, f, tris, paint, ao=.10):
    me = bpy.data.meshes.new(name); me.from_pydata(v.tolist(), [], f.tolist()); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, tris / len(f)); bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.modifier_apply(modifier="d"); o.select_set(False)
    me = o.data; n = len(me.vertices); p = np.empty(n * 3); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3)
    e = 1e-3; g = np.stack([field(p + e * k) - field(p - e * k) for k in np.eye(3)], 1); g /= np.linalg.norm(g, axis=1)[:, None] + 1e-9
    # how open the water is just outside each point: hollows stay dark
    occ = sum(np.clip(field(p + g * d) / d, 0, 1) for d in (ao * .3, ao, ao * 2.5)) / 3
    c = np.clip(paint(p, g) * (.34 + .66 * occ)[:, None], 0, 1)
    at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT"); at.data.foreach_set("color", np.c_[c, np.ones(n)].astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool)); print(name, n, len(me.polygons), flush=True)
    # y up, as the game has it
    q = np.c_[p[:, 0], -p[:, 2], p[:, 1]]; me.vertices.foreach_set("co", q.ravel()); me.update()
    near = np.stack([field(p + .006 * k) - field(p - .006 * k) for k in np.eye(3)], 1); near /= np.linalg.norm(near, axis=1)[:, None] + 1e-9
    me.normals_split_custom_set_from_vertices(np.c_[near[:, 0], -near[:, 2], near[:, 1]].tolist()); return o

lin = lambda r, g, b: (np.array([r, g, b]) / 255.) ** 2.2
mix = lambda a, b, t: a + (b - a) * np.clip(t, 0, 1)[:, None]

def grow(rng, at, direction, length, radius, depth, spread, up=.35, segs=None):
    segs = [] if segs is None else segs; d = direction / np.linalg.norm(direction); b = at + d * length; segs.append((at, b, radius, radius * .74, depth))
    if depth:
        for k in range(rng.integers(2, 4)):
            w = rng.normal(size=3); w -= (w @ d) * d; w /= np.linalg.norm(w); grow(rng, b, d + w * spread * rng.uniform(.7, 1.3) + V(0, up, 0), length * rng.uniform(.66, .92), radius * .76, depth - 1, spread, up, segs)
    return segs
def union(P, segs, k=.012):
    out = np.full(len(P), 9.)
    for a, b, r0, r1, _ in segs:
        near = np.linalg.norm(P - (a + b) / 2, axis=1) < np.linalg.norm(b - a) / 2 + r0 + .12
        if near.any(): out[near] = smin(out[near], capsule(P[near], a, b, r0, r1), k)
    return out

def staghorn(rng, scale=1.0, stems=6):
    segs = []
    for i in range(stems):
        a = i * 2.4 + rng.uniform(-.3, .3); lean = .25 + .5 * (i / stems); grow(rng, V(math.cos(a) * .07, -.02, math.sin(a) * .07) * scale, V(math.cos(a) * lean, 1, math.sin(a) * lean), .17 * scale, .036 * scale, 3, .75, .25, segs)
    return segs
def BranchCoral():
    segs = staghorn(np.random.default_rng(4)); f = lambda P: smin(union(P, segs), np.linalg.norm(P * [1, 1.8, 1], axis=1) - .15, .03) + noise(P, 95, 1) * .0025
    tips = np.array([s[1] for s in segs if s[4] == 0]); tree = cKDTree(tips); v, t = mesh(f, V(-.75, -.05, -.75), V(.75, .85, .75), .012)
    return finish("BranchCoral", f, v, t, 2000, lambda p, n: mix(np.tile([.60, .56, .52], (len(p), 1)), V(1, .98, .94), 1 - tree.query(p)[0] / .13), .06)

def TableCoral():
    """Tiers of finger-tipped plates on one foot, each tier uneven, holed and broken at the rim."""
    rng = np.random.default_rng(8); tiers = [(V(0, .34, 0), .60, 1), (V(.24, .20, .17), .34, 2), (V(-.27, .24, -.12), .30, 3)]; K = []
    for c, R0, s in tiers:
        n = int(900 * R0 * R0 / .36); r = np.sqrt(rng.uniform(.01, 1, n)) * R0 * .97; a = np.arange(n) * 2.39996; K.append(c + np.c_[r * np.cos(a), .10 * r / R0 + .02 * np.sin(a * 5 + s), r * np.sin(a)])
    knobs = np.vstack(K); tall = rng.uniform(.018, .050, len(knobs)); lean = rng.normal(size=(len(knobs), 3)) * .22; tree = cKDTree(knobs)
    def f(P):
        out = np.full(len(P), 9.)
        for c, R0, s in tiers:
            q = P - c; R = np.hypot(q[:, 0], q[:, 2]); A = np.arctan2(q[:, 2], q[:, 0]); edge = R0 * (1 + .09 * np.sin(A * 3 + s) + .06 * np.sin(A * 7 + s * 2) + .045 * np.sin(A * 17) + .03 * np.sin(A * 31))
            y = q[:, 1] - .10 * R / R0 - .02 * np.sin(A * 5 + s); plate = np.maximum(np.abs(y + .5 * np.clip(R / R0, 0, 1) * .012) - .015 - .012 * np.clip(1 - R / R0, 0, 1), R - edge)
            plate = np.maximum(plate, .055 * R0 - np.abs(noise(q, 7.5 / R0, s)) - .09 * (R < edge * .55)); out = smin(out, plate, .03)
        foot = np.maximum(np.hypot(P[:, 0] + .04 * np.sin(P[:, 1] * 9), P[:, 2]) - (.065 + .5 * np.clip(P[:, 1] - .16, 0, 1) ** 1.3 + .22 * np.clip(.10 - P[:, 1], 0, 1)), np.abs(P[:, 1] - .17) - .20); out = smin(out, foot, .06) + noise(P, 26, 5) * .005
        d, i = tree.query(P); q = P - knobs[i] - lean[i] * (P[:, 1:2] - knobs[i, 1:2]); peg = np.maximum(np.hypot(q[:, 0], q[:, 2]) - .0125 + q[:, 1] * .08, np.abs(q[:, 1] - tall[i] * .5) - tall[i] * .8)
        return smin(out, np.where(out < .03, peg, 9), .010)
    v, t = mesh(f, V(-.8, -.03, -.8), V(.8, .56, .8), .0098)
    tips = lambda p: np.clip((p[:, 1] - knobs[tree.query(p)[1], 1]) / .035, 0, 1)
    return finish("TableCoral", f, v, t, 3000, lambda p, n: mix(mix(np.tile([.30, .24, .17], (len(p), 1)), V(.66, .56, .42), n[:, 1] * .5 + .5), V(1, .93, .80), tips(p) * (n[:, 1] > .1)), .05)

def maze(P, f, seed):
    """Meandering ridges: the folds of a brain coral."""
    w = np.stack([noise(P, f * .42, seed + k) for k in range(3)], 1) * .085; return noise(P + w, f, seed + 9)
def BrainCoral():
    def f(P):
        q = P * [1, 1.22, 1]; R = np.linalg.norm(q, axis=1); u = q / (R[:, None] + 1e-6); g = np.abs(maze(u, 15, 3)); return np.maximum(R - .42 - .014 * noise(u, 3, 5) + .030 * np.exp(-(g / .11) ** 2), -P[:, 1] - .04)
    v, t = mesh(f, V(-.5, -.06, -.5), V(.5, .42, .5), .0085)
    def paint(p, n): q = p * [1, 1.22, 1]; u = q / np.linalg.norm(q, axis=1)[:, None]; g = np.abs(maze(u, 15, 3)); return mix(np.tile([.34, .44, .22], (len(p), 1)), V(.96, .92, .70), (g - .06) / .16)
    return finish("BrainCoral", f, v, t, 2000, paint, .04)

def tubes(rng, n, s=1.0): return [(V(math.cos(i * 2.4) * .10 * math.sqrt(i), -.03, math.sin(i * 2.4) * .10 * math.sqrt(i)) * s, V(math.cos(i * 2.4) * .16, 1, math.sin(i * 2.4) * .16), rng.uniform(.28, .74) * s, rng.uniform(.050, .078) * s) for i in range(n)]
def tube_field(P, T):
    out = np.full(len(P), 9.)
    for a, d, h, r in T:
        d = d / np.linalg.norm(d); q = P - a; y = q @ d; e = np.linalg.norm(q - y[:, None] * d, axis=1); w = r * (.80 + .30 * np.clip(y / h, 0, 1) + .07 * np.sin(y * 34 + h * 40))
        out = smin(out, np.maximum(np.maximum(e - w, y - h), -np.maximum(e - w * .66, h * .45 - y)), .02)
    return out
def Sponge():
    T = tubes(np.random.default_rng(3), 8); f = lambda P: tube_field(P, T) + noise(P, 60, 4) * .004; v, t = mesh(f, V(-.5, -.04, -.5), V(.5, .85, .5), .011)
    return finish("Sponge", f, v, t, 1700, lambda p, n: mix(np.tile([.66, .60, .58], (len(p), 1)), V(1, .97, .90), p[:, 1] / .6), .06)

def FanCoral():
    rng = np.random.default_rng(12); segs = []
    def go(a, ang, L, r, d):
        b = a + V(math.sin(ang) * L, math.cos(ang) * L, rng.uniform(-.012, .012)); segs.append((a, b, r, r * .82, d))
        if d: [go(b, ang + s * rng.uniform(.22, .52), L * rng.uniform(.80, .96), r * .80, d - 1) for s in (-1, 1)]
    for s in (-.55, 0, .5): go(V(0, 0, 0), s, .16, .020, 5)
    f = lambda P: union(P, segs, .006); v, t = mesh(f, V(-.85, -.04, -.08), V(.85, .95, .08), .0078)
    return finish("FanCoral", f, v, t, 2200, lambda p, n: mix(np.tile([.62, .50, .50], (len(p), 1)), V(1, .95, .95), np.linalg.norm(p, axis=1) / .8), .02)

def LeafCoral():
    """Thin plates in a whorl, like a stone cabbage."""
    leaves = []; rng = np.random.default_rng(6)
    for i in range(11): t = i / 10; leaves.append((i * 2.39996, .10 + .40 * t, .42 - .20 * t, 1.25 - .75 * t))
    def one(P, l):
        a, reach, h, tilt = l; c, s = math.cos(a), math.sin(a); x = P[:, 0] * c + P[:, 2] * s; z = -P[:, 0] * s + P[:, 2] * c; y = P[:, 1]
        u = x * math.cos(tilt) + y * math.sin(tilt); w = -x * math.sin(tilt) + y * math.cos(tilt); wave = .020 * np.sin(z * 26 + a) * np.clip(u / .2, 0, 1.4) - 1.1 * z * z * .6
        return np.maximum(np.abs(w - wave) - .011, np.hypot(u - .22, z * 1.05) - .235 - .016 * np.sin(np.arctan2(z, u - .22) * 9 + a))
    f = lambda P: smin(np.minimum.reduce([one(P, l) for l in leaves]), np.linalg.norm(P * [1, 2, 1], axis=1) - .10, .03)
    v, t = mesh(f, V(-.6, -.05, -.6), V(.6, .55, .6), .0095)
    return finish("LeafCoral", f, v, t, 2600, lambda p, n: mix(np.tile([.40, .40, .30], (len(p), 1)), V(1, .96, .84), (np.linalg.norm(p, axis=1) - .16) / .26), .06)

def reef_head(name, seed, tris):
    """A boulder of old limestone with a whole garden grown over it."""
    rng = np.random.default_rng(seed); lumps = [(V(rng.uniform(-.75, .75), rng.uniform(.0, .55), rng.uniform(-.7, .7)), rng.uniform(.45, .8)) for _ in range(6)]
    tree = cKDTree(rng.uniform([-1.4, -.3, -1.4], [1.4, 1.5, 1.4], (34, 3)))
    def rock(P):
        out = np.full(len(P), 9.)
        for c, r in lumps: out = smin(out, np.linalg.norm((P - c) * [1, 1.15, 1], axis=1) - r, .16)
        w = P + np.stack([noise(P, 3, seed + 30 + k) for k in range(3)], 1) * .09; d, _ = tree.query(w, k=2)
        crack = np.exp(-((d[:, 1] - d[:, 0]) / .040) ** 2); h = (P[:, 1] + noise(P, 2.2, seed + 5) * .13) / .23; s = h - np.floor(h)   # old beds, undercut
        return np.maximum(out + noise(P, 4.2, seed) * .13 - np.abs(noise(P, 9, seed + 1)) * .13 - np.abs(noise(P, 23, seed + 2)) * .045 + noise(P, 47, seed + 3) * .010 + crack * .075 + np.where(s < .2, 1 - s / .2, 0) * .055, -P[:, 1] - .22)
    grown = []; pal = [lin(158, 104, 104), lin(176, 132, 82), lin(124, 108, 132), lin(170, 156, 100), lin(104, 128, 104), lin(150, 84, 66), lin(188, 164, 142)]
    for i in range(17):
        a = i * 2.39996; r = .20 + .95 * math.sqrt(i / 17); o = V(math.cos(a) * r, 2.2, math.sin(a) * r * .95); y = np.linspace(2.2, -.1, 240); hit = rock(np.c_[np.full(240, o[0]), y, np.full(240, o[2])]) < 0
        if not hit.any() or y[np.argmax(hit)] < .12: continue
        at = V(o[0], y[np.argmax(hit)] - .02, o[2]); kind = ("horn", "ball", "tube", "ball", "leaf", "horn", "ball")[i % 7]; s = rng.uniform(.75, 1.25); col = pal[(i * 3 + seed) % 7]
        if kind == "horn": g = staghorn(rng, .72 * s, 4); fn = lambda Q, g=g: union(Q, g)
        elif kind == "tube": T = tubes(rng, 5, .62 * s); fn = lambda Q, T=T: tube_field(Q, T)
        elif kind == "leaf": fn = lambda Q, s=s: np.minimum.reduce([np.maximum(np.abs(np.hypot(Q[:, 0], Q[:, 2]) - k * s - .55 * Q[:, 1] - .012 * np.sin(np.arctan2(Q[:, 2], Q[:, 0]) * 7 + k * 40)) - .011, np.abs(Q[:, 1] - .07 * s) - (.13 - k * .25) * s) for k in (.04, .11, .19)])
        else: fn = lambda Q, s=s, i=i: np.linalg.norm(Q * [1, 1.25, 1], axis=1) - .19 * s + .014 * np.exp(-(np.abs(maze(Q * 2.4 / s, 13, i)) / .12) ** 2)
        grown.append((at, .62 * s, fn, col, kind))
    def f(P):
        out = rock(P)
        for at, reach, fn, *_ in grown:
            near = np.linalg.norm(P - at, axis=1) < reach
            if near.any(): out[near] = smin(out[near], fn(P[near] - at), .018)
        return out
    v, t = mesh(f, V(-1.7, -.25, -1.7), V(1.7, 1.95, 1.7), .019)
    def paint(p, n):
        stone = mix(np.tile(lin(112, 104, 88), (len(p), 1)), lin(168, 150, 124), noise(p, 9, 2) * .5 + .5); stone = mix(stone, lin(82, 92, 52), np.clip(n[:, 1] * 1.4 - .55 + noise(p, 6, 7) * .9, 0, .75)); stone = mix(stone, lin(142, 104, 108), np.clip(noise(p, 7.5, 21) * 2.0 - .60, 0, .5)); stone *= .75 + .5 * np.clip(noise(p, 29, 23) * .5 + .5, 0, 1)[:, None]; best = np.abs(rock(p)) + .012; c = stone
        for at, reach, fn, col, kind in grown:
            near = np.linalg.norm(p - at, axis=1) < reach; d = np.full(len(p), 9.); d[near] = np.abs(fn(p[near] - at)); take = d < best; h = np.clip((p[:, 1] - at[1]) / .32, 0, 1); tint = mix(np.tile(col * .55, (len(p), 1)), np.clip(col * 1.15 + .04, 0, 1), h); c = np.where(take[:, None], tint, c); best = np.where(take, d, best)
        return c
    return finish(name, f, v, t, tris, paint, .10)
def ReefHeadA(): return reef_head("ReefHeadA", 1, 7000)
def ReefHeadB(): return reef_head("ReefHeadB", 5, 7000)

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True); import os
    kinds = [k for k in sys.argv[2:]] or ["BranchCoral", "TableCoral", "BrainCoral", "Sponge", "FanCoral", "LeafCoral", "ReefHeadA", "ReefHeadB"]
    made = [globals()[k]() for k in kinds]; out = sys.argv[1] if len(sys.argv) > 1 else OUT; os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_materials="NONE", export_yup=True)
    if os.environ.get("LOOK"):
        s = bpy.context.scene; m = bpy.data.materials.new("m"); m.use_nodes = True; nt = m.node_tree; a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Color"; nt.links.new(a.outputs[0], nt.nodes["Principled BSDF"].inputs[0]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = .8
        for i, o in enumerate(made): o.data.materials.append(m); big = o.name.startswith("ReefHead"); o.location = ((i % 6 - 2.5) * 1.6, 0, 0) if not big else ((i % 2 - .5) * 4, 4.0, .3)
        w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.35, .5, .6, 1); l = bpy.data.lights.new("l", "SUN"); l.energy = 3; lo = bpy.data.objects.new("l", l); lo.rotation_euler = (.6, .4, 0); s.collection.objects.link(lo)
        cam = bpy.data.cameras.new("c"); cam.lens = 38; co = bpy.data.objects.new("c", cam); co.location = (0, -7.6, 4.6); co.rotation_euler = (1.08, 0, 0); s.collection.objects.link(co); s.camera = co; s.render.engine = "CYCLES"; s.cycles.samples = 16; s.cycles.use_denoising = True; s.render.resolution_x, s.render.resolution_y = 1500, 850; s.render.filepath = os.environ["LOOK"]; bpy.ops.render.render(write_still=True)
