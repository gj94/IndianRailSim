"""Builds assets/sounds/life/ (docs/life-sound.md) from the synthesised WAVs
(tools/life-sound/synth_life.py) and the spoken takes (tools/life-sound/render_calls.py):
trims and levels each sound, layers the crowd babble from the spoken sentences, writes mono 16-bit
WAVs and bank.json (groups, vendors, lengths, levels).

WAV, not Vorbis as the announcements are: starting a Vorbis stream costs the main thread
about 0.7 ms (the decoder's set-up) and loading the 133 files 0.9 s; a WAV starts in 0.05 ms.
To stay small the spoken calls are kept at 22.05 kHz and the babble and other dull sounds
(LOW) at 16 kHz; the rest at 32 kHz.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/build_life_bank.py

Then Godot --import (take the import lock). Every sound is levelled to -20 dBFS over its
sounding part (frames within 30 dB of its loudest), peak at most -1.5 dBFS: the game's
levels (game/life_sound.gd LEVEL) are set on top of that.
"""
import json, os, hashlib
import numpy as np, soundfile as sf, librosa
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WAV = os.path.join(ROOT, ".local", "life", "soundlife", "wav")
TTS = os.path.join(ROOT, ".local", "life", "soundlife", "tts")
STAGE = os.path.join(ROOT, ".local", "life", "soundlife", "stage")
DEST = os.path.join(ROOT, "assets", "sounds", "life")
SR = 32000
TARGET = -20.0
LOOPS = {"crickets", "melam", "crossing-bell", "idle-bike", "idle-auto", "idle-bus", "tube-hum", "fan", "snore", "loudspeaker-melody",
         "sparrows-0", "sparrows-1", "babble-platform", "babble-crowd", "babble-coach", "babble-night"}


# Sounds with nothing above 5 kHz are kept at 16 kHz.
LOW = ("babble-", "loudspeaker-melody", "melam", "church-bell", "snore", "idle-", "tube-hum", "fan", "pigeons-", "trolley-")


FAMILY = {"chaya": "tea", "chaya2": "tea", "kaapi": "tea", "tea": "tea", "vada": "snacks", "pazham": "snacks", "vadai": "snacks",
          "vellam": "water", "thanni": "water", "pathram": "paper", "kadala": "nuts", "biriyani": "meals"}


def active_rms(y):
    frame = 1024
    n = len(y) // frame
    if n == 0: return float(np.sqrt(np.mean(y ** 2)) + 1e-12)
    p = (y[: n * frame].reshape(n, frame) ** 2).mean(axis=1)
    keep = p > p.max() * 1e-3
    return float(np.sqrt(p[keep].mean()) + 1e-12)


def level(y, target=TARGET, ceiling=-1.5):
    y = y - y.mean()
    y = y * (10 ** (target / 20) / active_rms(y))
    top = 10 ** (ceiling / 20)
    peak = np.abs(y).max()
    if peak > top:
        # A soft knee over the last 6 dB instead of a quieter file: shouts and bells keep their level.
        knee = top * .5
        over = np.abs(y) > knee
        y[over] = np.sign(y[over]) * (knee + (top - knee) * np.tanh((np.abs(y[over]) - knee) / (top - knee)))
    return y


def speech(path, speed=1.0):
    y, sr = sf.read(path, always_2d=True); y = y.mean(axis=1)
    y, _ = librosa.effects.trim(y, top_db=38, frame_length=1024, hop_length=256)
    y = librosa.resample(y, orig_sr=sr, target_sr=int(SR / speed)) if speed != 1.0 else librosa.resample(y, orig_sr=sr, target_sr=SR)
    y = signal.sosfilt(signal.butter(2, 110, btype="high", fs=SR, output="sos"), y)
    edge = int(.012 * SR)
    y[:edge] *= np.linspace(0, 1, edge); y[-edge:] *= np.linspace(1, 0, edge)
    return y


def lp(x, hz):
    return signal.sosfilt(signal.butter(2, hz, btype="low", fs=SR, output="sos"), x)


def wrap_add(buf, x, at, gain):
    n = len(buf); i = int(at * SR) % n
    x = x[: n]
    first = min(len(x), n - i)
    buf[i: i + first] += gain * x[:first]
    if first < len(x): buf[: len(x) - first] += gain * x[first:]


def babble(clips, rng, seconds, voices, cut, near, room):
    """Many people talking at once: `voices` sentences laid round the loop, each at its own
    distance (level and dullness) and pitch; `near` of them close enough to stand out a
    little. Wrapped round the loop's end, so it has no seam."""
    out = np.zeros(int(seconds * SR))
    for v in range(voices):
        y = clips[rng.integers(len(clips))]
        rate = rng.uniform(.92, 1.09)
        y = librosa.resample(y, orig_sr=SR, target_sr=int(SR * rate))
        close = v < near
        y = lp(y, rng.uniform(cut * 1.3, cut * 2.2) if close else rng.uniform(cut * .55, cut * 1.1))
        # Not a voice at a microphone: across a platform the chest's boom is gone.
        y = signal.sosfilt(signal.butter(2, 220, btype="high", fs=SR, output="sos"), y)
        y = y / active_rms(y)
        wrap_add(out, y, rng.uniform(0, seconds), rng.uniform(.5, .8) if close else rng.uniform(.12, .42))
    # Under the voices: people shifting, bags put down, sandals on the floor.
    n = len(out)
    bed = signal.sosfilt(signal.butter(2, [150, 1400], btype="band", fs=SR, output="sos"), np.tile(rng.standard_normal(n), 2))[n:]
    out = out / active_rms(out) + .05 * bed / (np.sqrt(np.mean(bed ** 2)) + 1e-9)
    for k in range(int(seconds * (1.5 + voices / 12.0))):
        m = int(.05 * SR); tap = lp(rng.standard_normal(m), rng.uniform(400, 1500)) * np.exp(-np.arange(m) / (SR * rng.uniform(.004, .012)))
        wrap_add(out, tap, rng.uniform(0, seconds), rng.uniform(.1, .5))
    if room > 0:
        wet = lp(out, 1800); mixed = out.copy()
        for k in range(10):
            wrap_add(mixed, wet, rng.uniform(.02, .18), room * rng.uniform(.3, .8))
        out = mixed
    return out


def main():
    os.makedirs(STAGE, exist_ok=True); os.makedirs(DEST, exist_ok=True)
    sounds = {}     # name -> samples
    info = {}
    # 1. The synthesised sounds.
    for f in sorted(os.listdir(WAV)):
        if not f.endswith(".wav"): continue
        y, sr = sf.read(os.path.join(WAV, f)); assert sr == SR
        sounds[f[:-4]] = y
    # 2. The spoken takes.
    with open(os.path.join(TTS, "tts-jobs.json"), encoding="utf-8") as f:
        jobs = json.load(f)
    vendors = {"ml": {}, "ta": {}}; shouts = {"ml": [], "ta": []}; kids_raw = []; talk = []
    rejected = []
    said = []
    for j in jobs:
        if not os.path.exists(j["path"]): continue
        if j["kind"] == "babble":
            talk.append(speech(j["path"]))
            # A few sentences are also kept whole: a neighbour in the coach saying something,
            # someone answering a phone.
            n = int(j["id"].split("_")[2])
            if (j["lang"] == "ml" and n in (1, 2, 5) and j["speaker"] in ("Harish", "Anjali")) or (j["lang"] in ("ta", "hi") and n == 1 and j["speaker"] in ("Jaya", "Rohit")):
                said.append(talk[-1])
            continue
        y = speech(j["path"], 1.32 if j["kind"] == "kids" else 1.0)
        per_char = len(y) / SR / max(1, len(j["text"])) * (1.32 if j["kind"] == "kids" else 1.0)
        # A take whose length does not fit its text (the voice stalled or ran on) is left out.
        if per_char < .045 or per_char > .22 or len(y) < .6 * SR:
            rejected.append("%s %.2f s (%.3f s a character)" % (j["id"], len(y) / SR, per_char)); continue
        if j["kind"] in ("call", "shout"):
            # Nobody can listen here: a take that is mostly unvoiced (a whisper, a rasp) or
            # sits on a noise floor is taken as a failed one and left out.
            f0, vf, vp = librosa.pyin(y, fmin=80, fmax=600, sr=SR, frame_length=1024)
            p = librosa.feature.rms(y=y, frame_length=1024, hop_length=256)[0]
            span = 20 * np.log10((np.percentile(p, 95) + 1e-9) / (np.percentile(p, 8) + 1e-9))
            if np.mean(vf) < .35 or span < 22.0:
                rejected.append("%s voiced %.0f %%, level range %.0f dB" % (j["id"], 100 * np.mean(vf), span)); continue
        name = j["id"].replace("_", "-")
        if j["kind"] in ("call", "shout"):
            # A call carries: a little higher than the spoken take, and harder (a shouted
            # voice has more of its energy at 1-4 kHz).
            # A vendor draws out the end of his call ("chaayeee"): in every second take the last
            # voiced stretch is made 1.7 times as long (the other take is left as spoken).
            if j["kind"] == "call" and j["seed"] == 23:
                hop = 256
                runs = np.flatnonzero(np.diff(np.concatenate([[0], vf.astype(int), [0]])))
                starts, ends = runs[0::2], runs[1::2]
                long_runs = [(a0, b0) for a0, b0 in zip(starts, ends) if (b0 - a0) * hop / SR > .09]
                if long_runs:
                    a0, b0 = long_runs[-1]
                    i0 = int(a0 * hop + (b0 - a0) * hop * .35); i1 = min(len(y), int(b0 * hop))
                    if i1 - i0 > int(.05 * SR):
                        held = librosa.effects.time_stretch(y[i0:i1], rate=1 / 1.7)
                        fade = int(.008 * SR); w = np.linspace(0, 1, fade)
                        head = y[:i0].copy(); tail = y[i1:].copy()
                        held[:fade] = held[:fade] * w + head[-fade:] * (1 - w) if len(head) >= fade else held[:fade]
                        head = head[:-fade] if len(head) >= fade else head
                        if len(tail) >= fade:
                            held[-fade:] = held[-fade:] * (1 - w) + tail[:fade] * w; tail = tail[fade:]
                        y = np.concatenate([head, held, tail])
            y = librosa.effects.pitch_shift(y, sr=SR, n_steps=2.5 if j["kind"] == "call" else 1.5)
            y = y + 1.4 * signal.sosfilt(signal.butter(2, [1200, 3800], btype="band", fs=SR, output="sos"), y)
        if j["kind"] == "call":
            # One man sells tea and coffee, another fried snacks: his calls are one voice's takes
            # of all that he sells, so he does not say the same thing every time.
            what = FAMILY.get(j["id"].split("_")[1], j["id"].split("_")[1])
            key = what + "-" + j["speaker"].lower()
            vendors[j["lang"]].setdefault(key, {"id": key, "what": what, "takes": [], "tea": what == "tea"})
            vendors[j["lang"]][key]["takes"].append(name); sounds[name] = y
        elif j["kind"] == "shout":
            shouts[j["lang"]].append(name); sounds[name] = y
        else:
            kids_raw.append(y)
    rng = np.random.default_rng(4410)
    # Children by the line shouting as the train passes: three or four pitched-up takes together.
    for k in range(4):
        n = int(3.4 * SR); out = np.zeros(n)
        for v in range(rng.integers(3, 5)):
            y = kids_raw[rng.integers(len(kids_raw))]
            y = librosa.resample(y, orig_sr=SR, target_sr=int(SR / rng.uniform(.95, 1.12)))
            at = int(rng.uniform(0, 1.2) * SR); m = min(len(y), n - at)
            out[at: at + m] += y[:m] / active_rms(y) * rng.uniform(.5, 1.0)
        last = np.nonzero(np.abs(out) > 1e-3 * np.abs(out).max())[0][-1]
        sounds["kids-%d" % k] = out[: last + int(.05 * SR)]
    for k, y in enumerate(said): sounds["say-%d" % k] = signal.sosfilt(signal.butter(2, 170, btype="high", fs=SR, output="sos"), y)
    # The crowd: sparse talk on a platform, a dense crowd, fellow passengers in a coach, a few
    # low voices at night.
    if talk:
        sounds["babble-platform"] = babble(talk, rng, 16.0, 26, 2700, 2, .25)
        sounds["babble-crowd"] = babble(talk, rng, 16.0, 60, 2300, 3, .3)
        sounds["babble-coach"] = babble(talk, rng, 18.0, 18, 2800, 2, .08)
        sounds["babble-night"] = babble(talk, rng, 18.0, 5, 1700, 0, .1)
        sounds.pop("murmur-fallback", None)
    else:
        for name in ("babble-platform", "babble-crowd", "babble-coach", "babble-night"):
            sounds[name] = sounds["murmur-fallback"]
        sounds.pop("murmur-fallback", None)
    # 3. Level, encode, describe.
    for old in os.listdir(DEST):
        if old.endswith(".ogg") or old.endswith(".ogg.import") or (old.endswith(".wav") and old[:-4] not in sounds) or (old.endswith(".wav.import") and old[:-11] not in sounds):
            os.remove(os.path.join(DEST, old))
    total = 0
    for name in sorted(sounds):
        y = level(np.asarray(sounds[name], dtype=np.float64))
        stage = os.path.join(STAGE, name + ".wav"); sf.write(stage, y.astype(np.float32), SR, subtype="PCM_16")
        rate = 16000 if name.startswith(LOW) else (22050 if name.startswith(("call-", "shout-", "kids-", "baby-", "say-")) else SR)
        out = y if rate == SR else librosa.resample(y, orig_sr=SR, target_sr=rate)
        if name in LOOPS and rate != SR:
            # A whole number of the loop's samples, resampled as a loop (no edge transient).
            m = int(round(len(y) * rate / SR))
            out = librosa.resample(np.concatenate([y, y, y]), orig_sr=SR, target_sr=rate)[m: 2 * m]
        dst = os.path.join(DEST, name + ".wav")
        sf.write(dst, np.clip(out, -1, 1).astype(np.float32), rate, subtype="PCM_16")
        size = os.path.getsize(dst); total += size
        S = np.abs(librosa.stft(y, n_fft=1024, hop_length=512)) ** 2
        freqs = librosa.fft_frequencies(sr=SR, n_fft=1024)
        info[name] = {"seconds": round(len(y) / SR, 2), "loop": name in LOOPS, "rms_db": round(20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12), 1),
                      "active_db": round(20 * np.log10(active_rms(y)), 1), "peak_db": round(20 * np.log10(np.abs(y).max() + 1e-12), 1),
                      "centroid_hz": int((S.sum(axis=1) * freqs).sum() / (S.sum() + 1e-20)), "bytes": size, "rate": rate,
                      "sha1": hashlib.sha1((y * 32767).astype("<i2").tobytes()).hexdigest()[:12]}
    groups = {}
    for name in sorted(sounds):
        if name.startswith(("call-", "shout-")): continue
        stem = name.rsplit("-", 1)[0] if name.rsplit("-", 1)[-1].isdigit() else name
        groups.setdefault(stem, []).append(name)
    groups["horn-small"] = ["horn-bike", "horn-bike2", "horn-auto"]
    groups["horn-car"] = ["horn-car", "horn-car2"]
    groups["horn-big"] = ["horn-bus", "horn-lorry"]
    groups["glass"] = ["glass-stir", "glass-set", "glass-urn"]
    groups["whistle"] = ["whistle-long", "whistle-two", "whistle-short"]
    groups["phone"] = ["phone-a", "phone-b", "phone-trill"]
    for lang in shouts: groups["shout-" + lang] = shouts[lang]
    bank = {"root": "res://assets/sounds/life/", "rate": SR, "level_db": TARGET, "groups": groups,
            "vendors": {lang: [v for v in vendors[lang].values() if v["takes"]] for lang in vendors},
            "files": info,
            "made_by": "tools/life-sound/synth_life.py (numpy synthesis) and tools/life-sound/render_calls.py (AI4Bharat Indic Parler-TTS, Apache-2.0, synthetic voices)"}
    with open(os.path.join(DEST, "bank.json"), "w", encoding="utf-8") as f:
        json.dump(bank, f, ensure_ascii=False, indent=1)
    print("%d sounds, %.2f MB; %d vendors (ml), %d (ta); %d sentences in the babble" % (len(sounds), total / 1e6, len(bank["vendors"]["ml"]), len(bank["vendors"]["ta"]), len(talk)))
    for r in rejected: print("left out:", r)


if __name__ == "__main__":
    main()
