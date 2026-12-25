"""Joins the filmed shots into video/new_game_intro.ogv with voices, recorded sounds
and a synthesised score.   python3 tools/film/cut.py <frames folder>
Needs numpy and an ffmpeg with libtheora/libvorbis. Prints the caption times."""
import subprocess, sys, os, glob, wave
import numpy as np
NIGHT = ["a_core", "b_city", "c_market", "d_ice", "e_window", "f_lamp", "g_street", "h_wave", "i_rush", "j_deep"]
SHOTS = NIGHT + ["k_raft", "l_nova", "m_build", "n_hunt", "o_dive", "p_machines", "l_home"]
FPS, RATE = 24, 48000
folder = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.dirname(os.path.dirname(here))
frames, start, length = [], {}, {}
for shot in SHOTS:
    found = sorted(glob.glob(f"{folder}/{shot}/*.jpg")); assert found, shot
    start[shot] = len(frames) / FPS; length[shot] = len(found) / FPS; frames += found
total = len(frames) / FPS; night = start["k_raft"]; home = start["l_home"]
print({k: round(v, 2) for k, v in start.items()}, "total", round(total, 3))
n = int(total * RATE); mix = np.zeros((n, 2), np.float32); talk = np.zeros((n, 2), np.float32)

def load(path, *effects):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, *(["-af", ",".join(effects)] if effects else []), "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
def put(sound, at, gain=1.0, fade_in=.01, fade_out=.05, long=None, loop=False, to=mix):
    if loop and long: sound = np.tile(sound, (int(long * RATE / len(sound)) + 1, 1))
    if long: sound = sound[:int(long * RATE)]
    sound = sound * gain; a, b = min(int(fade_in * RATE), len(sound)), min(int(fade_out * RATE), len(sound))
    sound[:a] *= np.linspace(0, 1, a)[:, None]
    if b: sound[-b:] *= np.linspace(1, 0, b)[:, None]
    i = max(0, int(at * RATE)); m = min(len(sound), n - i)
    if m > 0: to[i:i + m] += sound[:m]
game = lambda p, *e: load(f"{root}/audio/{p}", *e)
real = lambda p, *e: load(f"{root}/tools/audio_sources/{p}", *e)

# ---- score
rng = np.random.default_rng(3)
def pad(notes, at, long, gain, bright=.35):
    t = np.arange(int(long * RATE)) / RATE; out = np.zeros((len(t), 2), np.float32)
    for note in notes:
        f = 440 * 2 ** ((note - 69) / 12)
        for ch in (0, 1):
            for cents in (-7, 0, 6):
                g = f * 2 ** ((cents + (ch - .5) * 3) / 1200); ph = rng.random() * 6.28
                for h in range(1, 7): out[:, ch] += np.sin(2 * np.pi * g * h * t + ph * h) * bright ** (h - 1) / h
    put(out * (1 + .12 * np.sin(2 * np.pi * .23 * t))[:, None] / (len(notes) * 3), at, gain, min(1.4, long * .4), min(2.0, long * .45))
def bell(note, at, gain):                      # a soft struck string, the film's small tune
    t = np.arange(int(3.2 * RATE)) / RATE; f = 440 * 2 ** ((note - 69) / 12); s = sum(np.sin(2 * np.pi * f * h * (1 + .0004 * h * h) * t) * np.exp(-t * (1.1 + h * 1.3)) / h ** 1.4 for h in range(1, 7))
    s *= np.minimum(t / .006, 1); put(np.stack([s, np.roll(s, 260)], 1).astype(np.float32), at, gain); put(np.stack([np.roll(s, 900), s], 1).astype(np.float32), at + .31, gain * .3)
def drum(at, gain, deep=46):
    t = np.arange(int(1.1 * RATE)) / RATE; hit = np.sin(2 * np.pi * (deep * t + 22 * (1 - np.exp(-t * 26)) / 26 * 2)) * np.exp(-t * 4.6)
    put(np.repeat(hit[:, None], 2, 1).astype(np.float32), at, gain)
S = start
pad([38, 45, 53], 0, 5.0, .16); pad([34, 46, 53, 58], S["b_city"] - .3, 4.0, .16); pad([37, 44, 49, 52], S["b_city"] + 3.0, 4.2, .20, .5)
pad([38, 45, 50, 57], S["c_market"] - .2, 4.6, .12); pad([36, 43, 49, 52], S["d_ice"] - .2, 3.6, .20, .5)
pad([41, 48, 53, 60], S["e_window"] - .3, 5.2, .15, .28); pad([40, 47, 52, 55], S["f_lamp"] - .3, 3.4, .15, .3)
pad([38, 45, 50, 53, 57], S["g_street"] - .3, 4.8, .24, .5); pad([36, 43, 48, 51, 55, 60], S["h_wave"] - .2, 5.8, .30, .58)
pad([34, 41, 53], S["j_deep"] + .2, 4.0, .13, .2); pad([50, 57, 62], S["k_raft"], 5.2, .12, .25); pad([46, 53, 62, 65], S["l_nova"] - .3, 3.6, .13, .25); pad([48, 55, 64, 67], S["l_nova"] + 2.4, 3.6, .14, .28)
pad([38, 50, 57, 62], S["m_build"] - .2, 4.6, .20, .4); pad([34, 46, 53, 58, 62], S["p_machines"] - .2, 3.0, .24, .5); pad([38, 50, 57, 62, 66, 69], home - .2, total - home + .2, .22, .36)
for note, at in ((62, .9), (65, 1.7), (69, 2.5), (67, 3.6)): bell(note, at, .10)
for note, at in ((69, .2), (65, 1.1), (62, 2.0), (60, 3.0)): bell(note, S["e_window"] + at, .13)
for note, at in ((62, .6), (65, 1.5), (69, 2.4), (74, 3.6)): bell(note, S["l_nova"] + at, .11)
for note, at in ((62, .1), (66, .9), (69, 1.7), (74, 2.7), (78, 3.6)): bell(note, home + at, .12)
for i in range(int((home - S["m_build"]) * 2.4)): drum(S["m_build"] + i / 2.4, .26 if i % 2 else .40)
for i in range(int(length["g_street"] * 2.2)): drum(S["g_street"] + i / 2.2, .30 + .04 * i, 42)
for at in (S["b_city"] + 3.1, S["d_ice"], S["f_lamp"], S["h_wave"], home): drum(at, .75, 34)

# ---- the world: recordings first, then the machines
put(game("sea_wind.wav"), 0, .10, 1, 1, S["c_market"], True); put(game("combat/boss_power_up.wav"), S["b_city"] + 2.9, .30)
put(game("rain_ambience.wav"), S["c_market"], .55, .1, .15, length["c_market"], True); put(game("rain_ambience.wav"), S["e_window"], .16, .3, .2, length["e_window"], True)
put(game("rain_ambience.wav"), S["f_lamp"], .55, .1, .1, S["i_rush"] - S["f_lamp"], True)
for i, at in enumerate(np.arange(.2, 3.4, .52)): put(game(f"real/step_stone{i % 5 + 1}.wav"), S["c_market"] + at, .22)
for i in range(46): put(game(f"real/step_stone{i % 5 + 1}.wav"), S["f_lamp"] + 1.0 + i * .125 + rng.random() * .08, .10 + .010 * min(i, 26))
put(game("sea/sea_quake.wav"), S["c_market"] + 3.0, .7, .2, .4, 2.4); put(game("sea/sea_quake.wav"), S["d_ice"], .9, .05, .5, 3.2)
put(game("thunder_near.wav"), S["d_ice"] + .7, .60); put(game("combat/explosion.wav", "asetrate=30000", "aresample=48000"), S["d_ice"] + 1.2, .40)
put(game("thunder_far.wav"), S["e_window"] + 1.1, .55); put(game("thunder_far.wav"), S["f_lamp"] + 1.5, .5); put(game("thunder_near.wav"), S["g_street"] + .75, .5); put(game("thunder_near.wav"), S["h_wave"] + .5, .5)
deep = ("asetrate=26000", "aresample=48000", "lowpass=f=1500")       # surf slowed until it is a mountain of water
swell = int((S["i_rush"] - S["f_lamp"]) * RATE); roar = real("surf.wav", *deep); roar = np.tile(roar, (swell // len(roar) + 1, 1))[:swell]
put(roar * np.linspace(.15, 1.0, swell)[:, None] ** 1.5, S["f_lamp"], 1.5, .4, .3)
put(real("wave_break.wav", "asetrate=36000", "aresample=48000"), S["h_wave"] + .3, 1.1, .5, .3, S["j_deep"] - S["h_wave"] - .3); put(real("wave_break.wav"), S["i_rush"], 1.0, .1, .12, length["i_rush"])
put(real("plunge1.wav"), S["j_deep"] - .12, .9); put(game("water/water_entry2.wav"), S["j_deep"] - .05, .7); put(game("water/underwater_bed.ogg"), S["j_deep"], .55, .05, .5, length["j_deep"])
put(real("shore.wav"), S["k_raft"] + .1, .30, .8, .6, S["m_build"] - S["k_raft"], True); put(game("gull_call1.wav"), S["k_raft"] + .2, .10)
put(game("chop.ogg"), S["m_build"] + .2, .4); put(game("chop.ogg"), S["m_build"] + .75, .4)
put(game("water/underwater_bed.ogg"), S["o_dive"], .6, .1, .2, length["o_dive"]); put(game("combat/boss_roar.wav"), S["p_machines"] + .1, .40); put(game("combat/boss_step1.wav"), S["p_machines"] + 1.2, .5)
put(real("shore.wav"), home, .34, .6, .4, total - home, True)

# ---- voices
hero = ("highpass=f=70", "asetrate=23280", "aresample=48000", "equalizer=f=180:width_type=o:width=1.2:g=2.5", "equalizer=f=3200:width_type=o:width=1.4:g=1.5", "acompressor=threshold=-22dB:ratio=3:attack=8:release=160:makeup=2", "aecho=0.9:0.55:23|37|61:0.10|0.07|0.05")
nova = ("highpass=f=160", "asetrate=24720", "aresample=48000", "chorus=0.8:0.6:14|21:0.28|0.20:0.7|0.9:1.2|1.6", "flanger=delay=2:depth=1.2:speed=0.4:width=28", "acompressor=threshold=-22dB:ratio=3:attack=6:release=140:makeup=2", "aecho=0.9:0.5:19|31:0.12|0.08")
aeon = ("highpass=f=60", "asetrate=20600", "aresample=48000", "tremolo=f=46:d=0.18", "flanger=delay=5:depth=2:speed=0.15:regen=30:width=50", "acompressor=threshold=-24dB:ratio=4:attack=5:release=180:makeup=2.5", "aecho=0.85:0.7:90|170|290:0.30|0.22|0.14", "apad=pad_dur=0.6")
LINES = [("h1", "a_core", .4, hero, 1.0), ("h2", "b_city", .05, hero, 1.0), ("a1", "b_city", 3.15, aeon, .95), ("h3", "c_market", .6, hero, 1.0), ("h4", "d_ice", .05, hero, 1.05), ("h5", "e_window", 1.2, hero, 1.0),
    ("h6", "j_deep", .4, hero, 1.0), ("h7", "k_raft", .7, hero, 1.0), ("n1", "l_nova", 2.3, nova, 1.0), ("h8", "m_build", .45, hero, 1.0), ("h9", "p_machines", .3, hero, 1.05), ("h10", "l_home", .7, hero, 1.05)]
for name, shot, at, tone, gain in LINES:
    v = load(f"{here}/voice/{name}.wav", *tone); loud = np.sqrt(np.mean(v[np.abs(v).max(1) > .02] ** 2)); v *= .135 / loud
    heard = np.where(np.abs(v).max(1) > .012)[0]; put(v, S[shot] + at, gain, .005, .08, to=talk)
    print(f"cue {name}: {S[shot] + at + heard[0] / RATE:.2f} - {S[shot] + at + heard[-1] / RATE:.2f}")
loud = np.abs(talk).max(1); k = int(.30 * RATE); env = np.convolve(loud[::48], np.ones(k // 48) * 48 / k, "same").repeat(48)[:n]; env = np.pad(env, (0, n - len(env)))
mix *= (1 - .58 * np.clip(env / .04, 0, 1))[:, None]
out = mix * .8 + talk * 1.15; fade = int(.5 * RATE); out[-fade:] *= np.linspace(1, .0, fade)[:, None]
out = np.tanh(out * 1.05) ; out *= .89 / max(.89, np.abs(out).max()); print("peak", round(float(np.abs(out).max()), 3), "voice/bed rms", round(float(talk[loud > .02].std()), 3), round(float(mix[loud > .02].std()), 3))
with wave.open(f"{folder}/sound.wav", "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE); w.writeframes((out * 32000).astype("<i2").tobytes())
if "dry" in sys.argv: sys.exit()
with open(f"{folder}/list.txt", "w") as f:
    for p in frames: f.write(f"file '{os.path.abspath(p)}'\nduration {1 / FPS:.6f}\n")
# The title lies over the last shot and is gone before its last picture, where the game opens.
a, b = home + 2.5, total - 1.0
draw = f"drawtext=text='{{}}':fontcolor=white:fontsize={{}}:x=(w-text_w)/2:y={{}}:alpha='min(clip((t-{a:.2f})/0.6,0,1),clip(({b:.2f}-t)/0.5,0,1))':shadowx=2:shadowy=2:shadowcolor=black@0.6"
look = f"fps={FPS},scale=960:540:flags=lanczos,eq=gamma=1.22:contrast=1.03:saturation=0.96:enable='lt(t,{night:.3f})',noise=alls=3:allf=t:enable='lt(t,{night:.3f})',fade=in:0:10," \
    f"fade=t=in:st={night:.3f}:d=0.7:color=white:enable='gte(t,{night:.3f})'," + draw.format("OCEAN SURVIVAL", 60, "h*0.16") + "," + draw.format("NINETY-FIVE PERCENT WATER. ONE SURVIVOR.", 19, "h*0.16+68")
film = f"{root}/video/new_game_intro.ogv"
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", f"{folder}/list.txt", "-i", f"{folder}/sound.wav", "-vf", look, "-t", f"{total:.4f}",
    "-c:v", "libtheora", "-b:v", "6500k", "-g", "24", "-pix_fmt", "yuv420p", "-c:a", "libvorbis", "-q:a", "5", film], check=True)
subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{total - .12:.3f}", "-i", film, "-frames:v", "1", "-q:v", "2", "-update", "1", f"{root}/video/intro_arrival.jpg"], check=True)
print("size", os.path.getsize(film) // 1024, "KB")
