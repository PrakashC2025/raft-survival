"""AEON's six colossal machines, one asset each, all driven by the same joints.

    python colossus.py preview Reefback out.png [stand|kneel|back|front]
    python colossus.py bake Reefback OUT_DIR [2048]
    python colossus.py frames ../../scripts/titan_frames.gd

Parts face -Z and limbs hang along -Y from their joints. FRAMES holds every
machine's proportions and its standing and fallen pose; the game reads the same
numbers from scripts/titan_frames.gd, together with the walkable back.
"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from colossus_kit import *
import sdf_kit

def taper(w1, w2, h, c=.10, d=None):
    d = c if d is None else d; a, b, h = w1 / 2, w2 / 2, h / 2
    return [(-a + c, h), (a - c, h), (a, h - c), (b, -h + d), (b - d, -h), (-b + d, -h), (-b, -h + d), (-a, h - c)]
BOTH = (-1, 1)

# ------------------------------------------------------------ the six frames
# Lengths in the machine's own metres (multiplied by its size in the game).
STAND = dict(hip=(0, 3.95, .1), lean=(-.06, 0, 0), back=(-.30, 0, 0), look=(.22, 0, 0), feet=((-.95, 0, .15), (.95, 0, -.15)), hands=((-2.35, 3.05, -1.45), (2.35, 3.05, -1.45)), knee=(.28, .10, -1), elbow=(.75, -.15, .75), tiptoe=0.0)
KNEEL = dict(hip=(0, 2.05, 1.35), lean=(-.55, 0, 0), back=(-.62, 0, 0), look=(.35, 0, 0), feet=((-.85, .35, 3.10), (.85, .35, 3.10)), hands=((-1.75, .90, -2.55), (1.75, .90, -2.55)), knee=(.25, -.55, -1), elbow=(1.0, .1, .4), tiptoe=-.75)
def frame_of(stand=None, kneel=None, **over):
    f = dict(thigh=1.9, shin=1.86, sole=.42, upper=1.9, fore=1.85, fist=(.92, .92), hip=(.62, -.15, 0), shoulder=(1.72, 2.35, 0), head=(0, 2.80, -.62), waist=.45, extra=[])
    f.update(over); f["stand"] = {**STAND, **(stand or {})}; f["kneel"] = {**KNEEL, **(kneel or {})}; return f

FRAMES = {
    # Amphibious salvager: a crab whose shell is the climbable back.
    "Reefback": frame_of(thigh=1.55, shin=1.75, sole=.34, upper=1.25, fore=1.35, fist=(1.55, 1.75), hip=(1.75, .0, -2.05), shoulder=(1.55, 2.75, -.25), head=(0, 3.15, -.42), waist=.0,
        stand=dict(hip=(0, 2.25, 1.75), lean=(0, 0, 0), back=(-1.36, 0, 0), look=(1.30, 0, 0), feet=((-3.0, 0, -.75), (3.0, 0, -.75)), hands=((-2.7, 1.75, -3.6), (2.7, 1.9, -3.5)), knee=(1.0, 1.35, -.25), elbow=(1.0, .75, .4)),
        kneel=dict(hip=(0, 1.02, 1.75), lean=(0, 0, 0), back=(-1.30, 0, 0), look=(1.05, 0, 0), feet=((-3.35, 0, -1.0), (3.35, 0, -1.0)), hands=((-2.9, 1.35, -3.2), (2.9, 1.5, -3.2)), knee=(1.0, 1.35, -.25), elbow=(1.0, .5, .5), tiptoe=0.0),
        extra=[dict(hip=(s * 1.75, .0, z), foot=(s * fx, 0, fz), down=(s * (fx + .3), 0, fz), thigh=1.45, shin=1.65, sole=.34, bend=(s * 1.0, 1.4, bz)) for z, fx, fz, bz in ((-.75, 3.25, 1.15, .1), (.35, 2.7, 3.15, .55)) for s in BOTH]),
    # Fast charger: tall sprung heels, body slung forward behind the horns.
    "Drifthorn": frame_of(thigh=1.75, shin=1.75, sole=1.02, upper=1.65, fore=1.75, fist=(.95, .95), hip=(.58, -.1, 0), shoulder=(1.55, 2.30, -.1), head=(0, 2.95, -.55), waist=.35,
        stand=dict(hip=(0, 3.75, .75), lean=(-.12, 0, 0), back=(-.62, 0, 0), look=(.55, 0, 0), feet=((-.95, 0, .35), (.95, 0, .05)), hands=((-2.25, 2.35, -2.0), (2.25, 2.35, -2.0)), knee=(.25, .15, -1)),
        kneel=dict(hip=(0, 2.20, 1.5), back=(-.66, 0, 0), look=(.55, 0, 0), feet=((-.85, .10, 2.28), (.85, .10, 2.28)), hands=((-1.75, .74, -2.55), (1.75, .74, -2.55)), tiptoe=-.10)),
    # Furnace on two short legs: wide, low and heavy.
    "Cindermaw": frame_of(thigh=1.45, shin=1.45, sole=.45, upper=1.75, fore=1.70, fist=(1.30, 1.95), hip=(.95, -.05, 0), shoulder=(2.15, 2.45, 0), head=(0, 2.55, -1.12), waist=.40,
        stand=dict(hip=(0, 3.12, .1), lean=(-.03, 0, 0), back=(-.20, 0, 0), look=(.10, 0, 0), feet=((-1.35, 0, .10), (1.35, 0, -.15)), hands=((-2.95, 2.55, -1.35), (2.95, 2.65, -1.25))),
        kneel=dict(hip=(0, 2.14, 1.25), feet=((-1.2, .60, 3.41), (1.2, .60, 3.41)), hands=((-2.3, 1.19, -2.45), (2.3, 1.17, -2.35)), tiptoe=-.57)),
    # White arctic gun platform: racks above the shoulders, radiator mane.
    "Frostmane": frame_of(thigh=2.0, shin=2.0, sole=.45, upper=1.80, fore=1.80, fist=(1.05, 1.75), hip=(.80, -.15, 0), shoulder=(1.95, 2.45, 0), head=(0, 2.85, -.80), waist=.45,
        stand=dict(hip=(0, 4.22, .1), feet=((-1.15, 0, .15), (1.15, 0, -.15)), hands=((-2.65, 3.45, -1.45), (2.65, 3.55, -1.65)), knee=(.35, .10, -1)),
        kneel=dict(hip=(0, 2.45, 1.4), feet=((-1.0, .58, 2.25), (1.0, .58, 2.25)), hands=((-2.0, .87, -2.55), (2.05, 1.33, -2.35)), tiptoe=-.48)),
    # Forest harvester: long thin legs, long arms with saw and grapple.
    "Rootking": frame_of(thigh=2.55, shin=2.55, sole=.40, upper=2.25, fore=2.25, fist=(1.55, 1.55), hip=(.62, -.15, 0), shoulder=(1.62, 2.55, 0), head=(0, 3.05, -.55), waist=.65,
        stand=dict(hip=(0, 5.05, .1), lean=(-.05, 0, 0), back=(-.26, 0, 0), look=(.25, 0, 0), feet=((-1.2, 0, .2), (1.2, 0, -.2)), hands=((-2.75, 3.75, -1.75), (2.75, 3.75, -1.75)), knee=(.35, .10, -1)),
        kneel=dict(hip=(0, 3.31, 1.6), feet=((-1.0, .83, 4.1), (1.0, .83, 4.1)), hands=((-1.9, 1.44, -2.75), (1.9, 1.70, -2.75)), tiptoe=-.80)),
    # AEON's guardian: upright, crowned, shield and energy blade.
    "Stonekeeper": frame_of(thigh=2.1, shin=2.05, sole=.45, upper=1.95, fore=1.90, fist=(.95, .95), hip=(.68, -.15, 0), shoulder=(1.85, 2.45, 0), head=(0, 3.02, -.42), waist=.55,
        stand=dict(hip=(0, 4.38, .1), lean=(-.02, 0, 0), back=(-.12, 0, 0), look=(.10, 0, 0), feet=((-1.05, 0, .15), (1.05, 0, -.15)), hands=((-2.15, 3.95, -1.85), (2.65, 3.55, -1.25)), knee=(.30, .10, -1)),
        kneel=dict(hip=(0, 2.89, 1.45), feet=((-.9, .85, 2.99), (.9, .85, 2.99)), hands=((-1.9, 1.10, -2.65), (1.9, .98, -2.65)), tiptoe=-1.12)),
}
# primary, secondary, accent, preview light, preview size
PAINT = {
    "Reefback": ((.040, .145, .165), (.30, .30, .27), (.62, .17, .02), (.10, .75, 1.0), .98),
    "Drifthorn": ((.36, .245, .105), (.075, .075, .08), (.45, .045, .02), (1.0, .55, .10), 1.0),
    "Cindermaw": ((.125, .125, .13), (.42, .085, .025), (.62, .36, .02), (1.0, .30, .05), 1.10),
    "Frostmane": ((.62, .65, .67), (.13, .16, .20), (.03, .16, .42), (.45, .82, 1.0), 1.14),
    "Rootking": ((.060, .095, .040), (.16, .15, .13), (.62, .40, .03), (.55, 1.0, .20), 1.10),
    "Stonekeeper": ((.050, .053, .062), (.46, .30, .10), (.28, .02, .025), (1.0, .16, .10), 1.32),
}
def paints(kind):
    a, b, c = PAINT[kind][:3]
    paint("p1", a, .10, .42, wear=.62 if kind != "Stonekeeper" else .5)
    paint("p2", b, .15 if kind != "Stonekeeper" else .95, .46 if kind != "Stonekeeper" else .30, (.22, .22, .22) if kind != "Stonekeeper" else (.72, .58, .30), .6)
    paint("p3", c, .08, .42, wear=.7)
    paint("mark", (.66, .67, .64) if kind != "Frostmane" else (.06, .08, .10), 0, .55, (.25, .25, .25), .95)

# --------------------------------------------------------- the common back
PIT = lambda: box((1.24, 1.10, 1.5), (0, 1.28, 1.02), r=.04)
NUMBER = {"Reefback": "07", "Drifthorn": "12", "Cindermaw": "31", "Frostmane": "44", "Rootking": "58", "Stonekeeper": "01"}
def deck(k, kind, wide=1.0):
    """Hull and back: a hatch frame, side walkways, a collar and tread bars."""
    hull = k.block((2.35 * wide, 2.75, 1.45), (0, 1.50, .10), "dark", r=.18); hull.cut(PIT())
    f = k.plate(cut_rect(1.98, 1.82, .20), .30, (0, 1.28, .99), mat="p2", lip=.10, bolts=.040); f.cut(PIT())
    for s in BOTH:
        k.plate([(-.34, 1.02), (.30, .90), (.36, -.86), (.16, -1.05), (-.34, -1.05)] if s > 0 else [(-.30, .90), (.34, 1.02), (.34, -1.05), (-.16, -1.05), (-.36, -.86)], .20, (s * 1.36, 1.18, .93), (s * .20, 0, 1), lip=.08, splits=(((-.4, -.25), (.4, -.25)),))
        for i in range(5): k.block((.44, .05, .06), (s * 1.34, .55 + i * .30, 1.045 + .0), "steel", (0, s * .2, 0), .012)
        k.lamp(.07, .42, (s * .985, 1.28, 1.145), (0, 0, 1), bezel=.02)
        k.rungs((s * .72, -.02, .93), (s * .72, .30, .98), (.42, 0, 0), 2, .026)
    k.plate(cut_rect(2.55 * wide, .62, .16), .20, (0, 2.50, .955), (0, .16, 1), splits=(((-.55, .4), (-.55, -.4)), ((.55, .4), (.55, -.4))), lip=.08)
    k.plate(cut_rect(1.9 * wide, .42, .12), .20, (0, 2.88, .80), (0, .55, 1), mat="p2", lip=.07)
    k.plate(cut_rect(1.75, .40, .12), .20, (0, .16, .88), (0, -.18, 1), lip=.07)
    k.hazard(1.5, .10, (0, .305, 1.0), (0, 0, 1), stripes=9)
    k.stencil(NUMBER[kind], .30, (-.98 + .0, 2.52, 1.055), (0, .16, 1))
    k.stencil("AEON", .20, (.92, 2.52, 1.055), (0, .16, 1))
    return hull

def belly(k, w=1.0, front=-.62, mat="p1"):
    """Ribbed waist and the skirts that close the hull's lower corners."""
    for i in range(4): k.add(lathe([(.62 - .035 * i, -.09), (.70 - .035 * i, -.05), (.70 - .035 * i, .05), (.62 - .035 * i, .09)], (0, .10 - .17 * i, .06), "joint" if i % 2 else "dark", squash=(1.12 * w, .82)))
    for s in BOTH:
        k.plate(flip([(-.42, .40), (.42, .40), (.42, .02), (.10, -.44), (-.42, -.44)], s), .14, (s * .72 * w, .52, front), (s * .16, -.10, -1), mat=mat, trim="p2", lip=.08, bolts=.030)
        k.plate(flip([(-.46, .46), (.46, .46), (.34, -.40), (-.34, -.40)], s), .13, (s * 1.17 * w, .46, .05), (s, -.22, 0), mat="p2", lip=.08, bolts=.030)
        k.piston((s * .52 * w, .10, -.42), (s * .40 * w, -.52, -.34), .075)

def lid(kind):
    """Hinged at its upper edge: the origin is the hinge, the face looks +Z."""
    k = Mech()
    k.plate(cut_rect(1.42, 1.28, .14), .18, (0, -.64, 0), lip=.10, bolts=.045)
    k.plate(cut_rect(.92, .74, .16), .10, (0, -.66, .11), mat="p2" if kind != "Stonekeeper" else "p1", lip=.0, groove=0, bolts=0, trim="p2" if kind == "Stonekeeper" else None, trim_by=.04)
    # AEON's sign: an eye with a line through it.
    k.add(torus(.235, .034, (0, -.66, .165), "steel", "z")); k.add(ball(.095, (0, -.66, .15), "lamp", (1, 1, .6)))
    for s in BOTH:
        k.add(rod((s * .27, -.66, .165), (s * .42, -.66, .165), .026, .020, "steel"))
        k.add(rod((s * .44, -1.08, .09), (s * .44, -1.08, .20), .035, .035, "steel"))
        k.drum((s * .46, .0, -.02), .085, .20, "steel")
        k.hazard(.30, .08, (s * .44, -.15, .095), (0, 0, 1), stripes=4)
    k.add(rod((-.44, -1.08, .20), (.44, -1.08, .20), .035, .035, "steel"))
    k.stencil("KEEP CLEAR".replace(" ", "")[:4], .09, (0, -.205, .100), (0, 0, 1))
    return k.parts

def core(kind):
    k = Mech(); k.add(ball(.33, (0, 0, 0), "lamp"))
    for i in range(6):
        a = i / 6 * 2 * PI; c, s = math.cos(a), math.sin(a)
        k.block((.17, .70, .24), (c * .42, s * .42, -.02), "joint", (0, 0, a - PI / 2), .03)
        k.add(rod((c * .30, s * .30, .22), (c * .56, s * .50, .05), .035, .045, "copper"))
    k.add(torus(.36, .045, (0, 0, .14), "steel", "z"), torus(.36, .045, (0, 0, -.14), "steel", "z"))
    for a in (.5, 1.57, 2.64): k.add(torus(.345, .020, (0, 0, 0), "black", "x", rot(0, a, 0)))
    k.add(ball(.42, (0, 0, -.30), "dark"))
    return k.parts

def seal(kind):
    """Power coupling on a shoulder. Its face looks +Y."""
    k = Mech()
    k.add(lathe([(.54, -.24), (.54, .02), (.47, .09), (.40, .09)], mat="p1"), lathe([(.33, .0), (.33, .13), (.28, .16)], mat="joint"), torus(.385, .040, (0, .09, 0), "lamp"))
    k.add(lathe([(.15, .10), (.15, .22), (.11, .25)], mat="p3"))
    for i in range(6):
        a = i / 6 * 2 * PI; c, s = math.cos(a), math.sin(a)
        k.block((.15, .12, .15), (c * .50, .06, s * .50), "steel", (0, -a, 0), .025)
        k.add(screw((c * .50, .13, s * .50), .036, (0, 1, 0), "steel", True))
        if i % 2: k.add(rod((c * .16, .17, s * .16), (c * .34, .12, s * .34), .035, .030, "copper"))
    return k.parts

def debris(kind):
    k = Mech(); k.plate([(-.5, .30), (.18, .42), (.52, .05), (.30, -.38), (-.38, -.30)], .14, (0, 0, 0), bow=.25, bolts=.045)
    k.block((.5, .16, .16), (.02, -.02, -.12), "joint", (0, 0, .5), .03); k.add(rod((-.3, .1, -.1), (.35, .25, -.15), .035, .035, "steel"))
    return k.parts
def knee_plate(kind, w=.92, h=1.10, z=-.58, style=0):
    """The armour that must break first. Face -Z, centred on the knee."""
    k = Mech(); f = (0, 0, -1)
    top = [(-w * .30, h * .55), (w * .30, h * .55), (w * .5, h * .22), (w * .44, -h * .22), (w * .20, -h * .55), (-w * .20, -h * .55), (-w * .44, -h * .22), (-w * .5, h * .22)]
    k.plate(top, .17, (0, 0, z), f, mat="p3" if kind not in ("Stonekeeper", "Frostmane") else "p1", trim="p2", lip=.10, bolts=.040, bow=.18, skip=2)
    k.add(torus(.215, .042, (0, .02, z - .09), "steel", "z"), ball(.165, (0, .02, z - .055), "lamp", (1, 1, .6)))
    for s in BOTH:
        k.block((.10, .30, .40), (s * w * .47, .02, z + .20), "joint", r=.03)
        k.hazard(w * .30, .07, (s * w * .22, -h * .36, z - .085), f, stripes=3, thick=.04) if kind in ("Reefback", "Cindermaw", "Rootking") else None
    return k.parts

# ------------------------------------------------------------- limb parts
def beam(k, L, w, mat="p1", front=True, outer=True, d=None, plate_w=1.0, back="piston", top=.16, cables=True, inset=.0):
    """A limb between two joints: inner girder, side plates, front plate, rams."""
    d = w if d is None else d
    k.block((w * .60, L - .25, d * .62), (0, -L / 2, 0), "dark", r=.06)
    for i in range(3): k.block((w * .66, .07, d * .68), (0, -L * (.28 + .22 * i), 0), "joint", r=.015)
    if outer:
        for s in BOTH: k.plate(taper(d * .92, d * .72, L * .70, .13), .13, (s * w * .43, -L * .50 + top * .2, 0), (s, 0, 0), mat=mat, lip=.085, splits=(((-d * .5, L * .05), (d * .5, L * .12)),), bolts=.032, skip=2)
    if front: k.plate(taper(w * .92 * plate_w, w * .66 * plate_w, L * .74, .14, .18), .16, (0, -L * .49, -d * .47), (0, 0, -1), mat=mat, trim="p2", lip=.095, splits=(((-w * .5, -L * .08), (w * .5, -L * .08)),))
    if back == "piston":
        for s in BOTH: k.piston((s * w * .20, -.18, d * .46), (s * w * .18, -L + .16, d * .40), .075)
    if cables:
        for s in BOTH: k.cable([(s * w * .30, .05, d * .22), (s * w * .52, -L * .30, d * .40), (s * w * .44, -L * .70, d * .42), (s * w * .26, -L, d * .20)], .032)

def finger(k, at, way, lengths, r, mat="p2", curl=.55, tip="steel"):
    """A jointed mechanical finger bending from `way` toward -Z... each link boxed."""
    p = np.array(at, float); d = np.array(way, float); d /= np.linalg.norm(d); side_ = np.cross(d, (0, 0, -1.0)); side_ = side_ / max(.01, np.linalg.norm(side_))
    for i, n in enumerate(lengths):
        q = p + d * n; last = i == len(lengths) - 1
        k.add(ball(r * 1.12, p, "joint"))
        m = np.stack([side_, -d, np.cross(side_, -d)], 1)
        k.add(box((r * 2.0, n * .82, r * 1.9), (p + q) / 2, tip if last else mat, r * .35, m, .82 if not last else 2.2 if False else 1.0))
        if last: k.add(rod(q - d * n * .25, q + d * r * 1.4, r * .85, r * .25, tip))
        c, s = math.cos(curl), math.sin(curl); axis = side_
        d = d * c + np.cross(axis, d) * s; d /= np.linalg.norm(d); p = q

def wedge_foot(k, sole, w, long, mat="p1", toes=2, heel=.42):
    """Ankle at the origin, sole flat on the ground `sole` below it."""
    s = sole
    k.drum((0, 0, 0), min(.30, s * .62), w * .55)
    k.add(side([(heel, -s + .10), (heel - .08, -s * .35), (.10, -s * .08), (-long * .35, -s * .28), (-long * .62, -s + .16), (-long * .62, -s + .06), (heel, -s + .06)], w * .30, mat="dark", r=.03))
    k.add(box((w * .96, .10, long * .62 + heel), (0, -s + .05, heel / 2 - long * .31), "rubber", .03))
    for q in BOTH:
        k.add(side([(heel * .8, -s + .14), (heel * .6, -s * .42), (.0, -s * .30), (-long * .40, -s * .42), (-long * .58, -s + .14)], .055, (q * w * .40, 0, 0), mat, .02))
        k.piston((q * w * .22, -s * .55, heel * .8), (q * w * .20, .34, heel * .55), .05)
    k.plate(taper(w * .62, w * .84, long * .52, .08), .10, (0, -s * .40, -long * .32), (0, 1, -.42), (0, 0, 1), mat=mat, trim="p2", lip=.07, bolts=.028)
    span = w / toes
    for i in range(toes):
        x = (i - (toes - 1) / 2) * span
        k.add(side([(-long * .56, -s + .02), (-long * .56, -s * .38), (-long * .74, -s * .45), (-long, -s + .12), (-long, -s + .02)], span * .42, (x, 0, 0), "p2", .03))
        k.add(box((span * .5, .04, .10), (x, -s * .52, -long * .80), "steel", .01, (.6, 0, 0)))

def neck(k, r=.30): 
    k.add(rod((0, -.55, .15), (0, .18, .0), r, r * .92, "joint"))
    for i in range(3): k.add(torus(r * 1.06, .035, (0, -.34 + i * .16, .10 - i * .04), "black", turn=(-.2, 0, 0)))
    for s in BOTH: k.cable([(s * r * 1.1, -.5, .2), (s * r * 1.7, -.2, .15), (s * r * 1.1, .12, .1)], .035)

# ------------------------------------------------------------ STONEKEEPER
def keeper():
    kind = "Stonekeeper"; f = (0, 0, -1); P = {}
    k = Mech(); deck(k, kind)
    for s in BOTH:
        k.plate(flip([(-.52, .42), (.40, .52), (.62, .20), (.50, -.38), (.05, -.56), (-.52, -.30)], s), .22, (s * .62, 2.12, -.82), (s * .30, .10, -1), trim="p2", bow=.10, lip=.10)
        k.plate(flip([(-.22, .40), (.30, .30), (.22, -.36), (-.22, -.44)], s), .14, (s * .92, 1.22, -.50), (s * .75, 0, -1), mat="p1", trim="p2", lip=.07, bolts=.028)
        k.plate(taper(1.0, .8, 1.55, .15), .14, (s * 1.24, 1.55, -.12), (s, 0, 0), mat="p1", lip=.08, splits=(((-.5, .1), (.5, .1)),))
        k.vent(.44, .30, (s * 1.32, 2.0, -.10), (s, 0, 0), glow=True)
        k.cable([(s * .40, .35, -.62), (s * .74, .75, -.72), (s * .62, 1.25, -.70)], .045); k.cable([(s * .28, .30, -.62), (s * .58, .62, -.76), (s * .50, 1.15, -.74)], .035)
        k.add(ball(.42, (s * 1.45, 2.38, 0), "joint"))
        k.plate(flip([(-.34, .26), (.36, .14), (.30, -.18), (-.34, -.24)], s), .12, (s * .52, 2.76, -.56), (s * .3, .75, -1), mat="p2", lip=.06, bolts=.026)
    k.plate([(-.17, .62), (.17, .62), (.26, .1), (0, -.70), (-.26, .1)], .20, (0, 2.12, -.98), f, mat="p2", lip=.0, groove=0, bolts=0)
    k.eye((0, 2.28, -1.06), f, .17)
    k.lamp(.05, .42, (0, 1.80, -1.08), f, bezel=.02)
    for i in range(3): k.plate(taper(1.02 - .10 * i, .94 - .10 * i, .34, .10), .16, (0, 1.36 - .37 * i, -.72 + .03 * i), (0, -.10, -1), mat="p1", trim="p2", trim_by=.03, lip=.06, bolts=.024)
    belly(k); P["Torso"] = k.parts
    k = Mech(); k.block((1.5, .62, 1.05), (0, -.02, .05), "dark", r=.12); k.drum((0, .30, .05), .46, .5, axis="y")
    for s in BOTH: k.drum((s * .68, -.15, 0), .34, .34); k.plate(taper(.62, .46, .92, .12, .20), .12, (s * .40, -.52, -.62), (s * .15, .18, -1), trim="p2", lip=.08, bolts=.030); k.plate(taper(.86, .66, 1.05, .14, .22), .13, (s * 1.02, -.42, .06), (s, .22, 0), trim="p2", lip=.08, bolts=.032); k.plate(taper(.58, .44, .80, .12), .12, (s * .38, -.40, .68), (0, .15, 1), trim="p2", lip=.08, bolts=.03)
    k.plate([(-.26, .30), (.26, .30), (.30, -.2), (0, -.80), (-.30, -.2)], .16, (0, -.10, -.72), f, mat="p2", lip=.07, bolts=.0); k.eye((0, .02, -.82), f, .12)
    P["Pelvis"] = k.parts
    k = Mech(); neck(k, .27); k.block((.74, .95, .86), (0, .58, -.02), "dark", r=.16, taper=.86)
    k.plate([(-.20, .52), (.20, .52), (.30, .22), (.26, -.30), (0, -.60), (-.26, -.30), (-.30, .22)], .16, (0, .52, -.50), (0, -.06, -1), mat="p2", lip=0, groove=0, bolts=0, bow=.35)
    k.lamp(.46, .075, (0, .66, -.605), f, bezel=.03); k.lamp(.05, .34, (0, .38, -.605), f, bezel=.02)
    for s in BOTH:
        k.plate(flip([(-.24, .42), (.26, .30), (.22, -.34), (-.10, -.56), (-.24, -.30)], s), .12, (s * .40, .52, -.18), (s, 0, -.32), trim="p2", trim_by=.03, lip=.06, bolts=.024)
        k.add(ball(.13, (s * .47, .52, .10), "steel", (.5, 1, 1)))
    k.add(lathe([(.50, 1.00), (.52, 1.05), (.52, 1.17), (.48, 1.20)], (0, 0, -.03), "p2"))
    for i in range(9):
        a = (i - 4) * .52; d = np.array((math.sin(a), 0, -math.cos(a))); tall = .95 if i == 4 else .62 - .05 * abs(i - 4)
        k.plate([(-.11, -tall / 2), (.11, -tall / 2), (.09, tall * .18), (0, tall / 2), (-.09, tall * .18)], .06, np.array((0, 1.14 + tall / 2, -.03)) + d * (.50 + tall * .12), d + V(0, -.22, 0), mat="p2", lip=0, groove=0, bolts=0, chamfer=.02)
        k.add(box((.045, tall * .42, .05), np.array((0, 1.20 + tall * .30, -.03)) + d * (.535 + tall * .10), "lamp", .008, face(d + V(0, -.22, 0))))
    P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .50, .62); beam(k, 1.95, .82, outer=True)
    for i in range(3): k.plate([(-.78 + .07 * i, .32), (.78 - .07 * i, .32), (.88 - .07 * i, -.12), (.50, -.46), (-.50, -.46), (-.88 + .07 * i, -.12)], .17, (.58 + .14 * i - .05 * i * i, .50 - .42 * i, 0), (1, .95 - .40 * i, 0), mat="p1", trim="p2", bow=.24, lip=.11, bolts=.040)
    for q in BOTH: k.block((.30, .30, .16), (.42, .28, q * .50), "p2", r=.05)
    k.plate([(-.46, -.30), (.46, -.30), (.34, .16), (0, .52), (-.34, .16)], .13, (.52, .92, 0), (1, .28, 0), mat="p2", lip=.08, bolts=.03); k.block((.42, .34, .5), (.34, .66, 0), "dark", r=.06)
    P["UpperArm"] = k.parts
    def fore(shield):
        k = Mech(); k.drum((0, 0, 0), .40, .66); beam(k, 1.90, .78, front=not shield)
        k.add(lathe([(.40, -1.82), (.44, -1.78), (.44, -1.58), (.40, -1.54)], mat="p2"))
        if shield:
            big = [(-.78, 1.75), (0, 2.02), (.78, 1.75), (1.02, .95), (.92, -.75), (0, -2.10), (-.92, -.75), (-1.02, .95)]
            k.plate(big, .16, (0, -1.05, -.86), f, trim="p2", trim_by=.09, bow=.16, lip=.16, groove=.024, bolts=.055, chamfer=.05, splits=(((-1.0, .55), (1.0, .55)), ((-.92, -.55), (.92, -.55))))
            k.plate([(-.44, .74), (.44, .74), (.60, .1), (0, -.92), (-.60, .1)], .12, (0, -.90, -.98), f, mat="p1", trim="p2", trim_by=.06, lip=.10, bolts=.035)
            k.eye((0, -.80, -1.06), f, .24)
            for s in BOTH: k.lamp(.06, .85, (s * .74, -1.0, -.86), (s * .22, 0, -1), bezel=.03); k.block((.16, .5, .5), (s * .22, -.9, -.55), "joint")
            for s in BOTH: k.block((.16, .3, .5), (s * .22, -1.5, -.55), "joint")
        else:
            k.plate(taper(.70, .52, .95, .14), .12, (.46, -.85, -.10), (1, 0, -.35), mat="p1", trim="p2", lip=.08)
            k.lamp(.05, .60, (0, -.95, -.475), f, bezel=.02)
        return k.parts
    P["ForeL"], P["ForeR"] = fore(True), fore(False)
    def hand(blade):
        k = Mech(); k.drum((0, -.05, 0), .24, .42); k.block((.60, .46, .50), (0, -.36, 0), "p1", r=.08); k.plate(cut_rect(.50, .38, .08), .08, (0, -.34, .26), (0, 0, 1), mat="p2", lip=.05, bolts=.024)
        for i in range(4): finger(k, ((i - 1.5) * .155, -.56, -.12), (0, -1, -.35), (.22, .20, .16), .068, curl=1.05)
        finger(k, (-.30, -.34, -.18), (-.25, -.6, -.9), (.20, .18), .07, curl=.5)
        if blade:
            d = np.array((0, -.75, -.66)); d /= np.linalg.norm(d); at = np.array((0, -.62, -.30)); m = np.stack([V(1, 0, 0), -d, np.cross(V(1, 0, 0), -d)], 1)
            k.add(rod(at - d * .55, at + d * .45, .085, .085, "joint", True), rod(at - d * .66, at - d * .52, .12, .12, "p2", True))
            k.add(box((.26, .20, .74), at + d * .50, "p2", .04, m), box((.18, .55, .44), at + d * .80, "p1", .05, m), box((.10, .60, .30), at + d * .86, "steel", .02, m))
        return k.parts
    P["HandL"], P["HandR"] = hand(False), hand(True)
    d = np.array((0, -.75, -.66)); d /= np.linalg.norm(d); m = np.stack([V(1, 0, 0), -d, np.cross(V(1, 0, 0), -d)], 1); at = np.array((0, -.62, -.30)) + d * 1.05
    k = Mech(); k.add(Solid(lambda Q: _blade(Q), (-.09, -3.3, -.30), (.09, .05, .30), "lamp", at, m)); P["Blade"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .62); beam(k, 2.10, .96); k.plate(taper(.80, .58, 1.10, .16, .2), .13, (.50, -.85, .0), (1, .05, 0), trim="p2", lip=.09); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .42, .70); beam(k, 2.05, .86, front=False)
    k.plate([(-.34, .62), (.34, .62), (.46, .25), (.34, -.62), (.16, -.80), (-.16, -.80), (-.34, -.62), (-.46, .25)], .18, (0, -1.12, -.42), (0, -.04, -1), trim="p2", bow=.30, lip=.10, splits=(((0, .62), (0, -.8)),)); k.lamp(.05, .5, (0, -1.0, -.53), f, bezel=.02)
    k.plate(taper(.62, .42, 1.1, .14), .13, (0, -.86, .44), (0, .06, 1), trim="p2", lip=.09); P["Shin"] = k.parts
    k = Mech(); wedge_foot(k, .45, .92, 1.25); P["Foot"] = k.parts
    P["Knee"] = knee_plate(kind); return P
def _blade(P):
    """Diamond section, narrowing to a point; hilt end at y = 0, tip downward."""
    t = np.clip(-P[..., 1] / 3.25, 0, 1); w = np.where(t < .84, .27 - .06 * t, .2196 * (1 - t) / .16)
    side_ = (np.abs(P[..., 0]) * 3.4 + np.abs(P[..., 2]) - w) * .28
    return np.maximum(side_, np.maximum(P[..., 1], -3.25 - P[..., 1])).astype(np.float32)

# -------------------------------------------------------------- CINDERMAW
def furnace():
    kind = "Cindermaw"; f = (0, 0, -1); P = {}
    k = Mech(); hull = deck(k, kind, 1.30)
    k.add(lathe([(1.28, -.62), (1.34, -.55), (1.34, .30), (1.20, .42)], (0, 1.42, -.55), "p1", "z"))
    k.add(ringed([(.86, 0), (1.18, 0), (1.18, .16), (1.10, .24), (.92, .24), (.86, .16)], (0, 1.42, -1.05), "p2", "z"))
    for i in range(16): a = i / 16 * 2 * PI; k.add(screw((math.cos(a) * 1.02, 1.42 + math.sin(a) * 1.02, -1.29), .052, f, "steel", True))
    k.add(lathe([(.88, 0), (.88, .05)], (0, 1.42, -1.03), "lamp", "z"))
    for i in range(7): x = (i - 3) * .25; h = 2 * math.sqrt(max(.02, .90 ** 2 - x * x)); k.block((.105, h, .20), (x, 1.42, -1.17), "joint", r=.03)
    for y in (-.42, .42): k.block((1.6, .11, .13), (0, 1.42 + y, -1.27), "joint", r=.03)
    for s in BOTH:
        k.plate(flip([(-.55, .42), (.45, .42), (.62, .12), (.52, -.50), (-.30, -.50), (-.55, -.16)], s), .22, (s * 1.36, 2.36, -.70), (s * .32, .22, -1), lip=.10, bolts=.045)
        k.plate(taper(1.35, 1.10, 1.75, .18), .18, (s * 1.62, 1.35, .05), (s, -.08, 0), lip=.10, splits=(((-.7, .2), (.7, .2)),), bolts=.045); k.vent(.72, .52, (s * 1.76, 1.62, .05), (s, -.08, 0), glow=True, slats=6)
        # Chimneys, clear of the walkway.
        k.add(lathe([(.30, 0), (.30, .9), (.36, .94), (.36, 1.12), (.29, 1.14)], (s * 2.02, 2.62, .62), "joint", turn=(.10, 0, s * -.13))); k.parts[-1].cut(lathe([(.23, .5), (.23, 1.4)], (s * 2.02, 2.62, .62), turn=(.10, 0, s * -.13)))
        k.add(torus(.31, .05, (s * 2.05, 2.86, .64), "p2", turn=(.10, 0, s * -.13))); k.add(lathe([(.44, -.25), (.44, .10), (.34, .22)], (s * 2.0, 2.55, .60), "p1", turn=(.1, 0, s * -.13)))
        k.cable([(s * .9, .15, -.6), (s * 1.42, .45, -.9), (s * 1.50, 1.1, -.85), (s * 1.45, 1.7, -.80)], .085); k.cable([(s * .7, .10, -.6), (s * 1.24, .28, -.92), (s * 1.42, .85, -.98)], .055, "copper")
        k.add(ball(.60, (s * 1.78, 2.45, 0), "joint"))
    k.hazard(2.3, .20, (0, 2.70, -.72), (0, .35, -1), stripes=11); k.plate(taper(1.5, 1.2, .44, .14), .2, (0, .28, -.92), (0, -.3, -1), mat="p2", lip=.07)
    P["Torso"] = k.parts
    k = Mech(); k.block((2.1, .70, 1.25), (0, -.02, .05), "dark", r=.14); k.drum((0, .32, .05), .66, .4, axis="y")
    for s in BOTH: k.drum((s * .95, -.05, 0), .46, .50); k.plate(taper(.95, .75, .80, .14), .16, (s * .62, -.36, -.74), (0, .15, -1), lip=.09); k.plate(taper(1.05, .85, .80, .16), .16, (s * 1.42, -.22, .02), (s, .12, 0), mat="p2", lip=.09); k.plate(taper(.8, .6, .7, .14), .14, (s * .5, -.3, .78), (0, .1, 1), lip=.08)
    k.hazard(1.0, .14, (0, .06, -.78), f, stripes=5); P["Pelvis"] = k.parts
    k = Mech(); k.add(rod((0, -.2, .45), (0, .2, .1), .42, .38, "joint")); k.block((1.25, .62, .95), (0, .32, 0), "dark", r=.12)
    k.plate(taper(1.05, 1.30, .46, .16), .16, (0, .60, -.30), (0, .80, -1), lip=.08); k.plate(taper(1.3, .9, .42, .10, .2), .18, (0, -.02, -.50), (0, -.25, -1), mat="p2", lip=0, bolts=0)
    k.block((1.02, .20, .08), (0, .30, -.50), "black", r=.02)
    for x, r in ((-.36, .13), (0, .175), (.36, .13)): k.eye((x, .33, -.53), f, r)
    for i in range(8): k.block((.075, .26, .12), ((i - 3.5) * .125, -.05, -.625), "steel", (0.1, 0, 0), .02)
    k.block((.95, .05, .05), (0, -.05, -.575), "lamp", r=.01)
    for s in BOTH: k.plate(taper(.7, .6, .6, .14), .13, (s * .66, .28, .0), (s, 0, -.1), lip=.07); k.add(rod((s * .52, .62, .1), (s * .62, 1.05, .25), .045, .03, "steel")); k.lamp(.16, .10, (s * .5, .72, -.36), (0, .1, -1))
    P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .62, .80); beam(k, 1.75, 1.02)
    k.plate([(-.80, .40), (.80, .40), (.92, .05), (.78, -.48), (-.78, -.48), (-.92, .05)], .24, (.62, .46, 0), (1, 1.0, 0), bow=.12, lip=.13, bolts=.055, mat="p1"); k.plate(taper(1.5, 1.2, .62, .2), .18, (.86, -.14, 0), (1, .1, 0), mat="p2", lip=.10, bolts=.045); k.hazard(1.25, .12, (.98, .12, 0), (1, .35, 0), stripes=7)
    P["UpperArm"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .52, .84); beam(k, 1.70, 1.0, back=""); k.add(lathe([(.60, -1.66), (.66, -1.58), (.66, -1.12), (.58, -1.02)], mat="p2")); k.add(torus(.68, .05, (0, -1.36, 0), "steel"))
    for s in BOTH: k.piston((s * .30, -.1, .56), (s * .34, -1.2, .56), .10); k.vent(.4, .32, (s * .56, -.75, -.1), (s, 0, 0), slats=4, glow=True)
    k.cable([(0, -.1, .55), (.1, -.5, .78), (0, -1.1, .66)], .07); P["ForeR"] = k.parts
    k = Mech(); k.add(lathe([(.50, .02), (.56, -.04), (.56, -.26), (.50, -.32)][::-1], mat="joint"))
    def drill(Q):
        y = -Q[..., 1]; t = np.clip((y - .28) / 1.67, 0, 1); a = np.arctan2(Q[..., 2], Q[..., 0]); r = np.hypot(Q[..., 0], Q[..., 2])
        ridge = np.abs(((a / (2 * PI) * 2 + y * 2.1) % 1.0) - .5) * 2
        return (np.maximum(np.maximum((r - (.56 * (1 - t) ** .85 + .03) * (.80 + .26 * ridge)) * .52, .24 - y), y - 1.95)).astype(np.float32)
    k.add(Solid(drill, (-.66, -1.98, -.66), (.66, -.2, .66), "chrome"))
    for i in range(9): a = i * 2.4; y = .42 + i * .15; r = .56 * (1 - (y - .28) / 1.67) ** .85 + .05; k.add(box((.12, .14, .10), (math.cos(a) * r, -y, math.sin(a) * r), "p3", .02, (0, -a, .3)))
    P["HandR"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .52, .84); beam(k, 1.70, 1.0, back="piston")
    for s in BOTH: k.add(lathe([(.10, -.68), (.27, -.60), (.27, .52), (.10, .62)], (s * .42 - .30, -.85, .72), "p3")); k.add(torus(.275, .03, (s * .42 - .30, -.55, .72), "steel"), torus(.275, .03, (s * .42 - .30, -1.15, .72), "steel")); k.cable([(s * .42 - .3, -1.5, .72), (s * .3, -1.75, .60), (s * .15, -1.72, .3)], .05)
    P["ForeL"] = k.parts
    k = Mech(); k.add(lathe([(.46, -.34), (.52, -.28), (.52, -.02), (.46, .04)], mat="p2"), lathe([(.30, -.95), (.34, -.9), (.40, -.36), (.30, -.3)], mat="joint"))
    sh = k.add(lathe([(.54, -1.30), (.54, -1.24), (.42, -.62), (.38, -.60)], mat="p1")); sh.cut(lathe([(.47, -1.5), (.47, -1.20), (.34, -.66)]))
    k.add(lathe([(.30, -.98), (.30, -.93)], mat="lamp"))
    for i in range(5): a = i / 5 * 2 * PI; k.add(rod((math.cos(a) * .24, -.7, math.sin(a) * .24), (math.cos(a) * .26, -1.18, math.sin(a) * .26), .055, .045, "copper")); k.block((.10, .40, .05), (math.cos(a + .6) * .50, -.98, math.sin(a + .6) * .50), "black", (0, -a - .6 + PI / 2, 0), .01)
    P["HandL"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .50, .80); beam(k, 1.45, 1.20); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .50, .84); beam(k, 1.45, 1.22, mat="p1"); k.hazard(.80, .12, (0, -1.18, -.68), f, stripes=5); P["Shin"] = k.parts
    k = Mech(); wedge_foot(k, .45, 1.42, 1.30, toes=3, heel=.68); P["Foot"] = k.parts
    P["Knee"] = knee_plate(kind, 1.12, 1.10, -.70); return P

# -------------------------------------------------------------- FROSTMANE
def arctic():
    kind = "Frostmane"; f = (0, 0, -1); P = {}
    k = Mech(); deck(k, kind, 1.15)
    for s in BOTH:
        k.plate(flip([(-.62, .40), (.55, .55), (.80, .25), (.66, -.42), (-.10, -.62), (-.62, -.34)], s), .24, (s * .78, 2.06, -.86), (s * .26, .16, -1), lip=.11, bolts=.045, splits=(((-.7, .02), (.8, .10)),))
        k.plate(flip([(-.40, .13), (.40, .13), (.34, -.13), (-.40, -.13)], s), .10, (s * .72, 2.40, -1.02), (s * .26, .16, -1), mat="p3", lip=0, bolts=.024)
        k.plate(taper(1.2, .95, 1.7, .18), .16, (s * 1.42, 1.45, .0), (s, -.06, 0), lip=.10, splits=(((-.6, .15), (.6, .15)),)); k.vent(.6, .40, (s * 1.52, 1.85, 0), (s, -.06, 0), glow=False)
        k.plate(taper(.62, .50, .92, .12), .14, (s * .82, 1.05, -.62), (s * .5, 0, -1), mat="p1", lip=.08); k.cable([(s * .3, .3, -.62), (s * .55, .7, -.80), (s * .42, 1.35, -.80)], .05)
        k.add(ball(.50, (s * 1.62, 2.45, 0), "joint"))
        # Missile racks high on the shoulders, tilted up.
        m = rot(.30, 0, 0); at = np.array((s * 2.02, 3.62, -.10))
        k.block((.40, .70, .5), (s * 1.95, 3.0, .02), "joint", (0, 0, s * .2), .05)
        k.add(box((1.22, .98, 1.55), at, "p1", .08, m)); k.add(box((1.28, .16, 1.30), at + m @ V(0, .44, .05), "p2", .04, m)); k.add(box((1.10, .84, .06), at + m @ V(0, 0, -.79), "black", .02, m))
        for i in range(3):
            for j in range(3):
                q = at + m @ V((i - 1) * .345, (j - 1) * .275, -.80); k.add(tube(.142, .105, .16, q + m @ V(0, 0, .02), "steel", "z", turn=(.30, 0, 0))); k.add(lathe([(.090, -.06), (.085, .02), (.0, .14)], q + m @ V(0, 0, .0), "p3", turn=m @ rot(-PI / 2, 0, 0)))
        k.plate(cut_rect(1.2, .66, .12), .08, at + m @ V(s * .63, .0, .05), m @ V(s, 0, 0), m @ V(0, 1, 0), mat="p1", lip=.07, bolts=.030); k.stencil("44", .34, at + m @ V(s * .675, 0, .05), m @ V(s, 0, 0), m @ V(0, 1, 0), mat="p3"); k.lamp(.8, .05, at + m @ V(0, -.42, -.80), m @ V(0, 0, -1), m @ V(0, 1, 0), bezel=.02)
    k.add(ringed([(.24, 0), (.42, 0), (.42, .12), (.36, .18), (.24, .18)], (0, 1.72, -1.02), "p2", "z")); k.eye((0, 1.72, -1.12), f, .23)
    for i in range(3): k.plate(taper(1.05 - .08 * i, .98 - .08 * i, .30, .08), .15, (0, 1.12 - .33 * i, -.76), (0, -.1, -1), mat="p2" if i % 2 else "p1", lip=.06, bolts=.024)
    k.plate(taper(1.3, 1.6, .34, .12), .16, (0, 2.78, -.60), (0, .8, -1), mat="p2", lip=.06); belly(k, 1.12, -.66); P["Torso"] = k.parts
    k = Mech(); k.block((1.8, .66, 1.12), (0, -.02, .05), "dark", r=.12); k.drum((0, .32, .05), .54, .45, axis="y")
    for s in BOTH: k.drum((s * .80, -.15, 0), .40, .42); k.plate(taper(.80, .62, .82, .14, .2), .14, (s * .50, -.40, -.68), (0, .15, -1), lip=.09); k.plate(taper(1.0, .8, .95, .16, .2), .14, (s * 1.24, -.32, .02), (s, .15, 0), lip=.09); k.plate(taper(.7, .55, .7, .12), .13, (s * .46, -.32, .72), (0, .1, 1), lip=.08)
    k.plate(taper(.5, .3, .8, .1), .14, (0, -.28, -.76), f, mat="p3", lip=.06, bolts=.026); P["Pelvis"] = k.parts
    # Head: a lion's outline made of radiator fins round a long armoured snout.
    k = Mech(); neck(k, .32); k.block((.80, .80, 1.0), (0, .48, -.05), "dark", r=.16)
    k.plate([(-.34, .30), (.34, .30), (.40, .02), (.22, -.30), (-.22, -.30), (-.40, .02)], .16, (0, .82, -.38), (0, 1, -.75), lip=.07, bolts=.026)
    k.add(side([(-.35, .66), (-1.02, .44), (-1.10, .26), (-1.02, .10), (-.35, .06)], .25, mat="p1", r=.05)); k.add(side([(-.35, .06), (-.98, .06), (-.92, -.08), (-.35, -.16)], .21, mat="p2", r=.03)); k.block((.36, .035, .56), (0, .075, -.74), "lamp", r=.01); k.vent(.26, .14, (0, .36, -1.09), (0, .15, -1), slats=3)
    for s in BOTH:
        m = face((s * .38, .10, -1)); k.add(box((.34, .085, .10), (s * .34, .56, -.56), "lamp", .02, m @ rot(0, 0, s * .28))); k.add(box((.46, .12, .18), (s * .35, .67, -.55), "p1", .03, m @ rot(0, 0, s * .28)))
        k.plate(taper(.6, .45, .5, .1), .10, (s * .43, .36, -.12), (s, 0, -.2), lip=.06, bolts=.024)
    for ring, (n, r0, r1, z, w, t) in enumerate(((13, .50, 1.30, .10, .27, .10), (11, .48, 1.00, -.16, .22, .08))):
        for i in range(n):
            a = (i - (n - 1) / 2) * (PI * 1.56 / (n - 1)); d = np.array((math.sin(a), math.cos(a), 0)); L = r1 - r0; mid = np.array((0, .45, z)) + d * (r0 + L / 2) + V(0, 0, .20 * (1 - ring))
            out = V(0, 0, -1) + d * .32; k.plate([(-w * .42, -L / 2), (w * .42, -L / 2), (w * .5, L * .22), (w * .2, L / 2), (-w * .2, L / 2), (-w * .5, L * .22)], t, mid, out, d, mat="p1" if (i + ring) % 2 == 0 else "p2", lip=0, groove=0, bolts=0, chamfer=.02)
            if ring == 0: k.add(box((.04, L * .55, .05), mid + V(0, 0, -.045) + d * .04, "lamp", .008, face(out, d)))
    P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .52, .70); beam(k, 1.80, .92)
    k.plate([(-.74, .36), (.74, .36), (.84, .0), (.60, -.46), (-.60, -.46), (-.84, .0)], .20, (.58, .34, 0), (1, .8, 0), bow=.18, lip=.12, bolts=.045); k.plate(taper(1.2, .9, .5, .16), .14, (.72, -.22, 0), (1, .05, 0), mat="p3", lip=.08); P["UpperArm"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .44, .74); beam(k, 1.80, .90); k.add(lathe([(.42, -1.75), (.48, -1.68), (.48, -1.46), (.42, -1.40)], mat="p2")); k.plate(taper(.8, .6, 1.0, .14), .12, (.50, -.80, 0), (1, 0, 0), mat="p1", lip=.08); P["ForeL"] = k.parts
    k = Mech(); k.drum((0, -.05, 0), .30, .52); k.block((.80, .50, .60), (0, -.38, 0), "p1", r=.09); k.plate(cut_rect(.64, .40, .08), .08, (0, -.36, .31), (0, 0, 1), mat="p2", lip=.05, bolts=.028)
    for i in range(3): finger(k, ((i - 1) * .27, -.62, -.10), (0, -1, -.30), (.30, .28, .30), .105, curl=.55, tip="chrome")
    finger(k, (-.40, -.40, -.18), (-.4, -.6, -.8), (.26, .28), .10, curl=.4, tip="chrome"); P["HandL"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .44, .74); beam(k, 1.80, .98, back=""); k.add(lathe([(.58, -1.78), (.62, -1.70), (.62, -.95), (.54, -.85)], mat="p1"))
    for i in range(3): k.add(torus(.64, .045, (0, -1.06 - i * .24, 0), "lamp" if i == 1 else "p2"))
    for s in BOTH: k.add(lathe([(.08, -.55), (.19, -.48), (.19, .42), (.08, .50)], (s * .27, -.55, .58), "p3")); k.cable([(s * .27, -1.05, .58), (s * .35, -1.3, .70), (s * .3, -1.6, .55)], .05)
    P["ForeR"] = k.parts
    k = Mech(); k.add(lathe([(.50, -.30), (.56, -.22), (.56, .02), (.48, .08)], mat="p2")); b = k.add(lathe([(.34, -1.72), (.40, -1.66), (.40, -1.40), (.31, -1.32), (.31, -.60), (.42, -.50), (.42, -.28)], mat="joint")); b.cut(lathe([(.25, -1.9), (.25, -1.2)])); k.add(lathe([(.25, -1.34), (.25, -1.28)], mat="lamp"))
    for i in range(4): k.add(torus(.335, .050, (0, -.70 - i * .16, 0), "copper"))
    for i in range(3): a = i / 3 * 2 * PI + .5; q = V(math.cos(a), 0, math.sin(a)); k.plate(taper(.24, .16, 1.15, .06), .09, q * .47 + V(0, -.92, 0), q, mat="p1", lip=.0, groove=0, bolts=.022); k.lamp(.04, .7, q * .53 + V(0, -.92, 0), q, bezel=.015)
    P["HandR"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .44, .72); beam(k, 2.0, 1.08); k.plate(taper(.6, .5, .30, .08), .09, (0, -.55, -.62), f, mat="p3", lip=.0, groove=0, bolts=.024); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .46, .78); beam(k, 2.0, 1.0, front=False); k.plate([(-.44, .70), (.44, .70), (.56, .30), (.50, -.70), (-.50, -.70), (-.56, .30)], .22, (0, -1.15, -.46), (0, -.05, -1), bow=.16, lip=.11, bolts=.042, splits=(((-.5, -.2), (.5, -.2)),)); k.plate(taper(.7, .55, 1.05, .14), .14, (0, -.95, .50), (0, .05, 1), mat="p2", lip=.09); P["Shin"] = k.parts
    k = Mech(); wedge_foot(k, .45, 1.22, 1.45, toes=3, heel=.55); P["Foot"] = k.parts
    P["Knee"] = knee_plate(kind, 1.02, 1.16, -.62); return P

# --------------------------------------------------------------- ROOTKING
def forester():
    kind = "Rootking"; f = (0, 0, -1); P = {}
    k = Mech(); deck(k, kind, .95)
    k.plate(taper(1.25, .95, 1.25, .18), .20, (0, 1.95, -.82), (0, .06, -1), lip=.11, bolts=.045, splits=(((-.7, -.15), (.7, -.15)),)); k.vent(.80, .44, (0, 1.62, -.94), (0, .06, -1), slats=6, glow=True)
    for s in BOTH:
        k.plate(flip([(-.24, .62), (.22, .50), (.28, -.45), (-.10, -.66), (-.24, -.5)], s), .16, (s * .88, 2.05, -.66), (s * .9, .05, -1), lip=.08, bolts=.034); k.add(rod((s * .72, .55, -.95), (s * .80, 2.70, -1.05), .070, .070, "p3", True)); k.add(rod((s * .80, 2.70, -1.05), (s * 1.05, 2.95, -.2), .070, .070, "p3", True))
        k.plate(taper(1.05, .80, 1.6, .16), .15, (s * 1.20, 1.45, .0), (s, 0, 0), lip=.09, splits=(((-.6, .1), (.6, .1)),)); k.vent(.5, .5, (s * 1.29, 1.05, 0), (s, 0, 0), slats=6); k.add(ball(.42, (s * 1.36, 2.52, 0), "joint")); k.eye((s * .46, 2.42, -.94), f, .13)
        k.add(lathe([(.11, 0), (.11, .95), (.14, 1.0), (.14, 1.15), (.10, 1.16)], (s * 1.62, 2.75, .62), "joint", turn=(-.12, 0, s * -.12)))
        k.cable([(s * .35, .1, -.6), (s * .62, .55, -.85), (s * .45, 1.15, -.88)], .055); k.piston((s * .55, .05, -.55), (s * .50, 1.05, -.78), .075)
    for y in (.75, 1.10): k.add(rod((-.76, y, -.98), (.76, y, -.98), .055, .055, "p3", True))
    k.hazard(1.1, .16, (0, 2.62, -.90), (0, .3, -1), stripes=6); k.add(lathe([(.22, -.55), (.22, .55)], (0, .62, -.72), "joint", "x")); k.add(torus(.24, .04, (-.2, .62, -.72), "steel", "x"), torus(.24, .04, (.2, .62, -.72), "steel", "x")); belly(k, .92, -.60); P["Torso"] = k.parts
    k = Mech(); k.block((1.35, .72, .95), (0, .0, .05), "dark", r=.10); k.drum((0, .42, .05), .42, .62, axis="y")
    for s in BOTH: k.drum((s * .62, -.15, 0), .36, .34); k.plate(taper(.62, .45, .85, .12, .2), .13, (s * .36, -.36, -.56), (0, .12, -1), lip=.08); k.plate(taper(.9, .65, .95, .16), .13, (s * .94, -.30, .02), (s, .12, 0), lip=.08); k.plate(taper(.55, .45, .62, .1), .12, (s * .34, -.25, .60), (0, .1, 1), lip=.07)
    P["Pelvis"] = k.parts
    # Head: a narrow mask with four lamps under a crown of steel branches.
    k = Mech(); neck(k, .25); k.block((.62, 1.05, .72), (0, .55, 0), "dark", r=.12); k.plate([(-.26, .56), (.26, .56), (.36, .25), (.20, -.50), (0, -.72), (-.20, -.50), (-.36, .25)], .16, (0, .55, -.42), (0, -.05, -1), bow=.4, lip=.08, bolts=.028)
    for s in BOTH:
        for y, r in ((.74, .105), (.46, .075)): k.eye((s * .175, y, -.525), (s * .22, 0, -1), r)
        k.plate(taper(.5, .4, .85, .12), .10, (s * .36, .55, -.02), (s, 0, -.15), lip=.07, bolts=.026)
        main = [(s * .24, 1.02, .02), (s * .62, 1.42, .10), (s * 1.00, 1.70, .02), (s * 1.24, 2.22, -.14)]
        for i, (a, b) in enumerate(zip(main[:-1], main[1:])):
            a, b = np.array(a), np.array(b); k.add(rod(a, b, .105 - .02 * i, .09 - .02 * i, "p3", True), ball(.13 - .02 * i, b, "joint")); q = b + V(s * (-.10 + .12 * i), .52 - .07 * i, -.42); k.add(rod(b, q, .06 - .008 * i, .045, "p3", True)); k.lamp(.12, .16, q + V(0, .03, -.03), (0, 0, -1)); k.add(rod(a + (b - a) * .5, a + (b - a) * .5 + V(s * .10, -.05, -.40), .045, .02, "steel"))
        k.cable([(s * .2, .95, .2), (s * .5, 1.30, .28), (s * .92, 1.60, .16)], .03)
    k.block((.70, .16, .62), (0, 1.05, .02), "p2", r=.04); k.vent(.20, .30, (0, .10, -.50), (0, -.1, -1), slats=5); P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .46, .58); beam(k, 2.25, .70, back=""); k.piston((.0, -.15, .52), (0, -2.05, .46), .11); k.plate([(-.55, .30), (.55, .30), (.62, .0), (.42, -.42), (-.42, -.42), (-.62, .0)], .16, (.48, .30, 0), (1, .75, 0), bow=.22, lip=.10, bolts=.038); k.hazard(.8, .10, (.60, -.06, 0), (1, .5, 0), stripes=5); P["UpperArm"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .62); beam(k, 2.25, .68, mat="p1", back=""); k.piston((0, .2, .50), (0, -1.6, .42), .10); k.add(lathe([(.34, -2.18), (.40, -2.12), (.40, -1.90), (.34, -1.84)], mat="p3"), lathe([(.24, -.5), (.27, -.45), (.27, .45), (.24, .5)], (-.40 + .0, -1.0, .18), "p2")); P["ForeR"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .62); beam(k, 2.25, .68, mat="p1", back=""); k.piston((0, .2, .50), (0, -1.6, .42), .10); w = k.add(lathe([(.42, -.30), (.42, -.24), (.26, -.22), (.26, .22), (.42, .24), (.42, .30)], (.0, -1.25, .52), "p3", "x")); 
    for i in range(5): k.add(torus(.31, .035, ((i - 2) * .08, -1.25, .52), "steel", "x"))
    k.cable([(0, -1.6, .55), (0, -1.95, .35), (0, -2.25, .05)], .045, "steel"); P["ForeL"] = k.parts
    k = Mech(); k.drum((0, -.02, 0), .26, .50); k.block((.28, .60, .34), (.24, -.34, 0), "p3", r=.05); k.block((.20, .95, .30), (.21, -.70, 0), "p1", r=.05); gd = k.add(ringed([(1.05, -.11), (1.16, -.11), (1.16, .11), (1.05, .11)], (0, -1.05, 0), "p1", "x")); gd.cut(box((2, 3, 3), (0, -2.35, -.9), turn=(.5, 0, 0))); k.drum((0, -1.05, 0), .22, .34, cap="steel"); k.piston((.30, -.1, .30), (.24, -.85, .28), .05); P["HandR"] = k.parts
    def saw(Q):
        y, z = Q[..., 1], Q[..., 2]; r = np.hypot(y, z); a = np.arctan2(z, y); tooth = ((a / (2 * PI) * 26) % 1.0)
        d = np.maximum((r - (.96 + .10 * tooth)) * .75, np.abs(Q[..., 0]) - .035 - .02 * np.clip((r - .8) * 4, 0, 1))
        holes = np.hypot(r - .58, 0) ; b = (a + PI / 5) % (2 * PI / 5) - PI / 5
        return np.maximum(d, .13 - np.hypot(r * np.cos(b) - .56, r * np.sin(b))).astype(np.float32)
    k = Mech(); k.add(Solid(saw, (-.07, -1.08, -1.08), (.07, 1.08, 1.08), "chrome"), lathe([(.30, -.07), (.30, .07)], mat="p2", axis="x")); P["Saw"] = k.parts
    k = Mech(); k.drum((0, -.02, 0), .26, .46); k.add(lathe([(.30, -.62), (.38, -.56), (.38, -.30), (.26, -.20)], mat="p3")); k.eye((0, -.42, -.38), f, .08)
    for i in range(4):
        a = i / 4 * 2 * PI + PI / 4; q = V(math.cos(a), 0, math.sin(a)); m = np.stack([np.cross(V(0, 1, 0), q), V(0, 1, 0), q], 1)
        k.add(side([(.22, -.50), (.42, -.42), (.80, -.86), (.72, -1.30), (.34, -1.62), (.28, -1.56), (.56, -1.22), (.60, -.92), (.34, -.62)], .10, (0, 0, 0), "p1" if i % 2 else "p2", .02, m)); k.piston(q * .24 + V(0, -.30, 0), q * .60 + V(0, -.80, 0), .045); k.add(rod(q * .50 + V(0, -1.42, 0), q * .28 + V(0, -1.68, 0), .07, .02, "steel"))
    P["HandL"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .58); beam(k, 2.55, .78, back=""); k.piston((0, -.2, .50), (0, -2.3, .46), .12); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .64); beam(k, 2.55, .72, back=""); k.piston((0, -.3, .48), (0, -2.35, .30), .11); k.add(rod((-.30, -.8, -.52), (-.24, -2.1, -.46), .05, .05, "p3", True), rod((.30, -.8, -.52), (.24, -2.1, -.46), .05, .05, "p3", True)); P["Shin"] = k.parts
    k = Mech(); wedge_foot(k, .40, .92, 1.15, toes=2, heel=.40)
    for s in BOTH: k.add(side([(-.55, -.38), (-.60, -.18), (-1.15, -.22), (-1.42, -.38)], .07, (s * .22, 0, 0), "steel", .015)); k.add(side([(.30, -.38), (.36, -.18), (.72, -.24), (.92, -.38)], .07, (s * .14, 0, 0), "steel", .015))
    P["Foot"] = k.parts; P["Knee"] = knee_plate(kind, .86, 1.12, -.54); return P

# -------------------------------------------------------------- DRIFTHORN
def charger():
    kind = "Drifthorn"; f = (0, 0, -1); P = {}; ahead = V(0, .67, -.74)
    k = Mech(); deck(k, kind, .95)
    k.add(side([(-.55, 2.95), (-1.05, 2.45), (-1.12, 1.85), (-.70, 1.05), (-.45, .95), (-.45, 2.95)], .42, mat="p1", r=.05)); k.lamp(.34, .10, (0, 2.20, -1.11), (0, .10, -1)); k.vent(.46, .52, (0, 1.42, -.99), (0, -.55, -1), slats=6, glow=True)
    for s in BOTH:
        k.plate(flip([(-.30, .60), (.40, .42), (.50, -.05), (.10, -.72), (-.24, -.62)], s), .16, (s * .72, 1.98, -.70), (s * .75, .10, -1), lip=.09, bolts=.036)
        for i in range(4): k.block((.12, .11, 1.05), (s * (.98 - .06 * i), .40 + i * .23, -.20), "p2", (0, s * .25, 0), .03)
        k.plate(taper(.95, .7, 1.0, .16), .14, (s * 1.18, 1.95, .02), (s, 0, 0), lip=.08); k.add(ball(.40, (s * 1.30, 2.28, -.1), "joint")); k.cable([(s * .3, .1, -.55), (s * .55, .5, -.75), (s * .4, 1.1, -.78)], .05)
        # Shoulder cannons: they look straight ahead once the body leans.
        at = np.array((s * 1.98, 3.12, .12)); m = face(ahead, (0, .74, .67)); k.block((.30, .62, .42), (s * 1.78, 2.72, .05), "joint", (0, 0, s * .35), .05); k.add(box((.62, .52, 1.10), at, "p1", .07, m), box((.50, .16, .8), at + m @ V(0, .30, -.05), "p2", .03, m))
        for q in BOTH:
            a = at + m @ V(q * .15, .0, .50); b = a + ahead * .95; k.add(rod(a, b, .085, .080, "joint", True)); k.add(tube(.125, .070, .24, b - ahead * .05, "steel", turn=m @ rot(0, PI, 0))); k.add(torus(.10, .02, a + ahead * .45, "steel", turn=m @ rot(PI / 2, 0, 0)))
        k.stencil("12", .26, at + m @ V(s * .318, 0, -.05), m @ V(s, 0, 0), m @ V(0, 1, 0))
        k.lamp(.05, .30, at + m @ V(s * .315, 0, -.42), m @ V(s, 0, 0), m @ V(0, 1, 0), bezel=.02)
    k.plate(taper(1.0, 1.3, .36, .12), .16, (0, 2.92, -.42), (0, 1, -.6), mat="p2", lip=.06); belly(k, .88, -.58, "p2"); P["Torso"] = k.parts
    k = Mech(); k.block((1.25, .60, 1.0), (0, 0, .05), "dark", r=.12); k.drum((0, .28, .05), .42, .4, axis="y")
    for s in BOTH: k.drum((s * .58, -.1, 0), .36, .34); k.plate(taper(1.0, .66, .85, .18, .24), .13, (s * .90, -.18, .05), (s, .15, 0), lip=.08); k.plate(taper(.5, .4, .7, .1), .12, (s * .32, -.32, -.58), (0, .1, -1), lip=.07)
    k.plate(taper(.8, .5, .6, .14), .14, (0, .05, .62), (0, .3, 1), mat="p1", lip=.08); k.add(rod((0, .1, .6), (0, .35, 1.25), .13, .08, "joint")); k.add(rod((0, .35, 1.25), (0, .30, 1.85), .09, .03, "p2")); k.lamp(.10, .06, (0, .40, 1.62), (0, 1, 0), (0, 0, 1)); P["Pelvis"] = k.parts
    # Head: a ram with a wedge face and two swept steel horns.
    k = Mech(); neck(k, .30); k.block((.72, .66, .95), (0, .38, -.05), "dark", r=.14)
    k.add(side([(.10, .82), (-.50, .80), (-1.22, .34), (-1.30, .08), (-1.14, -.10), (-.55, .0), (.10, .10)], .27, mat="p1", r=.05)); k.plate([(-.24, .52), (.24, .52), (.30, .1), (.16, -.48), (-.16, -.48), (-.30, .1)], .12, (0, .66, -.80), (0, 1, -.62), (0, .62, 1), mat="p2", lip=.06, bolts=.030); k.block((.44, .05, .44), (0, .045, -1.0), "lamp", (.1, 0, 0), .01)
    k.add(side([(-.40, .0), (-1.10, -.06), (-1.0, -.24), (-.40, -.22)], .20, mat="p2", r=.03))
    for s in BOTH:
        k.add(box((.10, .10, .34), (s * .285, .50, -.72), "lamp", .02, (.42, s * .12, 0))); k.add(box((.13, .10, .46), (s * .29, .60, -.70), "p2", .02, (.42, s * .12, 0))); k.vent(.16, .12, (s * .275, .16, -1.05), (s, 0, -.2), slats=2); k.drum((s * .44, .62, -.10), .20, .16, "joint")
        pts = [(s * .48, .64, -.10), (s * 1.05, .72, .02), (s * 1.55, .84, -.30), (s * 1.62, 1.02, -.92), (s * 1.34, 1.22, -1.55)]
        for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])): k.add(rod(a, b, .20 - .045 * i, .165 - .046 * i, "p2" if i == 0 else "chrome")); 
        for i in range(3): q = np.array(pts[0]) + (np.array(pts[1]) - np.array(pts[0])) * (.25 + .27 * i); k.add(torus(.205, .03, q, "p1" if i % 2 else "steel", "x"))
        k.lamp(.05, .22, (s * 1.02, .735, -.165), (0, 0, -1), (s, 0, 0), bezel=.015)
    P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .42, .56); beam(k, 1.65, .66); k.plate([(-.52, .34), (.46, .34), (.62, .05), (.36, -.44), (-.40, -.44), (-.60, .0)], .15, (.44, .24, 0), (1, .7, 0), bow=.25, lip=.09, bolts=.036); P["UpperArm"] = k.parts
    for tag in "R":
        k = Mech(); k.drum((0, 0, 0), .36, .60); beam(k, 1.75, .70); k.plate([(-.40, .72), (.40, .72), (.46, .1), (.24, -.60), (-.24, -.60), (-.46, .1)], .15, (0, -.98, -.44), f, mat="p1", trim="p2", bow=.2, lip=.09); k.add(side([(.30, -.30), (.95, -.02), (.40, -.75)], .06, (0, 0, .10), "chrome", .015)); P["Fore" + tag] = k.parts
        k = Mech(); k.drum((0, -.05, 0), .24, .46); k.block((.68, .46, .56), (0, -.36, 0), "p2", r=.08); k.plate(cut_rect(.74, .34, .08), .20, (0, -.66, -.30), (0, -.6, -1), mat="p1", lip=.0, bolts=.03)
        for i in range(3): k.add(rod(((i - 1) * .24, -.72, -.36), ((i - 1) * .24, -.90, -.56), .10, .02, "chrome")); finger(k, ((i - 1) * .22, -.58, .02), (0, -1, -.25), (.20, .18), .08, curl=.9)
        P["Hand" + tag] = k.parts
    k = Mech(); k.drum((0, 0, 0), .42, .56); beam(k, 1.75, .86); k.plate(taper(1.0, .55, 1.1, .2, .16), .13, (.44, -.62, .02), (1, .04, 0), lip=.09); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .36, .60); beam(k, 1.75, .66); k.add(side([(.20, -.1), (.62, -.45), (.40, -1.3), (.20, -1.4)], .16, mat="p2", r=.04)); P["Shin"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .28, .50); k.add(rod((0, 0, 0), (0, -.80, -.42), .20, .16, "dark")); k.plate(taper(.44, .34, .72, .08), .13, (0, -.38, -.40), (0, .48, -1), mat="p1", lip=.07, bolts=.028); k.piston((0, -.05, .30), (0, -.78, -.10), .085)
    for s in BOTH: k.piston((s * .24, .02, .10), (s * .18, -.74, -.30), .055)
    k.drum((0, -.80, -.42), .19, .56); k.add(box((.80, .09, 1.06), (0, -.975, -.62), "rubber", .03)); k.plate(taper(.5, .7, .56, .1), .10, (0, -.80, -.72), (0, 1, -.5), (0, 0, 1), mat="p1", lip=.06, bolts=.026)
    for s in BOTH: k.add(side([(-.45, -.98), (-.50, -.72), (-.90, -.76), (-1.32, -.98)], .16, (s * .20, 0, 0), "p2", .03)); k.add(rod((s * .20, -.90, -1.15), (s * .21, -.97, -1.42), .07, .02, "chrome"))
    k.add(side([(-.20, -.98), (-.20, -.80), (.10, -.84), (.28, -.98)], .13, mat="p2", r=.03)); P["Foot"] = k.parts
    P["Knee"] = knee_plate(kind, .82, 1.02, -.54); return P

# --------------------------------------------------------------- REEFBACK
def salvager():
    kind = "Reefback"; f = (0, 0, -1); P = {}
    # The torso lies flat: +Y is ahead, +Z is up.
    k = Mech(); deck(k, kind, 1.05)
    for s in BOTH:
        for i, (y, h) in enumerate(((.42, .92), (1.42, .96), (2.40, .92))): k.plate(cut_rect(.98, h, .16), .18, (s * 1.80, y, .56 - .03 * abs(i - 1)), (s * .85, 0, 1), lip=.10, bolts=.042, bow=.10)
        k.add(lathe([(.10, -1.35), (.30, -1.22), (.34, -1.05), (.34, 1.05), (.30, 1.22), (.10, 1.35)], (s * 1.86, 1.45, -.18), "p3")); 
        for y in (-.75, 0, .75): k.add(torus(.345, .035, (s * 1.86, 1.45 + y, -.18), "steel")); 
        k.stencil("SALVAGE"[:3], .20, (s * 2.21, 1.45, -.18), (s, 0, 0), (0, 0, 1)); k.add(ball(.42, (s * 1.42, 2.75, -.25), "joint")); k.block((.6, .5, .5), (s * 1.15, 2.72, -.2), "dark")
        k.plate(flip([(-.46, .30), (.30, .30), (.52, -.10), (.40, -.34), (-.46, -.34)], s), .18, (s * .95, 3.10, .30), (s * .25, 1, .55), (0, 0, 1), lip=.09, bolts=.04); k.lamp(.30, .12, (s * .95, 3.24, .14), (s * .2, 1, .1), (0, 0, 1))
        k.cable([(s * 1.2, 2.6, -.5), (s * 1.0, 1.6, -.75), (s * .8, .4, -.6)], .07)
    k.hazard(1.5, .16, (0, 3.12, .36), (0, 1, .5), (0, 0, 1), stripes=8); k.block((1.9, 2.4, .5), (0, 1.4, -.72), "joint", r=.12)
    for y in (.6, 1.3, 2.0): k.block((2.1, .12, .56), (0, y, -.74), "p2", r=.03)
    # A mast with a lamp and a coil of net on the stern.
    k.add(rod((1.12, .12, .95), (1.16, -.10, 2.35), .045, .03, "steel")); k.add(ball(.09, (1.16, -.10, 2.40), "lamp")); k.add(rod((-1.12, .12, .95), (-1.12, .0, 1.75), .035, .03, "steel")); k.add(torus(.18, .03, (-1.12, .0, 1.80), "p3", "y")); P["Torso"] = k.parts
    # Chassis: beams that carry six legs, and two ducted propellers astern.
    k = Mech(); k.block((1.5, .9, 1.3), (0, .05, .30), "dark", r=.14)
    for s in BOTH:
        k.block((.34, .42, 3.4), (s * 1.38, -.12, -.88), "p2", r=.07); k.block((.10, .16, 3.0), (s * 1.57, -.12, -.88), "joint", r=.03)
        for z in (-2.05, -.75, .35): k.drum((s * 1.62, 0, z), .34, .34, axis="z")
        k.add(ringed([(.52, 0), (.66, 0), (.66, .50), (.60, .58), (.52, .58)], (s * .74, .25, 1.55), "p1", "z")); k.add(ball(.17, (s * .74, .25, 1.25), "p3", (1, 1, 1.5))); k.add(rod((s * .74, -.28, 1.25), (s * .74, .78, 1.25), .04, .04, "steel"))
        for i in range(4): a = i * PI / 2 + .4; k.add(box((.20, .46, .035), (s * .74 + math.cos(a) * .30, .25 + math.sin(a) * .30, 1.24), "brass", .01, rot(0, 0, a - PI / 2) @ rot(0, .6, 0)))
        k.plate(taper(1.2, .9, .7, .14), .14, (s * .72, .72, .92), (0, 1, .35), (0, 0, -1), lip=.08)
    P["Pelvis"] = k.parts
    k = Mech(); k.add(rod((0, -.30, .15), (0, .1, .0), .34, .30, "joint")); k.block((1.30, .50, .85), (0, .20, .0), "dark", r=.12); k.plate(taper(1.05, 1.38, .60, .16), .16, (0, .46, -.14), (0, 1, -.42), (0, 0, 1), lip=.09, bolts=.036); k.add(box((1.05, .15, .10), (0, .22, -.46), "black", .02)); k.add(box((.96, .070, .10), (0, .23, -.485), "lamp", .01)); k.plate(taper(1.25, .95, .26, .08), .12, (0, .02, -.42), (0, -.35, -1), mat="p2", lip=0, bolts=.030)
    for s in BOTH:
        k.add(rod((s * .46, .45, .05), (s * .58, .98, -.12), .075, .06, "joint")); k.eye((s * .59, 1.06, -.20), (s * .15, .05, -1), .165, "p3"); k.add(ball(.19, (s * .59, 1.06, -.04), "p1"))
        for i in range(2): finger(k, (s * (.30 + .26 * i), -.02, -.42), (s * (.25 - .5 * i), -.55, -1), (.26, .24, .18), .06, mat="p2", curl=.35)
        k.add(rod((s * .62, .35, .2), (s * 1.05, .95, .75), .018, .010, "steel"))
    P["Head"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .42, .60); beam(k, 1.25, .78); k.plate(taper(.95, .75, .62, .16), .16, (.46, .02, 0), (1, .35, 0), bow=.2, lip=.09); P["UpperArm"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .70); beam(k, 1.35, .84); k.hazard(.6, .12, (0, -1.0, -.49), f, stripes=4); P["ForeR"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .40, .70); beam(k, 1.35, .84, back=""); 
    for s in BOTH: k.add(lathe([(.08, -.5), (.2, -.42), (.2, .42), (.08, .5)], (s * .24, -.62, .56), "p2"))
    P["ForeL"] = k.parts
    # The claw: a fixed jaw here, the moving one is its own part.
    hook = [(-.12, -.10), (-.58, -.28), (-.88, -.78), (-.82, -1.40), (-.42, -1.98), (-.06, -2.18), (-.20, -1.80), (-.40, -1.42), (-.42, -1.02), (-.26, -.74), (.02, -.62)]
    k = Mech(); k.drum((0, -.05, 0), .36, .62); k.block((.80, .52, .62), (0, -.36, 0), "p2", r=.10); k.plate(hook, .46, (0, -.10, 0), f, mat="p1", lip=.09, bolts=0, chamfer=.06); k.plate(grown(hook, -.10), .54, (0, -.10, 0), f, mat="p1", lip=0, groove=0, bolts=0, chamfer=.05)
    for i in range(5): p = [(-.24, -.86), (-.38, -1.16), (-.40, -1.44), (-.28, -1.74), (-.10, -2.06)][i]; k.add(box((.20, .16, .30), (p[0] + .02, p[1] - .06, 0), "chrome", .02, (0, 0, .75 - .1 * i)))
    k.piston((-.38, .02, .36), (-.62, -.86, .30), .08); P["HandR"] = k.parts
    jaw = [(x * -.92, y + .25) for x, y in hook][::-1]
    k = Mech(); k.drum((0, 0, 0), .24, .60); k.plate(jaw, .38, (-.16, .0, 0), f, mat="p3", lip=.09, bolts=0, chamfer=.05)
    for i in range(5): p = [(.20, -.62), (.32, -.92), (.32, -1.20), (.20, -1.52), (.02, -1.82)][i]; k.add(box((.18, .16, .28), (p[0] - .15, p[1], 0), "chrome", .02, (0, 0, -.75 + .1 * i)))
    P["Jaw"] = k.parts
    k = Mech(); k.add(lathe([(.42, -.36), (.48, -.28), (.48, .0), (.40, .08)], mat="p2"), lathe([(.24, -1.36), (.26, -1.3), (.30, -.4), (.36, -.34)], mat="joint")); b = k.add(lathe([(.34, -1.76), (.40, -1.70), (.40, -1.44), (.30, -1.30)], mat="p3")); b.cut(lathe([(.25, -1.9), (.25, -1.5)])); k.add(lathe([(.25, -1.60), (.25, -1.55)], mat="lamp"))
    for i in range(3): a = i / 3 * 2 * PI; q = V(math.cos(a), 0, math.sin(a)); k.add(rod(q * .40 + V(0, -.3, 0), q * .34 + V(0, -1.45, 0), .055, .055, "copper", True)); k.add(torus(.33, .035, (0, -.6 - i * .28, 0), "steel"))
    P["HandL"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .32, .56); beam(k, 1.55, .66, back="piston"); P["Thigh"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .32, .60); beam(k, 1.75, .56, back=""); k.piston((0, -.1, .36), (0, -1.35, .26), .075); P["Shin"] = k.parts
    k = Mech(); k.drum((0, 0, 0), .18, .36); k.add(rod((0, 0, 0), (0, -.30, 0), .17, .20, "joint", True)); k.add(lathe([(.36, -.34), (.38, -.30), (.34, -.22), (.18, -.16)], mat="p3")); 
    for i in range(3): a = i / 3 * 2 * PI - PI / 2; q = V(math.cos(a), 0, math.sin(a)); k.add(rod(q * .26 + V(0, -.26, 0), q * .62 + V(0, -.32, 0), .08, .03, "steel"))
    P["Foot"] = k.parts; P["Knee"] = knee_plate(kind, .78, .98, -.50); return P

BUILD = {"Reefback": salvager, "Drifthorn": charger, "Cindermaw": furnace, "Frostmane": arctic, "Rootking": forester, "Stonekeeper": keeper}
SEALS = ((-1.36, 2.96, .55), (1.36, 2.96, .55)); LID_HINGE = (0, 1.92, 1.24); CORE = (0, 1.28, .86)
JAW = (.12, -.35, 0); SAW = (0, -1.05, 0)
def parts_of(kind):
    paints(kind); P = BUILD[kind](); P["Lid"] = lid(kind); P["Core"] = core(kind); P["Seal"] = seal(kind); P["Debris"] = debris(kind); return P

# Everything is modelled for the right side; the left side is its mirror. A part
# named "..L" replaces the mirrored "..R" where the two arms differ.
def layout(kind, pose):
    """[(part, 3x3 basis with mirror, position)] for one pose of the machine."""
    F = FRAMES[kind]; P = F[pose]; A = lambda v: np.array(v, float); out = []
    E = lambda e: rot(*e)
    def bone(down, front):
        y = -down / np.linalg.norm(down); z = -(front - y * front.dot(y)); n = np.linalg.norm(z)
        z = z / n if n > .01 else V(0, 0, 1); return np.stack([np.cross(y, z), y, z], 1)
    def solve(a, b, la, lb, bend):
        line = b - a; far = np.clip(np.linalg.norm(line), abs(la - lb) + .02, la + lb - .005); way = line / np.linalg.norm(line)
        s = bend - way * bend.dot(way); s /= np.linalg.norm(s); al = (la * la + far * far - lb * lb) / (2 * far); j = a + way * al + s * math.sqrt(max(0, la * la - al * al))
        return j, a + way * far
    put = lambda n, m, at, s=1: out.append((n, m @ np.diag((s, 1, 1)), at))
    pel, pm = A(P["hip"]), E(P["lean"]); tor, tm = pel + pm @ V(0, F["waist"], 0), pm @ E(P["back"])
    put("Pelvis", pm, pel); put("Torso", tm, tor); put("Core", tm, tor + tm @ A(CORE)); put("Lid", tm, tor + tm @ A(LID_HINGE)); put("Head", tm @ E(P["look"]), tor + tm @ A(F["head"]))
    for i, w in enumerate(BOTH): put("Seal", tm @ rot(.42, 0, -w * .20), tor + tm @ A(SEALS[i]))
    names = BUILDNAMES[kind]
    def leg(hip, foot, a, b, sole, bend, w, knee):
        hip = pel + pm @ hip; j, end = solve(hip, foot + V(0, sole, 0), a, b, bend); put("Thigh", bone(j - hip, bend), hip, w); m = bone(end - j, bend); put("Shin", m, j, w)
        if knee: put("Knee", m, j)
        put("Foot", E((P["tiptoe"] if knee else 0, -w * .18, 0)), end, w)
    for i, w in enumerate(BOTH):
        leg(A(F["hip"]) * (w, 1, 1), A(P["feet"][i]), F["thigh"], F["shin"], F["sole"], A(P["knee"]) * (w, 1, 1), w, True)
        sh = tor + tm @ (A(F["shoulder"]) * (w, 1, 1)); el = A(P["elbow"]) * (w, 1, 1); j, end = solve(sh, A(P["hands"][i]), F["upper"], F["fore"], el)
        m1, m2 = bone(j - sh, -el), bone(end - j, -el); put("UpperArm", m1, sh, w); side_ = "L" if w < 0 else "R"
        put("Fore" + side_ if "Fore" + side_ in names else "ForeR", m2, j, w); put("Hand" + side_ if "Hand" + side_ in names else "HandR", m2, end, w)
        if w > 0 and "Jaw" in names: put("Jaw", m2, end + m2 @ A(JAW), w)
        if w > 0 and "Saw" in names: put("Saw", m2, end + m2 @ A(SAW), w)
        if w > 0 and "Blade" in names:
            d = A((0, -.75, -.66)); d /= np.linalg.norm(d); put("Blade", m2, end, w)
    for e in F["extra"]: leg(A(e["hip"]), A(e["foot"] if pose == "stand" else e["down"]), e["thigh"], e["shin"], e["sole"], A(e["bend"]), math.copysign(1, e["hip"][0]), False)
    return out
BUILDNAMES = {k: () for k in BUILD}

def preview(kind, out, view="stand", step=.03):
    import bpy, pickle
    from mathutils import Matrix, Vector
    P = parts_of(kind); BUILDNAMES[kind] = tuple(P); pose = "kneel" if view.startswith("kneel") else "stand"; bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    mats = {}
    def material(name):
        if name in mats: return mats[name]
        c, metal, rough = MATERIALS[name][:3]; m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rough
        if name == "lamp": b.inputs["Emission Color"].default_value = (*PAINT[kind][3], 1); b.inputs["Base Color"].default_value = (*PAINT[kind][3], 1); b.inputs["Emission Strength"].default_value = 6
        mats[name] = m; return m
    meshes, low, high = {}, np.full(3, 9.0), np.full(3, -9.0); C = np.array(((1, 0, 0), (0, 0, -1), (0, 1, 0)), float)
    for name, m, at in layout(kind, pose):
        if name not in meshes:
            vs, fs, ids, base = [], [], [], 0
            for s in P[name]:
                made = sdf_kit._surface(s, step if name != "Lid" else step * .6)
                if made is None: continue
                vs.append(made[0]); fs.append(made[1] + base); base += len(made[0]); ids += [s.mat] * len(made[1])
            v, f = np.concatenate(vs), np.concatenate(fs); mesh = bpy.data.meshes.new(name); mesh.from_pydata((v @ C.T).tolist(), [], f.tolist()); order = list(dict.fromkeys(ids))
            for q in order: mesh.materials.append(material(q))
            mesh.polygons.foreach_set("material_index", np.array([order.index(q) for q in ids], np.int32)); mesh.polygons.foreach_set("use_smooth", np.ones(len(f), bool)); mesh.update(); mesh.set_sharp_from_angle(angle=.6); meshes[name] = (mesh, v)
        mesh, v = meshes[name]; o = bpy.data.objects.new(name, mesh); w = np.eye(4); w[:3, :3] = C @ m @ C.T; w[:3, 3] = C @ at; o.matrix_world = Matrix(w.tolist()); sc.collection.objects.link(o)
        q = v @ m.T + at
        if q[:, 1].min() < -.05: print("   under the ground:", name, q[:, 1].min().round(2), flush=True)
        low = np.minimum(low, q.min(0)); high = np.maximum(high, q.max(0))
    size = PAINT[kind][4]; print(kind, pose, "low", low.round(2), "high", high.round(2), "tall in game", round(high[1] * size, 2), "wide", round((high[0] - low[0]) * size, 2), flush=True)
    bpy.ops.mesh.primitive_plane_add(size=300); g = bpy.context.object; gm = bpy.data.materials.new("g"); gm.use_nodes = True; gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.20, .17, .11, 1); g.data.materials.append(gm)
    man = 1.8 / size                              # the survivor, for scale
    bpy.ops.mesh.primitive_cylinder_add(radius=.22 / size, depth=man, location=(-high[0] - 1.5, 1.5, man / 2)); bpy.context.object.data.materials.append(material("p3"))
    world = bpy.data.worlds.new("w"); sc.world = world; world.use_nodes = True; world.node_tree.nodes["Background"].inputs[0].default_value = (.42, .55, .72, 1); world.node_tree.nodes["Background"].inputs[1].default_value = .7
    l = bpy.data.lights.new("l", "SUN"); l.energy = 4.2; l.color = (1, .90, .76); l.angle = .02; o = bpy.data.objects.new("l", l); o.rotation_euler = Vector((-.9 if "back" not in view else .8, 1.0 if "back" not in view else -.7, .95)).to_track_quat("Z", "Y").to_euler(); sc.collection.objects.link(o)
    mid = (low + high) / 2; tall = high[1]; span = max(tall, (high[0] - low[0]) * .72)
    eye, look = {"stand": ((-.55 * span * 1.25, 1.2, -1.75 * span), (0, tall * .49, 0)), "front": ((0, tall * .5, -2.0 * span), (0, tall * .49, 0)), "back": ((1.0 * span, tall * .72, 1.5 * span), (0, tall * .47, 0)), "side": ((-2.0 * span, tall * .45, 0), (0, tall * .47, mid[2])), "kneel": ((.9 * span * 1.3, span * 1.1, 1.35 * span), (0, tall * .38, mid[2]))}[view]
    cam = bpy.data.cameras.new("c"); cam.lens = 45; c = bpy.data.objects.new("c", cam); e, t = Vector((C @ np.array(eye)).tolist()), Vector((C @ np.array(look)).tolist()); c.location = e; c.rotation_euler = (e - t).to_track_quat("Z", "Y").to_euler(); sc.collection.objects.link(c); sc.camera = c
    sc.render.engine = "CYCLES"; sc.cycles.samples = 14; sc.cycles.use_denoising = True; sc.render.resolution_x = 860; sc.render.resolution_y = 860; sc.render.filepath = out; sc.view_settings.view_transform = "AgX"; bpy.ops.render.render(write_still=True)


# Triangles per part: about 27,000 for a whole machine, limbs drawn twice.
SHARE = dict(Torso=6400, Lid=700, Core=520, Seal=520, Pelvis=2300, Head=3200, UpperArm=1300, ForeL=1300, ForeR=1300, HandL=1500, HandR=1500, Thigh=1050, Shin=1050, Foot=1000, Knee=420, Debris=240, Jaw=450, Saw=520, Blade=90)
def bake(kind, out, size=2048):
    P = parts_of(kind); pieces = []
    for name, solids in P.items():
        for s in solids:
            low, high = s.bounds(); e = np.sort(high - low)
            s.fine = e[2] < .15 or (e[1] < .10 and e[0] < .05) or s.mat == "mark"
        pieces.append(Piece(name, solids, step=.011 if name in ("Lid", "Core", "Seal", "Knee", "Debris") else .015, faces=SHARE[name]))
    if kind == "Reefback":                        # six legs: spend less on each
        for p in pieces: p.faces = {"Thigh": 700, "Shin": 700, "Foot": 420, "Torso": 7200}.get(p.name, p.faces)
    asset = "boss_" + kind.lower(); lows = build(asset, pieces, out, size, 8.0, True, charts=True, reach=.075, share={"orm": .5, "glow": .25})
    print(kind, "triangles", sum(len(o.data.polygons) for o in lows.values()), flush=True); export(asset, lows, out)

def back_grid(kind):
    """Height of the back (torso +Z) over a grid of x and y with the hatch shut."""
    half = 2.4 if kind == "Reefback" else 1.8; xs, ys = np.linspace(-half, half, 25), np.linspace(-.1, 3.1, 23); X, Y = np.meshgrid(xs, ys); zs = np.arange(2.0, -.4, -.02, dtype=np.float32)
    Q = np.stack([np.broadcast_to(X[..., None], X.shape + zs.shape), np.broadcast_to(Y[..., None], X.shape + zs.shape), np.broadcast_to(zs, X.shape + zs.shape)], -1).astype(np.float32); inside = np.zeros(Q.shape[:-1], bool)
    for s in parts_of(kind)["Torso"]: inside |= s.dist(Q) < 0
    first = inside.argmax(-1); top = np.where(inside.any(-1), zs[first], -9.0); top[top > 1.36] = -9.0; top[(np.abs(X) < .72) & (np.abs(Y - 1.28) < .66)] = 1.24
    return half, [round(float(v), 2) for v in top.ravel()]

def frames(path):
    g = lambda v: ("Vector3(%s)" % ",".join("%g" % round(float(q), 4) for q in v)) if len(v) == 3 and not hasattr(v[0], "__len__") else "[" + ",".join(g(q) if hasattr(q, "__len__") else "%g" % q for q in v) + "]"
    def d(o): return "{" + ",".join('"%s":%s' % (k, d(v) if isinstance(v, dict) else "[" + ",".join(map(d, v)) + "]" if isinstance(v, list) else g(v) if hasattr(v, "__len__") else "%g" % v) for k, v in o.items()) + "}"
    lines = ["extends RefCounted", "## Proportions, standing and fallen pose and walkable back of every boss machine.", "## Written by tools/modelling/colossus.py (frames); do not edit by hand.", "const FRAMES := {"]
    for kind in FRAMES: half, z = back_grid(kind); lines.append('\t"%s":%s,' % (kind, d({**FRAMES[kind], "back_half": half}))); FRAMES[kind]["z"] = z
    lines += ["}", "## Back heights: 23 rows along the spine from y = -.1 to 3.1, 25 across.", "const BACKS := {"] + ['\t"%s":[%s],' % (k, ",".join("%g" % v for v in FRAMES[k]["z"])) for k in FRAMES] + ["}"]
    open(path, "w").write("\n".join(lines) + "\n")

if __name__ == "__main__":
    job = sys.argv[1]
    if job == "preview":
        for v in (sys.argv[4].split(",") if len(sys.argv) > 4 else ["stand"]): preview(sys.argv[2], os.path.join(sys.argv[3], "%s_%s.png" % (sys.argv[2], v)), v)
    elif job == "bake": bake(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 2048)
    elif job == "frames": frames(sys.argv[2])
