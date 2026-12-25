"""Voices of the sea (audio/sea): dolphin whistles and clicks, a humpback's
song, the growl of a sea quake, gas breaking out of the floor, a heavy breach.
Synthesized from seeded noise and sweeps; CC0 project audio."""
import sys; from pathlib import Path
import numpy as np; from scipy import signal
sys.argv = [sys.argv[0]]
exec(Path(__file__).with_name("generate_real_audio.py").read_text().split("def blast(")[0])
OUT = Path(__file__).resolve().parents[1] / "audio" / "sea"
def tone(f, amp, harm=(1,)): ph = 2 * np.pi * np.cumsum(f) / R; return sum(g * np.sin(ph * (k + 1)) for k, g in enumerate(harm)) * amp
def far(x, s, wet, seed=1):
    rng = np.random.default_rng(seed); ir = rng.standard_normal(n_(s)) * np.exp(-tt(s) / (s * .28)); ir = band(ir, 60, 2600); w = signal.fftconvolve(x, ir)[:len(x)]; return x + w / (np.abs(w).max() + 1e-9) * np.abs(x).max() * wet
def dolphin(i):
    rng = np.random.default_rng(i); x = np.zeros(n_(1.5)); s = rng.uniform(.45, .7); u = tt(s) / s
    f = 6200 + 3600 * np.sin(np.pi * (u * rng.uniform(1.0, 2.2) + rng.uniform(0, 1))) + 900 * u; add(x, tone(f, np.sin(np.pi * u) ** .6, (1, .18)), .05, .5)
    t0 = .6
    for k in range(38): add(x, burst(rng, .012, 3500, 15000, .0009), t0, .55 * np.sin(np.pi * (k + 1) / 40)); t0 += .030 - .024 * (k / 38)
    save(f"dolphin{i}", far(x, .7, .5, i), .6, rate=22050)
def whale():
    x = np.zeros(n_(9.0))
    for at, s, a, b, v in ((.1, 2.2, 190, 420, 5), (2.6, 1.6, 520, 240, 7), (4.4, 2.6, 130, 330, 4), (7.0, 1.3, 610, 380, 9)):
        u = tt(s) / s; f = a + (b - a) * u ** 1.4 + 14 * np.sin(2 * np.pi * v * tt(s)); add(x, tone(f, np.sin(np.pi * u) ** .8, (1, .42, .22, .10)), at, .5)
    save("whale_song", far(x, 3.0, 1.1), .7, .4, 22050)
def quake():
    rng = np.random.default_rng(9); s = 7.0; u = tt(s) / s; e = np.clip(u / .12, 0, 1) * (1 - u) ** .8
    x = band(rng.standard_normal(n_(s)), 26, 95) * e * 5 + band(rng.standard_normal(n_(s)), 90, 420) * e * (.4 + .6 * np.abs(band(rng.standard_normal(n_(s)), 0, 5)) * 40) * .5
    for _ in range(26): add(x, burst(rng, .5, 60, 700, .06), rng.uniform(.3, 5.0), rng.uniform(.4, 1.3))
    save("sea_quake", np.tanh(x), .85, .6, 22050)
def gas():
    rng = np.random.default_rng(12); x = np.zeros(n_(5.0))
    for k in range(420):
        f0 = 90 * 2 ** rng.uniform(0, 3.4); m = rng.uniform(.03, .10); v = tt(m); add(x, np.sin(2 * np.pi * np.cumsum(f0 * (1 + .9 * v / m)) / R) * np.exp(-v / (m * .3)) * np.sin(np.pi * np.minimum(1, v / m * 6) / 2), rng.beta(1.3, 1.6) * 4.8, rng.uniform(.1, .5) * (300 / f0) ** .4)
    save("gas_seep", x, .7, .5, 22050)
def breach():
    rng = np.random.default_rng(15); x = np.zeros(n_(1.9)); add(x, burst(rng, 1.2, 45, 420, .13, .006), 0, 3); add(x, burst(rng, 1.6, 350, 6000, .28, .02), .01, 1.5); add(x, burst(rng, 1.5, 1800, 9000, .35, .12), .12, .7)
    save("breach", np.tanh(x), .85, .2, 22050)
[dolphin(i) for i in (1, 2, 3)]; whale(); quake(); gas(); breach()
