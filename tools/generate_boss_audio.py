"""Generate the sounds of the six boss machines offline (audio/combat/boss_*).

Synthesized from seeded noise, resonators and sweeps like the other robot
sounds, so nothing needs crediting; CC0 project audio. Requires numpy and scipy:
    python tools/generate_boss_audio.py
"""
import numpy as np
from generate_combat_audio import t, noise, band, sweep, decay, save


def modes(seconds, partials, tau, seed=0):
    """Struck steel: inharmonic partials, the high ones dying first."""
    r = np.random.default_rng(seed)
    out = np.zeros(len(t(seconds)))
    for f, a in partials:
        out += a * np.sin(2 * np.pi * f * t(seconds) + r.uniform(0, 6)) * np.exp(-t(seconds) / (tau * (300 / f) ** .45))
    return out


def fade(seconds, attack, release):
    x = t(seconds)
    return np.clip(x / attack, 0, 1) * np.clip((seconds - x) / release, 0, 1)


def main():
    R = np.random.default_rng
    for i in range(2):                      # a foot of forty tonnes
        n = .95; r = R(200 + i)
        x = sweep(n, 78 - 8 * i, 30, .4) * decay(n, .16, .002) * 1.3 + band(noise(r, n), 60, 420) * decay(n, .10, .002) * .9
        x += modes(n, [(186, .3), (311, .22), (523, .12), (890, .07)], .22, i) + band(noise(r, n), 900, 4200) * decay(n, .05, .01) * .18
        save(f"boss_step{i+1}", x, .95, .12)
    for i in range(3):                      # shot or blade on thick plate
        n = 1.1; r = R(210 + i); k = 1 + .09 * i
        x = modes(n, [(212 * k, .5), (538 * k, .55), (861 * k, .42), (1377 * k, .36), (2190 * k, .25), (3350 * k, .16)], .34, i) * np.clip(t(n) / .0006, 0, 1)
        save(f"boss_clang{i+1}", x + band(noise(r, n), 1800, 9000) * decay(n, .014), .9, .15)
    n = 1.5; r = R(220)                     # its voice: two detuned horns and air
    f = 64 + 26 * np.sin(np.pi * t(n) / n)
    saw = sum(np.sin(2 * np.pi * np.cumsum(f * h * d) / 22050) / h ** .8 for h in range(1, 12) for d in (1, 1.013))
    x = band(np.tanh(saw * .8), 50, 1900) * (1 + .35 * np.sin(2 * np.pi * 23 * t(n))) + band(noise(r, n), 200, 1500) * .5
    save("boss_roar", x * fade(n, .07, .5), .95, .1)
    n = 1.4; r = R(221)                     # a fault: chopped tone and crackle
    gate = (band(noise(r, n), 0, 18) > .0).astype(float)
    x = np.sign(np.sin(2 * np.pi * np.cumsum(180 + 900 * (np.sin(2 * np.pi * 7 * t(n)) > .3)) / 22050)) * .35 * gate
    x += band(noise(r, n), 1500, 9000) * (r.random(len(t(n))) > .985).repeat(1) * 2.4 + band(noise(r, n), 90, 700) * gate * .8 + sweep(n, 320, 40) * .5 * decay(n, .5)
    save("boss_glitch", band(x, 60, 8000), .85, .15)
    n = .85; r = R(222)                     # rams: rising whine over oil hiss
    save("boss_hydraulic", (sweep(n, 95, 330, .7) * .5 + sweep(n, 192, 655, .7) * .25 + band(noise(r, n), 700, 3600) * .32 + sweep(n, 48, 90) * .5) * fade(n, .05, .22), .7, .06)
    n = 1.1                                 # charging a weapon
    save("boss_power_up", (sweep(n, 110, 1250, 2.2) * .5 + sweep(n, 165, 1880, 2.2) * .25 + sweep(n, 55, 120) * .5) * (t(n) / n) ** .8 * (1 + .3 * np.sin(2 * np.pi * 31 * t(n))), .7, .05)
    n = .5; r = R(223)
    save("boss_launch", band(noise(r, n), 300, 5200) * decay(n, .16, .004) + sweep(n, 260, 60, .5) * decay(n, .10) * .9, .85, .08)
    n = .42; r = R(224)
    save("boss_cannon", sweep(n, 210, 44, .4) * decay(n, .07) * 1.3 + band(noise(r, n), 500, 6500) * decay(n, .035) + modes(n, [(640, .2), (1010, .14)], .1), .9, .06)
    n = .75; r = R(225)
    hum = np.exp(-((t(n) - .20) / .13) ** 2)
    save("swing_big", band(noise(r, n), 120, 1100) * hum + sweep(n, 120, 60) * hum * .6, .9, .08)
    n = .95; r = R(226)
    save("boss_blade", (np.sin(2 * np.pi * 92 * t(n)) + .7 * np.sin(2 * np.pi * 184.8 * t(n)) + band(noise(r, n), 900, 6000) * .5) * np.exp(-((t(n) - .22) / .15) ** 2) + modes(n, [(1460, .2), (2310, .13)], .4) * decay(n, .4, .15), .85, .1)
    save("boss_beep", np.sin(2 * np.pi * 1750 * t(.10)) * fade(.10, .004, .03), .5, .02)
    # Lasting weapons: each lasts a little longer than the gap at which it is
    # repeated, with soft ends, so the repeats melt into one sound.
    n = .95; e = fade(n, .20, .30)
    save("boss_water", (band(noise(R(230), n), 350, 5200) + band(noise(R(231), n), 80, 340) * 1.1) * e, .7, .01)
    save("boss_flame", (band(noise(R(232), n), 45, 420) * 1.6 + band(noise(R(233), n), 420, 2400) * .5) * (1 + .5 * band(noise(R(234), n), 3, 16) / .1).clip(.4, 1.8) * e, .85, .01)
    save("boss_frost", (band(noise(R(235), n), 2200, 9000) * .8 + np.sin(2 * np.pi * 1180 * t(n)) * .12 + np.sin(2 * np.pi * 1573 * t(n)) * .10 + band(noise(R(236), n), 120, 500) * .5) * e, .65, .01)
    save("boss_beam", (np.sign(np.sin(2 * np.pi * 58 * t(n))) * .5 + np.sin(2 * np.pi * 117.4 * t(n)) * .6 + band(noise(R(237), n), 700, 5000) * .45) * e, .85, .01)
    teeth = np.abs(np.sin(2 * np.pi * 88 * t(n)))
    save("boss_saw", (band(noise(R(238), n), 1200, 7500) * teeth + np.sin(2 * np.pi * 703 * t(n)) * .22 + np.sin(2 * np.pi * 176 * t(n)) * .35) * e, .65, .01)
    grind = (np.sin(2 * np.pi * 26 * t(n)) > -.3) * .7 + .3
    save("boss_drill", (band(noise(R(239), n), 70, 1500) * grind + np.sign(np.sin(2 * np.pi * 52 * t(n))) * .4 + np.sin(2 * np.pi * 410 * t(n)) * .14) * e, .85, .01)
    n = 1.5; r = R(240)
    save("boss_steam", band(noise(r, n), 1100, 9500) * (.35 + decay(n, .5, .03)) * fade(n, .02, .6) + band(noise(r, n), 60, 300) * decay(n, .25), .8, .2)


if __name__ == "__main__":
    main()
