"""Draws the leaf sprays and bark used by the forest trees. Original artwork.

Spray channels: R light and shade on each leaf, G veins, B twig, A coverage.
The shader supplies the colour, so one spray serves young and old leaves.
Bark: a tiling height field turned into albedo (grey) and a normal map.
"""
import math, sys
import numpy as np
from PIL import Image, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "textures/foliage"
N = 1024
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N


def paint(canvas, base, angle, length, width, shape, tone, curl):
    """One leaf over everything already painted; soft shadow falls below it."""
    c, s = math.cos(angle), math.sin(angle)
    dx, dy = xx - base[0], yy - base[1]
    along = (dx * s - dy * c) / length
    side = (dx * c + dy * s) - curl * length * along * along
    a = np.clip(along, 0, 1)
    half = width * np.power(np.clip(np.sin(np.pi * np.power(a, shape)), 0, 1), .85) + 1e-6
    inside = np.clip((half - np.abs(side)) * N / 1.4 + .5, 0, 1) * (along > 0) * (along < 1)
    near = np.clip(1.25 - np.abs(side) / (half + .012), 0, 1) * (along > -.05) * (along < 1.08)
    canvas[0] *= 1 - .42 * near * canvas[3]
    q = side / half
    fold = .5 + .30 * np.tanh(q * 5) + .16 * (1 - q * q)
    ribs = np.sin((along * 13 - np.abs(q) * 2.3) * 2 * np.pi)
    vein = np.clip(1 - np.abs(side) * N / 2.6, 0, 1) + .32 * np.clip(ribs - .72, 0, 1) * 3 * (np.abs(q) < .93)
    light = tone * (.62 + .5 * fold) * (.86 + .14 * a) + .05 * ribs * (np.abs(q) < .95)
    for i, v in enumerate((light, np.clip(vein, 0, 1), np.zeros_like(a))):
        canvas[i] = canvas[i] * (1 - inside) + v * inside
    canvas[3] = np.maximum(canvas[3], inside)


def twig(canvas, a, b, w0, w1):
    a, b = np.array(a), np.array(b)
    d = b - a
    t = np.clip(((xx - a[0]) * d[0] + (yy - a[1]) * d[1]) / (d @ d), 0, 1)
    dist = np.hypot(xx - a[0] - t * d[0], yy - a[1] - t * d[1])
    w = w0 + (w1 - w0) * t
    m = np.clip((w - dist) * N / 1.4 + .5, 0, 1)
    for i, v in enumerate((.75, 0, 1)):
        canvas[i] = canvas[i] * (1 - m) + v * m
    canvas[3] = np.maximum(canvas[3], m)


def spray(name, kind, seed):
    rng = np.random.default_rng(seed)
    canvas = [np.full((N, N), .55, np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)]
    stems = [((.5, .99), (.5, .30))]
    for k, (y, ang, ln) in enumerate([(.86, -.95, .36), (.78, .95, .38), (.64, -.80, .36), (.56, .82, .34), (.44, -.6, .26), (.38, .62, .24)]):
        stems.append(((.5, y), (.5 + math.sin(ang) * ln, y - math.cos(ang) * ln)))
    for a, b in stems:
        twig(canvas, a, b, .0065 if a[1] > .9 else .004, .002)
    leaves = []
    for a, b in stems:
        axis = math.atan2(b[0] - a[0], a[1] - b[1])
        count = {"broad": 6, "long": 7, "palm": 3}[kind]
        for i in range(count + 1):
            t = .30 + .70 * i / count
            at = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            turn = axis + (0 if i == count else (1 if i % 2 else -1) * rng.uniform(.65, 1.05))
            leaves.append((at, turn))
    rng.shuffle(leaves)
    for at, turn in leaves:
        tone = rng.uniform(.66, 1.0)
        if kind == "broad":
            paint(canvas, at, turn, rng.uniform(.135, .18), rng.uniform(.036, .046), .72, tone, rng.uniform(-.12, .12))
        elif kind == "long":
            paint(canvas, at, turn, rng.uniform(.17, .23), rng.uniform(.021, .027), .85, tone, rng.uniform(-.25, .25))
        else:
            for f in range(7):
                paint(canvas, at, turn + (f - 3) * .42, .125 * (1 - .07 * abs(f - 3)), .019, .95, tone * rng.uniform(.9, 1.05), 0)
    img = np.stack([np.clip(c, 0, 1) for c in canvas], -1)
    # Fade out anything that touches the border so cards never show an edge.
    edge = np.minimum(np.minimum(xx, 1 - xx), yy)
    img[..., 3] *= np.clip(edge * N / 3, 0, 1)
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}.png")


def tile_noise(shape, cells, rng):
    gy, gx = cells
    grid = rng.random((gy, gx))
    y = np.linspace(0, gy, shape[0], endpoint=False)
    x = np.linspace(0, gx, shape[1], endpoint=False)
    y0, x0 = y.astype(int), x.astype(int)
    fy, fx = y - y0, x - x0
    fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None]
    g = lambda a, b: grid[np.ix_(a % gy, b % gx)]
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy


def bark():
    rng = np.random.default_rng(41)
    shape = (1024, 512)
    warp = (tile_noise(shape, (5, 4), rng) - .5) * 60 + (tile_noise(shape, (17, 9), rng) - .5) * 22
    def warped(field):
        idx = (np.arange(shape[1])[None] + warp).astype(int) % shape[1]
        return np.take_along_axis(field, idx, 1)
    # Cracks follow the level lines of stretched noise: long, forking, vertical.
    plates = np.abs(warped(tile_noise(shape, (6, 12), rng)) * 2 - 1)
    fine = np.abs(warped(tile_noise(shape, (19, 30), rng)) * 2 - 1)
    cracks = np.clip(plates * 3.4, 0, 1) ** .7 * .66 + np.clip(fine * 2.6, 0, 1) * .30
    cross = tile_noise(shape, (60, 16), rng)
    grain = tile_noise(shape, (180, 128), rng) * .6 + tile_noise(shape, (400, 250), rng) * .4
    h = np.clip(cracks + (cross - .5) * .16 + (grain - .5) * .16, 0, 1)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 4.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 4.0
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    tone = np.clip(.16 + .84 * np.power(h, 1.25) + (tile_noise(shape, (6, 5), rng) - .5) * .22, 0, 1)
    Image.fromarray((tone * 255).astype(np.uint8), "L").save(f"{OUT}/bark_tone.png")
    Image.fromarray(((n * .5 + .5) * 255).astype(np.uint8), "RGB").save(f"{OUT}/bark_normal.png")


spray("spray_broad", "broad", 3)
spray("spray_long", "long", 5)
spray("spray_palm", "palm", 9)
bark()


def forest_floor():
    """Tiling leaf litter: fallen leaves of every age on dark soil, with twigs."""
    size = 1024
    rng = np.random.default_rng(77)
    soil = tile_noise((size, size), (40, 40), rng) * .5 + tile_noise((size, size), (150, 150), rng) * .5
    rgb = np.stack([.15 + .13 * soil, .105 + .095 * soil, .065 + .06 * soil], -1).astype(np.float32)
    height = (soil * .25).astype(np.float32)
    browns = np.array([[.36, .22, .10], [.27, .165, .085], [.43, .30, .14], [.20, .125, .07], [.33, .27, .12], [.22, .25, .09], [.47, .36, .19]])
    for i in range(620):
        length = rng.uniform(26, 62)
        r = int(length * 1.25)
        cx, cy = rng.integers(0, size, 2)
        gy, gx = np.mgrid[-r:r, -r:r].astype(np.float32)
        ang = rng.uniform(0, 2 * np.pi)
        along = (gx * math.cos(ang) + gy * math.sin(ang)) / length + .5
        side = -gx * math.sin(ang) + gy * math.cos(ang) - rng.uniform(-9, 9) * (along - .5) ** 2 * 3
        wide = length * rng.uniform(.16, .27)
        half = wide * np.clip(np.sin(np.pi * np.clip(along, 0, 1) ** .8), 0, 1) ** .85 + 1e-4
        inside = np.clip((half - np.abs(side)) / 1.2 + .5, 0, 1) * (along > 0) * (along < 1)
        shadow = np.clip(1.35 - np.abs(side - 2.5) / (half + 4), 0, 1) * (along > -.06) * (along < 1.06)
        ys, xs = np.arange(cy - r, cy + r) % size, np.arange(cx - r, cx + r) % size
        at = np.ix_(ys, xs)
        base = browns[rng.integers(len(browns))] * rng.uniform(.65, 1.1)
        rib = np.clip(1 - np.abs(side) / 1.4, 0, 1) * .35 + .10 * np.sin((along * 15 - np.abs(side / half) * 2) * 2 * np.pi)
        fold = .88 + .22 * np.tanh(side / half * 3)
        patch = rgb[at] * (1 - .5 * shadow[..., None])
        rgb[at] = patch * (1 - inside[..., None]) + np.clip(base * (fold + rib)[..., None], 0, 1) * inside[..., None]
        top = height[at].max() * .35 + .35 + .18 * (1 - np.clip(np.abs(side / half), 0, 1) ** 2)
        height[at] = height[at] * (1 - inside) + top * inside
    height = height / height.max()
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 5
    n = np.stack([-dx, dy, np.ones_like(height)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB").save(f"{OUT}/forest_floor.jpg", quality=88)
    Image.fromarray(((n * .5 + .5) * 255).astype(np.uint8), "RGB").save(f"{OUT}/forest_floor_normal.jpg", quality=90)


def turf():
    """Tiling short grass seen from above: thousands of blades, lit at the tips."""
    size = 1024
    rng = np.random.default_rng(12)
    from PIL import ImageDraw
    big = Image.new("RGB", (size, size), (26, 32, 12))
    d = ImageDraw.Draw(big)
    for i in range(26000):
        x, y = rng.uniform(0, size, 2)
        a = rng.uniform(0, 2 * np.pi)
        ln = rng.uniform(12, 34)
        k = .35 + .75 * i / 26000
        g = np.array([rng.uniform(52, 98), rng.uniform(88, 128), rng.uniform(24, 44)]) * k
        if rng.random() < .10:
            g = np.array([142, 122, 66]) * k
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                if -40 < x + ox < size + 40 and -40 < y + oy < size + 40:
                    d.line([(x + ox, y + oy), (x + ox + math.cos(a) * ln, y + oy + math.sin(a) * ln)], fill=tuple(int(v) for v in g), width=2 if rng.random() < .6 else 3)
    big.save(f"{OUT}/turf.jpg", quality=88)


forest_floor()
turf()


def frond():
    """A fern frond: paired leaflets shortening to the tip (same channels as a spray)."""
    rng = np.random.default_rng(19)
    canvas = [np.full((N, N), .5, np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)]
    twig(canvas, (.5, .995), (.5, .03), .007, .002)
    pairs = 24
    for i in range(pairs):
        t = .10 + .88 * i / pairs
        length = .43 * math.sin(math.pi * min(1, t * .80 + .20) ** 1.0) ** .8 * (1 if i > 1 else .8) + .02
        for side in (-1, 1):
            paint(canvas, (.5, 1 - t * .965), side * (1.28 - .45 * t), length, .0165, .62, rng.uniform(.68, .98), side * -.10)
    img = np.clip(np.stack(canvas, -1), 0, 1)
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").resize((512, 512), Image.LANCZOS).save(f"{OUT}/frond.png")


frond()


def real_spray(name, seed):
    """Leaves drawn after the real trees: how they sit on the twig matters most.
    mango: long leathery leaves in whorls at the twig ends, hanging down;
    apple: oval saw-toothed leaves in small spurs along a grey twig;
    neem: feathery compound leaves, curved toothed leaflets in pairs;
    jack: big glossy oval leaves, widest past the middle;
    strand: a hanging cord of the lantern willow with small leaves and lights."""
    rng = np.random.default_rng(seed)
    canvas = [np.full((N, N), .55, np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)]
    leaf = lambda *a: paint(canvas, *a)
    if name == "mango":
        ends = [(.5, .42), (.26, .56), (.75, .60)]
        for e in ends:
            twig(canvas, (.5, .99), e, .008, .005)
        for ex, ey in ends:
            for k in rng.permutation(11):
                turn = (k - 5) * .50 + rng.uniform(-.12, .12)
                ln = rng.uniform(.27, .35) * (1 if abs(turn) < 1.9 else .86)
                leaf((ex, ey), turn, ln, ln * .115, .92, rng.uniform(.62, 1), math.copysign(.24, turn) + rng.uniform(-.06, .06))
    elif name == "apple":
        spurs = [(.5, .30), (.34, .46), (.67, .42), (.27, .68), (.74, .66), (.5, .60)]
        for e in spurs:
            twig(canvas, (.5, .99), e, .010, .004)
        for ex, ey in spurs:
            for k in range(6):
                ln = rng.uniform(.125, .165)
                leaf((ex, ey), k * 1.047 + rng.uniform(-.3, .3), ln, ln * .30, .78, rng.uniform(.6, 1), rng.uniform(-.15, .15))
    elif name == "neem":
        for ang, ln, y in [(-1.15, .44, .86), (1.15, .44, .82), (-.55, .60, .70), (.58, .60, .68), (0.02, .66, .74)]:
            b = (.5 + math.sin(ang) * ln * .92, y - math.cos(ang) * ln)
            twig(canvas, (.5, y), b, .0042, .002)
            axis = math.atan2(b[0] - .5, y - b[1])
            for i in range(9):
                t = .16 + .84 * i / 8
                at = (.5 + (b[0] - .5) * t, y + (b[1] - y) * t)
                for side in (-1, 1):
                    l = .115 * (1 - .35 * abs(t - .5))
                    leaf(at, axis + side * (1.05 if i < 8 else .3), l, .0135, .72, rng.uniform(.62, 1), side * -.34)
        twig(canvas, (.5, .99), (.5, .66), .008, .005)
    elif name == "jack":
        ends = [(.5, .40), (.27, .58), (.73, .56)]
        for e in ends:
            twig(canvas, (.5, .99), e, .011, .007)
        for ex, ey in ends:
            for k in rng.permutation(7):
                ln = rng.uniform(.22, .27)
                leaf((ex, ey), (k - 3) * .74 + rng.uniform(-.15, .15), ln, ln * .26, 1.35, rng.uniform(.62, 1), rng.uniform(-.1, .1))
    else:
        for x0 in (.18, .5, .82):
            top, low = (x0, .0), (x0 + rng.uniform(-.05, .05), .97 - rng.uniform(0, .25))
            twig(canvas, low, top, .0035, .006)
            for i in range(24):
                t = i / 24
                at = (top[0] + (low[0] - top[0]) * t, top[1] + (low[1] - top[1]) * t)
                leaf(at, math.pi + (1 if i % 2 else -1) * rng.uniform(.45, .8), rng.uniform(.055, .085), .0085, .8, rng.uniform(.6, 1), .1)
    img = np.clip(np.stack(canvas, -1), 0, 1)
    edge = np.minimum(np.minimum(xx, 1 - xx), yy if name != "strand" else np.ones_like(yy))
    img[..., 3] *= np.clip(edge * N / 3, 0, 1)
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").resize((512, 512), Image.LANCZOS).save(f"{OUT}/spray_{name}.png")


for index, tree in enumerate(("mango", "apple", "neem", "jack", "strand")):
    real_spray(tree, 60 + index)
