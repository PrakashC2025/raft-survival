"""Generate the game's water, fishing and eating sounds offline.

Owner (2026-12-22) asked to replace the old swimming, underwater and ocean
sounds completely. Every sound here is synthesized from seeded noise and
physical models (Minnaert bubble resonance, filtered splashes, wave swells,
snapping-shrimp crackle), so there is no third-party recording to credit.
The outputs are CC0 project audio.

Requires numpy and scipy; long loops are encoded to Ogg Vorbis with ffmpeg.
Run from the project root:  python tools/generate_water_audio.py
"""
from pathlib import Path
import subprocess
import wave
import numpy as np
from scipy import signal

RATE = 22050
ROOT = Path(__file__).resolve().parents[1] / "audio"
WATER = ROOT / "water"


def sec(seconds):
    return int(round(seconds * RATE))


def noise(rng, seconds):
    return rng.standard_normal(sec(seconds))


def band(x, low, high, order=2):
    nyquist = RATE / 2
    if low <= 0:
        sos = signal.butter(order, min(high, nyquist * .98) / nyquist, "lowpass", output="sos")
    elif high >= nyquist:
        sos = signal.butter(order, low / nyquist, "highpass", output="sos")
    else:
        sos = signal.butter(order, [low / nyquist, high / nyquist], "bandpass", output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x, cutoff, order=2):
    return band(x, 0, cutoff, order)


def envelope(count, attack, decay, hold=0.0):
    t = np.arange(count) / RATE
    rise = np.clip(t / max(attack, 1e-4), 0, 1) ** 1.5
    fall = np.exp(-np.maximum(t - attack - hold, 0) / max(decay, 1e-4))
    # Taper the last third to silence so no burst ends with an audible cut.
    tail = np.clip((count - np.arange(count)) / max(count * .33, 1), 0, 1)
    return rise * fall * (.5 - .5 * np.cos(np.pi * tail))


def place(out, clip, start):
    begin = sec(start)
    if begin >= len(out):
        return
    end = min(len(out), begin + len(clip))
    out[begin:end] += clip[:end - begin]


def bubble(f0, seconds=None, amp=1.0, rise=0.08, rng=None):
    """One air bubble ringing at its Minnaert frequency, pitch rising as it
    nears the surface, with a short damped decay."""
    decay = 1.0 / (0.043 * f0 + 0.0014 * f0 ** 1.5 + 14.0)
    length = seconds or min(decay * 7, .35)
    t = np.arange(sec(length)) / RATE
    frequency = f0 * (1 + rise * f0 * t / 100.0)
    phase = 2 * np.pi * np.cumsum(frequency) / RATE
    tone = np.sin(phase) * np.exp(-t / decay)
    attack = np.clip(t / .0015, 0, 1)
    tail = np.clip((len(t) - np.arange(len(t))) / max(len(t) * .3, 1), 0, 1)
    return tone * attack * amp * (.5 - .5 * np.cos(np.pi * tail))


def bubble_cloud(rng, seconds, count, low, high, amp, start_spread=None):
    out = np.zeros(sec(seconds))
    spread = start_spread or seconds * .8
    for _ in range(count):
        f0 = np.exp(rng.uniform(np.log(low), np.log(high)))
        start = rng.uniform(0, spread) ** 1.3 / max(spread ** .3, 1e-3)
        place(out, bubble(f0, amp=amp * rng.uniform(.35, 1.0) * (400 / f0) ** .35, rng=rng), start)
    return out


def splash(rng, seconds, low, high, attack, decay, amp=1.0, tilt=0.0):
    x = band(noise(rng, seconds), low, high, 2)
    if tilt:
        x = x + tilt * band(noise(rng, seconds), low * .5, low * 1.5)
    # Splashes are lumpy: many tiny water drops, not smooth hiss.
    grain = np.abs(band(noise(rng, seconds), 30, 140)) ** .6
    x *= .55 + grain / max(grain.max(), 1e-6)
    return x * envelope(len(x), attack, decay) * amp


def normalise(x, peak=.85):
    x = x - np.mean(x)
    return x * (peak / max(np.max(np.abs(x)), 1e-9))


def fade(x, fade_in=.003, fade_out=.03):
    a, b = sec(fade_in), sec(fade_out)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def write_wav(path, x, channels=1):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = np.clip(x, -1, 1)
    pcm = (data * 32767).astype("<i2")
    with wave.open(str(path), "wb") as out:
        out.setnchannels(channels)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm.tobytes())


def write_ogg(path, stereo):
    temp = path.with_suffix(".tmp.wav")
    write_wav(temp, stereo.reshape(-1), channels=2)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(temp), "-c:a", "libvorbis", "-q:a", "3", str(path)], check=True)
    temp.unlink()


def seamless(stereo, overlap):
    """Cross-fade the end into the start so the loop has no seam."""
    n = sec(overlap)
    head, body = stereo[:n], stereo[n:]
    ramp = np.linspace(0, 1, n)[:, None]
    body[-n:] = body[-n:] * (1 - ramp) + head * ramp
    return body


# --- swimming -------------------------------------------------------------

def surface_stroke(seed):
    """A front-crawl arm stroke at the surface. t=0 is the hand entering the
    water: a soft plunk with spray, then the pull's gurgle under the hand and
    drops falling back as the arm recovers."""
    rng = np.random.default_rng(seed)
    total = 1.0
    out = np.zeros(sec(total))
    entry = band(noise(rng, .09), 140, 900) * envelope(sec(.09), .004, .03) * .9
    place(out, entry, 0)
    place(out, splash(rng, .35, 900, 7500, .006, .07, .55), .002)
    place(out, bubble_cloud(rng, .4, 9, 350, 1400, .32, .12), .01)
    pull = lowpass(noise(rng, .55), 650) * envelope(sec(.55), .14, .16, .08)
    pull *= .6 + .4 * np.sin(np.linspace(0, 7, len(pull)) + rng.uniform(0, 3)) ** 2
    place(out, pull * .7, .12)
    place(out, bubble_cloud(rng, .45, 6, 250, 700, .25, .3), .2)
    # Drops falling off the recovering arm.
    for _ in range(rng.integers(9, 15)):
        place(out, bubble(rng.uniform(1300, 3600), amp=rng.uniform(.05, .16)), rng.uniform(.45, .92))
    place(out, splash(rng, .2, 2000, 9000, .02, .08, .12), .55)
    return fade(normalise(out, .8), .001, .08)


def under_stroke(seed):
    """An arm stroke heard under water: a pressure whoosh past the ears and a
    few low bubbles, no spray."""
    rng = np.random.default_rng(seed)
    total = 1.05
    out = np.zeros(sec(total))
    whoosh = lowpass(noise(rng, .9), 380, 3) * envelope(sec(.9), .22, .22, .1)
    place(out, whoosh * 1.2, 0)
    place(out, lowpass(noise(rng, .25), 120, 2) * envelope(sec(.25), .03, .08) * 1.4, .02)
    place(out, bubble_cloud(rng, .6, 7, 180, 650, .35, .35), .1)
    return fade(normalise(lowpass(out, 1800), .75), .002, .1)


def water_entry(seed):
    """Jumping or falling into the sea: a body slap, a tall spray that rains
    back down, and the rumble of the bubble cloud under the surface."""
    rng = np.random.default_rng(seed)
    total = 2.2
    out = np.zeros(sec(total))
    place(out, lowpass(noise(rng, .25), 260, 3) * envelope(sec(.25), .003, .07) * 1.6, 0)
    place(out, band(noise(rng, .12), 300, 2200) * envelope(sec(.12), .002, .03) * 1.1, 0)
    place(out, splash(rng, 1.0, 500, 9500, .012, .26, 1.0, tilt=.4), .005)
    for _ in range(40):
        place(out, bubble(rng.uniform(900, 4200), amp=rng.uniform(.04, .15)), rng.uniform(.25, 1.4))
    place(out, splash(rng, .9, 1800, 9000, .15, .3, .22), .35)
    cloud = bubble_cloud(rng, 1.6, 70, 140, 900, .5, 1.0)
    place(out, lowpass(cloud, 1600) * .9, .08)
    place(out, lowpass(noise(rng, 1.5), 200) * envelope(sec(1.5), .1, .45) * .5, .1)
    return fade(normalise(out, .9), .001, .2)


def tread(seed):
    """A small lap of water against the chest while treading water."""
    rng = np.random.default_rng(seed)
    out = np.zeros(sec(.6))
    place(out, lowpass(noise(rng, .35), 700) * envelope(sec(.35), .05, .09) * .7, 0)
    place(out, bubble_cloud(rng, .4, 5, 400, 1300, .22, .2), .03)
    return fade(normalise(out, .6), .002, .06)


# --- fishing ------------------------------------------------------------------

def line_whiz(seed):
    """Casting: the rod whips through the air and the line hisses off the reel."""
    rng = np.random.default_rng(seed)
    total = .75
    out = np.zeros(sec(total))
    n = sec(.3)
    t = np.arange(n) / RATE
    centre = 2600 * np.exp(-t * 5) + 500
    swish = np.zeros(n)
    raw = noise(rng, .3)
    for i in range(0, n, 256):
        block = raw[i:i + 512]
        if len(block) < 64:
            break
        swish[i:i + len(block)] += band(block, centre[i] * .6, centre[i] * 1.6)[:len(swish[i:i + len(block)])] * np.hanning(len(block))[:len(swish[i:i + len(block)])]
    place(out, swish * envelope(n, .07, .08) * .9, 0)
    hiss = band(noise(rng, .55), 3500, 9000) * envelope(sec(.55), .02, .25) * .32
    flutter = 1 + .5 * np.sin(2 * np.pi * 63 * np.arange(len(hiss)) / RATE)
    place(out, hiss * flutter, .12)
    return fade(normalise(out, .7), .002, .08)


def lure_plop(seed, size=1.0):
    """The float or lure landing on the water: a hollow plunk and two drops."""
    rng = np.random.default_rng(seed)
    out = np.zeros(sec(.5))
    place(out, bubble(520 / size, amp=1.0, rise=.25), 0)
    place(out, band(noise(rng, .05), 600, 3500) * envelope(sec(.05), .002, .012) * .5, 0)
    place(out, bubble(1250 / size, amp=.35), .05)
    place(out, bubble(2300, amp=.15), .16)
    return fade(normalise(out, .75), .001, .05)


def nibble(seed):
    """A fish testing the bait: the float twitches with a tiny plip."""
    rng = np.random.default_rng(seed)
    out = np.zeros(sec(.3))
    place(out, bubble(rng.uniform(900, 1300), amp=.7), 0)
    place(out, bubble(rng.uniform(1600, 2400), amp=.3), .07)
    return fade(normalise(out, .5), .001, .04)


def fish_splash(seed):
    """A hooked fish thrashing at the surface: three quick tail slaps."""
    rng = np.random.default_rng(seed)
    out = np.zeros(sec(1.0))
    for index, at in enumerate([0, .16 + rng.uniform(0, .05), .38 + rng.uniform(0, .08)]):
        level = 1.0 - index * .2
        place(out, band(noise(rng, .06), 200, 1400) * envelope(sec(.06), .002, .015) * level, at)
        place(out, splash(rng, .25, 1000, 8000, .004, .05, .6 * level), at + .002)
        place(out, bubble_cloud(rng, .25, 5, 500, 2000, .2 * level, .1), at + .01)
    return fade(normalise(out, .8), .001, .1)


def reel_crank(seed):
    """One turn of the reel handle: a fine ratchet of clicks with gear hum."""
    rng = np.random.default_rng(seed)
    total = .42
    out = np.zeros(sec(total))
    clicks = 14
    for index in range(clicks):
        at = index * total / clicks * rng.uniform(.97, 1.03)
        click = band(noise(rng, .012), 2500, 8000) * envelope(sec(.012), .0005, .0025)
        place(out, click * rng.uniform(.6, 1.0), at)
    hum = np.sin(2 * np.pi * 180 * np.arange(len(out)) / RATE) * .05
    hum += band(noise(rng, total), 300, 900) * .08
    out += hum * np.hanning(len(out))
    return fade(normalise(out, .55), .003, .03)


# --- eating -------------------------------------------------------------------

def chew(seed):
    """One chew with the mouth closed: soft muffled crunch and a wet squelch."""
    rng = np.random.default_rng(seed)
    out = np.zeros(sec(.22))
    place(out, lowpass(noise(rng, .12), 900) * envelope(sec(.12), .01, .035) * .8, 0)
    for _ in range(rng.integers(4, 9)):
        crack = band(noise(rng, .006), 1200, 4500) * envelope(sec(.006), .0004, .0015)
        place(out, crack * rng.uniform(.2, .55), rng.uniform(.005, .08))
    place(out, band(noise(rng, .1), 400, 1600) * envelope(sec(.1), .02, .03) * .35, .06)
    return fade(normalise(lowpass(out, 3200), .55), .001, .03)


def swallow(seed):
    """A quiet swallow: a short low throat gulp."""
    rng = np.random.default_rng(seed)
    n = sec(.28)
    t = np.arange(n) / RATE
    frequency = 260 * np.exp(-t * 4.5) + 95
    tone = np.sin(2 * np.pi * np.cumsum(frequency) / RATE) * envelope(n, .02, .05)
    body = lowpass(noise(rng, .28), 500) * envelope(n, .03, .08) * .6
    out = tone * .7 + body
    return fade(normalise(lowpass(out, 1200), .45), .002, .04)


# --- ambience loops -----------------------------------------------------------

def ocean_loop(seconds=32.0, seed=31):
    """Open sea heard from a raft: slow swells, waves cresting into whitewash,
    a fine fizz of popping foam, and water lapping and slapping at the logs."""
    rng = np.random.default_rng(seed)
    total = seconds + 3.0
    count = sec(total)
    channels = []
    events = []
    at = rng.uniform(0, 2)
    while at < total:
        events.append((at, rng.uniform(.55, 1.0), rng.uniform(2.2, 3.8)))
        at += rng.uniform(4.5, 8.5)
    laps = []
    at = rng.uniform(0, .8)
    while at < total:
        laps.append((at, rng.uniform(.3, 1.0)))
        at += rng.uniform(.7, 2.6)
    for side in range(2):
        side_rng = np.random.default_rng(seed + 10 + side)
        out = np.zeros(count)
        # Deep swell under everything.
        rumble = lowpass(side_rng.standard_normal(count), 140, 2)
        swell = .55 + .45 * np.sin(2 * np.pi * np.arange(count) / RATE / 7.3 + side * .4) ** 2
        out += rumble * swell * .9
        for start, strength, length in events:
            start += side_rng.uniform(-.12, .12)
            n = sec(length + 1.5)
            body = band(side_rng.standard_normal(n), 250, 1400) * envelope(n, length * .45, length * .38) * .55
            crest = band(side_rng.standard_normal(n), 900, 7000)
            grain = np.abs(band(side_rng.standard_normal(n), 8, 60))
            crest *= .4 + grain / max(grain.max(), 1e-6)
            crest *= envelope(n, length * .55, length * .45)
            place(out, (body + crest * .5) * strength, start)
        fizz = band(side_rng.standard_normal(count), 3000, 9500) * .07
        fizz *= .6 + .4 * np.sin(2 * np.pi * np.arange(count) / RATE / 5.1 + side) ** 2
        out += fizz
        for start, strength in laps:
            start += side_rng.uniform(-.04, .04)
            slap = lowpass(side_rng.standard_normal(sec(.22)), 750) * envelope(sec(.22), .012, .05)
            place(out, slap * strength * .9, start)
            place(out, bubble_cloud(side_rng, .5, int(4 + 6 * strength), 300, 1500, .18 * strength, .25), start + .02)
        channels.append(out)
    stereo = np.stack(channels, axis=1)
    stereo = seamless(stereo, 3.0)
    return stereo * (.8 / np.max(np.abs(stereo)))


def underwater_loop(seconds=24.0, seed=47):
    """Under the sea: a deep pressure hum, the muffled wash of waves overhead,
    the faint crackle of snapping shrimp on the reef, and distant bubbles."""
    rng = np.random.default_rng(seed)
    total = seconds + 3.0
    count = sec(total)
    channels = []
    for side in range(2):
        side_rng = np.random.default_rng(seed + 5 + side)
        t = np.arange(count) / RATE
        out = lowpass(side_rng.standard_normal(count), 110, 3) * 1.2
        wash = band(side_rng.standard_normal(count), 160, 520)
        wash *= .25 + .75 * np.clip(np.sin(2 * np.pi * t / 6.4 + side * .5), 0, 1) ** 2
        out += wash * .45
        crackle = np.zeros(count)
        hits = side_rng.integers(0, count, int(total * 55))
        crackle[hits] = side_rng.uniform(-1, 1, len(hits)) * side_rng.uniform(.3, 1.0, len(hits)) ** 2
        crackle = band(crackle, 900, 6000)
        out += crackle * 1.4
        for _ in range(int(total / 2.2)):
            place(out, bubble_cloud(side_rng, 1.0, side_rng.integers(3, 10), 200, 900, .12, .7), side_rng.uniform(0, total - 1))
        channels.append(out)
    stereo = np.stack(channels, axis=1)
    stereo = seamless(stereo, 3.0)
    return stereo * (.75 / np.max(np.abs(stereo)))


def main():
    for index in range(3):
        write_wav(WATER / f"swim_stroke{index + 1}.wav", surface_stroke(101 + index))
    for index in range(2):
        write_wav(WATER / f"under_stroke{index + 1}.wav", under_stroke(201 + index))
    write_wav(WATER / "water_entry.wav", water_entry(301))
    for index in range(2):
        write_wav(WATER / f"tread{index + 1}.wav", tread(311 + index))
    write_wav(WATER / "line_whiz.wav", line_whiz(401))
    write_wav(WATER / "lure_plop.wav", lure_plop(402))
    for index in range(2):
        write_wav(WATER / f"nibble{index + 1}.wav", nibble(403 + index))
    for index in range(2):
        write_wav(WATER / f"fish_splash{index + 1}.wav", fish_splash(411 + index))
    write_wav(WATER / "reel_crank.wav", reel_crank(421))
    for index in range(3):
        write_wav(WATER / f"chew{index + 1}.wav", chew(501 + index))
    write_wav(WATER / "swallow.wav", swallow(511))
    write_ogg(WATER / "ocean_waves.ogg", ocean_loop())
    write_ogg(WATER / "underwater_bed.ogg", underwater_loop())


if __name__ == "__main__":
    main()
