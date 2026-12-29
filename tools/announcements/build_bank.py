"""Builds the station announcement clip bank (docs/station-announcements.md).

    py -3 tools/announcements/build_bank.py --need              what the day needs that the bank has not
    py -3 tools/announcements/build_bank.py --list              the script, every clip and its text
    py -3 tools/announcements/build_bank.py --jobs              write the jobs file for the voice
    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/announcements/render_indic.py   speak them (GPU)
    py -3 tools/announcements/build_bank.py --finish --new      add the new clips, bank.json
    py -3 tools/announcements/build_bank.py --finish            all of them again from their recordings

`--pack=<pack.json>` asks for a day before it is installed (every step takes it); otherwise the
installed day's catalogue is read. A name keeps the clip number it has in bank.json for good, and a
new name takes one never used: recordings are found by that number, so a day with other trains must
not shift them (sorted afresh, every name after the first new one would have had another's voice).
What each recording says is kept beside them (texts.json); a clip whose text has changed is spoken again.

A sentence is four clips: `<lang>/attn`, `<lang>/id_<ID>` ("Train number K, one"),
`<lang>/name_NNN` (the service's name: 189 of them) and a tail `<lang>/<kind>_<n>`
(arriving, arrived or departing with the platform number, or `late_<minutes>`). Whole
phrases, so a neural voice keeps its natural melody and there are three joins a sentence.
Texts: tools/announcements/texts.py. The loudspeaker sound is the game's (StationPA bus).

Voices: AI4Bharat Indic Parler-TTS (Apache-2.0), speakers Anjali (Malayalam), Divya (Hindi),
Jaya (Tamil), Mary (Indian English): the women's voices, the user's choice of 10 Dec 2026.
`--voice=sapi` still makes an English-only bank with Windows' own voice, with no GPU.

ffmpeg comes from the Python package imageio_ffmpeg.
"""
import json, math, os, re, struct, subprocess, sys, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import texts
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOGUE = os.path.join(ROOT, "data", "timetables", "round_the_clock", "starts", "catalogue.json")
OUT = os.path.join(ROOT, "assets", "sounds", "announcements")
WORK = os.path.join(ROOT, ".local", "announcements")
DASH = "\u2013"
ORDER = ["ml", "ta", "hi", "en"]
SPEAKER = {"ml": "Anjali", "hi": "Divya", "ta": "Jaya", "en": "Mary"}
# Which languages a station speaks, by the script of its name board (game/station_announcer.gd).
REGIONS = {"kerala": ["ml", "hi", "en"], "tamil_nadu": ["ta", "hi", "en"]}
TEMPLATE = ["attn", "#id", "@name", "#tail"]
TYPE_WORDS = {"Passenger", "Mail", "Express", "Superfast", "MEMU", "DEMU", "Humsafar", "Tejas", "Antyodaya", "Garib", "Vande",
              "Intercity", "Jan", "Rajdhani", "Duronto", "Sampark", "Special", "Fast"}

PACK = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--pack=")), "")

def services():
    with open(PACK or CATALOGUE, encoding="utf-8") as f:
        rows = json.load(f)["services"]
    rows = list(rows.values()) if isinstance(rows, dict) else rows
    return [r for r in rows if not str(r.get("name", "")).endswith("Light engine")]  # nobody is told of an engine alone

def service_names():
    """[(name, origin, destination, type, via)] for every distinct service name."""
    names = sorted({str(r.get("name", "")) for r in services() if r.get("name")})
    places = {n.split(DASH, 1)[0].strip() for n in names if DASH in n}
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
            words = rest.split(" ")
            cut = next((i for i, w in enumerate(words) if w in TYPE_WORDS), len(words))
            destination = " ".join(words[:max(1, cut)])
        out.append((n, origin, destination, rest[len(destination):].strip(), via))
    return out

def bank():
    """The bank as it is ({} without one)."""
    path = os.path.join(OUT, "bank.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)

def slugs(names, known, used=()):
    """{name: slug}: the slug a name has already, for a new name one that nothing has had."""
    taken = [int(m.group(1)) for m in (re.match(r"name_(\d+)$", s) for s in list(known.values()) + list(used)) if m]
    after = max(taken, default=-1) + 1
    out = {}
    for n in names:
        if n in known:
            out[n] = known[n]
        else:
            out[n] = "name_%03d" % after
            after += 1
    return out

GIVEN = os.path.join(WORK, "names.json")

def given():
    """{name: slug} of the names sent to be spoken but not in the bank yet. Without it the names of a
    list half spoken got new numbers the next time, their recordings being in the way (28 Dec 2026)."""
    if not os.path.exists(GIVEN):
        return {}
    with open(GIVEN, encoding="utf-8") as f:
        return json.load(f)

def give(names):
    every = {**given(), **names}
    with open(GIVEN, "w", encoding="utf-8") as f:
        json.dump(every, f, ensure_ascii=False, indent=0)

def recorded():
    """Slugs of every name ever recorded here, in the bank or not."""
    out = set()
    for folder in [os.path.join(OUT, l) for l in ORDER] + [os.path.join(WORK, v, "wav", l) for v in ("indic", "sapi") for l in ORDER]:
        if os.path.isdir(folder):
            out.update(os.path.splitext(f)[0] for f in os.listdir(folder) if f.startswith("name_") and f.endswith((".ogg", ".wav")))
    return out

def script(langs):
    """({clip id: text}, {service name: slug}, [what could not be said])."""
    clips, names, missing = {}, {}, []
    rows = service_names()
    known = {**given(), **bank().get("names", {})}
    names = slugs([row[0] for row in rows], known, recorded())
    ids = sorted({str(r["id"]) for r in services() if r.get("id")})
    for lang in langs:
        clips[lang + "/attn"] = texts.attention(lang)
        clips[lang + "/id_SPECIAL"] = texts.special(lang)
        for sid in ids:
            text = texts.number(lang, sid)
            if text is None:
                missing.append("%s id %s" % (lang, sid))
            else:
                clips["%s/id_%s" % (lang, sid)] = text
        for row in rows:
            text = texts.name(lang, *row[1:])
            if text is None:
                missing.append("%s name %s" % (lang, row[0]))
            else:
                clips["%s/%s" % (lang, names[row[0]])] = text
        for kind in ("arriving", "arrived", "departing"):
            for n in texts.PLATFORMS:
                clips["%s/%s_%d" % (lang, kind, n)] = texts.tail(lang, kind, n)
        for m in texts.LATE_STEPS:
            clips["%s/late_%d" % (lang, m)] = texts.tail(lang, "late", m)
    return clips, names, missing

def said_path(voice):
    return os.path.join(WORK, voice, "texts.json")

def stale(voice, clips):
    """Recordings that say something else than the script now does. A bank from before texts.json was
    kept has none: its recordings are taken at their word, which the lasting numbers make safe."""
    if not os.path.exists(said_path(voice)):
        return []
    with open(said_path(voice), encoding="utf-8") as f:
        said = json.load(f)
    return [c for c, t in clips.items() if c in said and said[c] != t]

def remember(voice, clips):
    said = {}
    if os.path.exists(said_path(voice)):
        with open(said_path(voice), encoding="utf-8") as f:
            said = json.load(f)
    said.update(clips)
    os.makedirs(os.path.dirname(said_path(voice)), exist_ok=True)
    with open(said_path(voice), "w", encoding="utf-8") as f:
        json.dump(said, f, ensure_ascii=False, indent=0)

def unknown_words(rows):
    """The words of the names that texts.py cannot say in the Indian languages, with a service each."""
    out = {}
    for n, origin, destination, kind, via in rows:
        for table, phrase in ((texts.PLACES, origin), (texts.PLACES, destination), (texts.KINDS, kind), (texts.PLACES, via)):
            if phrase in table or not phrase:
                continue
            for w in phrase.split(" "):
                if w not in texts.WORDS:
                    out.setdefault(w, n)
    return out

def need(clips, names, missing):
    """Prints what the day needs and the bank has not."""
    have = set(bank().get("clips", []))
    new = {c: t for c, t in clips.items() if c not in have}
    kinds = {"numbers": "/id_", "names": "/name_", "sentences": ""}
    count = {k: 0 for k in kinds}
    for c in new:
        count["numbers" if "/id_" in c else "names" if "/name_" in c else "sentences"] += 1
    for c, t in new.items():
        print(c, "|", t)
    ids = sorted({c.split("/id_")[1] for c in new if "/id_" in c})
    fresh = sorted(n for n, s in names.items() if any(c.endswith("/" + s) for c in new))
    idle = sorted(c for c in have if c not in clips and c != "chime")
    print()
    print("Numbers without a voice (%d): %s" % (len(ids), " ".join(ids)))
    print("Names without a voice (%d):" % len(fresh))
    for n in fresh:
        print("  %s  %s" % (names[n], n))
    print("Words texts.py cannot say (%d): %s" % (len(unknown_words(service_names())), ", ".join("%s (%s)" % w for w in unknown_words(service_names()).items())))
    print("Needed %d clips: %d there, %d to speak (%d numbers, %d names, %d sentences), about %.0f minutes of speech; %d cannot be said; %d clips of the bank are no longer used"
          % (len(clips), len(clips) - len(new), len(new), count["numbers"], count["names"], count["sentences"], sum(len(t) for t in new.values()) * 0.075 / 60, len(missing), len(idle)))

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

def wav_path(voice, cid):
    return os.path.join(WORK, voice, "wav", cid.replace("/", os.sep) + ".wav")

def seconds(path):
    with wave.open(path, "rb") as w:
        return w.getnframes() / float(w.getframerate())

def speak_sapi(clips):
    jobs = [{"text": t.replace("Memu", "M E M U").replace("Demu", "D E M U"), "path": wav_path("sapi", c)} for c, t in clips.items() if not os.path.exists(wav_path("sapi", c))]
    for j in jobs:
        os.makedirs(os.path.dirname(j["path"]), exist_ok=True)
    spec = os.path.join(WORK, "sapi-jobs.json")
    with open(spec, "w", encoding="utf-8") as f:
        json.dump(jobs, f)
    ps = r"""
Add-Type -AssemblyName System.Speech
$jobs = Get-Content -Raw -Encoding UTF8 '%s' | ConvertFrom-Json
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
try { $s.SelectVoice('Microsoft Zira Desktop') } catch {}
$s.Rate = -1
foreach ($j in $jobs) { $s.SetOutputToWaveFile($j.path); $s.Speak($j.text); }
$s.SetOutputToNull(); $s.Dispose()
""" % spec.replace("'", "''")
    if jobs:
        subprocess.run(["powershell", "-NoProfile", "-Command", ps], check=True)

def suspects(voice, clips):
    """Clips whose length does not fit their text: a neural voice sometimes rambles or cuts short.
    Each language's speaking rate is taken from its own clips (median seconds per character)."""
    out = []
    by_lang = {}
    for cid, text in clips.items():
        p = wav_path(voice, cid)
        if os.path.exists(p):
            by_lang.setdefault(cid.split("/")[0], []).append((cid, seconds(p), len(text)))
    for lang, rows in by_lang.items():
        rates = sorted(s / max(1, n) for _, s, n in rows)
        rate = rates[len(rates) // 2]
        for cid, s, n in rows:
            want = rate * n
            if s < 0.45 * want - 0.2 or s > 1.9 * want + 1.2:
                out.append((cid, round(s, 1), round(want, 1)))
    return out

def main():
    args = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
    voice = args.get("voice", "indic")
    langs = [l for l in args.get("only", "en" if voice == "sapi" else ",".join(ORDER)).split(",") if l in ORDER]
    clips, names, missing = script(langs)
    if "list" in args:
        for cid, text in clips.items():
            print(cid, "|", text)
        print(len(clips), "clips,", len(names), "names;", len(missing), "cannot be said:", missing[:8])
        return
    if "need" in args:
        need(clips, names, missing)
        return
    os.makedirs(WORK, exist_ok=True)
    only_new = "new" in args
    before = bank() if only_new else {}
    if "jobs" in args:
        for c in stale(voice, clips):
            if os.path.exists(wav_path(voice, c)):
                os.remove(wav_path(voice, c))
        if only_new:
            clips = {c: t for c, t in clips.items() if c not in set(before.get("clips", []))}
        jobs = [{"id": c, "lang": c.split("/")[0], "speaker": SPEAKER[c.split("/")[0]], "text": t, "path": wav_path(voice, c)} for c, t in clips.items()]
        with open(os.path.join(WORK, "indic-jobs.json"), "w", encoding="utf-8") as f:
            json.dump(jobs, f, ensure_ascii=False)
        give(names)
        todo = [j for j in jobs if not os.path.exists(j["path"])]
        print("%d clips, %d still to speak, about %.0f minutes of speech" % (len(jobs), len(todo), sum(len(j["text"]) for j in todo) * 0.075 / 60))
        return
    if "suspects" in args:
        bad = suspects(voice, clips)
        for row in bad:
            print("%s  %.1f s, expected about %.1f s" % row)
        print(len(bad), "suspect clips")
        if "drop" in args:
            for cid, _, _ in bad:
                os.remove(wav_path(voice, cid))
        return
    if voice == "sapi":
        speak_sapi(clips)
    if "finish" not in args and voice != "sapi":
        print("say --jobs, then render, then --finish"); return
    import imageio_ffmpeg
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    have = {c: t for c, t in clips.items() if os.path.exists(wav_path(voice, c))}
    lacking = [c for c in clips if c not in have]
    chime_wav = os.path.join(WORK, "chime.wav")
    chime(chime_wav)
    kept = [c for c in before.get("clips", []) if c in clips or c == "chime"]
    if only_new:
        have = {c: t for c, t in have.items() if c not in set(kept)}
        lacking = [c for c in lacking if c not in set(kept)]
    remember(voice, have)
    for lang in [] if only_new else langs:
        folder = os.path.join(OUT, lang)
        if os.path.isdir(folder):
            for f in os.listdir(folder):
                if f.endswith(".ogg") or f.endswith(".ogg.import"):
                    os.remove(os.path.join(folder, f))
    trim = "silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.03,areverse,silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.08,areverse,"
    done = list(kept)
    for cid in list(have) + ([] if "chime" in kept else ["chime"]):
        src = chime_wav if cid == "chime" else wav_path(voice, cid)
        dst = os.path.join(OUT, cid.replace("/", os.sep) + ".ogg")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        level = "volume=-3dB" if cid == "chime" else trim + "loudnorm=I=-19:TP=-2:LRA=7"
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", src, "-af", level, "-ac", "1", "-ar", "32000", "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
        done.append(cid)
    languages = [l for l in ORDER if l in langs and (l + "/attn") in set(done)]
    with open(os.path.join(OUT, "bank.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 2, "voice": {l: ("Windows Zira" if voice == "sapi" else "Indic Parler-TTS, " + SPEAKER[l]) for l in languages},
                   "languages": languages, "regions": {k: [l for l in v if l in languages] for k, v in REGIONS.items()},
                   "template": TEMPLATE, "names": names, "clips": sorted(set(done))}, f, ensure_ascii=False, indent=1)
    print("bank: %d clips, %s; %d not spoken yet%s" % (len(set(done)), languages, len(lacking), (": " + ", ".join(lacking[:6])) if lacking else ""))

if __name__ == "__main__":
    main()
