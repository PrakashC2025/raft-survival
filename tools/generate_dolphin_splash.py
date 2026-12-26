"""Water only for the leaping dolphins: the game's own recorded water entries
without the body slam (nothing under 420 Hz, a soft start, a long falling end)."""
import numpy as np, wave
from scipy.signal import butter, sosfilt
def read(p):
    w = wave.open(p); d = np.frombuffer(w.readframes(-1), np.int16).astype(float)/32768
    return d.reshape(-1, w.getnchannels()).mean(1), w.getframerate()
for n, source in enumerate(["water_entry", "water_entry2", "water_entry3"], 1):
    x, r = read(f"audio/water/{source}.wav")
    x = sosfilt(butter(6, [420, 7500], "band", fs=r, output="sos"), x)
    env = np.sqrt(sosfilt(butter(2, 18, fs=r, output="sos"), x*x).clip(0)) + 1e-4
    x = x/env**.55                                   # the slam no louder than the spray
    t = np.arange(len(x))/r
    x *= np.clip(t/.07, 0, 1)**1.5*np.exp(-np.maximum(0, t-.12)*2.6)*np.clip((t[-1]-t)/.15, 0, 1)
    x *= .5/np.abs(x).max()
    w = wave.open(f"audio/sea/dolphin_splash{n}.wav", "w"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(r)
    w.writeframes((x*32767).astype(np.int16).tobytes()); w.close(); print(n, len(x)/r, r)
