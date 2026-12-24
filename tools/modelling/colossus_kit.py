"""Hard-surface kit for the colossal machines: armour plates with framed seams,
bolts, vents, pistons, cables, lamps, hazard bands and stencil lettering.
Everything is a distance field from sdf_kit, so it bakes like the other assets."""
import math
import numpy as np
from sdf_kit import *
from sdf_kit import _poly, _basis

PI = math.pi
V = lambda x, y, z=0.0: np.array((x, y, z), float)

def face(normal, up=(0, 1, 0)):
    """Basis whose Z looks along `normal` and whose Y stays near `up`."""
    z = np.array(normal, float); z /= np.linalg.norm(z)
    y = np.array(up, float); y -= z * y.dot(z)
    if np.linalg.norm(y) < .05: y = np.array((0, 0, -1.0)) - z * -z[2]
    y /= np.linalg.norm(y)
    return np.stack([np.cross(y, z), y, z], 1)

def cut_rect(w, h, c, d=None):
    """Rectangle with cut corners: c above, d below."""
    d = c if d is None else d; w, h = w / 2, h / 2
    return [(-w + c, h), (w - c, h), (w, h - c), (w, -h + d), (w - d, -h), (-w + d, -h), (-w, -h + d), (-w, h - c)]
def flip(points, s): return points if s > 0 else [(-x, y) for x, y in points][::-1]
def grown(points, by):
    """Outline moved outwards; used for the trim that shows behind a plate."""
    pts = np.array(points, float); c = pts.mean(0); out = []
    n = len(pts)
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    way = 1 if area > 0 else -1
    for i in range(n):
        a, b, c_ = pts[i - 1], pts[i], pts[(i + 1) % n]
        e1, e2 = b - a, c_ - b; e1 /= np.linalg.norm(e1); e2 /= np.linalg.norm(e2)
        n1, n2 = np.array((e1[1], -e1[0])) * way, np.array((e2[1], -e2[0])) * way
        m = n1 + n2; m /= max(.3, np.linalg.norm(m)); out.append(tuple(b + m * by / max(.45, m.dot(n1))))
    return out

STROKES = {"0": "abcdef", "O": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg", "A": "abcefg", "E": "afged", "F": "afge", "H": "fegbc", "L": "fed", "U": "fedcb", "S": "afgcd", "-": "g",
           "N": "febcx", "R": "abefgy", "K": "fegy", "D": "abcdef", "I": "bc", "T": "am", "X": "xy2", "P": "abfge", "C": "afed", "V": "fbz"}

class Mech:
    def __init__(self): self.parts = []
    def add(self, *s): self.parts += s; return s[0]

    def plate(self, outline, thick, at, normal=(0, 0, 1), up=(0, 1, 0), mat="p1", lip=.09, groove=.016, splits=(), bolts=.036, chamfer=.035, trim=None, trim_by=.05, bow=0.0, skip=1):
        """Armour plate. Its outer face looks along `normal`; `at` is its middle."""
        pts = np.array(outline, float); h = thick / 2; m = face(normal, up)
        cuts = [np.array(s, float) for s in splits]
        def fn(P):
            x, y, z = P[..., 0], P[..., 1], P[..., 2]
            if bow: z = z + bow * x * x
            d2 = _poly(pts, x, y); a = np.abs(z) - h
            d = np.maximum(np.maximum(d2, a), (d2 + a + chamfer) * .7071)
            if groove:
                line = np.abs(d2 + lip) - groove if lip else np.full(d2.shape, 9.0, np.float32)
                for a_, b_ in cuts:
                    ab = b_ - a_; t = np.clip(((x - a_[0]) * ab[0] + (y - a_[1]) * ab[1]) / ab.dot(ab), 0, 1)
                    line = np.minimum(line, np.hypot(x - a_[0] - ab[0] * t, y - a_[1] - ab[1] * t) - groove)
                d = np.maximum(d, -np.maximum(line, (h - groove * 2.2) - z))
            return d
        deep = bow * max(abs(pts[:, 0].min()), abs(pts[:, 0].max())) ** 2
        s = self.add(Solid(fn, (pts[:, 0].min(), pts[:, 1].min(), -h - max(0, deep)), (pts[:, 0].max(), pts[:, 1].max(), h + max(0, -deep)), mat, at, m))
        if trim: self.plate(grown(outline, trim_by), thick * .62, np.array(at, float) - m[:, 2] * thick * .42, normal, up, trim, lip=0, groove=0, bolts=0, chamfer=chamfer * .7, bow=bow)
        if bolts:
            inner = grown(outline, -lip * 1.9)
            for q in inner[::skip]:
                spot = np.array(at) + m @ V(q[0], q[1], h - bow * q[0] ** 2)
                self.add(screw(spot, bolts, m[:, 2], "steel", True))
        return s

    def block(self, size, at, mat="dark", turn=None, r=.05, taper=1.0): return self.add(box(size, at, mat, r, turn, taper))

    def vent(self, w, h, at, normal, up=(0, 1, 0), slats=5, mat="dark", glow=False, lipmat="p2", deep=.10):
        m = face(normal, up); at = np.array(at, float)
        frame_ = self.add(box((w + .14, h + .14, deep), at, lipmat, .03, m))
        frame_.cut(box((w, h, deep * 3), at, r=.02, turn=m), soft=.004)
        self.add(box((w, h, .03), at - m[:, 2] * deep * .42, "lamp" if glow else "black", .005, m))
        for i in range(slats):
            y = (i + .5) / slats * h - h / 2
            self.add(box((w, h / slats * .34, deep * .85), at + m[:, 1] * y + m[:, 2] * deep * .04, mat, .008, m @ rot(.55, 0, 0)))

    def piston(self, a, b, r=.07, share=.52):
        a, b = np.array(a, float), np.array(b, float); mid = a + (b - a) * share; n = (b - a) / np.linalg.norm(b - a)
        self.add(rod(a, mid, r, r, "joint", True), rod(mid - n * r * .2, b, r * .55, r * .55, "chrome", True), rod(mid - n * r * .7, mid + n * r * .25, r * 1.22, r * 1.22, "steel", True))
        for q in (a, b): self.add(ball(r * 1.15, q, "dark"))

    def cable(self, points, r=.035, mat="rubber"): self.add(pipe(points, r, mat))

    def drum(self, at, radius, wide, mat="joint", axis="x", cap="p2"):
        """A hinge: grooved barrel with a bolted cap at each end."""
        at = np.array(at, float); w = wide / 2; c = radius * .16
        self.add(lathe([(radius - c, -w), (radius, -w + c), (radius, w - c), (radius - c, w)], at, mat, axis))
        for q in (-.55, 0, .55): self.parts[-1].cut(torus(radius, radius * .055, at + {"x": V(q * w, 0, 0), "y": V(0, q * w, 0), "z": V(0, 0, q * w)}[axis], axis=axis), soft=.003)
        way = {"x": V(1, 0, 0), "y": V(0, 1, 0), "z": V(0, 0, 1)}[axis]
        for s in (-1, 1):
            self.add(lathe([(radius * .74, -.03), (radius * .74, .03), (radius * .58, .06)], at + way * s * (w + .01), cap, axis if s > 0 else axis, turn=None))
            self.add(ball(radius * .30, at + way * s * (w + .03), "steel", (1, 1, 1)))
            side_ = face(way * s)
            for i in range(6):
                q = side_ @ V(math.cos(i * PI / 3), math.sin(i * PI / 3), 0) * radius * .52
                self.add(screw(at + way * s * (w + .055) + q, radius * .085, way * s, "steel", True))

    def lamp(self, w, h, at, normal, up=(0, 1, 0), bezel=.035, deep=.05):
        m = face(normal, up); at = np.array(at, float)
        self.add(box((w + bezel * 2, h + bezel * 2, deep), at, "dark", .015, m).cut(box((w, h, deep), at + m[:, 2] * deep * .7, r=.01, turn=m), soft=.003))
        self.add(box((w, h, deep * .5), at + m[:, 2] * deep * .10, "lamp", .008, m))

    def eye(self, at, normal, r, hood="dark"):
        m = face(normal); at = np.array(at, float)
        turn = m @ rot(PI / 2, 0, 0)
        self.add(lathe([(r * 1.35, -r * .5), (r * 1.35, r * .25), (r * 1.12, r * .55), (r * .98, r * .55), (r * .94, r * .1)], at, hood, turn=turn))
        self.add(ball(r * .92, at + m[:, 2] * r * .02, "lamp", (1, 1, .55), m))
        self.add(torus(r * .55, r * .05, at + m[:, 2] * r * .44, "black", turn=turn))

    def hazard(self, w, h, at, normal, up=(0, 1, 0), stripes=6, thick=.05):
        m = face(normal, up); at = np.array(at, float)
        whole = lambda: box((w, h, thick), at, "hazard", .01, m)
        self.add(whole())
        for i in range(stripes):
            x = (i + .5) / stripes * (w + h) - (w + h) / 2
            self.add(box((w / stripes * .52, h * 2.2, thick + .010), at + m[:, 0] * x, "black", .004, m @ rot(0, 0, -.65)).within(whole_grown(w, h, thick, at, m)))

    def stencil(self, text, high, at, normal, up=(0, 1, 0), mat="mark", gap=.24):
        """Block letters painted on: slabs that stand a hair proud of the plate."""
        m = face(normal, up); at = np.array(at, float); w = high * .56; t = high * .15
        across = len(text) * w + (len(text) - 1) * w * gap; x0 = -across / 2 + w / 2
        a, b = w / 2 - t / 2, high / 2 - t / 2
        lines = {"a": ((-a, b), (a, b)), "b": ((a, b), (a, 0)), "c": ((a, 0), (a, -b)), "d": ((-a, -b), (a, -b)), "e": ((-a, 0), (-a, -b)), "f": ((-a, b), (-a, 0)), "g": ((-a, 0), (a, 0)), "m": ((0, b), (0, -b)), "x": ((-a, b), (a, -b)), "y": ((-a * .2, 0), (a, -b)), "z": ((-a, 0), (0, -b))}
        for i, letter in enumerate(text):
            for k in STROKES.get(letter, ""):
                if k not in lines: continue
                p, q = np.array(lines[k][0]), np.array(lines[k][1]); d = q - p; n = np.linalg.norm(d); mid = (p + q) / 2
                self.add(box((n + t * .8, t, .045), at + m @ V(x0 + i * w * (1 + gap) + mid[0], mid[1], -.010), mat, .003, m @ rot(0, 0, math.atan2(d[1], d[0]))))

    def rungs(self, a, b, across, count, r=.022, mat="steel"):
        a, b, c = (np.array(q, float) for q in (a, b, across))
        for i in range(count):
            p = a + (b - a) * (i / max(1, count - 1)); self.add(rod(p - c / 2, p + c / 2, r, r, mat))

def whole_grown(w, h, thick, at, m): return box((w, h, thick + .02), at, "hazard", .01, m)

def paint(name, colour, metal=.12, rough=.44, worn=(.20, .20, .20), wear=.62, grain="paint"):
    MATERIALS[name] = (colour, metal, rough, worn, .85, wear, grain, 0)
MATERIALS.update({
    "joint": ((.050, .053, .058), .80, .42, (.24, .24, .25), 1.0, .55, "brushed", 0),
    "chrome": ((.55, .56, .58), 1.0, .16, (.7, .7, .72), 1.0, .2, "brushed", 0),
    "black": ((.012, .012, .013), .0, .80, (.03, .03, .03), .0, .2, "stipple", 0),
    "hazard": ((.62, .36, .02), .0, .50, (.14, .13, .12), .7, .8, "paint", 0),
    "mark": ((.70, .70, .66), .0, .55, (.25, .25, .25), .4, .95, "paint", 0),
    "lamp": ((1.0, 1.0, 1.0), .0, .30, (1.0, 1.0, 1.0), .0, .0, "clean", 1),
})
