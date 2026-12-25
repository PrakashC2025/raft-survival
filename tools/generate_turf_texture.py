"""Draws the meadow turf and its normal map. Original artwork.

Usage: python3 tools/generate_turf_texture.py [output folder]
"""
import math, sys
import numpy as np
from PIL import Image, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "textures/foliage"


def turf():
    """Tiling meadow turf from above: curved, tapering blades that lie in soft
    swirls over thatch and soil, with clover here and there. Drawn at twice the
    size. The height of each blade becomes the normal map."""
    from PIL import ImageDraw
    size, up = 1024, 2
    big = size * up
    rng = np.random.default_rng(12)
    colour = Image.new("RGB", (big, big), (44, 38, 22))
    height = Image.new("L", (big, big), 20)
    dc, dh = ImageDraw.Draw(colour), ImageDraw.Draw(height)
    waves = [(rng.integers(1, 4), rng.integers(1, 4), rng.uniform(0, 6.28), rng.uniform(.5, 1.0)) for _ in range(5)]

    def swirl(x, y):
        return sum(w * math.sin(2 * math.pi * (i * x + j * y) / big + p) for i, j, p, w in waves)

    def both(draw, points, fill):
        xs, ys = [q[0] for q in points], [q[1] for q in points]
        for ox in (-big, 0, big):
            for oy in (-big, 0, big):
                if max(xs) + ox > 0 and min(xs) + ox < big and max(ys) + oy > 0 and min(ys) + oy < big:
                    draw.polygon([(x + ox, y + oy) for x, y in points], fill=fill)

    total = 30000
    for i in range(total):
        level = i / total
        x, y = rng.uniform(0, big, 2)
        flow = swirl(x, y)
        a = flow * 1.5 + rng.normal(0, .85)
        ln = rng.uniform(34, 104) * (.8 + .4 * level)
        w = rng.uniform(2.6, 5.2)
        bend = rng.normal(0, .55)
        lush = .5 + .5 * math.sin(flow * 1.9 + 1.0)
        green = np.array([rng.uniform(74, 104) + 9 * (1 - lush), rng.uniform(98, 124) + 4 * lush, rng.uniform(38, 56)])
        pick = rng.random()
        if pick < .10:
            green = np.array([150, 132, 84]) * rng.uniform(.8, 1.05)      # straw
        elif pick < .16:
            green = np.array([104, 84, 52]) * rng.uniform(.7, 1.0)        # old thatch
        tone = .42 + .62 * level
        steps = 5
        spine = []
        px, py, pa = x, y, a
        for k in range(steps + 1):
            spine.append((px, py, pa))
            px += math.cos(pa) * ln / steps
            py += math.sin(pa) * ln / steps
            pa += bend / steps
        for k in range(steps):
            (x0, y0, a0), (x1, y1, a1) = spine[k], spine[k + 1]
            w0, w1 = w * (1 - (k / steps) ** 2), w * (1 - ((k + 1) / steps) ** 2)
            t = (k + .5) / steps
            left = [(x0 - math.sin(a0) * w0, y0 + math.cos(a0) * w0), (x1 - math.sin(a1) * w1, y1 + math.cos(a1) * w1), (x1, y1), (x0, y0)]
            right = [(x0 + math.sin(a0) * w0, y0 - math.cos(a0) * w0), (x1 + math.sin(a1) * w1, y1 - math.cos(a1) * w1), (x1, y1), (x0, y0)]
            for half, fold in ((left, 1.07), (right, .88)):
                c = green * tone * (.74 + .36 * t) * fold
                both(dc, half, tuple(int(min(255, v)) for v in c))
            lift = int(255 * min(1, (.18 + .62 * level) * (.72 + .4 * math.sin(math.pi * min(1, t + .15)))))
            both(dh, left[:2] + right[1::-1], lift)
        if rng.random() < .005 and level > .5:                             # clover
            for leaf in range(3):
                ca = a + leaf * 2.094
                cx, cy, r = x + math.cos(ca) * 9, y + math.sin(ca) * 9, 9.5
                ring = [(cx + math.cos(q * .5236) * r, cy + math.sin(q * .5236) * r) for q in range(12)]
                both(dc, ring, tuple(int(v * tone) for v in (74, 110, 50)))
                both(dh, ring, 215)
    h = np.asarray(height.resize((size, size), Image.LANCZOS), np.float32) / 255
    rgb = np.asarray(colour.resize((size, size), Image.LANCZOS), np.float32) / 255
    wrap = np.pad(h, 32, mode="wrap")
    soft = np.asarray(Image.fromarray((wrap * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(7)), np.float32)[32:-32, 32:-32] / 255
    rgb *= np.clip(1 + (h - soft) * .85, .55, 1.25)[..., None]
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB").save(f"{OUT}/turf.jpg", quality=90)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.4
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.4
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype(np.uint8), "RGB").save(f"{OUT}/turf_normal.jpg", quality=90)


turf()
