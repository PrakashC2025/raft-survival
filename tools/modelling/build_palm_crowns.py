"""Grows coconut crowns leaf by leaf and bakes their distant cards. Original work.

    python tools/modelling/build_palm_crowns.py        (numpy + Pillow)

Reads the owner's palms (trunk, collar, fibre and nuts stay as they are) and
writes models/coconut_palm_grown.glb (two stems) and
models/coconut_palm_grown_single.glb with a new `leafs` mesh (every leaflet is a
folded blade) and `leafs_far` (curved cards), plus textures/foliage/palm_frond.png.

Vertex data shared by both meshes and shaders/palm_leaf.gdshader:
  COLOR   r brightness of this frond/leaflet, g dryness, b open sky, a looseness
  UV      near: along and across the leaflet (y 2 = rachis); far: card texture
  UV2     x place along the frond, y its own wind phase
"""
import json, math, os, struct, sys
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OWN = 0.17          # half width of a frond card, model units (about 0.8 m)
REACH = 1.16        # a card runs this far, in frond lengths (tip leaflets)
PAIRS = 84
UP = np.array([0, 1.0, 0])


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def leaflet(s, side, rng, rag):
    """Flat shape of the leaflet at `s`: length, angle to the rachis, width."""
    rise = min(1.0, (s - .13) / .22)
    length = .152 * (.42 + .58 * math.sin(rise * math.pi / 2)) * (1 - .70 * max(0, (s - .55) / .45) ** 1.7)
    length *= rng.uniform(.90, 1.06)
    angle = math.radians(74 - 46 * s ** 1.5) + rng.normal(0, .045)
    if rng.random() < rag * .5: length *= rng.uniform(.35, .8)
    return length, angle, .0072 * (1.0 - .38 * s) * rng.uniform(.88, 1.12)


class Mesh:
    def __init__(self):
        self.p, self.n, self.c, self.u, self.w, self.i = [], [], [], [], [], []

    def add(self, p, n, c, u, w):
        self.p.append(p); self.n.append(unit(n)); self.c.append(np.clip(c, 0, 1)); self.u.append(u); self.w.append(w)
        return len(self.p) - 1


class Frond:
    def __init__(self, origin, k, count, rng, dead=False):
        a = k / max(1, count - 1)
        self.rng, self.dead, self.a = rng, dead, a
        self.az = k * 2.39996 + rng.uniform(-.16, .16)
        self.phase = rng.random()
        if dead:
            self.e0, bend, self.length = rng.uniform(-.75, -.45), rng.uniform(.65, .95), rng.uniform(.50, .60)
            self.dry, self.rag, self.shade = rng.uniform(.82, 1), .55, rng.uniform(.75, 1.0)
        else:
            self.e0 = math.radians(86 - 88 * a ** .85) + rng.uniform(-.07, .07)
            bend = math.radians(14 + 74 * a ** .7) * rng.uniform(.9, 1.15)
            self.length = (.42 + .29 * min(1, a / .28)) * rng.uniform(.94, 1.06)
            self.dry = max(0, (a - .72) / .28) ** 1.6 * rng.uniform(.25, .8)
            self.rag = .03 + .30 * max(0, a - .45)
            self.shade = rng.uniform(.80, 1.04) * (1.0 + .22 * (1 - a) ** 3)
        self.origin = origin
        self.sky = (.95 - .30 * a) if not dead else .60
        self.dihedral = math.radians(30 - 26 * a) if not dead else -.5
        self.limp = (.14 + .78 * a) if not dead else 1.5
        roll_end = rng.choice([-1, 1]) * rng.uniform(.25, .85) * (.25 + a)
        veer = rng.uniform(-.28, .28)
        n = 25
        at = origin + np.array([math.cos(self.az), 0, math.sin(self.az)]) * .016 + UP * (.030 * (1 - 2 * a) if not dead else -.035)
        self.pts, self.frames = [], []
        for i in range(n):
            s = i / (n - 1)
            e, az = self.e0 - bend * s ** 1.45, self.az + veer * s * s
            t = np.array([math.cos(e) * math.cos(az), math.sin(e), math.cos(e) * math.sin(az)])
            side = np.array([-math.sin(az), 0, math.cos(az)])
            up = unit(np.cross(side, t))
            if up @ (UP * (1 if e > -1.2 else 0) + .3 * unit(np.array([math.cos(az), 0, math.sin(az)]) * 1.0)) < 0: up = -up
            r = roll_end * s ** 1.6
            side, up = side * math.cos(r) + up * math.sin(r), up * math.cos(r) - side * math.sin(r)
            self.pts.append(at.copy()); self.frames.append((t, side, up))
            at = at + t * self.length / (n - 1)
        self.pts = np.array(self.pts)

    def at(self, s):
        x = np.clip(s, 0, 1) * (len(self.pts) - 1)
        i = min(int(x), len(self.pts) - 2); f = x - i
        frame = [unit(self.frames[i][k] * (1 - f) + self.frames[i + 1][k] * f) for k in range(3)]
        p = self.pts[i] * (1 - f) + self.pts[i + 1] * f
        if s > 1: p = p + frame[0] * (s - 1) * self.length
        return p, frame

    def colour(self, s, tone, dry, loose):
        sky = self.sky * (.42 + .58 * min(1, max(0, s / .42)))
        return np.array([.62 * self.shade * tone, max(self.dry, dry), sky, loose])

    def out(self):
        return unit(np.array([math.cos(self.az), .9, math.sin(self.az)]))

    def rachis(self, m, sides, steps, to=1.0):
        rings = []
        for i in range(steps + 1):
            s = (i / steps) ** 1.25 * to
            p, (t, b, u) = self.at(s)
            wide = .0070 * (1 - s) ** 1.8 + .0040 * (1 - s) + .0006
            if s < .06: wide *= 1.0 + 1.6 * (1 - s / .06)      # the clasping leaf base
            ring = []
            for k in range(sides + 1):
                q = 2 * math.pi * k / sides
                n = b * math.cos(q) + u * math.sin(q)
                ring.append(m.add(p + b * math.cos(q) * wide + u * math.sin(q) * wide * .55, n,
                                  self.colour(max(s, .22), 1.0, .85 * max(0, 1 - s / .10), 0), (s, 2.0), (s, self.phase)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                m.i += [a[k], b[k], a[k + 1], a[k + 1], b[k], b[k + 1]]

    def near(self, m):
        rng = self.rng
        self.rachis(m, 5, 14)
        gap = 0
        for i in range(PAIRS):
            for side in (-1, 1):
                s = .135 + .865 * ((i + .5 * (side > 0)) / PAIRS) ** .95
                if gap > 0: gap -= 1; continue
                if rng.random() < self.rag * .10: gap = int(rng.integers(2, 7)); continue
                p, (t, b, u) = self.at(min(s, 1))
                L, ang, w = leaflet(s, side, rng, self.rag)
                if self.dead: L *= .86; w *= .62
                lift = self.dihedral + rng.normal(0, .07)
                d = t * math.cos(ang) + (b * side * math.cos(lift) + u * math.sin(lift)) * math.sin(ang)
                limp = self.limp * rng.uniform(.7, 1.35)
                d1 = unit(d - UP * limp * .30); d2 = unit(d - UP * limp * 1.25)
                mid = p + d1 * L * .42; tip = mid + d2 * L * .58
                across = unit(np.cross(u, d1)); face = unit(np.cross(d1, across))
                if face @ u < 0: face = -face
                twist = rng.normal(0, .22); across, face = across * math.cos(twist) + face * math.sin(twist), face * math.cos(twist) - across * math.sin(twist)
                tone, dry = rng.uniform(.88, 1.10), (rng.uniform(.3, .9) if rng.random() < .03 + self.rag * .3 else 0)
                soft = self.out() * .55
                col = lambda f: self.colour(s, tone, max(dry * f, self.dry), f)
                w2 = (s, (self.phase + i * .0137 + side * .003) % 1)
                a = m.add(p, face + soft, col(0.05), (0, 0), w2)
                l = m.add(mid - across * w - face * w * .15, face - across * .75 + soft, col(.5), (.42, 1), w2)
                f = m.add(mid - face * w * .85, face + soft, col(.5), (.42, 0), w2)
                r = m.add(mid + across * w - face * w * .15, face + across * .75 + soft, col(.5), (.42, 1), w2)
                e = m.add(tip, unit(np.cross(across, -d2)) * np.sign(unit(np.cross(across, -d2)) @ face + 1e-6) + soft, col(1), (1, .5), w2)
                m.i += [a, l, f, a, f, r, l, e, f, f, e, r]

    def far(self, m, steps, wings):
        """The same frond as curved cards; the lie of the leaflets is followed."""
        row = 1 if (self.rag > .13 or self.dead) else 0
        grid = []
        for i in range(steps + 1):
            x = .05 + (REACH - .05) * i / steps
            p, (t, b, u) = self.at(x)
            line = []
            for v in wings:
                side, q = np.sign(v), abs(v)
                flat = q * OWN * (.86 if self.dead else 1)
                lift = self.dihedral
                sidev = b * side * math.cos(lift) + u * math.sin(lift)
                drop = self.limp * (.26 * flat + 2.7 * flat * flat)
                P = p + sidev * flat - UP * drop if v else p
                n = u * 1.0 + self.out() * .55 + (b * side * .35 * q if v else 0)
                line.append(m.add(P, n, self.colour(x, 1.0, 0, q), (x / REACH, (row + .5 + v * .5) / 2), (min(x, 1.0), self.phase)))
            grid.append(line)
        for a, b in zip(grid, grid[1:]):
            for k in range(len(wings) - 1):
                m.i += [a[k], b[k], a[k + 1], a[k + 1], b[k], b[k + 1]]


def crown(origin, seed, near, far):
    count, hanging = 21, 3
    for k in range(count + hanging):
        rng = np.random.default_rng(seed * 1000 + k)
        dead = k >= count
        f = Frond(origin, k if not dead else k + .4, count, rng, dead)
        if dead: f.a = 1
        f.near(near)
        f.far(far, 7, (-1, -.55, 0, .55, 1))


def bake(path):
    """Both card pictures: a whole frond above, a torn old one below."""
    W, H, SS = 1024, 512, 3
    out = np.zeros((H * 2, W, 4), np.float32)
    span = REACH * .66
    for row, rag in enumerate((.04, .42)):
        rng = np.random.default_rng(70 + row)
        w, h = W * SS, H * SS
        ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
        img = [np.zeros((h, w), np.float32) for _ in range(4)]
        px = w / span; py = h / (2 * OWN)
        order = [(i, side) for i in range(PAIRS) for side in (-1, 1)]
        gap = 0
        for i, side in order:
            s = .135 + .865 * ((i + .5 * (side > 0)) / PAIRS) ** .95
            if gap > 0: gap -= 1; continue
            if rng.random() < rag * .10: gap = int(rng.integers(2, 7)); continue
            L, ang, wid = leaflet(s, side, rng, rag)
            wid *= .80
            ax, ay = s * .66, 0.0
            dx, dy = math.cos(ang), side * math.sin(ang)
            ex, ey = ax + dx * L, ay + dy * L
            x0, x1 = sorted((ax * px, ex * px)); y0, y1 = sorted((h / 2 + ay * py, h / 2 + ey * py))
            pad = int(wid * px * 1.6) + 4
            sl = (slice(max(0, int(y0) - pad), min(h, int(y1) + pad)), slice(max(0, int(x0) - pad), min(w, int(x1) + pad)))
            X, Y = xs[sl] / px - ax, (ys[sl] - h / 2) / py - ay
            curl = rng.normal(0, .05)
            al = (X * dx + Y * dy) / L
            ac = (-X * dy + Y * dx) / wid - curl * L / wid * al * al
            half = np.interp(al, [0, .10, .42, 1], [.55, .75, .92, .03])
            cov = (al >= 0) & (al <= 1) & (np.abs(ac) <= half)
            tone = rng.uniform(.80, 1.0); dry = rng.uniform(.4, 1) if rng.random() < .03 + rag * .3 else 0
            light = tone * (np.where(ac < 0, .98, .72) - .30 * np.exp(-(ac * 5) ** 2)) * (.80 + .2 * al)
            brown = np.clip(dry * al * 1.5 + np.clip(al - (.97 - rag * .35 * rng.random()), 0, 1) * 9 + rag * .22, 0, 1)
            for ch, val in ((0, light), (1, np.zeros_like(al)), (2, brown), (3, np.ones_like(al))):
                img[ch][sl] = np.where(cov, val, img[ch][sl])
        s = xs / px / .66
        wide = (.0070 * np.clip(1 - s, 0, 1) ** 1.8 + .0040 * np.clip(1 - s, 0, 1) + .0008)
        q = (ys - h / 2) / py / wide
        stem = (np.abs(q) < 1) & (s < 1) & (s > 0)
        for ch, val in ((0, .95 - .35 * q * q), (1, 1.0), (2, rag * .4), (3, 1.0)): img[ch] = np.where(stem, val, img[ch])
        a = np.stack(img, -1)
        cov = a[..., 3:].reshape(H, SS, W, SS, 1).mean((1, 3))
        rgb = (a[..., :3] * a[..., 3:]).reshape(H, SS, W, SS, 3).mean((1, 3)) / np.maximum(cov, 1e-4)
        # bleed colour outwards so shrinking the picture never darkens an edge
        fill, weight = rgb * cov, cov.copy()
        for r in (1, 2, 4, 8, 16, 32):
            blur = lambda z: (np.roll(z, r, 0) + np.roll(z, -r, 0) + np.roll(z, r, 1) + np.roll(z, -r, 1) + z) / 5
            fill, weight = blur(fill), blur(weight)
            rgb = np.where(cov > .02, rgb, np.where(weight > 1e-3, fill / np.maximum(weight, 1e-3), rgb))
            fill, weight = rgb * np.maximum(cov, weight > 1e-3), np.maximum(cov, (weight > 1e-3) * 1.0)
        cov[0:2] = 0; cov[-2:] = 0; cov[:, -2:] = 0
        out[row * H:(row + 1) * H] = np.concatenate([rgb, cov], -1)
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(path)


def read(path):
    d = open(path, "rb").read(); l = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + l]), d[28 + l:]


def write(source, target, origins):
    j, b = read(source)
    near, far = Mesh(), Mesh()
    for origin, seed in origins: crown(np.array(origin), seed, near, far)
    blob, views, accs = bytearray(), [], []

    def view(data, kind=None):
        while len(blob) % 4: blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), **({"target": kind} if kind else {})})
        blob.extend(data); return len(views) - 1

    def acc(arr, typ, comp, norm=False, kind=34962):
        a = {"bufferView": view(arr.tobytes(), kind), "componentType": comp, "count": len(arr), "type": typ}
        if norm: a["normalized"] = True
        if typ == "VEC3" and comp == 5126: a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        accs.append(a); return len(accs) - 1

    def old(index):
        a = dict(j["accessors"][index]); v = j["bufferViews"][a["bufferView"]]
        size = {5123: 2, 5125: 4, 5126: 4, 5121: 1}[a["componentType"]] * {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0); step = v.get("byteStride", size)
        a["bufferView"] = view(b"".join(b[start + i * step:start + i * step + size] for i in range(a["count"])), v.get("target")); a.pop("byteOffset", None)
        accs.append(a); return len(accs) - 1

    meshes, nodes, mats, images, textures, seen = [], [], [], [], [], {}
    for node in j["nodes"]:
        if "mesh" not in node or node["name"] in ("leafs", "Tree_3_leaf_stems"): continue
        prim = j["meshes"][node["mesh"]]["primitives"][0]
        meshes.append({"name": node["name"], "primitives": [{"attributes": {k: old(v) for k, v in prim["attributes"].items()}, "indices": old(prim["indices"]), "material": len(mats)}]})
        mat = json.loads(json.dumps(j["materials"][prim["material"]]))

        def keep(o):
            if isinstance(o, dict):
                for k, v in o.items():
                    if k.lower().endswith("texture") and "index" in v:
                        image = j["textures"][v["index"]]["source"]
                        if image not in seen:
                            seen[image] = len(images); images.append({"uri": "coconut_palm_%d.png" % image}); textures.append({"source": seen[image]})
                        v["index"] = seen[image]
                    else: keep(v)
        keep(mat); mats.append(mat)
        nodes.append({"name": node["name"], "mesh": len(meshes) - 1})
    mats.append({"name": "PalmLeaf", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [.2, .34, .1, 1], "metallicFactor": 0}})
    for name, m in (("leafs", near), ("leafs_far", far)):
        idx = np.array(m.i, np.uint32)
        prim = {"attributes": {"POSITION": acc(np.array(m.p, np.float32), "VEC3", 5126), "NORMAL": acc(np.array(m.n, np.float32), "VEC3", 5126),
                "TEXCOORD_0": acc(np.array(m.u, np.float32), "VEC2", 5126), "TEXCOORD_1": acc(np.array(m.w, np.float32), "VEC2", 5126),
                "COLOR_0": acc((np.array(m.c) * 255).astype(np.uint8), "VEC4", 5121, True)},
                "indices": acc(idx, "SCALAR", 5125, False, 34963), "material": len(mats) - 1}
        meshes.append({"name": name, "primitives": [prim]}); nodes.append({"name": name, "mesh": len(meshes) - 1})
        print(os.path.basename(target), name, len(m.p), "vertices", len(idx) // 3, "triangles", np.array(m.p).min(0).round(2), np.array(m.p).max(0).round(2))
    out = {"asset": {"version": "2.0", "generator": "build_palm_crowns.py", **({"extras": j["asset"]["extras"]} if "extras" in j["asset"] else {})}, "scene": 0,
           "scenes": [{"nodes": [len(nodes)]}], "nodes": nodes + [{"name": "CoconutPalm", "children": list(range(len(nodes)))}],
           "meshes": meshes, "materials": mats, "images": images, "textures": textures, "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    while len(blob) % 4: blob.append(0)
    text = json.dumps(out, separators=(",", ":")).encode(); text += b" " * (-len(text) % 4)
    with open(target, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)) + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


if __name__ == "__main__":
    tall, short = ((.126, 1.165, .027), 3), ((-.405, .950, -.029), 8)
    write(ROOT + "/models/coconut_palm.glb", ROOT + "/models/coconut_palm_grown.glb", [tall, short])
    write(ROOT + "/models/coconut_palm_single.glb", ROOT + "/models/coconut_palm_grown_single.glb", [tall])
    if "--mesh" not in sys.argv: bake(ROOT + "/textures/foliage/palm_frond.png")
