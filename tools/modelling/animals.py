"""Builds every animal in models/animals/.

    flock bake.lock python tools/modelling/animals.py [name ...]

Bone names are the contract with scripts/animal_rig.gd. Legs are numbered
front-left, front-right, hind-left, hind-right (crab: left four then right four,
front to back) and each ends in a "tip" bone on the sole.
"""
import os
import sys
import numpy as np
from animal_kit import (Model, Cone, Ball, V, srgb, noise, fbm, worley, smoothstep, mix)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "models", "animals")


def flat(c, p):
    return np.tile(c, (len(p), 1))


def fin(m, tag, lead, trail, thick, weights, normal=(1, 0, 0), sides=10):
    """A lens-section surface from paired leading/trailing edge points."""
    n = V(*normal) / np.linalg.norm(normal)
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    rings = []
    for i, (le, te) in enumerate(zip(lead, trail)):
        le, te = V(*le), V(*te)
        u = (1 - np.cos(a)) * .5  # 0 at the leading edge, 1 at the trailing
        section = np.sin(a) * thick[i] * (1.25 - u) * .9
        rings.append(le + (te - le) * u[:, None] + n * section[:, None])
    m.loft(tag, rings, weights)


def chain_weights(z, bones):
    """Blend between the two spine bones either side of z; bones = [(name, z)]."""
    if z <= bones[0][1]:
        return {bones[0][0]: 1}
    for (a, za), (b, zb) in zip(bones, bones[1:]):
        if z <= zb:
            t = (z - za) / (zb - za)
            return {a: 1 - t + .001, b: t + .001}
    return {bones[-1][0]: 1}


def body_loft(m, tag, stations, bones, sides=20, power=1.0):
    """stations: (z, half width, half height, centre y). Belly slightly flatter."""
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    rings, weights = [], []
    for z, w, h, y in stations:
        c, s = np.cos(a), np.sin(a)
        c = np.sign(c) * np.abs(c) ** power
        s = np.sign(s) * np.abs(s) ** power
        rings.append(np.stack([c * w, y + s * h * np.where(s < 0, .9, 1.0), np.full(sides, z)], 1))
        weights.append(chain_weights(z, bones))
    m.loft(tag, rings, weights)


# ------------------------------------------------------------------- boar

def boar():
    m = Model("boar")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, .62, .36))
    B("spine", "hips", (0, .63, .10))
    B("chest", "spine", (0, .65, -.18))
    B("neck", "chest", (0, .64, -.38))
    B("head", "neck", (0, .63, -.54))
    B("jaw", "head", (0, .52, -.60))
    B("tail1", "hips", (0, .67, .63))
    B("tail2", "tail1", (0, .56, .70))
    B("tail3", "tail2", (0, .45, .72))
    body = [
        Ball("hips", (0, .60, .37), (.195, .225, .28)),
        Ball("spine", (0, .565, .10), (.215, .235, .34)),
        Ball("chest", (0, .63, -.19), (.21, .295, .28)),
        Ball("chest", (0, .80, -.20), (.10, .13, .20)),
        Cone("neck", (0, .66, -.30), (0, .635, -.55), .20, .145, (.95, 1.05, 1)),
        Ball("head", (0, .625, -.60), (.135, .165, .17)),
        Cone("head", (0, .61, -.64), (0, .515, -.90), .112, .055, (.9, 1, 1)),
        Cone("head", (0, .535, -.88), (0, .51, -.945), .058, .062, (1, 1, .8)),
        Ball("head", (.075, .67, -.66), (.05, .045, .06)),
        Ball("head", (-.075, .67, -.66), (.05, .045, .06)),
        Cone("tail1", (0, .66, .60), (0, .56, .70), .038, .022),
        Cone("tail2", (0, .56, .70), (0, .45, .72), .022, .015),
        Cone("tail3", (0, .45, .72), (0, .37, .73), .022, .006),
    ]
    legs = []
    i = 0
    for front in (True, False):
        for side in (-1, 1):
            if front:
                a, b, c, d, tip = (side * .13, .58, -.24), (side * .15, .39, -.13), (side * .145, .20, -.23), (side * .145, .075, -.235), (side * .145, 0, -.265)
                parent = "chest"
            else:
                a, b, c, d, tip = (side * .125, .58, .39), (side * .165, .40, .28), (side * .15, .24, .49), (side * .148, .075, .45), (side * .148, 0, .42)
                parent = "hips"
            n = ["leg%d_%s" % (i, s) for s in "abcd"]
            B(n[0], parent, a)
            B(n[1], n[0], b)
            B(n[2], n[1], c)
            B(n[3], n[2], d)
            B("leg%d_tip" % i, n[3], tip)
            body += [
                Ball(n[0], (a[0] * .95, (a[1] + b[1]) * .5 + .03, (a[2] + b[2]) * .5), (.075, .145, .10 if front else .125)),
                Cone(n[0], a, b, .09 if front else .105, .060),
                Cone(n[1], b, c, .060, .037),
                Cone(n[2], c, d, .036, .030),
                Ball(n[2], c, (.038, .045, .042)),
                Cone(n[3], d, (tip[0], .045, tip[2] + .012), .033, .035),
            ]
            legs.append((n[3], tip, side))
            i += 1
    m.blob("skin", body, voxel=.011, k=.055, tris=5200, sigma=.03,
           cuts=[Cone("head", (-.2, .493, -1.0), (.2, .493, -1.0), .05),
                 Ball("head", (.098, .685, -.705), (.022, .018, .022)),
                 Ball("head", (-.098, .685, -.705), (.022, .018, .022))])
    m.blob("jaw", [Cone("jaw", (0, .515, -.60), (0, .462, -.885), .070, .028, (1.05, .8, 1))],
           voxel=.009, k=.01, tris=260)
    for bone, tip, side in legs:
        for toe in (-1, 1):
            x = tip[0] + toe * .019
            m.loft("hoof", [_disc((x, .0, tip[2] - .004), .022, .034),
                            _disc((x, .032, tip[2] + .006), .021, .030),
                            _disc((x, .062, tip[2] + .018), .013, .018)], [{bone: 1}] * 3)
    for side in (-1, 1):
        # tusks curl up and out of the lower jaw
        m.cone("tusk", "jaw", (side * .046, .478, -.83), (side * .083, .575, -.855), .016, 6, bend=(side * .02, 0, -.028))
        m.ball("eye", "head", (side * .094, .684, -.700), (.017, .015, .018))
        ear = "ear_l" if side < 0 else "ear_r"
        B(ear, "head", (side * .085, .755, -.555))
        base = V(side * .085, .745, -.555)
        tipv = V(side * .15, .90, -.50)
        fin(m, "ear", [base + (-.045, -.01, -.025), base * .45 + tipv * .55 + (-.04, .0, -.02), tipv],
            [base + (.045, -.01, .03), base * .45 + tipv * .55 + (.038, -.01, .025), tipv + (.004, -.004, .006)],
            [.016, .010, .002], [{ear: 1}] * 3, normal=(side * .35, -.25, -.9), sides=8)
        m.ball("nostril", "head", (side * .024, .524, -.991), (.012, .014, .006), seg=6)
    # bristle mane from the forehead over the shoulders to the rump
    spine = [("head", -.62), ("neck", -.42), ("chest", -.2), ("spine", .1), ("hips", .36)]
    ridge_z = [-.66, -.60, -.54, -.45, -.36, -.28, -.20, -.12, -.03, .08, .2, .33, .47]
    ridge_y = [.770, .793, .800, .840, .885, .925, .928, .900, .810, .800, .810, .820, .775]
    rng = np.random.default_rng(4)
    for k in range(84):
        z = -.66 + 1.13 * (k + rng.uniform(-.4, .4)) / 83
        y = np.interp(z, ridge_z, ridge_y) - .03
        x = rng.uniform(-.035, .035)
        length = np.interp(z, [-.66, -.3, -.1, .1, .47], [.075, .13, .11, .06, .04]) * rng.uniform(.75, 1.2)
        bone = max(chain_weights(z, spine).items(), key=lambda kv: kv[1])[0]
        m.cone("bristle", bone, (x, y, z), (x * 2.0, y + length * .8, z + length * .75), .012, 3)
    for k in range(9):
        m.cone("bristle", "tail3", (0, .40, .73), (rng.uniform(-.04, .04), .25 + rng.uniform(-.02, .05), .75 + rng.uniform(-.03, .04)), .012, 3)

    def strands(p):
        along = np.where((p[:, 1] < .36)[:, None], V(230, 45, 230), V(210, 190, 38))
        return noise(p * along, 3), noise(p * along * .43, 7)

    def paint(p, n, tag):
        if tag == "hoof":
            return mix(flat(srgb(38, 30, 24), p), srgb(74, 62, 50), fbm(p * 120) * .8)
        if tag == "tusk":
            return mix(flat(srgb(150, 122, 82), p), srgb(232, 222, 190), smoothstep(.49, .55, p[:, 1]))
        if tag == "eye":
            return flat(srgb(26, 13, 8), p)
        if tag == "nostril":
            return flat(srgb(20, 12, 11), p)
        a, b = strands(p)
        if tag == "bristle":
            c = mix(flat(srgb(24, 18, 14), p), srgb(146, 122, 92), smoothstep(.45, .9, a) * .7)
            return c
        big = fbm(p * 9, 11)
        c = mix(flat(srgb(54, 40, 31), p), srgb(92, 72, 54), big)
        c = mix(c, srgb(160, 138, 108), smoothstep(.62, .86, a) * .65)
        c = mix(c, srgb(22, 17, 13), smoothstep(.55, .8, b) * .6)
        y, z = p[:, 1], p[:, 2]
        c = mix(c, srgb(26, 20, 16), smoothstep(.33, .16, y) * .85)  # dark stockings
        c = mix(c, srgb(28, 22, 18), smoothstep(.80, .93, y) * .6)  # dark crest
        cheek = np.exp(-((z + .76) / .09) ** 2) * smoothstep(.62, .54, y)
        c = mix(c, srgb(150, 130, 104), cheek * .5 * (a > .35))
        muzzle = smoothstep(-.83, -.90, z)
        c = mix(c, srgb(62, 46, 40), muzzle * .8)
        disc = smoothstep(-.935, -.965, z)
        c = mix(c, mix(flat(srgb(120, 88, 82), p), srgb(86, 62, 58), fbm(p * 150, 2)), disc)
        if tag == "ear":
            inner = smoothstep(.0, -.55, n[:, 2])
            c = mix(c, srgb(78, 54, 46), inner * .6)
        if tag == "jaw":
            gums = smoothstep(.45, .8, n[:, 1])
            c = mix(c, srgb(80, 42, 40), gums)
        return c

    def bump(p, n, tag):
        if tag in ("hoof", "tusk", "eye", "nostril"):
            return fbm(p * 90) * .0006
        a, b = strands(p)
        leather = smoothstep(-.93, -.96, p[:, 2])
        return (a * .0022 + b * .004) * (1 - leather) + leather * fbm(p * 130) * .002

    def rough(p, n, tag):
        r = {"eye": .08, "hoof": .45, "tusk": .35, "nostril": .5}.get(tag, .86)
        r = np.full(len(p), r)
        if tag in ("skin",):
            r = np.where(p[:, 2] < -.945, .55, r)
        return r

    m.build(OUT, 1024, paint, rough, bump)


def _disc(at, rx, rz, sides=8):
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    return V(*at) + np.stack([np.cos(a) * rx, np.zeros(sides), np.sin(a) * rz], 1)


# ------------------------------------------------------------------- crocodile

def crocodile():
    m = Model("crocodile")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, .20, .24))
    B("spine", "hips", (0, .21, -.08))
    B("chest", "spine", (0, .20, -.42))
    B("neck", "chest", (0, .20, -.68))
    B("head", "neck", (0, .20, -.88))
    B("jaw", "head", (0, .162, -.90))
    B("tail1", "hips", (0, .19, .44))
    B("tail2", "tail1", (0, .17, .68))
    B("tail3", "tail2", (0, .15, .93))
    B("tail4", "tail3", (0, .13, 1.18))
    body = [
        Ball("hips", (0, .195, .24), (.20, .135, .30)),
        Ball("spine", (0, .20, -.10), (.245, .15, .34)),
        Ball("chest", (0, .20, -.43), (.215, .135, .28)),
        Cone("neck", (0, .20, -.56), (0, .195, -.88), .14, .11, (1.2, .82, 1)),
        Cone("tail1", (0, .19, .40), (0, .17, .68), .14, .105, (1.05, .92, 1)),
        Cone("tail2", (0, .17, .68), (0, .15, .93), .11, .082, (.72, 1.08, 1)),
        Cone("tail3", (0, .15, .93), (0, .13, 1.18), .090, .055, (.55, 1.2, 1)),
        Cone("tail4", (0, .13, 1.18), (0, .12, 1.52), .060, .007, (.45, 1.3, 1)),
    ]
    feet = []
    i = 0
    for front in (True, False):
        for side in (-1, 1):
            if front:
                a, b, c, tip = (side * .16, .17, -.47), (side * .35, .155, -.40), (side * .37, .055, -.53), (side * .39, 0, -.60)
                parent = "chest"
            else:
                a, b, c, tip = (side * .15, .17, .24), (side * .38, .17, .12), (side * .39, .06, .30), (side * .42, 0, .22)
                parent = "hips"
            n = ["leg%d_%s" % (i, s) for s in "abc"]
            B(n[0], parent, a)
            B(n[1], n[0], b)
            B(n[2], n[1], c)
            B("leg%d_tip" % i, n[2], tip)
            body += [
                Cone(n[0], a, b, .082 if front else .10, .050),
                Cone(n[1], b, c, .050, .032),
                Cone(n[2], c, (tip[0], .022, tip[2]), .032, .030, (1, .75, 1)),
            ]
            feet.append((n[2], tip, side, front))
            i += 1
    m.blob("hide", body, voxel=.012, k=.06, tris=3200, sigma=.03)
    # skull and lower jaw are separate shells so the mouth really opens
    lip = .166
    m.blob("skull", [
        Ball("head", (0, .20, -.94), (.125, .068, .13)),
        Cone("head", (0, .19, -.98), (0, .178, -1.36), .085, .040, (1.2, .68, 1)),
        Ball("head", (0, .184, -1.385), (.052, .032, .058)),
        Ball("head", (.064, .252, -.975), (.038, .036, .052)),
        Ball("head", (-.064, .252, -.975), (.038, .036, .052)),
        Ball("head", (0, .212, -1.405), (.030, .018, .030)),
    ], voxel=.0085, k=.035, tris=1100, cuts=[Ball("head", (0, lip - 1.5, -1.15), (1.5, 1.5, 1.5))])
    m.blob("jaw", [
        Ball("jaw", (0, .16, -.92), (.115, .058, .10)),
        Cone("jaw", (0, .163, -.95), (0, .158, -1.37), .080, .036, (1.18, .55, 1)),
    ], voxel=.0085, k=.025, tris=500, cuts=[Ball("head", (0, lip + 1.5, -1.15), (1.5, 1.5, 1.5))])
    rng = np.random.default_rng(8)
    for side in (-1, 1):
        for k in range(13):
            t = k / 12
            z = -.99 - .39 * t
            x = side * np.interp(t, [0, .6, 1], [.092, .058, .040])
            size = .016 + (.014 if k in (3, 8, 11) else 0) + rng.uniform(0, .004)
            m.cone("tooth", "head", (x, lip + .006, z), (x * 1.08, lip - size, z), .0055, 3)
            if k % 2:
                m.cone("tooth", "jaw", (x * .96, lip - .006, z - .016), (x * 1.04, lip + size * .9, z - .016), .0050, 3)
        m.ball("eye", "head", (side * .086, .262, -.985), (.019, .018, .024))
        m.ball("pupil", "head", (side * .1035, .263, -.987), (.0035, .013, .006), seg=6)
        m.ball("nostril", "head", (side * .015, .230, -1.41), (.008, .005, .012), seg=6)
    for bone, tip, side, front in feet:
        for toe in range(4 if not front else 5):
            spread = (toe - (2 if front else 1.5)) * .42 + side * .35
            d = V(np.sin(spread), 0, -np.cos(spread))
            base = V(*tip) + (0, .022, 0) + d * .012
            end = V(*tip) + (0, .010, 0) + d * .085
            m.cone("toe", bone, base, end, .013, 4, tip=.004)
            m.cone("claw", bone, end, end + d * .026 - (0, .009, 0), .005, 3)
    spine = [("neck", -.68), ("chest", -.42), ("spine", -.08), ("hips", .24), ("tail1", .55), ("tail2", .8), ("tail3", 1.05), ("tail4", 1.3)]
    top_z = [-.8, -.56, -.43, -.1, .24, .44, .68, .93, 1.18, 1.5]
    top_y = [.29, .312, .335, .350, .330, .322, .287, .248, .215, .14]

    def scute(x, y, z, w, h, length, bone_w):
        base = np.array([(x - w, y - .012, z), (x, y - .012, z - length), (x + w, y - .012, z), (x, y - .012, z + length)])
        peak = base * .12 + V(x, y + h, z + length * .25) * .88
        m.loft("scute", [base, peak], [bone_w] * 2)

    for k in range(22):
        z = -.66 + k * .064
        half = np.interp(z, [-.66, -.3, -.08, .24, .5, .75], [.075, .14, .17, .13, .085, .05])
        for row, offset in enumerate((-.62, -.22, .22, .62)):
            x = offset * half
            drop = (offset * half) ** 2 * 1.7
            h = .026 if row in (1, 2) else .018
            if z > .62 and row in (0, 3):
                continue
            scute(x, np.interp(z, top_z, top_y) - drop, z, .019, h, .026, chain_weights(z, spine))
    for k in range(15):
        z = .76 + k * .045
        side_x = np.interp(z, [.76, 1.0, 1.45], [.036, .010, 0])
        for side in (-1, 1) if z < 1.0 else (0,):
            scute(side * side_x, np.interp(z, top_z, top_y) - .004, z, .007, np.interp(z, [.76, 1.1, 1.5], [.045, .06, .025]), .024,
                  chain_weights(z, spine))

    def cells(p, n):
        dorsal = smoothstep(.1, .75, n[:, 1])
        a1, a2, aid = worley(p * V(36, 40, 25), 5)
        b1, b2, bid = worley(p * 58, 6)
        big = dorsal > .5
        edge = np.where(big, a2 - a1, b2 - b1)
        return dorsal, smoothstep(.02, .22, edge), np.where(big, aid, bid)

    def paint(p, n, tag):
        if tag in ("tooth", "claw"):
            c = flat(srgb(222, 208, 170) if tag == "tooth" else srgb(92, 78, 52), p)
            return mix(c, srgb(150, 126, 88), fbm(p * 200) * .5)
        if tag == "eye":
            return mix(flat(srgb(176, 142, 40), p), srgb(112, 86, 26), fbm(p * 300))
        if tag in ("pupil", "nostril"):
            return flat(srgb(8, 8, 6), p)
        dorsal, plate, ident = cells(p, n)
        z, y = p[:, 2], p[:, 1]
        c = mix(flat(srgb(74, 76, 52), p), srgb(118, 108, 70), fbm(p * 7, 21))
        c = mix(c, srgb(52, 52, 38), smoothstep(.3, .9, dorsal) * .55)
        band = smoothstep(.1, .7, np.sin(z * 21 + fbm(p * 6, 4) * 4))
        c = mix(c, srgb(30, 32, 24), band * smoothstep(-.3, .45, z) * .65)
        c = mix(c, srgb(36, 36, 26), smoothstep(.62, .75, fbm(p * 24, 9)) * .7)
        c = c * (.82 + ident[:, None] * .36)
        belly = smoothstep(.15, -.55, n[:, 1]) * smoothstep(.30, .16, y)
        flank = smoothstep(.20, .09, y) * smoothstep(.75, .45, np.abs(n[:, 1])) * (np.abs(p[:, 0]) < .26) * smoothstep(1.0, .6, z)
        c = mix(c, srgb(190, 178, 122), np.clip(belly + flank * .5, 0, 1))
        c = mix(c * .5, c, plate)
        if tag == "skull":
            c = mix(c, srgb(170, 154, 104), smoothstep(-.2, -.8, n[:, 1]))
        if tag == "jaw":
            c = mix(c, srgb(196, 182, 128), smoothstep(.2, -.4, n[:, 1]))
            c = mix(c, srgb(198, 138, 112), smoothstep(.75, .95, n[:, 1]))  # mouth
        return c

    def bump(p, n, tag):
        if tag in ("tooth", "claw", "eye", "pupil", "nostril"):
            return fbm(p * 150) * .0004
        dorsal, plate, ident = cells(p, n)
        return plate * np.where(dorsal > .5, .008, .0045) + fbm(p * 90) * .0012

    def rough(p, n, tag):
        base = {"eye": .06, "pupil": .06, "tooth": .35}.get(tag, .6)
        return np.full(len(p), base) + (fbm(p * 30) - .5) * .12 * (tag not in ("eye", "pupil"))

    m.build(OUT, 1024, paint, rough, bump)


# ------------------------------------------------------------------- crab

def crab():
    m = Model("crab")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, .105, 0))
    B("shell", "hips", (0, .11, 0))

    def limb(tag, bones, pts, radii, sides=6):
        rings, weights = [], []
        for k in range(len(pts) - 1):
            a, b = V(*pts[k]), V(*pts[k + 1])
            d = b - a
            ra, rb = radii[k]
            w = {bones[k]: 1}
            for t, swell in ((0, .7), (.18, 1.08), (.75, 1.0), (1.0, .72)):
                r = (ra + (rb - ra) * t) * swell
                a2 = np.linspace(0, 2 * np.pi, sides, endpoint=False)
                axis = d / np.linalg.norm(d)
                right = np.cross(axis, (0, 1, 0))
                right /= np.linalg.norm(right)
                up = np.cross(right, axis)
                rings.append(a + d * t + np.cos(a2)[:, None] * right * r + np.sin(a2)[:, None] * up * r)
                weights.append(w)
        m.loft(tag, rings, weights)

    m.blob("shell", [
        Ball("shell", (0, .115, .0), (.150, .058, .105)),
        Ball("shell", (0, .103, -.02), (.175, .038, .082)),
        Ball("shell", (0, .09, .02), (.11, .045, .10)),
        Ball("shell", (.045, .146, -.025), (.05, .022, .045)),
        Ball("shell", (-.045, .146, -.025), (.05, .022, .045)),
        Ball("shell", (0, .143, .045), (.055, .022, .04)),
    ] + [Cone("shell", (s * (.155 - k * .018), .108, -.05 - k * .016), (s * (.19 - k * .025), .112, -.075 - k * .022), .016, .002)
         for s in (-1, 1) for k in range(3)],
        voxel=.0055, k=.022, tris=2200)
    i = 0
    for side in (-1, 1):
        for row, z in enumerate((-.045, -.008, .030, .066)):
            spread = (row - 1.2) * .052
            length = 1.0 if row in (1, 2) else .9
            a = (side * .115, .095, z)
            b = (side * (.115 + .11 * length), .160, z + spread * .8)
            c = (side * (.115 + .185 * length), .085, z + spread * 1.6)
            tip = (side * (.115 + .215 * length), 0, z + spread * 2.1)
            n = ["leg%d_%s" % (i, s) for s in "abc"]
            B(n[0], "hips", a)
            B(n[1], n[0], b)
            B(n[2], n[1], c)
            B("leg%d_tip" % i, n[2], tip)
            limb("leg", n, [a, b, c, tip], [(.021, .016), (.016, .012), (.011, .0015)])
            i += 1
        s = "l" if side < 0 else "r"
        big = 1.18 if side > 0 else 1.0
        a = (side * .10, .095, -.07)
        b = (side * .19, .115, -.135)
        c = (side * .15, .100, -.195)
        d = (side * .055, .088, -.215)
        B("claw_%s_a" % s, "hips", a)
        B("claw_%s_b" % s, "claw_%s_a" % s, b)
        B("claw_%s_c" % s, "claw_%s_b" % s, c)
        hinge = (side * .10, .074, -.212)
        B("claw_%s_d" % s, "claw_%s_c" % s, hinge)
        limb("claw", ["claw_%s_a" % s, "claw_%s_b" % s], [a, b, c], [(.022, .02), (.021, .023)], 8)
        palm = "claw_%s_c" % s
        m.blob("claw", [
            Cone(palm, c, (side * .095, .098, -.212), .028 * big, .038 * big, (1, 1, .68)),
            Cone(palm, (side * .095, .110, -.212), (side * .025, .098, -.224), .022 * big, .004, (1, .9, .7)),
        ], voxel=.0045, k=.012, tris=260)
        m.cone("pincer", "claw_%s_d" % s, hinge, (side * .022, .086, -.226), .016 * big, 6, bend=(0, -.02, 0))
        eye = "eye_%s" % s
        B(eye, "hips", (side * .036, .14, -.09))
        limb("leg", [eye], [(side * .036, .135, -.088), (side * .046, .185, -.108)], [(.009, .008)])
        m.ball("eye", eye, (side * .047, .192, -.111), (.013, .013, .013), seg=8)

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(14, 10, 8), p)
        speck, _, ident = worley(p * 110, 3)
        c = mix(flat(srgb(150, 62, 32), p), srgb(196, 100, 44), fbm(p * 22, 2))
        c = mix(c, srgb(92, 36, 26), smoothstep(.52, .72, fbm(p * 34, 5)))
        c = mix(c, srgb(228, 170, 112), (speck < .22) * (ident > .55) * .7)
        under = smoothstep(.15, -.5, n[:, 1])
        c = mix(c, srgb(226, 196, 150), under)
        if tag == "leg":
            c = mix(c, srgb(70, 36, 28), smoothstep(.045, .008, p[:, 1]))
            c = mix(c, srgb(228, 190, 140), smoothstep(.5, .9, np.sin(np.abs(p[:, 0]) * 95)) * .35)
        if tag in ("claw", "pincer"):
            c = mix(c, srgb(238, 216, 176), smoothstep(.075, .03, np.abs(p[:, 0])) * .9)
        if tag == "shell":
            groove = np.exp(-((np.abs(p[:, 0]) - .085 + (p[:, 2] + .02) ** 2 * 5) / .006) ** 2)
            c = c * (1 - groove * .3 * smoothstep(.2, .8, n[:, 1]))[:, None]
        return c

    def bump(p, n, tag):
        f1, _, _ = worley(p * 150, 8)
        return smoothstep(.45, .1, f1) * .0016 + fbm(p * 60) * .0012

    def rough(p, n, tag):
        return np.full(len(p), .1 if tag == "eye" else .42) + fbm(p * 40) * .12

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- turtle

def turtle():
    m = Model("turtle")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, .11, 0))
    B("neck", "hips", (0, .11, -.24))
    B("head", "neck", (0, .13, -.34))
    B("jaw", "head", (0, .112, -.36))
    B("tail", "hips", (0, .08, .32))
    m.blob("shell", [
        Ball("hips", (0, .11, -.02), (.245, .105, .29)),
        Cone("hips", (0, .10, .08), (0, .085, .33), .15, .025, (1.2, .55, 1)),
    ], voxel=.011, k=.07, tris=1900, cuts=[Ball("hips", (0, .072 - 2, 0), (2, 2, 2))])
    m.blob("plastron", [Ball("hips", (0, .082, -.01), (.20, .038, .27))], voxel=.011, k=.02, tris=500)
    m.blob("skin", [
        Cone("neck", (0, .10, -.20), (0, .122, -.35), .066, .048),
        Ball("head", (0, .136, -.40), (.064, .054, .078)),
        Cone("head", (0, .137, -.42), (0, .122, -.485), .042, .016),
        Cone("tail", (0, .085, .28), (0, .06, .40), .026, .005),
    ], voxel=.0075, k=.03, tris=900, sigma=.02, cuts=[Cone("head", (-.2, .108, -.45), (.2, .108, -.45), .022)])
    m.blob("jaw", [Cone("jaw", (0, .106, -.36), (0, .104, -.47), .035, .012, (1.1, .55, 1))], voxel=.006, k=.01, tris=160)
    for side in (-1, 1):
        m.ball("eye", "head", (side * .054, .152, -.425), (.014, .014, .014))
    i = 0
    for front in (True, False):
        for side in (-1, 1):
            if front:
                pts = [(side * .17, .088, -.17), (side * .34, .060, -.215), (side * .46, .028, -.135), (side * .55, .012, -.02)]
                chord = [.085, .115, .085, .006]
            else:
                pts = [(side * .14, .075, .22), (side * .22, .050, .29), (side * .28, .025, .36), (side * .31, .014, .43)]
                chord = [.07, .095, .085, .012]
            n = ["leg%d_a" % i, "leg%d_b" % i]
            B(n[0], "hips", pts[0])
            B(n[1], n[0], pts[1])
            B("leg%d_tip" % i, n[1], pts[2])
            lead, trail = [], []
            for k, q in enumerate(pts):
                along = V(*pts[min(k + 1, 3)]) - V(*pts[max(k - 1, 0)])
                back = np.cross(along, (0, 1, 0)) * side
                back /= np.linalg.norm(back)
                if back[2] < 0:
                    back = -back
                lead.append(V(*q) - back * chord[k] * .4)
                trail.append(V(*q) + back * chord[k] * .6)
            fin(m, "flipper", lead, trail, [.028, .017, .009, .002],
                [{n[0]: 1}, {n[0]: .5, n[1]: .5}, {n[1]: 1}, {n[1]: 1}], normal=(0, 1, 0))
            i += 1

    def plates(p):
        # central row, side rows and the rim of a carapace
        x, z = p[:, 0], p[:, 2]
        a = np.abs(x)
        rim = np.sqrt((x / .245) ** 2 + ((z + .0) / .31) ** 2)
        seam = np.minimum(np.abs(a - .075 - .015 * np.cos(z * 45)), np.abs(rim - .80) * .2)
        central = np.abs(((z + .02) / .115) % 1 - .5) * .115
        side = np.abs(((z + .06 - a * .2) / .12) % 1 - .5) * .12
        edge = np.abs((np.arctan2(x, z) * 3.6) % 1 - .5) / 3.6 * .28
        cross = np.where(a < .075, central, np.where(rim < .80, side, edge))
        return smoothstep(.002, .009, np.minimum(seam, cross))

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(16, 12, 8), p)
        if tag == "shell":
            c = mix(flat(srgb(74, 66, 30), p), srgb(128, 96, 40), fbm(p * 16, 4))
            streak = fbm(np.stack([np.arctan2(p[:, 0], p[:, 2] + .02) * 9, np.hypot(p[:, 0], p[:, 2]) * 12, p[:, 1] * 10], 1), 6)
            c = mix(c, srgb(178, 134, 56), smoothstep(.55, .75, streak))
            c = mix(c, srgb(48, 42, 22), smoothstep(.55, .72, fbm(p * 30, 7)) * .7)
            c = mix(srgb(168, 146, 88)[None] * np.ones((len(p), 1)), c, plates(p))
            return mix(c, srgb(196, 172, 112), smoothstep(.2, -.3, n[:, 1]))
        if tag == "plastron":
            return mix(flat(srgb(206, 188, 128), p), srgb(160, 140, 90), fbm(p * 20))
        f1, f2, ident = worley(p * 52, 12)
        c = mix(flat(srgb(66, 70, 46), p), srgb(104, 98, 62), ident)
        c = mix(srgb(186, 168, 112)[None] * np.ones((len(p), 1)), c, smoothstep(.02, .2, f2 - f1))
        c = mix(c, srgb(198, 180, 122), smoothstep(.1, -.5, n[:, 1]))
        if tag == "jaw":
            c = mix(c, srgb(150, 130, 90), .5)
        return c

    def bump(p, n, tag):
        if tag == "shell":
            return plates(p) * .008 + fbm(p * 70) * .0012
        f1, f2, _ = worley(p * 52, 12)
        return smoothstep(.02, .25, f2 - f1) * .0022

    def rough(p, n, tag):
        return np.full(len(p), {"eye": .08, "shell": .45, "plastron": .6}.get(tag, .65))

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- gull

def gull():
    m = Model("gull")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, 0, 0))
    B("neck", "hips", (0, .025, -.12))
    B("head", "neck", (0, .062, -.185))
    B("tail", "hips", (0, .005, .15))
    m.blob("body", [
        Ball("hips", (0, 0, .0), (.078, .080, .18)),
        Ball("hips", (0, -.012, -.05), (.076, .078, .11)),
        Cone("hips", (0, .0, .08), (0, .012, .22), .055, .020, (1, .65, 1)),
        Cone("neck", (0, .015, -.11), (0, .066, -.19), .055, .037),
        Ball("head", (0, .072, -.215), (.041, .040, .052)),
    ], voxel=.0065, k=.035, tris=2000, sigma=.02)
    m.cone("bill", "head", (0, .068, -.255), (0, .052, -.335), .0165, 8, bend=(0, .007, 0))
    for side in (-1, 1):
        m.ball("eye", "head", (side * .036, .080, -.232), (.0085, .0085, .0085))
        s = "l" if side < 0 else "r"
        n = ["wing_%s%d" % (s, k) for k in (1, 2, 3)]
        B(n[0], "hips", (side * .055, .03, -.045))
        B(n[1], n[0], (side * .26, .035, -.065))
        B(n[2], n[1], (side * .46, .035, -.035))
        xs = [.035, .10, .20, .27, .36, .46, .56, .64, .69]
        le = [-.085, -.095, -.110, -.118, -.095, -.062, -.025, .018, .058]
        te = [.085, .080, .060, .045, .048, .058, .064, .072, .066]
        w = [{"hips": .5, n[0]: .5}, {n[0]: 1}, {n[0]: 1}, {n[0]: .5, n[1]: .5}, {n[1]: 1},
             {n[1]: .5, n[2]: .5}, {n[2]: 1}, {n[2]: 1}, {n[2]: 1}]
        fin(m, "wing", [(side * x, .032, z) for x, z in zip(xs, le)], [(side * x, .024, z) for x, z in zip(xs, te)],
            [.020, .019, .016, .014, .010, .007, .005, .003, .001], w, normal=(0, 1, 0))
        # legs folded back under the tail in flight
        m.cone("foot", "hips", (side * .03, -.065, .06), (side * .028, -.070, .185), .009, 5, tip=.005)
        for toe in (-1, 0, 1):
            m.cone("foot", "hips", (side * .028, -.070, .18), (side * .028 + toe * .014, -.072, .225), .0055, 4)
    fin(m, "tail", [(-.085, .010, .295), (-.045, .016, .15), (0, .02, .13), (.045, .016, .15), (.085, .010, .295)],
        [(-.0851, .010, .297), (-.038, .012, .30), (0, .012, .305), (.038, .012, .30), (.0851, .010, .297)],
        [.001, .006, .008, .006, .001], [{"tail": 1}] * 5, normal=(0, 1, 0), sides=8)

    def paint(p, n, tag):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        if tag == "eye":
            return flat(srgb(22, 14, 8), p)
        if tag == "bill":
            c = flat(srgb(232, 184, 44), p)
            spot = np.exp(-((z + .308) / .012) ** 2) * smoothstep(.062, .054, y)
            return mix(c, srgb(206, 56, 34), spot)
        if tag == "foot":
            return flat(srgb(214, 160, 130), p)
        feather = fbm(p * V(130, 130, 45), 3)
        white = mix(flat(srgb(222, 224, 220), p), srgb(244, 244, 238), feather)
        if tag == "wing":
            grey = mix(flat(srgb(112, 124, 136), p), srgb(142, 154, 164), feather)
            quill = smoothstep(.72, .92, np.sin(x * 190 + z * 40)) * smoothstep(-.02, .05, z)
            c = mix(grey, srgb(92, 102, 114), quill * .6)
            c = mix(c, white, smoothstep(.042, .062, z) * smoothstep(.55, .45, x))  # white trailing edge
            black = smoothstep(.50, .545, x + z * .35)
            c = mix(c, srgb(28, 28, 32), black)
            mirror = np.exp(-(((x - .625) / .018) ** 2 + ((z - .032) / .016) ** 2))
            c = mix(c, white, smoothstep(.4, .7, mirror))
            return mix(c, white * .93, smoothstep(.2, -.5, n[:, 1]) * (1 - black) * .85)
        mantle = smoothstep(.15, .65, n[:, 1]) * smoothstep(-.10, -.04, z) * smoothstep(.17, .10, z)
        c = mix(white, mix(flat(srgb(118, 130, 142), p), srgb(140, 150, 160), feather), mantle)
        return c

    def bump(p, n, tag):
        if tag in ("eye", "bill", "foot"):
            return fbm(p * 100) * .0003
        return fbm(p * V(150, 150, 50), 3) * .0018

    def rough(p, n, tag):
        return np.full(len(p), {"eye": .08, "bill": .35, "foot": .5}.get(tag, .72))

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- shark

SHARK_SPINE = [("head", -.62), ("hips", -.36), ("spine1", -.04), ("spine2", .28), ("spine3", .58), ("fluke", .86)]


def shark():
    m = Model("shark")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, 0, -.36))
    B("head", "hips", (0, 0, -.50))
    B("jaw", "head", (0, -.085, -.74))
    B("spine1", "hips", (0, 0, -.14))
    B("spine2", "spine1", (0, 0, .18))
    B("spine3", "spine2", (0, .005, .48))
    B("fluke", "spine3", (0, .015, .78))
    body_loft(m, "body", [
        (-1.22, .006, .004, -.022), (-1.19, .044, .026, -.020), (-1.11, .086, .052, -.012), (-.98, .128, .086, -.004),
        (-.82, .160, .125, .002), (-.64, .182, .160, .004), (-.44, .198, .192, .006), (-.20, .200, .208, .006),
        (.04, .182, .198, .004), (.28, .146, .164, .004), (.50, .104, .122, .006), (.70, .068, .082, .010),
        (.84, .048, .054, .016), (.93, .036, .044, .024), (1.00, .012, .022, .040)],
        SHARK_SPINE, sides=26, power=.92)
    m.blob("jaw", [Cone("jaw", (0, -.085, -.72), (0, -.082, -1.02), .082, .030, (1.35, .42, 1))], voxel=.009, k=.01, tris=340)
    rng = np.random.default_rng(2)
    for side in (-1, 1):
        for k in range(8):
            t = k / 7
            x = side * np.interp(t, [0, 1], [.092, .012])
            z = -.80 - .21 * t ** .8
            m.cone("tooth", "head", (x, -.070, z), (x, -.108 - rng.uniform(0, .006), z + .004), .0085, 3)
            m.cone("tooth", "jaw", (x * .92, -.074, z - .004), (x * .92, -.040, z - .006), .0070, 3)
        m.ball("eye", "head", (side * .128, .022, -.975), (.020, .025, .028))
        s = "l" if side < 0 else "r"
        B("fin_%s" % s, "hips", (side * .15, -.11, -.46))
        fin(m, "fin", [(side * .14, -.105, -.56), (side * .30, -.19, -.42), (side * .44, -.26, -.25), (side * .54, -.305, -.08)],
            [(side * .14, -.125, -.28), (side * .29, -.20, -.22), (side * .43, -.265, -.13), (side * .545, -.308, -.065)],
            [.030, .018, .010, .002], [{"hips": .5, "fin_%s" % s: .5}] + [{"fin_%s" % s: 1}] * 3, normal=(side * .45, 1, 0))
        fin(m, "fin", [(side * .06, -.12, .24), (side * .13, -.21, .36), (side * .17, -.245, .44)],
            [(side * .06, -.11, .44), (side * .125, -.205, .44), (side * .172, -.248, .455)],
            [.015, .008, .002], [{"spine2": 1}] * 3, normal=(side * .7, .7, 0), sides=8)
        fin(m, "fin", [(side * .03, .02, .80), (side * .085, .015, .90), (side * .12, .012, .96)],
            [(side * .025, .02, .95), (side * .08, .016, .97), (side * .12, .012, .975)],
            [.010, .006, .002], [{"spine3": 1}] * 3, normal=(0, 1, 0), sides=6)
    # first dorsal, second dorsal, anal
    fin(m, "fin", [(0, .17, -.24), (0, .30, -.14), (0, .43, -.02), (0, .52, .11)],
        [(0, .17, .17), (0, .27, .11), (0, .39, .09), (0, .515, .13)], [.040, .022, .012, .002],
        [{"spine1": 1}] * 4)
    fin(m, "fin", [(0, .11, .46), (0, .175, .53), (0, .215, .63)], [(0, .085, .66), (0, .125, .63), (0, .21, .645)],
        [.016, .009, .002], [{"spine3": 1}] * 3, sides=8)
    fin(m, "fin", [(0, -.095, .46), (0, -.16, .53), (0, -.20, .63)], [(0, -.07, .66), (0, -.11, .63), (0, -.195, .645)],
        [.016, .009, .002], [{"spine3": 1}] * 3, sides=8)
    # caudal fin: long upper lobe, shorter lower
    fin(m, "tail", [(0, .03, .84), (0, .18, .99), (0, .34, 1.13), (0, .47, 1.27), (0, .55, 1.40)],
        [(0, .02, 1.07), (0, .14, 1.12), (0, .29, 1.22), (0, .43, 1.31), (0, .545, 1.41)],
        [.032, .022, .016, .009, .002], [{"fluke": 1}] * 5)
    fin(m, "tail", [(0, -.01, .84), (0, -.12, .96), (0, -.21, 1.03), (0, -.29, 1.14)],
        [(0, .03, 1.07), (0, -.07, 1.08), (0, -.18, 1.10), (0, -.288, 1.15)],
        [.028, .018, .010, .002], [{"fluke": 1}] * 4)

    def gills(p):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        out = np.zeros(len(p))
        for k in range(5):
            at = -.70 + k * .052 + (y + .02) ** 2 * 1.6
            out = np.maximum(out, np.exp(-((z - at) / .0065) ** 2))
        return out * smoothstep(.10, .15, x) * smoothstep(.11, .05, np.abs(y + .01))

    def mouth(p):
        x, y, z = p[:, 0], p[:, 1], p[:, 2]
        line = y - (-.068 - .03 * np.clip((z + .9) / .2, -1, 1))
        return np.exp(-(line / .006) ** 2) * smoothstep(-.70, -.74, z) * smoothstep(-1.12, -1.07, z)

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(6, 7, 9), p)
        if tag == "tooth":
            return flat(srgb(226, 222, 206), p)
        y, z = p[:, 1], p[:, 2]
        top = mix(flat(srgb(78, 90, 98), p), srgb(104, 114, 120), fbm(p * 9, 1))
        top = mix(top, srgb(66, 74, 82), smoothstep(.55, .85, fbm(p * 45, 2)) * .5)
        belly = mix(flat(srgb(214, 218, 214), p), srgb(196, 200, 196), fbm(p * 20, 3))
        if tag in ("fin", "tail"):
            under = smoothstep(.1, -.6, n[:, 1]) * (y < 0) * (tag == "fin")
            c = mix(top, belly, under * .8)
            # dusky tips
            tip = np.clip(smoothstep(.40, .50, y) + smoothstep(-.25, -.29, y) + smoothstep(.46, .53, np.abs(p[:, 0])), 0, 1)
            return mix(c, srgb(22, 26, 30), tip * .9)
        line = -.035 + .03 * np.sin(z * 4.0) + (fbm(p * 14, 5) - .5) * .02
        c = mix(belly, top, smoothstep(-.035, .035, y - line))
        if tag == "jaw":
            c = mix(belly, srgb(176, 96, 92), smoothstep(.55, .9, n[:, 1]))
        c = mix(c, srgb(36, 40, 46), gills(p) * .85)
        c = mix(c, srgb(30, 24, 26), mouth(p) * .9)
        nostril = np.exp(-(((np.abs(p[:, 0]) - .045) / .018) ** 2 + ((z + 1.12) / .006) ** 2 + ((y + .045) / .03) ** 2))
        return mix(c, srgb(30, 30, 32), smoothstep(.3, .8, nostril))

    def bump(p, n, tag):
        if tag in ("eye", "tooth"):
            return np.zeros(len(p))
        return fbm(p * 130, 4) * .0009 - gills(p) * .006 - mouth(p) * .005

    def rough(p, n, tag):
        return np.full(len(p), {"eye": .05, "tooth": .3}.get(tag, .42))

    m.build(OUT, 1024, paint, rough, bump)


# ------------------------------------------------------------------- grouper

def grouper():
    m = Model("grouper")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, 0, -.14))
    B("head", "hips", (0, 0, -.18))
    B("jaw", "head", (0, -.06, -.30))
    B("spine1", "hips", (0, 0, .02))
    B("spine2", "spine1", (0, 0, .18))
    B("fluke", "spine2", (0, 0, .32))
    spine = [("head", -.26), ("hips", -.12), ("spine1", .06), ("spine2", .22), ("fluke", .36)]
    body_loft(m, "body", [
        (-.48, .012, .008, .004), (-.455, .055, .040, .010), (-.40, .082, .080, .016), (-.32, .100, .125, .018),
        (-.21, .112, .160, .014), (-.08, .112, .172, .008), (.06, .096, .156, .004), (.18, .070, .120, .002),
        (.27, .042, .078, .002), (.34, .024, .056, .002), (.37, .008, .040, .002)], spine, sides=22, power=.9)
    m.blob("jaw", [Cone("jaw", (0, -.058, -.29), (0, -.032, -.485), .058, .020, (1.35, .55, 1))], voxel=.007, k=.01, tris=300)
    for side in (-1, 1):
        m.ball("eye", "head", (side * .074, .062, -.375), (.020, .025, .025))
        m.ball("pupil", "head", (side * .092, .063, -.377), (.006, .014, .014), seg=6)
        s = "l" if side < 0 else "r"
        B("fin_%s" % s, "hips", (side * .10, -.03, -.20))
        fin(m, "fin", [(side * .100, -.005, -.215), (side * .155, -.020, -.155), (side * .185, -.050, -.11), (side * .190, -.085, -.075)],
            [(side * .096, -.075, -.195), (side * .140, -.100, -.14), (side * .172, -.105, -.10), (side * .189, -.090, -.073)],
            [.010, .006, .003, .001], [{"fin_%s" % s: 1}] * 4, normal=(side, .2, .6), sides=8)
        fin(m, "fin", [(side * .03, -.13, -.20), (side * .06, -.20, -.12), (side * .065, -.215, -.08)],
            [(side * .03, -.14, -.11), (side * .055, -.19, -.08), (side * .066, -.217, -.075)],
            [.008, .004, .001], [{"hips": 1}] * 3, sides=6)
    # spiny dorsal with a notched edge, soft rear dorsal, anal, rounded tail
    z = np.linspace(-.24, .14, 13)
    base = np.interp(z, [-.24, -.08, .06, .18], [.145, .170, .150, .11])
    height = np.where(np.arange(13) % 2 == 0, .072, .046) * np.interp(z, [-.24, -.18, .14], [.45, 1, .8])
    fin(m, "fin", [(0, y - .02, a) for y, a in zip(base, z)], [(0, y + h, a + .045) for y, a, h in zip(base, z, height)],
        [.010] * 13, [chain_weights(a, spine) for a in z], sides=6)
    fin(m, "fin", [(0, .11, .14), (0, .20, .18), (0, .20, .25), (0, .075, .28)],
        [(0, .10, .18), (0, .10, .24), (0, .09, .27), (0, .065, .285)], [.009, .005, .004, .002],
        [{"spine2": 1}] * 4, sides=8)
    fin(m, "fin", [(0, -.10, .09), (0, -.18, .14), (0, -.18, .21), (0, -.065, .26)],
        [(0, -.09, .14), (0, -.095, .20), (0, -.085, .24), (0, -.055, .265)], [.009, .005, .004, .002],
        [{"spine2": 1}] * 4, sides=8)
    angles = np.linspace(-1.0, 1.0, 9)
    fin(m, "tail", [(0, np.sin(a) * .045, .34 - abs(np.sin(a)) * .01) for a in angles],
        [(0, np.sin(a) * .145, .355 + np.cos(a * 1.1) * .135) for a in angles],
        [.012] * 9, [{"fluke": 1}] * 9, sides=8)

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(196, 160, 74), p)
        if tag == "pupil":
            return flat(srgb(8, 8, 8), p)
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        c = mix(flat(srgb(104, 84, 54), p), srgb(154, 126, 80), fbm(p * 11, 2))
        blot = smoothstep(.50, .62, fbm(p * V(9, 14, 13), 7))
        c = mix(c, srgb(52, 40, 28), blot * .85)
        f1, _, ident = worley(p * 46, 4)
        c = mix(c, srgb(206, 182, 128), (f1 < .28) * (ident > .5) * .75)
        c = mix(c, srgb(194, 176, 136), smoothstep(-.02, -.12, y) * smoothstep(.0, -.5, n[:, 1]))
        if tag == "body":
            gill = np.exp(-((z + .235 - .05 * np.cos(y * 14)) / .006) ** 2) * (x > .05) * (y < .10)
            mouthline = np.exp(-((y - (-.012 + (z + .42) * -.38)) / .006) ** 2) * smoothstep(-.33, -.37, z)
            c = mix(c, srgb(30, 22, 16), np.clip(gill * .8 + mouthline, 0, 1))
        if tag == "jaw":
            c = mix(c, srgb(170, 96, 86), smoothstep(.6, .9, n[:, 1]))
        if tag in ("fin", "tail"):
            rays = smoothstep(.3, .9, np.sin(np.arctan2(y, z - .12) * 90 if tag == "tail" else z * 420))
            c = mix(c, srgb(48, 36, 24), rays * .45)
        return c

    def bump(p, n, tag):
        if tag in ("eye", "pupil"):
            return np.zeros(len(p))
        f1, f2, _ = worley(p * 85, 3)
        return smoothstep(.0, .3, f2 - f1) * .0016 + fbm(p * 40) * .001

    def rough(p, n, tag):
        return np.full(len(p), .06 if tag in ("eye", "pupil") else .38)

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- ray

def ray():
    m = Model("ray")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, 0, 0))
    B("tail1", "hips", (0, .0, .36))
    B("tail2", "tail1", (0, .0, .62))
    B("tail3", "tail2", (0, .0, .90))
    half = [0, .09, .18, .30, .44, .58, .72, .84, .94]
    lead = [-.36, -.355, -.34, -.29, -.21, -.13, -.04, .06, .16]
    trail = [.38, .34, .26, .17, .14, .14, .15, .17, .175]
    thick = [.085, .080, .060, .040, .028, .018, .011, .006, .002]
    for s, side in (("l", -1), ("r", 1)):
        B("wing_%s1" % s, "hips", (side * .15, 0, 0))
        B("wing_%s2" % s, "wing_%s1" % s, (side * .40, 0, 0))
        B("wing_%s3" % s, "wing_%s2" % s, (side * .66, 0, 0))

    def weight(x):
        s = "l" if x < 0 else "r"
        a = abs(x)
        chain = [("hips", .06), ("wing_%s1" % s, .27), ("wing_%s2" % s, .52), ("wing_%s3" % s, .80)]
        return chain_weights(a, chain)

    xs = [-h for h in half[::-1]] + half[1:]
    le = lead[::-1] + lead[1:]
    te = trail[::-1] + trail[1:]
    th = thick[::-1] + thick[1:]
    fin(m, "body", [(x, 0, z) for x, z in zip(xs, le)], [(x, 0, z) for x, z in zip(xs, te)], th,
        [weight(x) for x in xs], normal=(0, 1, 0), sides=22)
    for side in (-1, 1):
        fin(m, "horn", [(side * .085, .0, -.34), (side * .105, -.008, -.44), (side * .085, -.015, -.51)],
            [(side * .15, .0, -.33), (side * .14, -.008, -.43), (side * .09, -.015, -.515)],
            [.018, .012, .003], [{"hips": 1}] * 3, normal=(0, 1, 0), sides=8)
        m.ball("eye", "hips", (side * .175, .012, -.315), (.022, .022, .026))
    rings = []
    for k, (z, r) in enumerate([(.34, .030), (.46, .017), (.62, .010), (.78, .007), (.92, .005), (1.10, .0015)]):
        a = np.linspace(0, 2 * np.pi, 7, endpoint=False)
        rings.append(np.stack([np.cos(a) * r, np.sin(a) * r, np.full(7, z)], 1))
    m.loft("tail", rings, [chain_weights(z, [("hips", .34), ("tail1", .46), ("tail2", .72), ("tail3", .98)])
                            for z in (.34, .46, .62, .78, .92, 1.10)])
    fin(m, "fin", [(0, .02, .30), (0, .09, .40)], [(0, .02, .42), (0, .088, .41)], [.010, .002], [{"hips": 1}] * 2, sides=6)

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(10, 12, 14), p)
        x, z = np.abs(p[:, 0]), p[:, 2]
        top = mix(flat(srgb(34, 44, 52), p), srgb(54, 64, 72), fbm(p * 8, 1))
        shoulder = smoothstep(.55, .75, fbm(p * 6, 3)) * smoothstep(-.02, -.20, z) * smoothstep(.45, .25, x)
        top = mix(top, srgb(176, 186, 188), shoulder * .8)
        belly = mix(flat(srgb(220, 222, 216), p), srgb(92, 100, 106), smoothstep(.45, .75, fbm(p * 17, 5)) * smoothstep(.0, .12, z) * .8)
        belly = mix(belly, srgb(44, 52, 60), smoothstep(.6, .85, x))
        c = mix(belly, top, smoothstep(-.3, .1, n[:, 1]))
        if tag == "body":
            gill = np.zeros(len(p))
            for k in range(5):
                gill = np.maximum(gill, np.exp(-((z + .14 - k * .05 - (x - .10) ** 2) / .006) ** 2))
            c = mix(c, srgb(50, 54, 58), gill * smoothstep(.06, .09, x) * smoothstep(.19, .15, x) * (n[:, 1] < -.3))
            mouth = np.exp(-((z + .335) / .010) ** 2) * (x < .09) * (np.abs(n[:, 1]) > .2) * (n[:, 1] < .3)
            c = mix(c, srgb(20, 20, 22), mouth)
        return c

    def bump(p, n, tag):
        return fbm(p * 70, 2) * .0014

    def rough(p, n, tag):
        return np.full(len(p), .06 if tag == "eye" else .45)

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- octopus

def octopus():
    m = Model("octopus")
    B = m.bone
    B("root", None, (0, 0, 0))
    B("hips", "root", (0, .11, 0))
    B("mantle", "hips", (0, .16, .05))
    m.blob("mantle", [
        Ball("hips", (0, .11, -.01), (.115, .075, .11)),
        Cone("mantle", (0, .17, .04), (0, .29, .17), .085, .125, (1, .95, 1)),
        Ball("mantle", (0, .30, .19), (.135, .125, .155)),
        Ball("hips", (.078, .175, -.065), (.047, .044, .047)),
        Ball("hips", (-.078, .175, -.065), (.047, .044, .047)),
        Cone("hips", (.07, .09, .06), (.12, .07, .10), .030, .022),
    ], voxel=.009, k=.055, tris=2400, sigma=.03)
    for side in (-1, 1):
        m.ball("eye", "hips", (side * .112, .188, -.080), (.018, .020, .022))
        m.ball("pupil", "hips", (side * .130, .188, -.082), (.004, .006, .017), seg=6)
    rng = np.random.default_rng(5)
    for i in range(8):
        angle = (i + .5) * np.pi / 4 + .0
        d = V(np.sin(angle), 0, -np.cos(angle))
        side = V(-d[2], 0, d[0])
        curl = (1 if i % 2 else -1) * rng.uniform(.6, 1.0)
        pts, radii = [], []
        for k in range(14):
            t = k / 13
            reach = .055 + .52 * t - .09 * t ** 4
            swing = np.sin(t * 3.6) * .09 * curl * t + curl * .11 * t ** 3
            y = .085 * (1 - t) ** 1.6 + .016 * (1 - t) + .006 + .05 * max(0, t - .75) ** 1.2 * 3
            pts.append(d * reach + side * swing + V(0, y, 0))
            radii.append(.056 * (1 - t) ** 1.1 + .004)
        n = ["arm%d_%s" % (i, s) for s in "abc"]
        B(n[0], "hips", pts[1])
        B(n[1], n[0], pts[5])
        B(n[2], n[1], pts[9])
        rings, weights = [], []
        for k, (q, r) in enumerate(zip(pts, radii)):
            along = pts[min(k + 1, 13)] - pts[max(k - 1, 0)]
            along /= np.linalg.norm(along)
            right = np.cross(along, (0, 1, 0))
            right /= np.linalg.norm(right)
            up = np.cross(right, along)
            a = np.linspace(0, 2 * np.pi, 9, endpoint=False)
            rings.append(q + np.cos(a)[:, None] * right * r + np.sin(a)[:, None] * up * r * .85)
            weights.append(chain_weights(float(k), [("hips", 0), (n[0], 2), (n[1], 6), (n[2], 10)]))
        m.loft("arm", rings, weights)

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(190, 154, 88), p)
        if tag == "pupil":
            return flat(srgb(8, 10, 10), p)
        c = mix(flat(srgb(142, 66, 44), p), srgb(190, 112, 68), fbm(p * 13, 3))
        c = mix(c, srgb(92, 38, 32), smoothstep(.50, .66, fbm(p * 31, 6)) * .85)
        f1, _, ident = worley(p * 70, 2)
        c = mix(c, srgb(230, 196, 156), (f1 < .24) * (ident > .5) * .7)
        under = smoothstep(.0, -.55, n[:, 1])
        c = mix(c, srgb(224, 182, 156), under)
        if tag == "arm":
            s1, _, _ = worley(p * 46, 9)
            sucker = smoothstep(.42, .30, s1) * smoothstep(.25, -.35, n[:, 1])
            c = mix(c, srgb(248, 226, 206), sucker)
        return c

    def bump(p, n, tag):
        if tag in ("eye", "pupil"):
            return np.zeros(len(p))
        f1, _, _ = worley(p * 70, 2)
        s1, _, _ = worley(p * 46, 9)
        return smoothstep(.5, .1, f1) * .0035 + smoothstep(.45, .25, s1) * smoothstep(.2, -.35, n[:, 1]) * .003

    def rough(p, n, tag):
        return np.full(len(p), .07 if tag in ("eye", "pupil") else .34)

    m.build(OUT, 512, paint, rough, bump)


# ------------------------------------------------------------------- whales

def _cetacean(m, stations, spine, sides):
    for name, parent, z in (("root", None, 0), ("hips", "root", spine[1][1]), ("head", "hips", spine[0][1] + .12), ("spine1", "hips", spine[2][1] - .1),
                            ("spine2", "spine1", spine[3][1] - .1), ("fluke", "spine2", spine[4][1] - .06)):
        m.bone(name, parent, (0, 0, z))
    body_loft(m, "body", stations, spine, sides=sides, power=.95)


def _flukes(m, z, y, span, chord, thick):
    """A whale's tail lies flat: two swept halves with a notch between them."""
    for side in (-1, 1):
        t = np.array([0, .30, .62, .86, 1.0])
        fin(m, "tail", [(side * span * a, y, z - chord * .55 + chord * (.10 * a + .95 * a ** 2)) for a in t],
            [(side * span * a, y, z + chord * (.42 + .05 * np.sin(a * 3) + .46 * a ** 1.5)) for a in t],
            [thick, thick * .75, thick * .5, thick * .28, thick * .05], [{"fluke": 1}] * 5, normal=(0, 1, 0), sides=10)


def dolphin():
    m = Model("dolphin")
    spine = [("head", -.72), ("hips", -.25), ("spine1", .20), ("spine2", .62), ("fluke", .98)]
    _cetacean(m, [
        (-1.22, .010, .008, -.045), (-1.205, .032, .022, -.045), (-1.13, .043, .030, -.043), (-1.05, .054, .040, -.036),
        (-1.00, .084, .080, -.010), (-.94, .118, .124, .012), (-.84, .150, .160, .018), (-.68, .180, .190, .014), (-.48, .205, .222, .008),
        (-.24, .205, .222, .004), (.02, .182, .202, .002), (.28, .140, .164, .004), (.52, .092, .122, .010), (.74, .062, .100, .016),
        (.92, .032, .066, .020), (1.02, .026, .040, .022), (1.10, .010, .012, .022)], spine, 24)
    _flukes(m, 1.04, .022, .34, .20, .026)
    fin(m, "fin", [(0, .20, -.14), (0, .29, -.02), (0, .37, .10), (0, .415, .21)], [(0, .19, .20), (0, .27, .17), (0, .355, .185), (0, .412, .225)],
        [.036, .022, .012, .002], [{"hips": .4, "spine1": .6}] * 4)
    for side in (-1, 1):
        s = "l" if side < 0 else "r"
        m.bone("fin_%s" % s, "hips", (side * .16, -.12, -.52))
        fin(m, "fin", [(side * .15, -.12, -.62), (side * .25, -.19, -.52), (side * .34, -.25, -.40), (side * .40, -.285, -.28)],
            [(side * .15, -.14, -.42), (side * .24, -.20, -.36), (side * .33, -.255, -.30), (side * .402, -.288, -.265)],
            [.030, .020, .010, .002], [{"hips": .5, "fin_%s" % s: .5}] + [{"fin_%s" % s: 1}] * 3, normal=(side * .5, 1, 0))
        m.ball("eye", "head", (side * .142, -.012, -.885), (.012, .016, .020))

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(14, 14, 18), p)
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        cape = mix(flat(srgb(86, 100, 114), p), srgb(102, 116, 128), fbm(p * 6, 1))
        flank = mix(flat(srgb(166, 178, 186), p), srgb(182, 192, 198), fbm(p * 5, 2))
        belly = flat(srgb(240, 240, 234), p)
        if tag in ("fin", "tail"):
            return mix(cape, srgb(78, 90, 102), smoothstep(.1, .35, x))
        wave = fbm(p * 4, 5) * .05
        c = mix(belly, flank, smoothstep(-.085, -.010, y + .03 * np.sin(z * 3.2) + wave - .02))
        c = mix(c, cape, smoothstep(.060, .135, y + .055 * np.cos(z * 3.6 + .5) + wave * .8))
        smile = np.exp(-((y - (-.052 + .040 * np.clip((z + .98) / .14, 0, 1) ** 1.6)) / .0055) ** 2) * smoothstep(-.80, -.86, z)
        c = mix(c, srgb(34, 38, 44), smile * .85)
        c = mix(c, srgb(52, 62, 74), np.exp(-(((y + .008) / .030) ** 2)) * smoothstep(-1.04, -.98, z) * smoothstep(-.84, -.90, z) * .6)
        blow = np.exp(-((x / .016) ** 2 + ((z + .80) / .010) ** 2)) * (y > .1)
        scars = smoothstep(.86, .95, fbm(p * V(8, 30, 7), 9))
        return mix(mix(c, srgb(24, 26, 30), blow), srgb(168, 176, 182), scars * .35)

    m.build(OUT, 512, paint, lambda p, n, tag: np.full(len(p), .05 if tag == "eye" else .38), lambda p, n, tag: fbm(p * 30, 4) * .0004)


def whale():
    """A humpback, drawn at one unit to seven metres."""
    m = Model("whale")
    spine = [("head", -.62), ("hips", -.22), ("spine1", .18), ("spine2", .54), ("fluke", .86)]
    _cetacean(m, [
        (-1.05, .012, .008, -.012), (-1.03, .045, .026, -.012), (-.97, .088, .058, -.014), (-.88, .122, .092, -.020), (-.76, .148, .128, -.028),
        (-.62, .166, .158, -.034), (-.44, .178, .182, -.034), (-.22, .180, .190, -.026), (.00, .164, .178, -.014), (.22, .132, .148, -.002),
        (.42, .092, .108, .006), (.60, .056, .072, .012), (.76, .032, .046, .016), (.88, .020, .026, .018), (.95, .008, .010, .018)], spine, 26)
    _flukes(m, .92, .018, .33, .16, .020)
    fin(m, "fin", [(0, .15, .13), (0, .19, .21), (0, .205, .27)], [(0, .13, .34), (0, .165, .31), (0, .203, .285)], [.026, .014, .002], [{"spine1": 1}] * 3)
    for side in (-1, 1):
        s = "l" if side < 0 else "r"
        m.bone("fin_%s" % s, "hips", (side * .15, -.09, -.46))
        t = np.linspace(0, 1, 9)
        fin(m, "fin", [(side * (.14 + .50 * a), -.09 - .16 * a, -.53 + .30 * a ** 1.3 + (.012 if i % 2 else 0)) for i, a in enumerate(t)],
            [(side * (.14 + .495 * a), -.095 - .16 * a, -.41 + .22 * a ** 1.2 - .03 * a) for a in t],
            list(np.interp(t, [0, .5, 1], [.024, .015, .002])), [{"hips": .5, "fin_%s" % s: .5}] + [{"fin_%s" % s: 1}] * 8, normal=(side * .3, 1, 0))
        m.ball("eye", "head", (side * .143, -.055, -.72), (.008, .010, .012), seg=6)
    rng = np.random.default_rng(4)
    knobs = [(side * rng.uniform(.01, .085), z) for z in np.linspace(-1.0, -.72, 9) for side in (-1, 1)]

    def paint(p, n, tag):
        if tag == "eye":
            return flat(srgb(10, 10, 12), p)
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        dark = mix(flat(srgb(30, 36, 42), p), srgb(50, 58, 66), fbm(p * 9, 1))
        pale = mix(flat(srgb(206, 208, 204), p), srgb(150, 156, 158), fbm(p * 12, 3))
        patch = smoothstep(.46, .58, fbm(p * 7, 6))
        if tag == "fin":
            return mix(mix(dark, pale, patch * .7), pale, smoothstep(.2, -.5, n[:, 1]))
        if tag == "tail":
            return mix(dark, pale, smoothstep(.1, -.4, n[:, 1]) * smoothstep(.30, .16, x + (fbm(p * 14, 2) - .5) * .2))
        c = mix(dark, pale, smoothstep(-.10, -.17, y + (fbm(p * 8, 8) - .5) * .09) * smoothstep(.35, .05, z))
        pleat = smoothstep(.2, .9, np.sin(np.arctan2(p[:, 0], -y) * 26)) * smoothstep(-.05, -.09, y) * smoothstep(.12, -.05, z)
        c = mix(c, srgb(26, 28, 32), pleat * .65)
        mouth = np.exp(-((y - (-.030 - .05 * np.clip((z + .95) / .25, 0, 1) ** 2)) / .0045) ** 2) * smoothstep(-.70, -.75, z)
        c = mix(c, srgb(14, 14, 16), mouth)
        f1, _, ident = worley(p * 30, 5)
        barnacle = (f1 < .22) * (ident > .72) * smoothstep(-.45, -.75, z)
        return mix(c, srgb(188, 184, 170), barnacle * .8)

    def bump(p, n, tag):
        if tag == "eye":
            return np.zeros(len(p))
        x, y, z = p[:, 0], p[:, 1], p[:, 2]
        out = fbm(p * 45, 4) * .0009
        if tag == "body":
            out += -smoothstep(.2, .9, np.sin(np.arctan2(x, -y) * 26)) * smoothstep(-.05, -.09, y) * smoothstep(.12, -.05, z) * .005
            for kx, kz in knobs:
                out += np.exp(-(((x - kx) / .009) ** 2 + ((z - kz) / .009) ** 2)) * (y > -.02) * .006
        return out

    m.build(OUT, 1024, paint, lambda p, n, tag: np.full(len(p), .05 if tag == "eye" else .36), bump)


# ------------------------------------------------------------------- eel, angler

def eel():
    m = Model("eel")
    zs = [-.45, -.18, .12, .42, .72, 1.02]
    names = ["head", "spine1", "spine2", "spine3", "spine4", "fluke"]
    m.bone("root", None, (0, 0, 0)); m.bone("hips", "root", (0, 0, -.40))
    parent = "hips"
    for name, z in zip(names, zs):
        m.bone(name, parent, (0, 0, z - .12 if name != "head" else -.52)); parent = "hips" if name == "head" else name
    m.bone("jaw", "head", (0, -.035, -.60))
    spine = list(zip(names, zs))
    body_loft(m, "body", [(-.92, .012, .010, .010), (-.90, .030, .022, .010), (-.82, .044, .038, .014), (-.70, .058, .064, .022), (-.56, .066, .088, .020), (-.40, .068, .092, .010),
                          (-.18, .064, .086, .004), (.10, .058, .080, .0), (.40, .050, .070, .0), (.70, .038, .056, .0), (.98, .022, .040, .0), (1.20, .008, .020, .0), (1.26, .002, .006, .0)], spine, sides=16)
    m.blob("jaw", [Cone("jaw", (0, -.034, -.60), (0, -.020, -.885), .044, .016, (1.1, .6, 1))], voxel=.007, k=.01, tris=220)
    z = np.linspace(-.50, 1.22, 16)
    top = np.interp(z, [-.56, -.18, .40, .98, 1.22], [.100, .088, .070, .040, .016])
    fin(m, "fin", [(0, t - .012, a) for t, a in zip(top, z)], [(0, t + .038, a + .03) for t, a in zip(top, z)], [.007] * 16, [chain_weights(a, spine) for a in z], sides=6)
    fin(m, "fin", [(0, -t * .85 + .010, a) for t, a in zip(top[7:], z[7:])], [(0, -t * .85 - .026, a + .03) for t, a in zip(top[7:], z[7:])], [.007] * 9, [chain_weights(a, spine) for a in z[7:]], sides=6)
    for side in (-1, 1):
        m.ball("eye", "head", (side * .040, .040, -.80), (.010, .013, .013), seg=8)
        for k in range(6):
            x = side * np.interp(k, [0, 5], [.036, .008]); a = -.76 - k * .026
            m.cone("tooth", "head", (x, .002, a), (x, -.022, a + .004), .0045, 3)
            m.cone("tooth", "jaw", (x * .8, -.016, a + .01), (x * .8, .008, a + .008), .0040, 3)

    def paint(p, n, tag):
        if tag == "eye": return flat(srgb(210, 206, 180), p)
        if tag == "tooth": return flat(srgb(228, 224, 206), p)
        c = mix(flat(srgb(92, 74, 30), p), srgb(136, 112, 48), fbm(p * 8, 1))
        f1, f2, _ = worley(p * V(17, 17, 13), 3)
        c = mix(c, srgb(30, 24, 14), smoothstep(.16, .04, f2 - f1) * .9)
        c = mix(c, srgb(208, 188, 120), (worley(p * 60, 7)[0] < .20) * .7)
        return mix(c, srgb(170, 86, 80), smoothstep(.6, .9, n[:, 1])) if tag == "jaw" else c

    m.build(OUT, 512, paint, lambda p, n, tag: np.full(len(p), .06 if tag == "eye" else .28), lambda p, n, tag: fbm(p * 60, 2) * .0008)


def angler():
    """What the poisoned deep made of an anglerfish: two lures, too many eyes."""
    m = Model("angler")
    B = m.bone
    B("root", None, (0, 0, 0)); B("hips", "root", (0, 0, -.05)); B("head", "hips", (0, .02, -.12)); B("jaw", "head", (0, -.10, -.14))
    B("spine1", "hips", (0, 0, .12)); B("spine2", "spine1", (0, 0, .30)); B("fluke", "spine2", (0, 0, .46))
    B("lure_a", "head", (0, .24, -.16)); B("lure_b", "lure_a", (0, .42, -.40))
    spine = [("head", -.22), ("hips", -.02), ("spine1", .18), ("spine2", .36), ("fluke", .50)]
    body_loft(m, "body", [(-.47, .105, .030, .040), (-.44, .165, .085, .050), (-.36, .205, .150, .055), (-.24, .235, .215, .040), (-.10, .230, .250, .015), (.05, .195, .220, .004),
                          (.18, .140, .165, .002), (.30, .085, .110, .002), (.40, .046, .070, .002), (.48, .022, .048, .002), (.51, .006, .030, .002)], spine, sides=26, power=.95)
    m.blob("jaw", [Cone("jaw", (0, -.13, -.13), (0, -.085, -.50), .17, .075, (1.25, .55, 1)), Ball("jaw", (0, -.055, -.53), (.05, .05, .05))], voxel=.012, k=.03, tris=520)
    rng = np.random.default_rng(3)
    for k in range(15):
        a = (k / 14 - .5) * 2.7
        x, z = np.sin(a) * .175, -.33 - np.cos(a) * .20
        L = rng.uniform(.055, .135)
        m.cone("tooth", "jaw", (x, -.065, z), (x * .96, -.065 + L, z + .015), .0095, 5)
        L = rng.uniform(.05, .11)
        m.cone("tooth", "head", (x * .94, .035, z + .035), (x * .92, .035 - L, z + .02), .0085, 5)
    for side in (-1, 1):
        for at, r in (((.165, .135, -.335), .030), ((.196, .085, -.300), .017), ((.130, .185, -.315), .014)):
            m.ball("eye", "head", (side * at[0], at[1], at[2]), (r, r, r))
        s = "l" if side < 0 else "r"
        B("fin_%s" % s, "hips", (side * .20, -.08, .02))
        fin(m, "fin", [(side * .19, -.03, -.03), (side * .29, -.02, .04), (side * .36, -.04, .12)], [(side * .18, -.14, .03), (side * .28, -.19, .12), (side * .35, -.18, .19)], [.014, .007, .002], [{"fin_%s" % s: 1}] * 3, normal=(side, .2, .5), sides=8)
        pts = [(side * .02, .22, -.16), (side * .05, .36, -.24), (side * .08, .43, -.40), (side * .10, .37, -.55), (side * .11, .27, -.63)]
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            m.cone("stalk", "lure_a" if i < 2 else "lure_b", a, b, .012 - i * .0018, 6)
        m.ball("glow", "lure_b", (side * .11, .255, -.64), (.030, .040, .030))
    z = np.linspace(.02, .36, 7)
    fin(m, "fin", [(0, np.interp(a, [0, .36], [.21, .08]) - .02, a) for a in z], [(0, np.interp(a, [0, .36], [.21, .08]) + (.09 if i % 2 else .05), a + .05) for i, a in enumerate(z)], [.009] * 7, [chain_weights(a, spine) for a in z], sides=6)
    angles = np.linspace(-1.0, 1.0, 9)
    fin(m, "tail", [(0, np.sin(a) * .045, .46) for a in angles], [(0, np.sin(a) * .20, .50 + np.cos(a) * .17 + (.03 if i % 2 else 0)) for i, a in enumerate(angles)], [.012] * 9, [{"fluke": 1}] * 9, sides=8)

    def paint(p, n, tag):
        if tag == "eye": return flat(srgb(150, 235, 215), p)
        if tag == "glow": return flat(srgb(170, 255, 225), p)
        if tag == "tooth": return flat(srgb(206, 200, 176), p)
        c = mix(flat(srgb(40, 30, 34), p), srgb(74, 52, 50), fbm(p * 9, 1))
        c = mix(c, srgb(104, 62, 60), smoothstep(.55, .75, fbm(p * 21, 4)) * .6)
        f1, _, ident = worley(p * 17, 6)
        c = mix(c, srgb(70, 220, 190), (f1 < .15) * (ident > .55) * .9)
        return mix(c, srgb(132, 58, 62), smoothstep(.5, .9, n[:, 1])) if tag == "jaw" else c

    def bump(p, n, tag):
        if tag in ("eye", "glow", "tooth"): return np.zeros(len(p))
        f1, f2, _ = worley(p * 26, 8)
        return fbm(p * 30, 2) * .004 + smoothstep(.0, .25, f2 - f1) * .002

    m.build(OUT, 512, paint, lambda p, n, tag: np.full(len(p), .08 if tag in ("eye", "glow") else .42), bump)


ALL = {f.__name__: f for f in (boar, crocodile, crab, turtle, gull, shark, grouper, ray, octopus, dolphin, whale, eel, angler)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in (sys.argv[1:] or ALL):
        ALL[name]()
