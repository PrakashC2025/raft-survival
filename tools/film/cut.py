"""Joins the filmed shots into video/new_game_intro.ogv with voices, game sounds
and a synthesised score.   python3 tools/film/cut.py <frames folder> <hero.mp3> <nova.mp3>
Needs numpy and an ffmpeg with libtheora/libvorbis."""
import subprocess, sys, os, glob, wave
import numpy as np
SHOTS = ["a_city", "b_order", "c_quake", "d_wave", "e_raft", "f_nova", "g_build", "h_hunt", "i_dive", "j_machines", "k_hero"]
FPS, RATE, TITLE = 24, 48000, 2.4
folder, hero_file, nova_file = sys.argv[1:4]
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
trim = {"j_machines": 52}                       # the last line lands on the suit
frames, start = [], {}
for shot in SHOTS:
    found = sorted(glob.glob(f"{folder}/{shot}/*.jpg"))
    assert found, shot
    start[shot] = len(frames) / FPS
    frames += found[-trim[shot]:] if shot in trim else found
film = len(frames) / FPS
total = film + TITLE
print({k: round(v, 2) for k, v in start.items()}, "film", round(film, 2), "total", round(total, 3))
n = int(total * RATE)
mix = np.zeros((n, 2), np.float32)

def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
def put(sound, at, gain=1.0, fade_in=.01, fade_out=.05, length=None, loop=False):
    if loop and length:
        sound = np.tile(sound, (int(length * RATE / len(sound)) + 1, 1))
    if length: sound = sound[:int(length * RATE)]
    sound = sound * gain
    a, b = min(int(fade_in * RATE), len(sound)), min(int(fade_out * RATE), len(sound))
    sound[:a] *= np.linspace(0, 1, a)[:, None]
    if b: sound[-b:] *= np.linspace(1, 0, b)[:, None]
    i = int(at * RATE); m = min(len(sound), n - i)
    if m > 0: mix[i:i + m] += sound[:m]
game = lambda p: load(f"{root}/audio/{p}")

# ---- score: slow minor pads, a low pulse once the machines are named
rng = np.random.default_rng(3)
def pad(notes, at, length, gain, bright=.35):
    t = np.arange(int(length * RATE)) / RATE; out = np.zeros((len(t), 2), np.float32)
    for note in notes:
        f = 440 * 2 ** ((note - 69) / 12)
        for ch in (0, 1):
            for cents in (-7, 0, 6):
                g = f * 2 ** ((cents + (ch - .5) * 3) / 1200); ph = rng.random() * 6.28
                for h in range(1, 7): out[:, ch] += np.sin(2 * np.pi * g * h * t + ph * h) * bright ** (h - 1) / h
    out *= (1 + .12 * np.sin(2 * np.pi * .23 * t))[:, None] / (len(notes) * 3)
    put(out, at, gain, min(1.6, length * .4), min(2.0, length * .45))
def drum(at, gain, deep=46):
    t = np.arange(int(.9 * RATE)) / RATE
    hit = np.sin(2 * np.pi * (deep * t + 22 * (1 - np.exp(-t * 26)) / 26 * 2)) * np.exp(-t * 5.5)
    put(np.repeat(hit[:, None], 2, 1).astype(np.float32), at, gain)
raft, nova, build = start["e_raft"], start["f_nova"], start["g_build"]
machines, suit = start["j_machines"], start["k_hero"]
pad([38, 45, 53], 0, 6.6, .20); pad([38, 46, 53, 58], 5.6, 6.0, .20)
pad([37, 44, 49, 52], start["c_quake"] - .6, 4.6, .25, .5); pad([36, 43, 51, 55, 60], start["d_wave"] - .4, raft - start["d_wave"] + 1.0, .28, .55)
pad([50, 57, 62], raft, 5.4, .13, .25); pad([46, 53, 62, 65], nova - .3, 3.4, .14, .25); pad([48, 55, 64, 67], nova + 2.6, 3.4, .15, .28)
pad([38, 50, 57, 62], build - .2, 4.6, .20, .4); pad([34, 46, 53, 58, 62], machines - .2, 3.0, .24, .5)
pad([38, 50, 57, 62, 66, 69], suit - .1, total - suit + .1, .30, .45)
for i in range(int((suit - build) * 2.2)): drum(build + i / 2.2, .30 if i % 2 else .42)
for at in (start["b_order"] + 1.9, start["c_quake"], suit, film): drum(at, .8, 36)

# ---- the world
put(game("sea_wind.wav"), 0, .20, 1, 1, raft, True)
put(game("combat/boss_power_up.wav"), start["b_order"] + 1.7, .45); put(game("combat/alarm.wav"), start["b_order"] + 2.6, .22)
put(game("thunder_far.wav"), start["c_quake"] - .1, .9)
for i in range(4): put(game("combat/explosion.wav"), start["c_quake"] + .6 + i * .6, .42 - i * .05)
put(game("water/ocean_waves.ogg"), start["d_wave"] - .3, 1.3, 1.2, .5, raft - start["d_wave"] + .4); put(game("thunder_near.wav"), start["d_wave"] + 1.2, .55)
put(game("water/ocean_waves.ogg"), raft + .1, .34, .8, .6, build - raft)
dive = start["i_dive"]; put(game("water/underwater_bed.ogg"), dive, .7, .1, .2, machines - dive)
put(game("combat/boss_roar.wav"), machines + .15, .55); put(game("combat/boss_step1.wav"), machines + 1.2, .6)
put(game("combat/boss_flame.wav"), suit, .25, .2, 1.5, total - suit, True)

# ---- voices: the hero's track opens for Nova between "around me" and "So I build"
hero, helper = load(hero_file), load(nova_file); cut = int(23.4 * RATE)
gap = build + .08 - 23.8
duck = np.ones(n, np.float32)
for track, at in ((hero[:cut], 0.0), (helper, nova + .35), (hero[cut:], 23.4 + gap)):
    i = int(at * RATE); m = min(len(track), n - i); loud = np.abs(track[:m]).max(1)
    k = int(.25 * RATE); env = np.convolve(loud[::48], np.ones(k // 48) * 48 / k, "same").repeat(48)[:m]
    duck[i:i + m] = np.minimum(duck[i:i + m], 1 - .5 * np.clip(env / .05, 0, 1))
mix *= duck[:, None]
put(hero[:cut], 0, 1.25); put(helper, nova + .35, 1.15); put(hero[cut:], 23.4 + gap, 1.25)
mix = np.tanh(mix * .95); fade = int(1.2 * RATE); mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
with wave.open(f"{folder}/sound.wav", "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE); w.writeframes((mix * 32000).astype("<i2").tobytes())
with open(f"{folder}/list.txt", "w") as f:
    for p in frames: f.write(f"file '{os.path.abspath(p)}'\nduration {1 / FPS:.6f}\n")
draw = "drawtext=text='{}':fontcolor=white:fontsize={}:x=(w-text_w)/2:y={}:alpha='clip((t-{})/0.7,0,1)':shadowx=2:shadowy=2"
look = f"fps={FPS},tpad=stop_mode=clone:stop_duration={TITLE},eq=contrast=1.05:saturation=1.06,fade=in:0:14," + \
    draw.format("OCEAN SURVIVAL", 62, "h*0.05", film - .5) + "," + draw.format("NINETY-FIVE PERCENT WATER. ONE SURVIVOR.", 19, "h*0.05+66", film + .1) + \
    f",fade=out:st={total - .35}:d=0.35:color=0x05080c"
out = f"{root}/video/new_game_intro.ogv"
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", f"{folder}/list.txt", "-i", f"{folder}/sound.wav", "-vf", look, "-t", f"{total:.4f}",
    "-c:v", "libtheora", "-q:v", "8", "-g", "24", "-pix_fmt", "yuv420p", "-c:a", "libvorbis", "-q:a", "5", out], check=True)
subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{total - .9:.3f}", "-i", out, "-frames:v", "1", "-q:v", "3", f"{root}/video/intro_arrival.jpg"], check=True)
print("hero second part starts", round(23.4 + gap, 2), "size", os.path.getsize(out) // 1024, "KB")
