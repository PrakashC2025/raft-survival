"""Speech for every story line. Offline, free: Kokoro-82M (Apache-2.0) through sherpa-onnx.

  python tools/generate_voices.py --model DIR [--jobs 2] [--list]

Reads the lines out of scripts/*.gd, writes audio/voice/<key>.ogg (mono 24 kHz Vorbis)
and audio/voice/index.json {key: [seconds, envelope]}. Only missing clips are made and
clips whose line is gone are removed, so run it again after any change of the text.
key = first 12 hex digits of sha1("WHO|text"), as in scripts/voice_box.gd.
"""
import argparse, ast, glob, hashlib, json, os, re, sys, zlib
from concurrent.futures import ProcessPoolExecutor
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "voice")
RATE = 24000
FPS = 15                    # mouth envelope, one digit 0-9 per step
# speaker number, speed, pitch factor, colour
CAST = {
    "YOU": (16, 1.00, 1.00, "plain"),
    "NOVA": (3, 1.04, 1.07, "nova"),
    "MIRA": (21, 0.97, 0.98, "radio"),
    "AEON": (27, 0.90, 0.84, "aeon"),
    "KAVAL": (14, 0.92, 0.88, "metal"),
    "FISHERMAN": (26, 0.95, 0.95, "radio"),
    "NURSE": (5, 1.03, 0.97, "radio"),
    "A CHILD": (10, 1.00, 1.20, "radio"),
    "STATIC": (12, 0.94, 0.97, "static"),
}
SPARE = [2, 9, 11, 13, 15, 17, 18, 20, 22, 23, 24, 25]     # anyone the story adds later
SAY_AS = {"Drifthorn": "Drift horn", "medkit": "med kit", "AEON": "Eon", "NOVA": "Nova", "KAVAL": "Kaval", "Guardian 01": "Guardian zero one", "·": ","}
SAD = ("mother", "cannot return", "lonely", "forty days", "stopped believing", "gone", "stay with me", "drowned", "small again")
CALM = ("rest", "heart is slower", "stars", "lamp", "healing", "shining", "listen", "just... look", "do not worry")
ALARM = ("don't stand still", "careful", "inbound", "defend", "leave", "keep them off", "danger", "stay clear", "do not swim")


def key_of(who, text): return hashlib.sha1((who + "|" + text).encode()).hexdigest()[:12]


STR = r'"((?:[^"\\]|\\.)*)"'
def plain(raw): return ast.literal_eval('"' + raw + '"')


EXTRA = []                  # --with DIR: other working trees whose scripts replace the files of this one
def script_files():
    files = {}
    for root in [ROOT] + EXTRA:
        for path in glob.glob(os.path.join(root, "scripts", "*.gd")):
            files[os.path.basename(path)] = path
    # The story first, so that a stopped run has the lines that matter most.
    return [files[n] for n in sorted(files, key=lambda n: ({"story_radio.gd": 0, "nova_advice.gd": 1, "nova_robot.gd": 2}.get(n, 9), n))]


def lines():
    """Every [who, text] the game can say; a text that goes on at run time is kept up to the join."""
    found, partial = {}, []
    def add(who, raw, rest=""):
        text = plain(raw).strip()
        if len(text) < 2: return
        if "%s" in text or "%d" in text: partial.append((who, text)); return
        if rest.lstrip().startswith("+"): partial.append((who, text))
        found[(who, text)] = True
    for path in script_files():
        code = open(path, encoding="utf-8").read()
        name = os.path.basename(path)
        for m in re.finditer(r'\[\s*(?:\d+\s*,\s*)?"([A-Z][A-Z ]*)"\s*,\s*' + STR + r'\s*\]', code):
            if name == "story_radio.gd" or m[1] in CAST:
                if m[1] == "STATIC" or re.search("[a-z]", m[2]): add(m[1], m[2])
        for m in re.finditer(r'\bsay\(\s*"([A-Z][A-Z ]*)"\s*,\s*' + STR + r'([^\n]{0,4})', code): add(m[1], m[2], m[3])
        if name in ("sea_life.gd", "nova_robot.gd", "nova_advice.gd", "nova_panel.gd", "recordings.gd"):
            for m in re.finditer(r'\b_nova\(\s*' + STR, code): add("NOVA", m[1])
            for m in re.finditer(r'"line"\s*:\s*' + STR, code): add("NOVA", m[1])
        if name == "island_missions.gd":
            for m in re.finditer(r'\b_say\(\s*' + STR + r'([^\n]{0,4})', code): add("NOVA", m[1], m[2])
            for m in re.finditer(r'"offer"\s*:\s*' + STR, code): add("NOVA", m[1])
        # What she knows about the thing in the hand: the panel shows it, she reads it out.
        if name == "wild_fruits.gd":
            for m in re.finditer(r'"(?:clue|fact)"\s*:\s*' + STR, code): add("NOVA", m[1])
        if name == "nova_lens.gd":
            for m in re.finditer(r'\t"[^"]+":\["[^"]*","[^"]*","[^"]*",' + STR, code): add("NOVA", m[1])
        if name == "item_guide.gd":
            block = code[code.index("const PURPOSES"):]
            for m in re.finditer(r'"[^"\n]+"\s*:\s*' + STR, block[:block.index("}")]): add("NOVA", m[1])
        # Marked by hand: a line that ends in  ## voice: WHO  has all its long texts spoken.
        for row in code.splitlines():
            m = re.search(r'## voice: ([A-Z ]+)$', row)
            if m:
                for s in re.finditer(STR, row[:m.start()]):
                    if " " in s[1] and re.search("[a-z]", s[1]): add(m[1].strip(), s[1])
    return list(found), partial


def mood(text):
    """[speed factor, pitch factor, loudness, pause factor]"""
    low = text.lower()
    speed, pitch, gain, wait = 1.0, 1.0, 1.0, 1.0
    if any(w in low for w in SAD): speed, pitch, gain, wait = .92, .985, .9, 1.35
    elif any(w in low for w in ALARM): speed, pitch, gain, wait = 1.10, 1.025, 1.08, .7
    elif any(w in low for w in CALM): speed, pitch, gain, wait = .94, 1.0, .92, 1.2
    if text.count("!") : speed *= 1.04; pitch *= 1.02; gain *= 1.05
    if len(text) < 28: speed *= .95
    return speed, pitch, gain, wait


def pieces(text):
    """[(words, silence after)] – dots and stops are breaths, not read marks."""
    text = re.sub(r"\.\.\.kssh\.\.\.|kssh\.\.\.|\.\.\.\s*kssh", "~", text)
    out = []
    for part in re.split(r"(\.\.\.|~|(?<=[.!?])\s+)", text):
        if part is None: continue
        if part in ("...", "~"):
            if out: out[-1][1] = .42
            else: out.append(["", .22])
        elif part.strip():
            for a, b in SAY_AS.items(): part = part.replace(a, b)
            words = " ".join(w.capitalize() if len(w) > 3 and w.isupper() else w for w in part.split())
            if re.search(r"\w", words): out.append([words.strip(), .16])
    return out


def band(x, low, high):
    from scipy.signal import butter, sosfilt
    return sosfilt(butter(4, [low, high], "band", fs=RATE, output="sos"), x)


def comb(x, ms, mix):
    n = int(RATE * ms / 1000); y = x.copy(); y[n:] += x[:-n] * mix; return y


def colour(x, kind, seed):
    from scipy.signal import butter, sosfilt
    rng = np.random.default_rng(seed); t = np.arange(len(x)) / RATE
    if kind == "nova":
        # A kind voice through a small speaker: close echo, a trace of a ring tone, no boom.
        x = sosfilt(butter(2, 170, "high", fs=RATE, output="sos"), x)
        x = comb(comb(x, 7.3, .26), 11.9, -.16) + x * np.sin(TAU * 62 * t) * .13
    elif kind == "aeon":
        # Two copies a hair apart and a long cold room.
        n = int(.013 * RATE); low = np.interp(np.arange(len(x)) * .988, np.arange(len(x)), x)
        x = x + .45 * low; x = comb(x, 4.1, .30)
        y = np.concatenate([x, np.zeros(int(.7 * RATE))]); wet = np.zeros_like(y)
        for ms, k in ((53, .24), (97, .19), (151, .14), (233, .10), (347, .07), (491, .045)):
            d = int(RATE * ms / 1000); wet[d:] += y[:-d] * k
        x = y + sosfilt(butter(2, 2600, "low", fs=RATE, output="sos"), wet)
    elif kind == "metal":
        x = comb(comb(x, 3.2, .38), 5.7, .24); x = np.tanh(x * 1.6) / 1.5
    elif kind in ("radio", "static"):
        rough = kind == "static"
        x = band(np.tanh(x * 2.2) / 1.7, 330, 3300)
        pad = int(.09 * RATE); x = np.concatenate([np.zeros(pad), x, np.zeros(pad)])
        hiss = band(rng.standard_normal(len(x)), 500, 3600)
        x = x + hiss * (.030 if rough else .009)
        for at in ([.02] if not rough else [.02, .3, .55, .8]):
            a = int(len(x) * at * (1 if rough else .2)); n = int(RATE * (.16 if rough else .035)); n = min(n, len(x) - a)
            x[a:a + n] += hiss[a:a + n] * np.hanning(n) * (.16 if rough else .07)
    return x


TAU = np.pi * 2
# Names the voice's word list does not know, in its own sound signs.
NAMES = {"kaval": "k ə v ˈ ɑ l"}
def extra_words(model, texts):
    """The engine skips a word it does not know. Build plurals, 's and -ed forms from the word they
    come from, and say which words are still unknown."""
    lex = {}
    for row in open(model + "/lexicon-us-en.txt", encoding="utf-8"):
        word, _, sound = row.strip().partition(" "); lex.setdefault(word.lower(), sound)
    made, lost = dict(NAMES), set()
    for text in texts:
        for words, _ in pieces(text):
            for w in re.findall(r"[a-z']+", words.lower()):
                w = w.strip("'")
                if not w or w in lex or w in made: continue
                for cut, bases in (("'s", [w[:-2]]), ("s", [w[:-1], w[:-2]]), ("d", [w[:-2], w[:-1], w[:-3]])):
                    base = next((b for b in bases if w.endswith(cut) and b in lex), None)
                    if not base: continue
                    sound = lex[base]; last = sound.split()[-1]
                    if cut == "d": end = "ᵻ d" if last in "td" else ("t" if last in "ptkfsʃʧθ" else "d")
                    else: end = "ᵻ z" if last in "szʃʒʧʤ" else ("s" if last in "ptkfθ" else "z")
                    made[w] = sound + " " + end; break
                else: lost.add(w)
    path = os.path.join(__import__("tempfile").gettempdir(), "raft_voice_words.txt")
    with open(path, "w", encoding="utf-8") as f: f.writelines(f"{a} {b}\n" for a, b in sorted(made.items()))
    if lost: print("NOT SPOKEN, spell these words another way in SAY_AS or NAMES:", sorted(lost))
    return path


_tts = None
def _speak(words, sid, speed, model):
    global _tts
    import sherpa_onnx as so
    if _tts is None:
        k = so.OfflineTtsKokoroModelConfig(model=model + "/model.onnx", voices=model + "/voices.bin", tokens=model + "/tokens.txt",
            data_dir=model + "/espeak-ng-data", lexicon=model + "/lexicon-us-en.txt," + os.path.join(__import__("tempfile").gettempdir(), "raft_voice_words.txt"), dict_dir=model + "/dict") if os.path.isdir(model + "/dict") else None
        _tts = so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(kokoro=k, num_threads=1), max_num_sentences=1))
    got = _tts.generate(words, sid=sid, speed=speed)
    x = np.asarray(got.samples, dtype=np.float64)
    loud = np.flatnonzero(np.abs(x) > .006)          # no dead air inside a sentence chain
    if len(loud): x = x[max(0, loud[0] - 480):loud[-1] + 960]
    if got.sample_rate != RATE: x = np.interp(np.arange(0, len(x), got.sample_rate / RATE), np.arange(len(x)), x)
    return x


def envelope(x):
    n = RATE // FPS; count = max(1, len(x) // n)
    r = np.array([np.sqrt(np.mean(x[i * n:(i + 1) * n] ** 2) + 1e-12) for i in range(count)])
    r = np.clip(r / max(1e-4, np.percentile(r, 95)), 0, 1) ** .8
    return "".join(str(int(v)) for v in np.round(r * 9))


def make(job):
    who, text, model, out = job
    import soundfile as sf
    sid, speed, pitch, kind = CAST.get(who, (SPARE[zlib.crc32(who.encode()) % len(SPARE)], 1.0, 1.0, "radio"))
    quick, high, gain, wait = mood(text); pitch *= high; parts = []
    for words, rest in pieces(text):
        if words:
            x = _speak(words, sid, speed * quick / pitch, model)
            parts.append(np.interp(np.arange(0, len(x), pitch), np.arange(len(x)), x))
        parts.append(np.zeros(int(rest * wait * RATE)))
    if not any(np.any(p) for p in parts): return None
    x = np.concatenate(parts[:-1] if len(parts) > 1 else parts)
    x = colour(x, kind, zlib.crc32(text.encode()))
    # Same loudness for everyone, then the mood on top; soft ends, no clicks, no clipping.
    talk = x[np.abs(x) > .02 * np.max(np.abs(x))]
    x = x * (.105 * gain / max(1e-6, np.sqrt(np.mean(talk ** 2))))
    x = np.where(np.abs(x) > .7, np.sign(x) * (.7 + .22 * np.tanh((np.abs(x) - .7) / .22)), x)
    n = int(.012 * RATE); x[:n] *= np.linspace(0, 1, n); x[-n:] *= np.linspace(1, 0, n)
    key = key_of(who, text)
    sf.write(os.path.join(out, key + ".tmp"), x.astype(np.float32), RATE, format="OGG", subtype="VORBIS", compression_level=.88)
    os.replace(os.path.join(out, key + ".tmp"), os.path.join(out, key + ".ogg"))
    return key, round(len(x) / RATE, 2), envelope(x), float(np.max(np.abs(x))), who


def main():
    a = argparse.ArgumentParser(); a.add_argument("--model"); a.add_argument("--jobs", type=int, default=2); a.add_argument("--list", action="store_true"); a.add_argument("--with", dest="extra", action="append", default=[])
    a = a.parse_args(); EXTRA.extend(a.extra); found, partial = lines()
    print(len(found), "lines;", len(partial), "are finished at run time (only the fixed start is spoken):")
    for who, text in partial: print("   ", who, "|", text)
    if a.list:
        for who, text in found: print(key_of(who, text), who, "|", text)
        return
    os.makedirs(OUT, exist_ok=True); path = os.path.join(OUT, "index.json")
    index = {k: v for k, v in json.load(open(path)).items() if os.path.exists(os.path.join(OUT, k + ".ogg"))} if os.path.exists(path) else {}
    want = {key_of(*l): l for l in found}
    for key in list(index):
        if key not in want: del index[key]
    for file in os.listdir(OUT):
        if re.fullmatch(r"[0-9a-f]{12}\.ogg(\.import)?|.*\.tmp", file) and file[:12] not in want: os.remove(os.path.join(OUT, file))
    # A clip made by a run that was stopped before it wrote the list is made again.
    todo = [(w, t, a.model, OUT) for k, (w, t) in want.items() if k not in index or not os.path.exists(os.path.join(OUT, k + ".ogg"))]
    extra_words(a.model, [t for _, t in found])
    print(len(todo), "to make", flush=True); peak = 0; total = 0
    with ProcessPoolExecutor(min(a.jobs, 2)) as pool:
        for i, got in enumerate(pool.map(make, todo)):
            if got is None: print("no words:", todo[i][1]); continue
            index[got[0]] = [got[1], got[2]]; peak = max(peak, got[3]); total += got[1]
            if i % 6 == 5: json.dump(index, open(path, "w"), separators=(",", ":"), sort_keys=True); print(i + 1, "done", flush=True)
    json.dump(index, open(path, "w"), separators=(",", ":"), sort_keys=True)
    size = sum(os.path.getsize(os.path.join(OUT, k + ".ogg")) for k in index)
    print(f"{len(index)} clips, {sum(v[0] for v in index.values()):.0f} s, {size / 1e6:.2f} MB; new: {total:.0f} s, highest peak {peak:.2f}")


if __name__ == "__main__": main()
