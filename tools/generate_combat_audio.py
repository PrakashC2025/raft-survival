"""Generate the robot, gun and exo-suit sounds offline (audio/combat).

Everything is synthesized from seeded noise, resonators and frequency sweeps,
so there is no third-party recording to credit. The outputs are CC0 project
audio. Requires numpy and scipy. Run from the project root:
    python tools/generate_combat_audio.py
"""
from pathlib import Path
import wave
import numpy as np
from scipy import signal

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "audio" / "combat"


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(rng, seconds):
    return rng.standard_normal(len(t(seconds)))


def band(x, low, high, order=2):
    n = RATE / 2
    if low <= 0:
        sos = signal.butter(order, min(high, n * .98) / n, "lowpass", output="sos")
    elif high >= n:
        sos = signal.butter(order, low / n, "highpass", output="sos")
    else:
        sos = signal.butter(order, [low / n, high / n], "bandpass", output="sos")
    return signal.sosfilt(sos, x)


def sweep(seconds, start, end, power=1.0):
    x = t(seconds) / seconds
    return np.sin(2 * np.pi * np.cumsum(start + (end - start) * x ** power) / RATE)


def decay(seconds, tau, attack=.0008):
    x = t(seconds)
    return np.clip(x / attack, 0, 1) * np.exp(-x / tau)


def save(name, x, peak=.9, fade=.01):
    x = np.asarray(x, dtype=float)
    n = int(fade * RATE)
    if n:
        x[-n:] *= np.linspace(1, 0, n)
    x = x / max(1e-6, np.max(np.abs(x))) * peak
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def loop(x, seam=.12):
    n = int(seam * RATE)
    ramp = np.linspace(0, 1, n)
    head = x[:n] * ramp + x[-n:] * (1 - ramp)
    return np.concatenate([head, x[n:-n]])


def gun(rng, body, crack, length, thump):
    x = noise(rng, length)
    shot = band(x, 900, 9500) * decay(length, crack) * 1.1
    shot += band(x, 140, 900) * decay(length, body) * 1.6
    shot += sweep(length, thump, 45, .35) * decay(length, body * .9) * 1.0
    tail = band(noise(rng, length), 200, 2400) * decay(length, length * .28, .02) * .16
    click = np.zeros(len(shot))
    c = int(.055 * RATE)
    click[c:c + 220] = band(rng.standard_normal(220), 2500, 8000) * np.exp(-np.arange(220) / 40) * .28
    return np.tanh((shot + tail + click) * 1.7)


def main():
    for i in range(3):
        save(f"pistol{i+1}", gun(np.random.default_rng(10 + i), .045, .012, .42, 210 - i * 9))
        save(f"rifle{i+1}", gun(np.random.default_rng(20 + i), .060, .018, .50, 165 - i * 8))
    rng = np.random.default_rng(30)
    n = .95
    arc = sweep(n, 2600, 120, .25) * decay(n, .16) * .7 + band(noise(rng, n), 1500, 9000) * decay(n, .05)
    arc += sweep(n, 160, 38, .5) * decay(n, .22) * 1.2
    arc += band(noise(rng, n), 2500, 8000) * decay(n, .3) * (np.sin(2 * np.pi * 47 * t(n)) > .3) * .3
    save("arc", np.tanh(arc * 1.4))

    def clicks(spec, length, seed):
        r = np.random.default_rng(seed)
        out = np.zeros(int(length * RATE))
        for at, low, high, tau, gain in spec:
            m = int(.12 * RATE)
            s = int(at * RATE)
            burst = band(r.standard_normal(m), low, high) * np.exp(-np.arange(m) / RATE / tau)
            ring = np.sin(2 * np.pi * (low + high) * .32 * np.arange(m) / RATE) * np.exp(-np.arange(m) / RATE / (tau * 1.6)) * .3
            out[s:s + m] += ((burst + ring) * gain)[:len(out) - s]
        return out
    save("reload_out", clicks([(.0, 900, 4000, .018, .8), (.10, 500, 2600, .03, .6)], .32, 40), .6)
    save("reload_in", clicks([(.0, 400, 2200, .03, .8), (.05, 1200, 5000, .015, 1.0)], .28, 41), .7)
    save("rack", clicks([(.0, 1500, 6000, .02, .7), (.11, 1000, 5200, .025, 1.0)], .34, 42), .7)
    save("dry", clicks([(.0, 2000, 7000, .010, 1.0)], .14, 43), .5)

    for i in range(2):
        r = np.random.default_rng(50 + i)
        n = .30
        x = sum(np.sin(2 * np.pi * f * t(n)) * decay(n, tau) * g
                for f, tau, g in [(1130 + 90 * i, .05, .7), (1870 + 70 * i, .035, .5), (3170, .02, .4)])
        save(f"robot_hit{i+1}", x + band(noise(r, n), 1500, 8000) * decay(n, .012) * 1.2, .7)
    n = .30
    save("critical", (np.sin(2 * np.pi * 1760 * t(n)) + .6 * np.sin(2 * np.pi * 2637 * t(n))) * decay(n, .07), .6)
    n = .72
    save("robot_charge", (sweep(n, 260, 1700, 2.2) + .4 * sweep(n, 520, 3400, 2.2)) * np.linspace(.1, 1, len(t(n))) ** 1.4, .55, .03)
    for i in range(2):
        r = np.random.default_rng(60 + i)
        n = .38
        save(f"robot_shot{i+1}", np.tanh((sweep(n, 1500 - 120 * i, 170, .4) * decay(n, .09) + band(noise(r, n), 800, 5000) * decay(n, .03) * .7) * 1.5), .75)
    r = np.random.default_rng(70)
    n = 1.5
    boom = band(noise(r, n), 0, 500) * decay(n, .32, .002) * 2.4 + band(noise(r, n), 500, 5000) * decay(n, .10) * .9 + sweep(n, 110, 28, .5) * decay(n, .35)
    crackle = band(noise(r, n), 1200, 7000) * (r.random(len(t(n))) > .996) * decay(n, .5) * 5
    save("explosion", np.tanh((boom + crackle) * 1.3), .95, .1)
    n = .42
    r = np.random.default_rng(71)
    env = np.exp(-((t(n) - .17) / .07) ** 2)
    save("bolt_whiz", (band(noise(r, n), 900, 3800) + sweep(n, 1500, 500) * .6) * env, .6)
    # Rotor and servo beds, looped
    r = np.random.default_rng(80)
    n = 2.24
    rev = t(n)
    rotor = sum(np.sin(2 * np.pi * 118 * k * rev + k) / k for k in range(1, 9)) * (1 + .22 * np.sin(2 * np.pi * 5 * rev))
    save("robot_rotor", loop(rotor * .5 + band(noise(r, n), 700, 3200) * .5 * (1 + .5 * np.sin(2 * np.pi * 59 * rev))), .5, 0)
    servo = sum(np.sin(2 * np.pi * 72 * k * rev) / k ** 1.2 for k in range(1, 7)) + .22 * np.sin(2 * np.pi * (610 + 45 * np.sin(2 * np.pi * 1 * rev)) * rev)
    save("robot_servo", loop(servo * .6 + band(noise(r, n), 200, 1400) * .22), .45, 0)
    # Suit
    n = 1.1
    save("suit_on", (sweep(n, 90, 640, 1.6) * .8 + sweep(n, 180, 1280, 1.6) * .3) * np.sin(np.pi * t(n) / n) ** .7 + clicks([(.08, 800, 4000, .02, .5), (.30, 800, 4000, .02, .6), (.52, 800, 4400, .02, .7), (.80, 500, 3000, .04, 1.0)], n, 90) * .8, .8)
    r = np.random.default_rng(91)
    save("thruster", loop(band(noise(r, 1.7), 90, 1500) + sweep(1.7, 70, 70) * .5), .6, 0)
    n = .9
    blast = sweep(n, 900, 50, .3) * decay(n, .16) + band(noise(r, n), 100, 2600) * decay(n, .13) * 1.2
    save("blast", np.tanh(blast * 1.6), .95)
    n = .34
    save("armor_hit", (np.sin(2 * np.pi * 420 * t(n)) * decay(n, .06) + band(noise(r, n), 600, 4200) * decay(n, .025)) , .75)
    # Interface
    n = .30
    save("radio_open", np.concatenate([np.sin(2 * np.pi * 880 * t(.07)), np.sin(2 * np.pi * 1320 * t(.10))]) * .8, .35, .03)
    n = 1.3
    alarm = np.sign(np.sin(2 * np.pi * 440 * t(n))) * .3 + sweep(n, 330, 590) * .7
    save("alarm", band(alarm * (np.sin(2 * np.pi * 3 * t(n)) > -.2), 200, 2600), .5, .08)

    # Water: the slap of the surface, the cavity closing, then falling drops.
    for i in range(2):
        r = np.random.default_rng(100 + i)
        n = 1.5
        slap = band(noise(r, n), 250, 5200) * decay(n, .07, .004)
        cavity = sweep(n, 150 - 20 * i, 55, .5) * np.exp(-((t(n) - .17) / .09) ** 2)
        wash = band(noise(r, n), 350, 3400) * np.exp(-((t(n) - .34) / .26) ** 2) * (.7 + .3 * band(noise(r, n), 2, 14) / .3)
        drops = np.zeros_like(slap)
        for _ in range(26):
            at, tau = r.uniform(.35, 1.3), r.uniform(.006, .02)
            k = t(n) - at
            f = r.uniform(900, 2600)
            drops += np.where(k > 0, np.sin(2 * np.pi * (f + 5200 * np.maximum(k, 0)) * k) * np.exp(-np.maximum(k, 0) / tau), 0) * r.uniform(.05, .2)
        save(f"dive{i+1}", slap + cavity * .9 + np.clip(wash, -2, 2) * .32 + drops, .85)
    for i in range(3):
        r = np.random.default_rng(110 + i)
        n = .55
        snap = band(noise(r, n), 1400, 9000) * decay(n, .012)
        plop = sweep(n, 320 + 50 * i, 980, .5) * decay(n, .035) * .7
        spray = band(noise(r, n), 1200, 6000) * np.exp(-((t(n) - .10) / .08) ** 2) * .35
        save(f"bullet_water{i+1}", snap + plop + spray, .8)


if __name__ == "__main__":
    main()
