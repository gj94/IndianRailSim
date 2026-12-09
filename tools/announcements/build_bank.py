"""Builds the station announcement clip bank (docs/station-announcements.md).

    py -3 tools/announcements/build_bank.py [--voice=sapi] [--only=en] [--list]

Stage 1 writes the script: every clip's id and text in each language, from the shipped
day's service names (data/timetables/round_the_clock/starts/catalogue.json) and the
fixed phrases below. Stage 2 speaks each clip with the chosen voice backend into
.local/announcements/<voice>/wav/. Stage 3 trims, levels (-19 LUFS, mono 32 kHz) and
encodes them to assets/sounds/announcements/<id>.ogg and writes bank.json, which
game/station_announcements.gd reads. The loudspeaker and shed sound are the game's
(the StationPA bus), so the clips stay clean and a better voice can replace this one
without touching the game: add a backend to BACKENDS and run again.

Backends:
  sapi    Windows' own speech (System.Speech). English only. Needs nothing installed.

ffmpeg comes from the Python package imageio_ffmpeg (already on this PC).
"""
import json, math, os, re, struct, subprocess, sys, wave

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOGUE = os.path.join(ROOT, "data", "timetables", "round_the_clock", "starts", "catalogue.json")
OUT = os.path.join(ROOT, "assets", "sounds", "announcements")
WORK = os.path.join(ROOT, ".local", "announcements")
LATE_STEPS = [10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90, 120]  # game/station_announcements.gd
PLATFORMS = range(1, 13)
DASH = "–"

# Sentence templates per kind and language: clip ids and slots (see station_announcements.gd).
TEMPLATES = {
    "arriving": {"en": ["en/attn", "en/train_no", "#id", "@name", "en/arriving", "#pf"]},
    "arrived": {"en": ["en/attn", "en/train_no", "#id", "@name", "en/arrived", "#pf"]},
    "departing": {"en": ["en/attn", "en/train_no", "#id", "@name", "en/departing", "#pf"]},
    "late": {"en": ["en/attn", "en/train_no", "#id", "@name", "en/late", "#late", "en/regret"]},
}

DIGITS_EN = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]

def fixed_en():
    clips = {
        "attn": "May I have your attention please.",
        "train_no": "Train number",
        "arriving": "is arriving shortly on",
        "arrived": "has arrived on",
        "departing": "is ready to leave from",
        "late": "is running late by",
        "regret": "The inconvenience caused is deeply regretted.",
    }
    for i, word in enumerate(DIGITS_EN):
        clips["c_%d" % i] = word + ","
    for ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
        clips["c_" + ch] = ch + ","
    for n in PLATFORMS:
        clips["pf_%d" % n] = "platform number %d." % n
    for m in LATE_STEPS:
        clips["min_%d" % m] = ("about %d minutes." % m) if m < 60 else {60: "about one hour.", 75: "about one hour and fifteen minutes.", 90: "about one and a half hours.", 120: "about two hours."}[m]
    return clips

def name_en(origin, destination, kind, via):
    kind = kind.replace("Mail / Express", "Mail Express").replace("MEMU", "M E M U").replace("DEMU", "D E M U")
    text = "the %s, from %s to %s" % (kind, origin, destination) if kind else "the train from %s to %s" % (origin, destination)
    if via:
        text += ", via " + via
    return text + ","

LANGUAGES = {"en": {"fixed": fixed_en, "name": name_en}}

def service_names():
    """[(name, origin, destination, type, via)] for every distinct service name."""
    with open(CATALOGUE, encoding="utf-8") as f:
        services = json.load(f)["services"]
    rows = services.values() if isinstance(services, dict) else services
    names = sorted({str(r.get("name", "")) for r in rows if r.get("name")})
    places = set()
    for n in names:
        if DASH in n:
            places.add(n.split(DASH, 1)[0].strip())
    out = []
    for n in names:
        if DASH not in n:
            out.append((n, "", "", n, ""))
            continue
        origin, rest = [p.strip() for p in n.split(DASH, 1)]
        via = ""
        m = re.search(r"\s+via\s+(.+)$", rest)
        if m:
            via = m.group(1).strip()
            rest = rest[: m.start()]
        destination = max((p for p in places if rest == p or rest.startswith(p + " ")), key=len, default="")
        if not destination:
            # A destination that never starts a train: take the words before the type words.
            words = rest.split(" ")
            cut = next((i for i, w in enumerate(words) if w in TYPE_WORDS), len(words))
            destination = " ".join(words[:max(1, cut)])
        kind = rest[len(destination):].strip()
        out.append((n, origin, destination, kind, via))
    return out

TYPE_WORDS = {"Passenger", "Mail", "Express", "Superfast", "MEMU", "DEMU", "Humsafar", "Tejas", "Antyodaya", "Garib", "Vande",
              "Intercity", "Jan", "Rajdhani", "Duronto", "Sampark", "Special", "Fast"}

def script(only):
    clips = {}      # id -> text
    names = {}      # service name -> slug
    rows = service_names()
    for i, row in enumerate(rows):
        names[row[0]] = "name_%03d" % i
    for lang, table in LANGUAGES.items():
        if only and lang not in only:
            continue
        for key, text in table["fixed"]().items():
            clips["%s/%s" % (lang, key)] = text
        for row in rows:
            clips["%s/%s" % (lang, names[row[0]])] = table["name"](*row[1:])
    return clips, names

def chime(path, rate=32000):
    """An original three-note station chime (struck-bar tones), not any railway's own."""
    notes = [(659.26, 0.0), (523.25, 0.42), (783.99, 0.84)]
    length = int(rate * 2.4)
    data = [0.0] * length
    for freq, start in notes:
        for k in range(int(start * rate), length):
            t = (k - start * rate) / rate
            env = math.exp(-t * 2.6) * min(1.0, t * 400.0)
            data[k] += env * (math.sin(2 * math.pi * freq * t) + 0.35 * math.sin(2 * math.pi * freq * 2.76 * t) * math.exp(-t * 6.0) + 0.15 * math.sin(2 * math.pi * freq * 5.4 * t) * math.exp(-t * 11.0))
    peak = max(abs(v) for v in data)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(v / peak * 0.7 * 32767)) for v in data))

def speak_sapi(jobs):
    """jobs: [(text, wav path)]. English only."""
    spec = os.path.join(WORK, "sapi-jobs.json")
    with open(spec, "w", encoding="utf-8") as f:
        json.dump([{"text": t, "path": p} for t, p in jobs], f)
    ps = r"""
Add-Type -AssemblyName System.Speech
$jobs = Get-Content -Raw -Encoding UTF8 '%s' | ConvertFrom-Json
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
try { $s.SelectVoice('Microsoft Zira Desktop') } catch {}
$s.Rate = -1
foreach ($j in $jobs) { $s.SetOutputToWaveFile($j.path); $s.Speak($j.text); }
$s.SetOutputToNull(); $s.Dispose()
""" % spec.replace("'", "''")
    subprocess.run(["powershell", "-NoProfile", "-Command", ps], check=True)

BACKENDS = {"sapi": {"speak": speak_sapi, "languages": ["en"]}}

def main():
    args = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
    voice = args.get("voice", "sapi")
    backend = BACKENDS[voice]
    only = [l for l in args.get("only", ",".join(backend["languages"])).split(",") if l in backend["languages"]]
    clips, names = script(only)
    if "list" in args:
        for cid, text in clips.items():
            print(cid, "|", text)
        print(len(clips), "clips,", len(names), "names")
        return
    import imageio_ffmpeg
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    wav_dir = os.path.join(WORK, voice, "wav")
    jobs = []
    for cid, text in clips.items():
        path = os.path.join(wav_dir, cid.replace("/", os.sep) + ".wav")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if not os.path.exists(path) or "force" in args:
            jobs.append((text, path))
    print("speaking", len(jobs), "of", len(clips), "clips with", voice)
    if jobs:
        backend["speak"](jobs)
    chime_wav = os.path.join(WORK, "chime.wav")
    chime(chime_wav)
    done = []
    # Old clips of languages being rebuilt go first, so a renamed service leaves nothing behind.
    for lang in only:
        folder = os.path.join(OUT, lang)
        if os.path.isdir(folder):
            for f in os.listdir(folder):
                if f.endswith(".ogg") or f.endswith(".ogg.import"):
                    os.remove(os.path.join(folder, f))
    for cid in list(clips) + ["chime"]:
        src = chime_wav if cid == "chime" else os.path.join(wav_dir, cid.replace("/", os.sep) + ".wav")
        dst = os.path.join(OUT, cid.replace("/", os.sep) + ".ogg")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        trim = "silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.03,areverse,silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.06,areverse,"
        level = "volume=-3dB" if cid == "chime" else "dynaudnorm=f=150:g=15:p=0.5,volume=-4dB"
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", src, "-af", ("" if cid == "chime" else trim) + level,
                        "-ac", "1", "-ar", "32000", "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
        done.append(cid)
    languages = [l for l in ["ml", "hi", "en"] if any(c.startswith(l + "/") for c in done)]
    # Languages built earlier with another voice stay in the bank.
    index_path = os.path.join(OUT, "bank.json")
    if os.path.exists(index_path):
        with open(index_path, encoding="utf-8") as f:
            old = json.load(f)
        for cid in old.get("clips", []):
            lang = cid.split("/")[0]
            if "/" in cid and lang not in only and os.path.exists(os.path.join(OUT, cid.replace("/", os.sep) + ".ogg")):
                done.append(cid)
                if lang not in languages:
                    languages.append(lang)
        languages = [l for l in ["ml", "hi", "en"] if l in languages]
    templates = {k: {l: t for l, t in v.items() if l in languages} for k, v in TEMPLATES.items()}
    with open(index_path, "w", encoding="utf-8") as f:
        json.dump({"version": 1, "voice": {l: voice for l in only}, "languages": languages, "templates": templates,
                   "names": names, "clips": sorted(set(done))}, f, ensure_ascii=False, indent=1)
    print("bank:", len(set(done)), "clips,", languages)

if __name__ == "__main__":
    main()
