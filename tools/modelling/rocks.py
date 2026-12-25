"""Scan-like sea rocks (models/rocks/rocks.glb): broken planes, bedding ledges,
cracks and pits sculpted as a solid, polygonised fine, thinned, and shaded with
the normals of the fine solid. Vertex colour, white where nothing special:
R = how open the spot is to the sky, G = 1 - worn edge, B = 1 - crack or pit.

    <python with bpy, scikit-image and scipy> tools/modelling/rocks.py [out.glb]
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy
from scipy.spatial import cKDTree
from reef import mesh, noise, smin

def smax(a, b, k): return -smin(-a, -b, k)
def fbm(P, f, seed, n=4): return sum(noise(P, f * 2.07 ** i, seed + i * 7) * .52 ** i for i in range(n))

def rock(size, seed, planes, bed, tilt):
    """`size` half extents, `planes` broken faces, `bed` ledge height, `tilt` of the beds."""
    rng = np.random.default_rng(seed); size = np.array(size, float)
    N = rng.normal(size=(planes, 3)); N /= np.linalg.norm(N, axis=1)[:, None]; D = rng.uniform(.70, .96, planes)
    pts = rng.uniform(-1.3, 1.3, (15, 3)); tree = cKDTree(pts); up = np.array([tilt, 1, tilt * .6]); up /= np.linalg.norm(up)
    def crack(q):
        d, _ = tree.query(q + np.stack([fbm(q, 2.6, seed + 40 + k, 3) for k in range(3)], 1) * .11, k=2); return np.exp(-((d[:, 1] - d[:, 0]) / .030) ** 2)
    def f(P):
        q = P / size; w = q + np.stack([noise(q, 1.7, seed + 60 + k) for k in range(3)], 1) * .13
        out = np.linalg.norm(w, axis=1) - 1
        for n, d in zip(N, D): out = smax(out, w @ n - d, .045)
        h = (q @ up + noise(q, 1.3, seed + 3) * .16) / bed; s = h - np.floor(h); ledge = np.where(s < .16, 1 - s / .16, 0) + .35 * s
        out = out + ledge * .040 + crack(q) * .058 - fbm(q, 3.1, seed + 9, 5) * .070 - np.abs(fbm(q, 7.0, seed + 19, 3)) * .030
        pit = np.clip(noise(q, 21, seed + 31) - .42, 0, 1); return (out + pit * .10) * size.min()
    return f, crack

def finish(name, f, crack, size, tris, step):
    lo = -np.array(size) * 1.3; v, t = mesh(f, lo, -lo, step)
    me = bpy.data.meshes.new(name); me.from_pydata(v.tolist(), [], t.tolist()); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, tris / len(t)); bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.modifier_apply(modifier="d"); o.select_set(False)
    me = o.data; n = len(me.vertices); p = np.empty(n * 3); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3)
    def grad(e): g = np.stack([f(p + e * k) - f(p - e * k) for k in np.eye(3)], 1); return g / (np.linalg.norm(g, axis=1)[:, None] + 1e-9)
    g = grad(.012); wide = grad(.09); s = min(size)
    openness = sum(np.clip(f(p + (g * .8 + [0, .35, 0]) * d) / (d * .72), 0, 1) for d in (.05 * s, .14 * s, .34 * s)) / 3
    curve = sum(f(p + d * .06 * s) for d in np.vstack([np.eye(3), -np.eye(3)])) / (6 * .06 * s)
    c = np.c_[.30 + .70 * openness, 1 - np.clip(curve * 3.2 - .10, 0, 1), 1 - np.clip(crack(p / size) * 1.1, 0, 1), np.ones(n)]
    at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT"); at.data.foreach_set("color", c.astype(np.float32).ravel())
    q = np.c_[p[:, 0], -p[:, 2], p[:, 1]]; me.vertices.foreach_set("co", q.ravel()); nn = g * .75 + wide * .25; nn /= np.linalg.norm(nn, axis=1)[:, None]; nn = np.c_[nn[:, 0], -nn[:, 2], nn[:, 1]]
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool)); me.update(); me.normals_split_custom_set_from_vertices(nn.tolist()); print(name, n, len(me.polygons), flush=True); return o

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True); made = []
    # Boulders fill the old boulder's box (1, .72, .86); crags the old unit reef rock.
    for name, size, seed, planes, bed, tilt, tris in [("BoulderA", (1.06, .78, .92), 3, 11, .34, .25, 2600), ("BoulderB", (1.04, .76, .94), 21, 8, .27, -.45, 2600), ("BoulderC", (1.08, .74, .90), 34, 14, .46, .6, 2600), ("CragA", (1.06, 1.06, 1.06), 47, 9, .24, .18, 3400), ("CragB", (1.06, 1.06, 1.06), 58, 12, .33, -.3, 3400)]:
        f, crack = rock(size, seed, planes, bed, tilt); made.append(finish(name, f, crack, size, tris, .021))
    out = sys.argv[1] if len(sys.argv) > 1 else "models/rocks/rocks.glb"; os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_materials="NONE", export_yup=True)
