"""Guns, rope gun and footsteps modelled on how the real sounds are made
(audio/real): pressure wave, muzzle noise, the action cycling, echoes from the
open; grains, stems, boards and water moving under heel and toe.
Synthesized from seeded noise, so nothing is credited. Outputs are CC0.
Requires numpy and scipy. Run from the project root:
    python tools/generate_real_audio.py"""
from pathlib import Path
import wave
import numpy as np
from scipy import signal

R = 44100
OUT = Path(__file__).resolve().parents[1] / "audio" / "real"
n_ = lambda s: int(s * R)
def tt(s): return np.arange(n_(s)) / R
def band(x, lo, hi, order=2):
    n = R / 2
    if lo <= 0: sos = signal.butter(order, min(hi, n * .98) / n, "lowpass", output="sos")
    elif hi >= n: sos = signal.butter(order, lo / n, "highpass", output="sos")
    else: sos = signal.butter(order, [lo / n, hi / n], "bandpass", output="sos")
    return signal.sosfilt(sos, x)
def add(x, y, at, gain=1.0):
    i = n_(at); m = min(len(y), len(x) - i)
    if m > 0: x[i:i + m] += y[:m] * gain
def env(s, tau, attack=.0004): u = tt(s); return np.clip(u / attack, 0, 1) * np.exp(-u / tau)
def burst(rng, s, lo, hi, tau, attack=.0004): return band(rng.standard_normal(n_(s)), lo, hi) * env(s, tau, attack)
def ring(s, partials):
    u = tt(s); return sum(g * np.sin(2 * np.pi * f * u + p) * np.exp(-u / d) for f, g, d, p in partials)
def save(name, x, peak=.92, fade=.02, rate=R):
    x = np.asarray(x, float); x = band(x, 28, R)
    m = n_(fade); x[-m:] *= np.linspace(1, 0, m) ** 2; x = x / np.abs(x).max() * peak
    # never a gap before the sound
    first = np.argmax(np.abs(x) > .004); x = x[max(0, first - 8):]
    if rate != R: x = signal.resample_poly(x, 1, R // rate)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(rate); f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(name, round(len(x) / rate, 2))

def blast(rng, ms, force, dark):
    """The pressure wave out of the muzzle, then the hot gas tearing the air."""
    s = .45; u = tt(s) * 1000
    p = (1 - u / ms) * np.exp(-1.1 * u / ms) * 9
    x = band(p, 0, 9000) * force
    x += burst(rng, s, 1800, 15000, .0065) * 2.6 * dark ** -.5
    x += burst(rng, s, 350, 2400, .024) * 5.2
    x += burst(rng, s, 70, 420, .058, .001) * 8.5 * dark
    u = tt(s); x += np.sin(2 * np.pi * np.cumsum(46 * dark ** -.4 + 95 * np.exp(-u / .018)) / R) * np.exp(-u / .075) * 2.6 * dark
    return np.tanh(x * .9)

def outdoors(rng, shot, length, wet):
    """Sea and shore give the shot back in scattered, ever duller echoes."""
    x = np.zeros(n_(length)); add(x, shot, 0); add(x, band(shot, 0, 6500), .0031, .55)
    tail = np.zeros(n_(length))
    for at in np.sort(rng.uniform(.035, length * .72, 46)): tail[n_(at)] += rng.choice((-1, 1)) * np.exp(-at / .30) * rng.uniform(.4, 1)
    soft = np.zeros(n_(length))
    for i, (a, b, hi) in enumerate(((.0, .16, 3800), (.10, .42, 1900), (.32, length, 900))):
        gate = np.zeros(n_(length)); gate[n_(a):n_(b)] = signal.windows.tukey(n_(b) - n_(a), .5)
        soft += band(signal.fftconvolve(tail * gate, shot)[:len(tail)], 60, hi, 1)
    wash = band(rng.standard_normal(n_(length)), 90, 1300) * env(length, .26, .02) * .22
    return x + (soft * .42 + wash) * wet

def click(rng, s, f, tau=.006, noise=1.0, body=.35):
    x = burst(rng, s, f * .55, f * 2.2, tau) * noise * 2
    return x + ring(s, [(f * r, body * g, tau * d, rng.uniform(0, 6)) for r, g, d in ((1, 1, 2.6), (1.53, .7, 2.0), (2.41, .5, 1.5), (3.37, .3, 1.0))])

def guns():
    for i in range(4):
        rng = np.random.default_rng(100 + i)
        x = outdoors(rng, blast(rng, .55, .8, .72), 1.15, .75)
        add(x, click(rng, .05, 2600), .031, .16); add(x, click(rng, .05, 1900), .058, .20)
        save(f"pistol{i+1}", np.tanh(x * 1.2))
        rng = np.random.default_rng(140 + i)
        b = blast(rng, 1.05, 1.15, 1.25); crack = burst(rng, .02, 2500, 16000, .0011) * 2.2
        s = np.zeros(len(b) + n_(.002)); add(s, crack, 0); add(s, b, .0016)
        x = outdoors(rng, s, 1.6, 1.0); add(x, click(rng, .06, 1500), .040, .16); add(x, click(rng, .06, 1150), .077, .20)
        save(f"rifle{i+1}", np.tanh(x * 1.3))
    rng = np.random.default_rng(5)
    def rail(s, lo, hi, up): u = np.linspace(0, 1, n_(s)); return band(rng.standard_normal(n_(s)), lo, hi) * np.sin(np.pi * u ** up) ** 1.5
    x = np.zeros(n_(.40)); add(x, click(rng, .05, 1700), 0, .7); add(x, rail(.20, 900, 5200, .8), .035, .45); add(x, click(rng, .08, 620, .012), .25, .5); save("mag_out", x, .7)
    x = np.zeros(n_(.42)); add(x, rail(.16, 900, 4600, 1.4), 0, .40); add(x, click(rng, .09, 950, .010), .17, 1.0); add(x, click(rng, .06, 2300), .182, .7); add(x, burst(rng, .1, 90, 300, .02), .17, 1.6); save("mag_in", x, .8)
    x = np.zeros(n_(.50)); add(x, click(rng, .05, 1500), 0, .5); add(x, rail(.12, 1300, 7000, .8), .01, .55); add(x, click(rng, .06, 1250, .008), .135, .9); add(x, rail(.05, 1500, 8000, 1.6), .22, .6); add(x, click(rng, .1, 1050, .012), .262, 1.3); add(x, ring(.2, [(3150, .25, .05, 0), (4720, .15, .035, 1)]), .262); save("bolt", x, .85)
    x = np.zeros(n_(.12)); add(x, click(rng, .04, 2900, .003), 0, 1); add(x, click(rng, .04, 1700, .004), .012, .6); save("hammer_dry", x, .6)

def rope_gun():
    rng = np.random.default_rng(31)
    for i in range(3):
        # A charge of gas behind the hook, the steel leaving the tube, the line running out.
        s = 1.05; u = tt(s); x = np.zeros(n_(s))
        add(x, np.tanh(burst(rng, .3, 60, 700, .030, .0008) * 7 + burst(rng, .3, 700, 6000, .010) * 3), 0, .95)
        add(x, burst(rng, .35, 2200, 12000, .070, .004), .012, 1.0)
        add(x, ring(.5, [(1180 + 40 * i, .22, .11, 0), (2710, .16, .08, 1), (4390, .10, .05, 2)]), .006)
        whirr = band(rng.standard_normal(n_(s)), 700, 5200) * (.55 + .45 * signal.sawtooth(2 * np.pi * np.cumsum(66 - 26 * u / s) / R)) * np.clip((u - .03) / .06, 0, 1) * np.exp(-np.maximum(u - .15, 0) / .30)
        save(f"rope_fire{i+1}", x + whirr * .85, .85)
        x = np.zeros(n_(.55)); add(x, click(rng, .2, 1350 + 130 * i, .018, 1, .8), 0, 1); add(x, burst(rng, .2, 80, 420, .028), 0, 2.2)
        add(x, ring(.5, [(2230 + 90 * i, .30, .09, 0), (3610, .22, .07, 1), (5480, .12, .05, 2)]), .002); add(x, band(rng.standard_normal(n_(.18)), 500, 2600) * env(.18, .05, .03), .05, .7)
        save(f"rope_bite{i+1}", x, .85)
        x = np.zeros(n_(.62))
        for k in range(11): add(x, click(rng, .03, rng.uniform(1700, 2100), .0035), .010 + .050 * k + rng.uniform(-.003, .003), rng.uniform(.6, 1))
        x += band(rng.standard_normal(len(x)), 180, 900) * .35 * signal.windows.tukey(len(x), .3)
        save(f"rope_reel{i+1}", x, .6)

def steps():
    """One footfall is a heel, the sole rolling, and the push of the toe."""
    def grains(rng, s, count, lo, hi, tau, shape):
        x = np.zeros(n_(s) + 600)
        at = rng.beta(*shape, count) * (s - .02)
        for a in at:
            m = int(rng.uniform(30, 260)); f = rng.uniform(lo, hi); g = rng.lognormal(-1, .8)
            u = np.arange(m) / R; x[n_(a):n_(a) + m] += np.sin(2 * np.pi * f * u + rng.uniform(0, 6)) * np.exp(-u / (tau * rng.uniform(.5, 1.6))) * g
        return x[:n_(s)]
    def sole(s, heel, toe, w1, w2, g): u = tt(s); return np.exp(-((u - heel) / w1) ** 2) + g * np.exp(-((u - toe) / w2) ** 2)
    for i in range(5):
        rng = np.random.default_rng(300 + i); s = .36; e = sole(s, .035, .175, .032, .055, .72)
        thud = burst(rng, s, 45, 190, .030, .004)
        soft = band(rng.standard_normal(n_(s)), 380, 3200, 1) * e
        x = soft * .9 + grains(rng, s, 900, 1500, 7000, .0010, (1.4, 2.2)) * e * .55 + thud * 1.5
        save(f"step_sand{i+1}", x, .55)
        s = .34; e = sole(s, .030, .160, .026, .050, .8)
        x = band(rng.standard_normal(n_(s)), 1400, 8500, 1) * e * .55 + grains(rng, s, 260, 2200, 9000, .0016, (1.3, 1.8)) * e * .9 + burst(rng, s, 50, 210, .026, .003) * 1.7
        save(f"step_grass{i+1}", x, .5)
        s = .34; x = np.zeros(n_(s)); f = rng.uniform(.93, 1.07)
        board = [(96 * f, 1.5, .050, 0), (171 * f, 1.0, .042, 1), (318 * f, .55, .026, 2), (546 * f, .30, .017, 3), (905 * f, .14, .010, 4)]
        add(x, ring(.25, board), .0, 1.0); add(x, burst(rng, .05, 700, 3800, .006), 0, .9); add(x, ring(.2, board), .115 + rng.uniform(-.01, .01), .5); add(x, burst(rng, .09, 900, 4200, .022, .012), .105, .40)
        save(f"step_wood{i+1}", x, .6)
        s = .30; x = np.zeros(n_(s)); add(x, burst(rng, .08, 900, 6500, .0075), 0, 1.5); add(x, burst(rng, .1, 90, 420, .016), 0, 1.6); add(x, burst(rng, .10, 1400, 7500, .022, .010), .095, .55); x += grains(rng, s, 46, 2200, 7800, .0022, (1.2, 2.4)) * .35
        save(f"step_stone{i+1}", x, .55)
        s = .40; e = sole(s, .06, .20, .050, .065, .9)       # snow is pressed until it gives, in small creaks
        x = grains(rng, s, 520, 900, 4200, .0022, (1.6, 1.8)) * e + band(rng.standard_normal(n_(s)), 500, 2600, 1) * e * .45 + burst(rng, s, 50, 170, .03, .008) * .9
        save(f"step_snow{i+1}", x, .5)
        s = .62; u = tt(s); x = np.zeros(n_(s)); add(x, burst(rng, .5, 350, 3400, .075, .010), 0, 1.3); add(x, burst(rng, .4, 1800, 9000, .060, .02), .03, .55); add(x, burst(rng, .3, 60, 260, .04, .004), 0, 1.4)
        for k in range(16):                                    # drops and little bubbles closing
            f0 = rng.uniform(500, 1900); m = rng.uniform(.015, .045); v = tt(m); add(x, np.sin(2 * np.pi * np.cumsum(f0 * (1 + 1.3 * v / m)) / R) * np.exp(-v / (m * .35)) * rng.uniform(.10, .38), rng.uniform(.05, .52))
        save(f"step_water{i+1}", x, .55)
        s = .42; x = np.zeros(n_(s)); add(x, burst(rng, .3, 45, 240, .045, .002), 0, 3.0); add(x, ring(.3, [(410 * f, .5, .05, 0), (873 * f, .35, .035, 1), (1540 * f, .2, .02, 2)]), 0); add(x, burst(rng, .05, 1200, 5000, .006), 0, .9)
        v = tt(.16); add(x, np.sin(2 * np.pi * np.cumsum(260 + 330 * np.sin(np.pi * v / .16)) / R) * np.sin(np.pi * v / .16) * .10, .16)
        save(f"step_suit{i+1}", x, .6)

guns(); rope_gun(); steps()
