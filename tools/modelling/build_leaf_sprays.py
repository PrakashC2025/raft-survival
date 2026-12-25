"""Models twigs of real 3D leaves and photographs them flat. Original artwork.

    python tools/modelling/build_leaf_sprays.py [names]     (numpy, scipy, Pillow)

Every leaf is a curved, folded surface that hangs by its own weight, drawn with
a depth buffer, so leaves overlap, turn edge-on and shade one another like a
picture of a real branch. Channels stay those of shaders/broadleaf.gdshader:
R light and shade, G veins and leaf-to-leaf difference, B twig, A coverage.
"""
import math, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "textures", "foliage")
N = 1024
DOWN = np.array([0, -1.0, 0])


def unit(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


class Twig:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.z = np.full((N, N), -9.0, np.float32)
        self.n = np.zeros((N, N, 3), np.float32); self.n[..., 2] = 1
        self.tone = np.ones((N, N), np.float32); self.vein = np.zeros((N, N), np.float32)
        self.wood = np.zeros((N, N), np.float32)

    def patch(self, P, tone, vein, wood):
        """Draws a grid of points P[u][v]; `vein` is a function of grid u, v."""
        nu, nv = P.shape[:2]
        du, dv = np.gradient(P, axis=0), np.gradient(P, axis=1)
        nor = unit(np.cross(du, dv)); nor = np.where(nor[..., 2:] < 0, -nor, nor)
        X, Y = P[..., 0] * N, (1 - P[..., 1]) * N
        U, V = np.meshgrid(np.linspace(0, 1, nu), np.linspace(-1, 1, nv), indexing="ij")
        for i in range(nu - 1):
            for k in range(nv - 1):
                for tri in (((i, k), (i + 1, k), (i, k + 1)), ((i + 1, k + 1), (i, k + 1), (i + 1, k))):
                    a, b, c = tri
                    x0, y0, x1, y1, x2, y2 = X[a], Y[a], X[b], Y[b], X[c], Y[c]
                    area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
                    if abs(area) < 1e-3: continue
                    lx, hx = int(max(0, min(x0, x1, x2))), int(min(N - 1, max(x0, x1, x2))) + 1
                    ly, hy = int(max(0, min(y0, y1, y2))), int(min(N - 1, max(y0, y1, y2))) + 1
                    if lx >= hx or ly >= hy: continue
                    gx, gy = np.meshgrid(np.arange(lx, hx) + .5, np.arange(ly, hy) + .5)
                    w1 = ((gx - x0) * (y2 - y0) - (x2 - x0) * (gy - y0)) / area
                    w2 = ((x1 - x0) * (gy - y0) - (gx - x0) * (y1 - y0)) / area
                    w0 = 1 - w1 - w2
                    z = w0 * P[a][2] + w1 * P[b][2] + w2 * P[c][2]
                    s = (slice(ly, hy), slice(lx, hx))
                    ok = (w0 >= -.02) & (w1 >= -.02) & (w2 >= -.02) & (z > self.z[s])
                    if not ok.any(): continue
                    self.z[s] = np.where(ok, z, self.z[s])
                    n = w0[..., None] * nor[a] + w1[..., None] * nor[b] + w2[..., None] * nor[c]
                    self.n[s] = np.where(ok[..., None], n, self.n[s])
                    self.tone[s] = np.where(ok, tone, self.tone[s]); self.wood[s] = np.where(ok, wood, self.wood[s])
                    if vein is not None:
                        self.vein[s] = np.where(ok, vein(w0 * U[a] + w1 * U[b] + w2 * U[c], w0 * V[a] + w1 * V[b] + w2 * V[c]), self.vein[s])
                    else: self.vein[s] = np.where(ok, 0, self.vein[s])

    def leaf(self, base, way, length, width, shape=.8, droop=.5, fold=.5, ribs=9, wave=.0, face=None, grid=(12, 7), look=None):
        rng = self.rng; nu, nv = grid
        way = unit(np.array(way, float)); face = np.array([rng.normal(0, .5), .5 + rng.normal(0, .35), 1.0]) if face is None else np.array(face, float)
        side = unit(np.cross(way, face)); p = np.array(base, float); P = np.zeros((nu, nv, 3))
        d = way.copy(); curl, roll = (0, 0) if look else (rng.normal(0, .25), rng.normal(0, .35))
        for i in range(nu):
            u = i / (nu - 1); up = unit(np.cross(side, d))
            r = roll * u; sd, un = side * math.cos(r) + up * math.sin(r), up * math.cos(r) - side * math.sin(r)
            half = width * max(.02, math.sin(math.pi * min(1, max(0, u)) ** shape)) ** .8
            for k in range(nv):
                v = -1 + 2 * k / (nv - 1)
                P[i, k] = p + sd * half * v * math.cos(fold) + un * (half * abs(v) * math.sin(fold) - half * v * v * .35 + wave * half * math.sin(u * 17 + v * 2) * abs(v))
            d = unit(d + (DOWN * droop + side * curl) / (nu - 1)); p = p + d * length / (nu - 1)
        tone, mark = look or (rng.uniform(.74, 1.0), rng.uniform(0, .45))

        def vein(u, v):
            line = np.clip(1 - np.abs(v) * 11, 0, 1) * (1 - .5 * u)
            sidev = np.clip(np.sin((u * ribs - np.abs(v) * 1.5) * 2 * np.pi) - .80, 0, 1) * 1.6 * (np.abs(v) < .9)
            return np.clip(mark + line * .55 + sidev * .35, 0, 1)
        self.patch(P, tone, vein, 0.0)

    def stem(self, pts, w0, w1):
        pts = np.array(pts, float); n = 14
        t = np.linspace(0, len(pts) - 1, n); c = np.stack([np.interp(t, range(len(pts)), pts[:, k]) for k in range(3)], -1)
        c = ndimage.gaussian_filter1d(c, 1.2, axis=0, mode="nearest")
        d = unit(np.gradient(c, axis=0)); side = unit(np.cross(d, [0, 0, 1.0])); w = np.linspace(w0, w1, n)[:, None]
        P = np.stack([c + side * w * math.cos(a) + np.array([0, 0, 1.0]) * w * math.sin(a) for a in np.linspace(math.pi, 0, 5)], 1)
        self.patch(P, self.rng.uniform(.75, .95), None, 1.0)
        return c

    def save(self, name):
        a = (self.z > -8).astype(np.float32)
        z = np.where(a > 0, self.z, np.nan)
        # Leaves lying behind others see less sky.
        shade = np.zeros((N, N), np.float32)
        for r, w in ((7, .25), (18, .35), (44, .40)):
            zz = np.where(a > 0, self.z, -1.0)
            near = ndimage.gaussian_filter(ndimage.maximum_filter(zz, r), r * .5)
            shade += w * np.clip((near - zz) / .16, 0, 1)
        n = unit(self.n)
        light = np.clip(n @ unit(np.array([-.35, .75, .62])) * .62 + .38, 0, 1)
        r = self.tone * (.30 + .72 * light) * (1 - .62 * shade)
        img = np.stack([r, self.vein, self.wood], -1).astype(np.float32)
        half = lambda q: q.reshape(N // 2, 2, N // 2, 2, -1).mean((1, 3))
        cov = half(a); rgb = half(img * a[..., None]) / np.maximum(cov, 1e-4)
        fill = rgb * (cov > .3); weight = (cov > .3).astype(np.float32)
        near = ndimage.distance_transform_edt(weight[..., 0] == 0, return_distances=False, return_indices=True)
        rgb = np.where(weight > 0, rgb, fill[near[0], near[1]])
        h = N // 2; e = np.arange(h); e = np.minimum(e, h - 1 - e); edge = np.clip(np.minimum(e[None, :], e[:, None] + (e[:, None] > 0) * 0) / 2., 0, 1)
        edge[-6:] = np.clip(np.minimum(np.arange(h), h - 1 - np.arange(h)) / 2., 0, 1)
        cov = cov * edge[..., None]
        Image.fromarray((np.clip(np.concatenate([rgb, cov], -1), 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, ("frond.png" if name == "fern" else "spray_%s.png" % name)))
        print(name, "cover %.2f" % cov.mean())


def around(rng, axis, tilt, spin):
    axis = unit(np.array(axis, float)); a = unit(np.cross(axis, [.3, .2, 1.0])); b = np.cross(axis, a)
    return axis * math.cos(tilt) + (a * math.cos(spin) + b * math.sin(spin)) * math.sin(tilt)


def grow(name, seed):
    t = Twig(seed); rng = t.rng; root = (.5, .0, 0)
    twigs = lambda ends, w0, w1: [t.stem([root, (.5 + (e[0] - .5) * .28, e[1] * .5, e[2] * .4), e], w0, w1) for e in ends]
    if name in ("mango", "jack"):
        ends = [(.50, .60, .10), (.24, .44, .02), (.76, .40, .05), (.40, .30, .16), (.64, .74, -.08)] if name == "mango" else [(.50, .62, .10), (.25, .43, .02), (.76, .42, .04), (.52, .28, .17), (.36, .74, -.08), (.66, .20, .10)]
        for c in twigs(ends, .0075, .004):
            axis = unit(c[-1] - c[-4])
            count = 17 if name == "mango" else 10
            for k in range(count):
                f = k / count
                tilt = .45 + 1.35 * f + rng.normal(0, .12)
                at = c[-1] - axis * (.10 * f)
                if name == "mango": ln = rng.uniform(.21, .30); t.leaf(at, around(rng, axis, tilt, k * 2.4), ln, ln * .115, .92, rng.uniform(.9, 1.9), .42, 11, .16)
                else: ln = rng.uniform(.19, .245); t.leaf(at, around(rng, axis, tilt, k * 2.4), ln, ln * .27, 1.25, rng.uniform(.3, .9), .30, 7, .05)
    elif name in ("apple", "broad"):
        ends = [(.50, .88, .02), (.18, .62, .05), (.82, .60, .0), (.28, .84, -.08), (.73, .82, -.06), (.14, .34, .02), (.86, .32, .04), (.46, .52, .16)]
        for c in twigs(ends, .006, .002):
            for k in range(15 if name == "apple" else 12):
                f = .26 + .74 * k / (14 if name == "apple" else 11); i = f * (len(c) - 1); j = min(int(i), len(c) - 2)
                at = c[j] + (c[j + 1] - c[j]) * (i - j); axis = c[min(j + 1, len(c) - 1)] - c[max(0, j - 1)]
                ln = rng.uniform(.105, .150) if name == "apple" else rng.uniform(.130, .185)
                t.leaf(at, around(rng, axis, (.25 if f > .97 else rng.uniform(.75, 1.25)), k * 2.4 + rng.normal(0, .3)), ln, ln * (.29 if name == "apple" else .30), .76, rng.uniform(.2, .9), rng.uniform(.25, .6), 6 if name == "apple" else 8, .10 if name == "apple" else .04)
    elif name == "neem":
        for k, e in enumerate([(.50, .97, -.02), (.12, .72, .03), (.88, .74, .0), (.27, .93, -.08), (.74, .94, -.06), (.06, .36, .06), (.94, .38, .08), (.30, .42, .15), (.66, .46, .17)]):
            c = t.stem([(.5, .02 + .02 * k, 0), (.5 + (e[0] - .5) * .55, e[1] * .72 + .06, e[2] * .5), e], .0045, .002)
            for i in range(3, len(c)):
                axis = unit(c[i] - c[i - 1])
                for side in (-1, 1):
                    sd = unit(np.cross(axis, [0, 0, 1.0])) * side
                    ln = rng.uniform(.085, .115) * (1 - .35 * abs(i / len(c) - .55))
                    t.leaf(c[i], axis * rng.uniform(.35, .65) + sd + np.array([0, 0, rng.normal(0, .3)]), ln, ln * .15, .72, rng.uniform(.5, 1.2), .3, 7, .12)
            t.leaf(c[-1], c[-1] - c[-2], .09, .013, .8, .4, .3, 6)
    elif name == "palm":
        ends = [(.5, .84, .02), (.22, .74, .0), (.78, .72, .02), (.14, .46, .06), (.86, .44, .05), (.36, .56, .14), (.63, .54, .16), (.5, .34, .20), (.30, .26, .10), (.72, .25, .11)]
        for c in twigs(ends, .0055, .002):
            axis = unit(unit(c[-1] - c[-3]) + np.array([0, .3, .75]))
            for k in range(7):
                ln = rng.uniform(.15, .19); t.leaf(c[-1], around(rng, axis, rng.uniform(1.0, 1.35), k * .8976 + rng.normal(0, .08)), ln, ln * .17, 1.05, rng.uniform(.7, 1.6), .35, 9)
    elif name == "long":
        ends = [(.5, .85, .0), (.24, .70, .04), (.76, .68, .02), (.38, .48, .14), (.62, .44, .12), (.16, .40, .06), (.85, .38, .05)]
        for c in twigs(ends, .006, .0025):
            for k in range(14):
                i = int(len(c) * (.42 + .57 * k / 13)) - 1; axis = unit(c[i] - c[i - 1]); ln = rng.uniform(.17, .23)
                t.leaf(c[i], around(rng, axis, rng.uniform(.5, 1.05), k * 2.1), ln, ln * .10, .85, rng.uniform(.2, .8), .35, 12)
    elif name == "bamboo":
        for e in [(.5, .90, .0), (.20, .76, .04), (.80, .74, .02), (.08, .48, .03), (.92, .46, .03), (.36, .60, .12), (.66, .56, .10)]:
            c = t.stem([root, (.5 + (e[0] - .5) * .45, e[1] * .70 + .05, e[2] * .5), e], .0045, .002)
            for k in range(12):
                i = 4 + int(k * .8); i = min(i, len(c) - 1); axis = unit(c[i] - c[i - 1]); ln = rng.uniform(.15, .24)
                t.leaf(c[i], unit(axis * .55 + around(rng, axis, rng.uniform(.4, 1.2), k * 2.7) * .7 + DOWN * .25), ln, ln * .075, .55, rng.uniform(.7, 1.8), .3, 3)
    elif name == "fern":
        c = t.stem([(.5, .0, 0), (.5, .5, .06), (.505, .985, 0)], .0065, .0015)
        for i in range(26):
            f = .10 + .88 * i / 25; at = np.array([np.interp(f, np.linspace(0, 1, len(c)), c[:, k]) for k in range(3)])
            reach = .40 * math.sin(math.pi * (f * .86 + .13)) ** .8 * (1.12 - f * .75)
            for side in (-1, 1):
                way = unit(np.array([side, .42 + .25 * f, .10 * math.sin(i * 2.1 + side)])); tip = at + way * reach - np.array([0, .10 * reach, 0])
                look = (rng.uniform(.80, 1), rng.uniform(.1, .35)); t.leaf(at, tip - at, reach * 1.02, .009, .5, .0, .3, 0, grid=(12, 3), face=(0, 0, 1), look=look)
                for k in range(int(5 + reach * 48)):
                    q = (k + .6) / int(5 + reach * 48); base = at + (tip - at) * q
                    for s2 in (-1, 1):
                        ln = .034 * (1 - q) ** .6 + .013
                        t.leaf(base, unit(way * .55 + s2 * np.cross(way, [0, 0, 1.0])), ln, ln * .25, .5, .2, .3, 0, grid=(5, 3), face=(0, 0, 1), look=look)
    t.save(name)


if __name__ == "__main__":
    for i, tree in enumerate(("mango", "apple", "neem", "jack", "broad", "palm", "long", "bamboo", "fern")):
        if len(sys.argv) < 2 or tree in sys.argv[1:]: grow(tree, 200 + i)
