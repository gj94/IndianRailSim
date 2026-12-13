"""Levels of a recording made by tools/record_life_sound.gd: for the master and each bus
recorded beside it, RMS, A-weighted RMS, the loudest second (A), the quietest second (A),
peak and clipped samples; what started when (from the JSON); and a spectrogram sheet.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/levels.py <file.wav> [--sheet=<png>]
"""
import sys, os, json, glob
import numpy as np, soundfile as sf
from scipy import signal


def a_weight(sr):
    f1, f2, f3, f4 = 20.598997, 107.65265, 737.86223, 12194.217
    nums = [(2 * np.pi * f4) ** 2 * 10 ** (1.9997 / 20), 0, 0, 0, 0]
    dens = np.polymul([1, 4 * np.pi * f4, (2 * np.pi * f4) ** 2], [1, 4 * np.pi * f1, (2 * np.pi * f1) ** 2])
    dens = np.polymul(np.polymul(dens, [1, 2 * np.pi * f3]), [1, 2 * np.pi * f2])
    return signal.bilinear(nums, dens, sr)


def db(x):
    return 20 * np.log10(max(x, 1e-12))


def describe(path):
    y, sr = sf.read(path, always_2d=True)
    if len(y) == 0: return None
    b, a = a_weight(sr)
    ya = signal.lfilter(b, a, y, axis=0)
    rms = np.sqrt(np.mean(y ** 2)); arms = np.sqrt(np.mean(ya ** 2))
    n = sr; secs = [np.sqrt(np.mean(ya[i: i + n] ** 2)) for i in range(0, len(ya) - n + 1, n // 2)] or [arms]
    return dict(seconds=len(y) / sr, rms=db(rms), a=db(arms), loud=db(max(secs)), quiet=db(min(secs)), peak=db(np.abs(y).max()), clipped=int((np.abs(y) >= .999).sum()))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    base = args[0][:-4]
    print("%-14s %7s %7s %7s %7s %7s %s" % ("bus", "RMS", "A", "loud1s", "quiet1s", "peak", "clipped"))
    files = [base + ".wav"] + sorted(glob.glob(base + "-*.wav"))
    for f in files:
        d = describe(f)
        if d is None: continue
        name = "master" if f == base + ".wav" else os.path.basename(f)[len(os.path.basename(base)) + 1: -4]
        print("%-14s %7.1f %7.1f %7.1f %7.1f %7.1f %d" % (name, d["rms"], d["a"], d["loud"], d["quiet"], d["peak"], d["clipped"]))
    if os.path.exists(base + ".json"):
        with open(base + ".json", encoding="utf-8") as fh: data = json.load(fh)
        print("life sound main thread:", data.get("life_ms"), "most voices", data.get("most_voices"))
        count = {}
        for row in data["timeline"]:
            for s in row.get("started", []):
                print("  %6.1f s  %-34s %5.1f km/h station %s standing %s crossing %s coach %s shell %s" % (row["t"], s, row["kmh"], row.get("station"), row.get("standing"), row.get("crossing"), row.get("coach"), row.get("shell")))
                count[s.split(":")[0]] = count.get(s.split(":")[0], 0) + 1
        print("started:", count)
        last = data["timeline"][-1] if data["timeline"] else {}
        print("at the end:", {k: last.get(k) for k in ("kmh", "station", "standing", "crossing", "coach", "shell", "gains", "voices")})
    if "sheet" in opts:
        import subprocess
        want = [f for f in files if any(k in f for k in ("lifesound", "train", "stationpa")) or f == base + ".wav"]
        subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "inspect_life.py"), opts["sheet"]] + want + ["--max-hz=8000"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    main()
