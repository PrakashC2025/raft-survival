"""Generate soft smoke, fire, flash and scorch sprites for combat effects.

Fractal noise shaped by hand, no third-party art: CC0 project textures.
Requires numpy, scipy and Pillow.  python tools/generate_combat_textures.py
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

OUT = Path(__file__).resolve().parents[1] / "textures" / "fx"
N = 192


def fractal(rng, n, base=3, octaves=6):
    total = np.zeros((n, n))
    amp = 1.0
    for o in range(octaves):
        cells = base * 2 ** o + 3
        grid = rng.random((cells, cells))
        total += amp * ndimage.zoom(grid, (n + 8) / (cells - 1), order=3)[4:n + 4, 4:n + 4]
        amp *= .52
    return (total - total.min()) / (total.max() - total.min())


def polar(n):
    y, x = np.mgrid[0:n, 0:n]
    x = (x + .5) / n * 2 - 1
    y = (y + .5) / n * 2 - 1
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def save(name, rgb, a):
    img = np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])
    Image.fromarray((img * 255).round().astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)


def smoke(rng):
    x, y, r, _ = polar(N)
    f = fractal(rng, N)
    body = np.clip((1.02 - r - (1 - f) * .62) * 2.6, 0, 1)
    body = body * body * (3 - 2 * body)
    h = ndimage.gaussian_filter(body * (.6 + f * .8), 1.6)
    gy, gx = np.gradient(h)
    light = np.clip(.56 + (-gx * .35 - gy * .8) * 13, .12, 1)
    return np.dstack([light] * 3), body * .95


def fire(rng):
    x, y, r, _ = polar(N)
    f = fractal(rng, N, 4)
    heat = np.clip((1.0 - r - (1 - f) * .75) * 2.4, 0, 1)
    rgb = np.dstack([np.clip(heat * 2.6, 0, 1), np.clip(heat * 1.7 - .22, 0, 1) ** 1.25, np.clip(heat * 1.5 - .75, 0, 1)])
    return rgb, np.clip(heat * 2.2, 0, 1)


def atlas(name, make, seed):
    sheets = [make(np.random.default_rng(seed + i)) for i in range(4)]
    rgb = np.vstack([np.hstack([sheets[0][0], sheets[1][0]]), np.hstack([sheets[2][0], sheets[3][0]])])
    a = np.vstack([np.hstack([sheets[0][1], sheets[1][1]]), np.hstack([sheets[2][1], sheets[3][1]])])
    save(name, rgb, a)


def flash(seed):
    rng = np.random.default_rng(seed)
    x, y, r, a = polar(N)
    rays = np.zeros((N, N))
    for k in range(9):
        at = rng.uniform(-np.pi, np.pi)
        width = rng.uniform(.05, .16)
        reach = rng.uniform(.45, .98)
        d = np.abs(np.angle(np.exp(1j * (a - at))))
        rays += np.exp(-(d / width) ** 2) * np.clip(1 - r / reach, 0, 1) ** 1.4
    f = fractal(rng, N, 5)
    v = np.clip(rays * (.55 + f * .8) + np.exp(-(r / .20) ** 2) * 1.6, 0, 1.6) * np.clip((1 - r) * 5, 0, 1)
    return np.dstack([np.clip(v * 1.8, 0, 1), np.clip(v * 1.25 - .05, 0, 1), np.clip(v * 1.2 - .42, 0, 1)]), np.clip(v * 1.6, 0, 1)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    atlas("smoke", smoke, 11)
    atlas("fire", fire, 31)
    save("flash", *flash(5))
    x, y, r, a = polar(96)
    glow = np.exp(-(r / .30) ** 2) * .8 + np.exp(-(r / .11) ** 2)
    glow *= np.clip((1 - r) * 4, 0, 1)
    save("glow", np.ones((96, 96, 3)), glow)
    rng = np.random.default_rng(77)
    x, y, r, a = polar(96)
    f = fractal(rng, 96, 5)
    mark = np.clip((.82 - r - (1 - f) * .5) * 3, 0, 1)
    hole = np.clip((.16 - r) * 14, 0, 1)
    save("scorch", np.zeros((96, 96, 3)) + .025, np.clip(mark * .7 + hole, 0, 1))


if __name__ == "__main__":
    main()
