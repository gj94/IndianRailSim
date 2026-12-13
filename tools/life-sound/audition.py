"""Strings the bank's sounds together by kind, so they can be heard in a few minutes:
.local/life/soundlife/audition/<kind>.wav, each sound once (loops: their first seconds) with
half a second between, and a text file saying what plays when.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/audition.py
"""
import json, os
import numpy as np, soundfile as sf, librosa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "sounds", "life")
OUT = os.path.join(ROOT, ".local", "life", "soundlife", "audition")
SR = 32000
KINDS = {
    "1-vendors-malayalam": lambda n: n.startswith("call-") and "-ta-" not in n,
    "2-vendors-tamil": lambda n: n.startswith("call-") and "-ta-" in n,
    "3-shouts-children-neighbours": lambda n: n.startswith(("shout-", "kids-", "say-")),
    "4-crowd-and-coach-talk": lambda n: n.startswith("babble-"),
    "5-birds-and-animals": lambda n: n.startswith(("song-", "crow-", "koel-", "kite-", "sparrows-", "pigeons-", "wings-", "rooster-", "dog-", "cow-", "goat-", "crickets")),
    "6-road-and-crossing": lambda n: n.startswith(("crossing-bell", "horn-", "idle-", "cycle-bell")),
    "7-platform-things": lambda n: n.startswith(("trolley-", "glass-", "whistle-", "tube-hum")),
    "8-in-the-coach": lambda n: n.startswith(("fan", "phone-", "cough-", "snore", "baby-")),
    "9-village": lambda n: n.startswith(("cooker-", "temple-bell", "church-bell", "loudspeaker-melody", "melam")),
}
os.makedirs(OUT, exist_ok=True)
with open(os.path.join(SRC, "bank.json"), encoding="utf-8") as f:
    bank = json.load(f)
names = sorted(bank["files"])
used = set()
for kind, test in KINDS.items():
    parts = []; notes = []; at = 0.0
    for name in names:
        if not test(name): continue
        used.add(name)
        y, sr = sf.read(os.path.join(SRC, name + ".wav"))
        if sr != SR: y = librosa.resample(y, orig_sr=sr, target_sr=SR)
        if bank["files"][name]["loop"]: y = y[: int(min(len(y) / SR, 8.0) * SR)]
        notes.append("%6.1f s  %s" % (at, name))
        parts += [y, np.zeros(int(.5 * SR))]; at += len(y) / SR + .5
    if not parts: continue
    sf.write(os.path.join(OUT, kind + ".wav"), np.concatenate(parts).astype(np.float32), SR, subtype="PCM_16")
    with open(os.path.join(OUT, kind + ".txt"), "w", encoding="utf-8") as f: f.write("\n".join(notes) + "\n")
    print("%-32s %3d sounds, %5.0f s" % (kind, len(notes), at))
left = [n for n in names if n not in used]
if left: print("not in any kind:", left)
