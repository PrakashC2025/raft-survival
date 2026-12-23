"""The stone titans: one jointed colossus with six different crowns.

About 9 m tall, facing -Z, limbs hanging along -Y from their joints. Run:
    python titan.py OUT_DIR [texture size]
Writes titan.glb, its baked maps, and titan_back.json: the walkable surface of
its back, sampled from the same distance field the mesh is made from.
"""
import json, math, os, sys
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from sdf_kit import *

PI = math.pi
_rng = np.random.default_rng(7)
_N = 48
_vol = gaussian_filter(_rng.standard_normal((_N,) * 3), 1.15, mode="wrap").astype(np.float32)
_vol /= np.abs(_vol).max()

def noise3(P, freq, octaves=3):
    total, gain = 0.0, 1.0
    for o in range(octaves):
        q = np.moveaxis(P * freq * 6.0 * 2 ** o + 11.3 * o, -1, 0)
        total = total + gain * map_coordinates(_vol, q, order=1, mode="grid-wrap"); gain *= .5
    return total

def rough(solid, amp=.07, freq=.5, cells=0.0, seed=1):
    """Weathers a solid: broad dents, and optionally broken into slabs."""
    inner = solid.fn
    tree = None
    if cells:
        from scipy.spatial import cKDTree
        span = solid.high - solid.low
        count = max(6, int(np.prod(span / cells)))
        tree = cKDTree(np.random.default_rng(seed).uniform(solid.low, solid.high, (count, 3)))
    def fn(P):
        d = inner(P)
        near = np.abs(d) < amp * 5 + .25
        if not near.any(): return d
        d = d.copy(); q = P[near]
        change = noise3(q, freq) * amp
        if tree is not None:
            r, i = tree.query(q, k=2)
            change = change + np.clip((r[:, 1] - r[:, 0]) / .11, 0, 1) * amp * .9 + ((i[:, 0] * 37 % 11) / 11.0 - .5) * amp * .9
        d[near] -= change.astype(np.float32)
        return d
    solid.fn = fn; solid.low = solid.low - amp * 2; solid.high = solid.high + amp * 2
    return solid

KEY = np.array([[1,1,1,1,1,1,1,0],[1,0,0,0,0,0,1,0],[1,0,1,1,1,0,1,0],[1,0,1,0,1,0,1,0],[1,0,1,0,0,0,1,0],[1,0,1,1,1,1,1,1]], bool)
def _key(u, v, tall):
    """1 where the meander pattern stands proud. v runs 0..tall."""
    cell = tall / 8.0
    j = np.floor(u / cell).astype(int) % 8; i = np.floor(v / cell).astype(int) - 1
    inside = (i >= 0) & (i < 6)
    return np.where(inside, KEY[5 - np.clip(i, 0, 5), j], np.abs(v / tall - .5) > .44).astype(np.float32)

def band(size, at, turn=None, depth=.035, mat="rock"):
    """Straight frieze: size (length, height, thickness), pattern on -+Z."""
    s = box(size, at, mat, .02, turn); inner = s.fn
    s.fn = lambda P: inner(P) + depth * (1 - _key(P[..., 0] + 50, P[..., 1] + size[1] / 2, size[1]))
    return s

def cuff(radius, tall, y, mat="rock", at=(0, 0, 0), depth=.035):
    s = lathe([(radius, y), (radius, y + tall)], at, mat, r=.02); inner = s.fn
    s.fn = lambda P: inner(P) + depth * (1 - _key(np.arctan2(P[..., 2], P[..., 0]) * radius + 50, P[..., 1] - y, tall))
    return s

def fur(solid, amp=.10):
    """Carved locks of a mane, running downward."""
    inner = solid.fn
    def fn(P):
        sway = noise3(P, .35, 2) * .9
        rows = P[..., 1] * 1.15 + sway
        lock = np.sin((P[..., 0] + .5 * np.sin(np.floor(rows) * 2.4) + sway * .5) * 9.0)
        lip = (rows - np.floor(rows))
        return inner(P) - amp * (.55 * (1 - np.abs(lock)) + .75 * (1 - lip))
    solid.fn = fn; solid.low = solid.low - amp * 1.4; solid.high = solid.high + amp * 1.4
    return solid

LID = (0, 1.28, 1.05)          # centre of the lid on the back, torso frame
def torso():
    pit = box((1.24, 1.10, 1.3), (0, 1.28, 1.02), r=.06)
    k = [rough(box((2.7, 1.5, 1.75), (0, 2.0, .08), "rock", .38, taper=.90), .09, .5, .85, 3).cut(pit),
         rough(box((2.05, 1.5, 1.5), (0, .72, .10), "rockdark", .32, taper=1.12), .08, .6, .6, 4).cut(pit),
         rough(box((1.15, .95, .55), (-.62, 1.95, -.72), "rock", .20, (0, .16, .05)), .07, .6),
         rough(box((1.15, .95, .55), (.62, 1.95, -.72), "rock", .20, (0, -.16, -.05)), .07, .6)]
    # Shawl of carved mane over the shoulders and down both sides of the lid.
    k.append(fur(rough(box((3.3, 1.05, 1.5), (0, 2.55, .22), "rock", .42, (.12, 0, 0)), .06, .5), .10).cut(pit))
    for s in (-1, 1):
        k.append(fur(rough(box((.72, 2.1, .70), (s * 1.14, 1.35, .70), "rock", .26, (0, 0, s * -.09)), .05, .6), .09).cut(pit))
        k.append(rough(ball(.62, (s * 1.62, 2.35, .05), "rockdark"), .06, .7))
    # Frame the lid closes into.
    frame_ = box((1.86, 1.72, .42), (0, 1.28, .92), "rock", .05)
    k.append(rough(frame_, .02, .8).cut(pit))
    for y in (.52, 2.04): k.append(band((1.80, .20, .10), (0, y, 1.13)))
    for s in (-1, 1): k.append(band((1.40, .20, .10), (s * .83, 1.28, 1.13), (0, 0, PI / 2)))
    for y in range(3):
        k.append(rough(box((1.5 - .1 * y, .20, .34), (0, .30 + .36 * y, -.78 + .02 * y), "rock", .07), .04, .8))
    return k

def lid():
    """Hinged at its upper edge: the origin is the hinge, the face looks +Z."""
    k = [rough(box((1.42, 1.28, .20), (0, -.64, 0), "rock", .04), .015, .9)]
    for y in (-.09, -1.19): k.append(band((1.36, .15, .10), (0, y, .085)))
    for s in (-1, 1): k.append(band((1.0, .15, .10), (s * .61, -.64, .085), (0, 0, PI / 2)))
    c = np.array((0, -.60, .10))
    for ring, (count, reach) in enumerate(((13, .47), (11, .36))):
        for i in range(count):
            a = i / count * 2 * PI + ring * .22
            d = np.array((math.sin(a), math.cos(a), 0))
            k.append(rod(c + d * .17 + (0, 0, .05 + .05 * ring), c + d * reach + (0, 0, .03 + .05 * ring), .058, .012, "rock"))
    k += [ball(.215, c + (0, .02, .06), "rock", (1, 1.08, .8)), box((.15, .17, .20), c + (0, -.03, .22), "rock", .05), box((.19, .10, .14), c + (0, -.12, .20), "rock", .04)]
    for s in (-1, 1):
        k += [ball(.030, c + (s * .085, .065, .205), "lava"), rod(c + (s * .03, .10, .22), c + (s * .15, .13, .17), .026, .018, "rock"), ball(.06, c + (s * .17, .19, .06), "rock")]
    k.append(torus(.17, .034, c + (0, -.27, .20), "bronze", "z"))
    k.append(ball(.055, c + (0, -.11, .27), "bronze"))
    return k

def core():
    k = [ball(.36, (0, 0, 0), "lava")]
    for i in range(6):
        a = i / 6 * 2 * PI
        k.append(rough(box((.20, .62, .34), (math.cos(a) * .40, math.sin(a) * .40, -.02), "rockdark", .05, (0, 0, a - PI / 2)), .03, .9))
    for i in range(4):
        a = i / 4 * 2 * PI + .4
        k.append(rod((math.cos(a) * .2, math.sin(a) * .2, .24), (math.cos(a) * .62, math.sin(a) * .5, .02), .035, .05, "bronze"))
    return k

def seal():
    """Round seal on a shoulder. Its face looks +Y."""
    k = [rough(lathe([(.52, -.20), (.52, .06), (.46, .10)], mat="rock"), .015, .9), torus(.47, .05, (0, .10, 0), "bronze"), lathe([(.13, .05), (.13, .17), (.09, .20)], mat="lava")]
    for i in range(8):
        a = i / 8 * 2 * PI
        k.append(rod((math.cos(a) * .17, .12, math.sin(a) * .17), (math.cos(a) * .40, .10, math.sin(a) * .40), .030, .014, "lava" if i % 2 else "bronze"))
    return k

def pelvis():
    k = [rough(box((1.9, .85, 1.35), (0, .05, .05), "rockdark", .28), .08, .6, .6, 5), cuff(1.02, .30, .32)]
    k[-1].at = np.array((0, 0, .05))
    for i in range(12):
        a = i / 12 * 2 * PI
        d = np.array((math.cos(a), 0, math.sin(a) * .82))
        k.append(rough(box((.50, 1.05, .15), d * 1.0 + (0, -.38, .05), "rock", .05, rot(0, PI / 2 - a, 0) @ rot(-.20, 0, 0)), .035, .9))
    return k

def head():
    k = [rough(box((.92, 1.0, 1.0), (0, .50, -.10), "rock", .30, taper=.92), .05, .7), rough(box((.74, .34, .5), (0, .10, -.42), "rockdark", .12), .04, .9),
         rough(box((.98, .20, .34), (0, .74, -.56), "rock", .07, (.18, 0, 0)), .03, .9), rough(box((.20, .36, .28), (0, .54, -.68), "rock", .06, (-.15, 0, 0)), .02, .9), rough(rod((0, -.45, .15), (0, .2, 0), .38, .34, "rockdark"), .05, .8)]
    for s in (-1, 1):
        k += [ball(.095, (s * .23, .60, -.585), "lava", (1.25, .62, .7)), rough(box((.26, .30, .3), (s * .34, .38, -.50), "rock", .09), .03, .9)]
    k.append(box((.44, .045, .10), (0, .20, -.665), "lava", .015))
    return k

# ---- crowns: one per island
def mane():
    k = []
    for ring, (count, reach, z) in enumerate(((15, 1.22, .10), (13, 1.02, -.16))):
        for i in range(count):
            a = (i + .5 * ring) / count * 2 * PI
            d = np.array((math.sin(a), math.cos(a) * .95, 0))
            k.append(rough(rod(np.array((0, .5, z)) + d * .42, np.array((0, .5, z + .38)) + d * reach, .24, .05, "rock"), .035, .9))
    return k
def horns():
    k = [rough(box((1.05, .30, .6), (0, 1.02, -.12), "rock", .10), .03, .8)]
    for s in (-1, 1):
        pts = [(s * .40, .95, -.05), (s * .95, 1.12, 0), (s * 1.35, 1.55, -.20), (s * 1.30, 2.05, -.55)]
        for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])): k.append(rough(rod(a, b, .24 - .06 * i, .18 - .06 * i, "rockdark"), .025, 1.1))
        for i in range(3): k.append(torus(.23 - .015 * i, .035, (s * (.52 + .13 * i), .98 + .04 * i, -.04), "bronze", "x"))
    return k
def crown():
    k = [cuff(.62, .30, .92, "rock")]
    k[0].at = np.array((0, 0, -.08))
    for i in range(9):
        a = i / 9 * 2 * PI
        d = np.array((math.sin(a), 0, -math.cos(a)))
        tall = .85 if i == 0 else .52
        k.append(rough(box((.26, tall, .16), d * .58 + (0, 1.20 + tall / 2, -.08), "rock", .04, (0, -a, 0), .35), .015, .9))
        k.append(ball(.06, d * .67 + (0, 1.08, -.08), "lava" if i == 0 else "bronze"))
    return k
def coral():
    rng, k = np.random.default_rng(3), []
    def grow(p, d, r, left):
        q = p + d * r * 3.4
        k.append(rough(rod(p, q, r, r * .80, "rockdark" if left > 1 else "rock"), .012, 1.4))
        if left:
            for unused in range(2): 
                e = d + rng.normal(0, .55, 3); grow(q, e / np.linalg.norm(e), r * .74, left - 1)
    for at in ((-.34, .9, 0), (.36, .92, .08), (0, .98, .22)): grow(np.array(at), np.array((at[0] * .9, 1, .1)) / 1.1, .15, 3)
    return k
def spikes():
    k = []
    for i in range(11):
        a = (i / 10 - .5) * 2.9
        for z, l in ((-.10, .75), (.28, 1.05)):
            d = np.array((math.sin(a), math.cos(a), .32)); d /= np.linalg.norm(d)
            k.append(rough(rod(np.array((0, .52, z)) + d * .36, np.array((0, .52, z)) + d * (.45 + l * (.7 + .3 * ((i * 7) % 5) / 4)), .16, .015, "rockdark" if i % 2 else "rock"), .02, 1.2))
    return k
def antlers():
    k = []
    for s in (-1, 1):
        main = [(s * .30, .92, 0), (s * .62, 1.45, .12), (s * 1.02, 1.85, .05), (s * 1.20, 2.40, -.15)]
        for i, (a, b) in enumerate(zip(main[:-1], main[1:])):
            k.append(rough(rod(a, b, .14 - .03 * i, .11 - .03 * i, "rockdark"), .015, 1.4))
            k.append(rough(rod(b, np.array(b) + (s * -.05, .50 - .06 * i, -.34), .085 - .015 * i, .02, "rockdark"), .012, 1.4))
        for i in range(4): k.append(rough(ball(.20, (s * (.22 + .10 * i), .98 - .13 * i, .16 + .07 * i), "rock", (1, .55, 1)), .04, 1.2))
    return k

def upper_arm():
    return [rough(ball(.66, (0, 0, 0), "rock", (1, .95, 1)), .08, .6, .5, 6), rough(rod((0, -.2, 0), (0, -1.85, 0), .47, .38, "rockdark"), .07, .6, .5, 7), rough(box((.95, .62, 1.0), (.10, .22, 0), "rock", .20, (0, 0, -.22)), .05, .7), cuff(.50, .26, -1.05)]
def forearm():
    return [rough(ball(.46, (0, 0, 0), "rockdark"), .05, .7), rough(rod((0, -.1, 0), (0, -1.75, 0), .50, .46, "rock"), .07, .6, .5, 8), cuff(.56, .30, -1.72), rough(cuff(.53, .12, -.52, "bronze", depth=0), .01, .8)]
def hand():
    k = [rough(box((.82, .62, .80), (0, -.30, 0), "rock", .18), .05, .7)]
    for i in range(4):
        x = (i - 1.5) * .205
        k += [rough(rod((x, -.42, -.32), (x, -.60, -.66), .125, .115, "rock"), .02, 1), rough(rod((x, -.60, -.66), (x, -.86, -.70), .11, .085, "rockdark"), .02, 1)]
    k.append(rough(rod((-.42, -.25, -.15), (-.58, -.60, -.45), .13, .09, "rock"), .02, 1))
    return k
def thigh():
    return [rough(rod((0, 0, 0), (0, -1.75, 0), .62, .46, "rockdark"), .08, .6, .5, 9), rough(box((1.05, 1.05, .5), (0, -.85, -.35), "rock", .18), .06, .6)]
def shin():
    return [rough(ball(.47, (0, 0, 0), "rockdark"), .05, .7), rough(rod((0, -.1, .05), (0, -1.75, .02), .46, .38, "rock"), .07, .6, .5, 10), cuff(.50, .30, -1.62),
            ]
def foot():
    """Ankle at the origin, sole .42 below it."""
    k = [rough(ball(.36, (0, 0, 0), "rockdark"), .04, .7), rough(box((.96, .40, 1.45), (0, -.20, -.24), "rock", .14, taper=.82), .05, .7, .5, 11)]
    for x in (-.30, 0, .30): k.append(rough(box((.27, .26, .46), (x, -.28, -1.02), "rockdark", .08), .03, .9))
    return k
def knee():
    """Armour that must be broken first. Face -Z."""
    k = [rough(plan([(-.42, .38), (0, .58), (.42, .38), (.36, -.40), (0, -.62), (-.36, -.40)], .13, (0, 0, -.52), "rock", .04), .02, .9), torus(.22, .04, (0, .02, -.66), "bronze", "z"), ball(.13, (0, .02, -.64), "lava")]
    for s in (-1, 1): k.append(rod((s * .26, .30, -.64), (s * .22, -.30, -.64), .035, .025, "bronze"))
    return k
def boulder(): return [rough(ball(.62, (0, 0, 0), "rock", (1, .85, .92)), .12, .7, .55, 12)]

PARTS = [("Torso", torso, .026, 5600), ("Lid", lid, .013, 1900), ("Core", core, .014, 700), ("Seal", seal, .012, 650), ("Pelvis", pelvis, .024, 1700), ("Head", head, .016, 1500),
         ("Mane", mane, .018, 1300), ("Horns", horns, .016, 800), ("Crown", crown, .013, 800), ("Coral", coral, .014, 1300), ("Spikes", spikes, .016, 900), ("Antlers", antlers, .014, 900),
         ("UpperArm", upper_arm, .022, 1000), ("Forearm", forearm, .020, 1000), ("Hand", hand, .017, 900), ("Thigh", thigh, .022, 800), ("Shin", shin, .021, 1200), ("Foot", foot, .017, 700), ("Knee", knee, .013, 450), ("Boulder", boulder, .018, 320)]

def back_surface(path):
    """Height of the back (torso +Z) over a grid of x and y, lid closed."""
    xs, ys = np.linspace(-1.8, 1.8, 25), np.linspace(-.1, 3.1, 23)
    X, Y = np.meshgrid(xs, ys); top = np.full(X.shape, -9.0)
    zs = np.arange(2.3, -.8, -.02, dtype=np.float32)
    P = np.stack([np.broadcast_to(X[..., None], X.shape + zs.shape), np.broadcast_to(Y[..., None], X.shape + zs.shape), np.broadcast_to(zs, X.shape + zs.shape)], -1).astype(np.float32)
    inside = np.zeros(P.shape[:-1], bool)
    for s in torso(): inside |= s.dist(P) < 0
    first = inside.argmax(-1); hit = inside.any(-1); top[hit] = zs[first[hit]]
    pit = (np.abs(X) < .7) & (np.abs(Y - 1.28) < .62); top[pit] = 1.14
    json.dump({"x0": -1.8, "dx": float(xs[1] - xs[0]), "nx": 25, "y0": -.1, "dy": float(ys[1] - ys[0]), "ny": 23, "z": [round(float(v), 3) for v in top.ravel()]}, open(path, "w"))

if __name__ == "__main__":
    out = sys.argv[1]; size = int(sys.argv[2]) if len(sys.argv) > 2 else 2048
    only = os.environ.get("ONLY")
    back_surface(os.path.join(out, "titan_back.json"))
    pieces = [Piece(n, f(), step=s, faces=c) for n, f, s, c in PARTS if not only or n in only.split(",")]
    export("titan", build("titan", pieces, out, size, 30.0, True, charts=True), out)
