"""Water sounds cut and layered from real recordings (tools/audio_sources, CC0,
see SOURCES.md there): jumping in, swimming, strokes under water, treading,
fish, the rush of bubbles round a diver's head and the sea heard from below.
A bigger body makes slower, lower water, so recordings are slowed, never thumped:
nothing here has energy under 90 Hz, which is what made the old jump sound like
hitting a board. Needs numpy and scipy, and ffmpeg for the loop.
    python tools/generate_recorded_water_audio.py"""
from pathlib import Path
import subprocess, wave, tempfile
import numpy as np
from scipy import signal
R = 44100
HERE = Path(__file__).resolve().parent
SRC, OUT = HERE / "audio_sources", HERE.parent / "audio" / "water"
n_ = lambda s: int(s * R)
def read(p):
    with wave.open(str(p)) as w: x = np.frombuffer(w.readframes(-1), "<i2") / 32768.0; r = w.getframerate(); c = w.getnchannels()
    x = x.reshape(-1, c).mean(1); return signal.resample_poly(x, R, r) if r != R else x
def band(x, lo, hi, order=2):
    if lo > 0: x = signal.sosfilt(signal.butter(order, lo / (R / 2), "highpass", output="sos"), x)
    return signal.sosfilt(signal.butter(order, min(hi, 21000) / (R / 2), "lowpass", output="sos"), x)
def slow(x, rate): k = np.arange(0, len(x) - 1, rate); return np.interp(k, np.arange(len(x)), x)
def unit(x): return x / (np.abs(x).max() + 1e-9)
def loud(x): return x / (np.sqrt(np.mean(x ** 2)) + 1e-9) * .12
def cut(x, a, s, up=.004, down=.12):
    x = x[n_(a):n_(a + s)].copy(); m, k = max(1, n_(up)), min(len(x), n_(down)); x[:m] *= np.linspace(0, 1, m); x[-k:] *= np.linspace(1, 0, k) ** 1.5; return x
def shape(x, attack, tau): t = np.arange(len(x)) / R; return x * np.clip(t / attack, 0, 1) * np.exp(-np.maximum(t - attack, 0) / tau)
def add(x, y, at, g=1.0): i = n_(at); m = min(len(y), len(x) - i); x[i:i + m] += y[:m] * g if m > 0 else 0
S = {p.stem: read(p) for p in SRC.glob("*.wav")}
def hits(name, floor=.12):
    """Where each splash in a recording starts and ends."""
    x = S[name]; h = n_(.01); e = np.array([np.abs(x[i:i + h]).max() for i in range(0, len(x) - h, h)]); on = e > floor * e.max(); out = []; i = 0
    while i < len(on):
        if on[i]:
            j = i
            while j < len(on) and on[j:j + 14].any(): j += 1
            out.append(unit(cut(x, max(0, i * .01 - .004), (j - i) * .01 + .14, .001))); i = j + 1
        else: i += 1
    return out
PLUNGE = hits("plunge1") + hits("plunge2") + hits("plunge3") + hits("plunge4"); SPLASH = hits("splash1") + hits("splash2")
WAVE, SURF, POUR, GLUG, SHORE = S["wave_break"], S["surf"], S["pour"], S["glug"], S["shore"]
def grain(x, rng, s): a = rng.uniform(0, len(x) / R - s - .05); return loud(x[n_(a):n_(a + s)])
def save(name, x, peak=.85, low=90, rate=22050, fade=.08):
    x = band(np.asarray(x, float), low, 15000); k = n_(fade); x[-k:] *= np.linspace(1, 0, k) ** 1.5; x = np.tanh(unit(x) * 1.25); x = unit(x) * peak
    first = np.argmax(np.abs(x) > .01); x = x[max(0, first - 20):]; x = signal.resample_poly(x, 1, R // rate) if rate != R else x
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f: f.setnchannels(1); f.setsampwidth(2); f.setframerate(rate); f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    F = np.abs(np.fft.rfft(x)) ** 2; q = np.fft.rfftfreq(len(x), 1 / rate); c = np.cumsum(F) / F.sum(); print(f"{name:16s}{len(x) / rate:5.2f}s  median {q[np.searchsorted(c, .5)]:5.0f} Hz  below 200 Hz {c[np.searchsorted(q, 200)]:.2f}")
def entry(k):
    """A person going in: the surface opens, a sheet of water goes up and rains
    back, and the hole closes over in a boil of bubbles."""
    rng = np.random.default_rng(40 + k); x = np.zeros(n_(2.6))
    for i in range(5): add(x, slow(PLUNGE[rng.integers(len(PLUNGE))], rng.uniform(.42, .72)), i * .028 + rng.uniform(0, .02), .75 - i * .08)
    for i in range(7): add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(.6, .95)), .01 + i * .045 + rng.uniform(0, .03), .62 - i * .06)
    add(x, shape(slow(grain(WAVE, rng, 1.6), .85), .035, .42), .012, 2.6)
    add(x, shape(grain(POUR, rng, 1.7), .22, .45), .28, 1.1)
    for i in range(9): add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(1.0, 1.7)), .45 + rng.beta(1.3, 2.2) * 1.3, rng.uniform(.05, .17))
    add(x, shape(band(slow(grain(GLUG, rng, .8), .5), 120, 1500), .15, .5), .22, 1.5)
    save(f"water_entry{k}" if k > 1 else "water_entry", x, .9, 100)
def stroke(k):
    rng = np.random.default_rng(60 + k); x = np.zeros(n_(1.15))
    add(x, slow(PLUNGE[rng.integers(len(PLUNGE))], rng.uniform(.75, .95)), 0, .55); add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(.8, 1.0)), .01, .4)
    add(x, shape(band(grain(WAVE, rng, .9), 180, 5000), .16, .20), .03, 1.5); add(x, shape(grain(POUR, rng, .6), .12, .16), .42, .55)
    save(f"swim_stroke{k}", x, .8, 120)
def under(k):
    """Water dragged past the ears, with the bubbles the hand takes down."""
    rng = np.random.default_rng(80 + k); x = np.zeros(n_(1.3))
    add(x, shape(band(slow(grain(SHORE, rng, .7), .6), 110, 620), .30, .26), 0, 2.2); add(x, shape(band(slow(grain(GLUG, rng, .5), .55), 200, 1700), .10, .22), .18, .75)
    save(f"under_stroke{k}", x, .75, 100)
def tread(k):
    rng = np.random.default_rng(100 + k); x = np.zeros(n_(.9)); add(x, shape(band(grain(WAVE, rng, .8), 200, 2600), .14, .16), 0, 1.0); add(x, slow(PLUNGE[rng.integers(len(PLUNGE))], 1.1), .1, .16); add(x, shape(grain(POUR, rng, .4), .06, .1), .24, .3)
    save(f"tread{k}", x, .6, 140)
def plunge():
    """The head goes under: the roar of the bubble cloud, thinning as it rises."""
    rng = np.random.default_rng(120); x = np.zeros(n_(2.4)); add(x, shape(band(slow(grain(WAVE, rng, 1.6), .55), 110, 1100), .04, .5), 0, 2.4)
    for i in range(16): add(x, shape(band(slow(grain(GLUG, rng, .30), rng.uniform(.45, 1.0)), 180, 2400), .03, .10), rng.beta(1.0, 2.0) * 1.8, rng.uniform(.4, 1.1))
    save("plunge", x, .8, 100)
def surface():
    rng = np.random.default_rng(130); x = np.zeros(n_(1.5)); add(x, shape(grain(WAVE, rng, .8), .05, .18), 0, 1.6); add(x, shape(grain(POUR, rng, 1.2), .06, .34), .04, 1.2)
    for i in range(8): add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(1.0, 1.6)), .1 + rng.beta(1.2, 2) * 1.0, rng.uniform(.05, .16))
    save("surface", x, .75, 140)
def fish(k):
    rng = np.random.default_rng(140 + k); x = np.zeros(n_(.8)); add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(.95, 1.15)), 0, .8); add(x, slow(SPLASH[rng.integers(len(SPLASH))], rng.uniform(1.1, 1.4)), .09, .5); add(x, shape(grain(POUR, rng, .5), .04, .10), .06, .35)
    save(f"fish_splash{k}", x, .75, 160)
def dart(k):
    """A school breaking away: many small tails beating at once, under water."""
    rng = np.random.default_rng(160 + k); x = np.zeros(n_(.8)); y = shape(band(grain(SHORE, rng, .7), 160, 1300), .04, .15); u = np.arange(len(y)) / R
    add(x, y * (1 + .5 * np.sin(2 * np.pi * (17 + 4 * k) * u)), 0, 1.0); save(f"fish_dart{k}", x, .7, 130)
def bed():
    """Under the sea: waves passing overhead, far bubbles, and the crackle of
    snapping shrimp from the reef (most of it above 1.5 kHz)."""
    s, over = 26.0, 3.0; sides = []
    for side in range(2):
        rng = np.random.default_rng(200 + side); x = np.zeros(n_(s + over))
        for base, rate, lo, hi, g in ((SURF, .42, 95, 420, 1.0), (SHORE, .5, 95, 650, .55)):
            y = slow(loud(base), rate); y = np.concatenate([y, y[::-1]] * 4)[n_(side * 1.7):]; add(x, band(y, lo, hi, 3), 0, g * 2.2)
        for _ in range(9): add(x, shape(band(slow(grain(GLUG, rng, .5), rng.uniform(.4, .8)), 200, 1600), .10, .25), rng.uniform(0, s), rng.uniform(.10, .3))
        c = np.zeros(len(x)); at = rng.integers(0, len(x) - 400, int((s + over) * 34))
        for i in at: m = rng.integers(20, 70); c[i:i + m] += rng.standard_normal(m) * np.exp(-np.arange(m) / (m * .25)) * rng.uniform(.15, 1.0) ** 3
        x += band(c, 1500, 7500) * .55; sides.append(x)
    x = np.stack(sides, 1); m, k = n_(s), n_(over); w = np.linspace(0, 1, k)[:, None]; y = x[:m].copy(); y[:k] = x[:k] * np.sqrt(w) + x[m:m + k] * np.sqrt(1 - w); y = y / np.abs(y).max() * .8
    with tempfile.TemporaryDirectory() as d:
        p = Path(d) / "bed.wav"
        with wave.open(str(p), "wb") as f: f.setnchannels(2); f.setsampwidth(2); f.setframerate(R); f.writeframes((y * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(p), "-c:a", "libvorbis", "-q:a", "3", str(OUT / "underwater_bed.ogg")], check=True)
    print("underwater_bed", round(len(y) / R, 1))
if __name__ == "__main__":
    print(len(PLUNGE), "plunges", len(SPLASH), "splashes")
    for k in (1, 2, 3): entry(k); stroke(k)
    for k in (1, 2): tread(k); fish(k); dart(k)
    for k in (1, 2, 3): under(k)
    plunge(); surface(); bed()
