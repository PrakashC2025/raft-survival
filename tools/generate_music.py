"""Composes the four quiet pieces of the game (original, no samples).
Run: python tools/generate_music.py   -> audio/music/*.ogg"""
import os
import numpy as np
import soundfile as sf
R = 32000
rng = np.random.default_rng(7)
def hz(n): return 440.0*2**((n-69)/12)
def env(n, a, r):
    t = np.arange(n)/R; e = np.minimum(1, t/a); k = int(r*R); e[-k:] *= np.linspace(1, 0, k)**1.6; return e
def pad(note, sec, bright=.35):
    n = int(sec*R); t = np.arange(n)/R; out = np.zeros((n, 2)); f = hz(note)
    for side in (0, 1):
        for det in (-.0021, .0013, .003):
            p = rng.uniform(0, 6.28); v = 1+.0012*np.sin(6.28*.17*t+p); w = 2*np.pi*np.cumsum(f*(1+det*(1 if side else -1))*v)/R
            for h in range(1, 6): out[:, side] += np.sin(w*h+p*h)*bright**(h-1)/h
    return out/3*env(n, sec*.35, sec*.45)[:, None]
def pluck(note, sec=5.0, soft=.5):
    n = int(sec*R); t = np.arange(n)/R; f = hz(note); out = np.zeros(n)
    for h, a in ((1, 1), (2, .42*soft), (3, .20*soft), (4.02, .10*soft)): out += a*np.sin(2*np.pi*f*h*t)*np.exp(-t*(1.0+h*.75))
    out *= np.minimum(1, t/.006); out[-R//4:] *= np.linspace(1, 0, R//4)
    a = rng.uniform(.3, .7); return np.stack([out*(1-a), out*a], 1)
def room(x, wet=.45):
    out = x.copy()
    for d, g in ((.031, .5), (.047, .45), (.071, .4), (.113, .35), (.173, .30), (.271, .25), (.419, .2), (.613, .14), (.887, .1)):
        k = int(d*R); y = np.zeros_like(x); y[k:] = x[:-k, ::-1]*g; out += y*wet
    return out
class Piece:
    def __init__(s, sec): s.x = np.zeros((int(sec*R), 2))
    def put(s, at, y, g):
        i = int(at*R); m = min(len(y), len(s.x)-i)
        if m > 0: s.x[i:i+m] += y[:m]*g
    def save(s, name, peak=.55):
        x = room(s.x); k = R*3; x[:k] *= np.linspace(0, 1, k)[:, None]; x[-k:] *= np.linspace(1, 0, k)[:, None]
        F = np.fft.rfftfreq(len(x), 1/R); X = np.fft.rfft(x, axis=0); X *= (1/(1+(F/5200)**4)*(F**2/(F**2+38**2)))[:, None]; x = np.fft.irfft(X, len(x), axis=0)
        x *= peak/np.abs(x).max(); os.makedirs("audio/music", exist_ok=True)
        with sf.SoundFile("audio/music/"+name, "w", R, 2, format="OGG", subtype="VORBIS", compression_level=.72) as f:
            for i in range(0, len(x), R): f.write(x[i:i+R].astype(np.float32))
        print(name, round(len(x)/R), "s", os.path.getsize("audio/music/"+name)//1024, "KB")
def song(name, sec, chords, step, scale, plucks, soft, low=-12, bright=.3):
    p = Piece(sec); at = 0.0; i = 0; last = len(scale)//2
    while at < sec-step:
        c = chords[i % len(chords)]
        for n in c: p.put(at, pad(n, step*1.55, bright), .16)
        p.put(at, pad(c[0]+low, step*1.5, .2), .20)
        for b in range(plucks):
            if rng.random() < .72:
                last = int(np.clip(last+rng.integers(-2, 3), 0, len(scale)-1)); n = scale[last]
                if b == 0: n = min(scale, key=lambda v: min(abs((v-q) % 12) for q in c)+abs(v-n)*.05)
                p.put(at+b*step/plucks+rng.uniform(0, .05), pluck(n, 5, soft), .22*rng.uniform(.6, 1))
        at += step; i += 1
    p.save(name)
D = [62, 64, 66, 69, 71, 74, 76, 78, 81]
song("calm_day.ogg", 76, [[50, 57, 62, 66], [47, 54, 59, 66], [55, 59, 62, 69], [57, 61, 64, 69]], 6.0, D, 6, .6)
song("still_night.ogg", 88, [[45, 52, 57, 60], [41, 48, 57, 64], [48, 55, 60, 64], [43, 50, 59, 62]], 8.0, [57, 60, 64, 67, 69, 72, 76], 4, .3, bright=.22)
song("deep_water.ogg", 70, [[38, 45, 53, 57], [34, 46, 50, 57], [36, 43, 52, 55]], 9.0, [69, 72, 74, 77, 81], 3, .15, low=0, bright=.16)
p = Piece(48.0)
beat = 60/92
for i in range(int(48/beat)):
    t = np.arange(int(.5*R))/R; thud = np.sin(2*np.pi*(46*t+9*(1-np.exp(-t*22))))*np.exp(-t*9); g = (.8, 0, .42, .3)[i % 4]
    p.put(i*beat, np.stack([thud, thud], 1), g*.7)
    n = [38, 38, 41, 38, 43, 41, 38, 36][(i//4) % 8]
    for half in (0, .5): p.put((i+half)*beat, pluck(n+12, .9, .9), .20)
for i in range(6):
    for n in ([38, 45, 50], [36, 43, 51], [41, 48, 50], [38, 45, 53])[i % 4]: p.put(i*8, pad(n, 11, .4), .15)
p.save("iron_pulse.ogg", .6)
