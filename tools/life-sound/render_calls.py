"""Speaks the vendors' calls, the porter, the waving children and the sentences the crowd
babble is layered from, with AI4Bharat Indic Parler-TTS (Apache-2.0; docs/life-sound.md).

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/render_calls.py [--only=call,babble] [--batch=8]

Writes raw takes to .local/life/soundlife/tts/<id>.wav (skipping those already there) and
tts-jobs.json beside them; tools/life-sound/build_life_bank.py turns them into the bank.
Synthetic voices only: no recording of a person is used. Needs the GPU (about 4 GB): run it
when nobody is playing.
"""
import json, os, sys, time, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, ".local", "life", "soundlife", "tts")
args = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
only = [k for k in args.get("only", "").split(",") if k]
batch = int(args.get("batch", "8"))

VENDOR = ("{name} shouts loudly in a high-pitched, expressive, sing-song voice, like a vendor on a railway platform calling out "
          "his wares, stretching the last word. The recording is very clear audio, very close, with no background noise.")
SHOUT = ("{name} shouts loudly and urgently at a fast pace. The recording is very clear audio, very close, with no background noise.")
CHAT = ("{name} speaks in a relaxed, casual, conversational voice at a normal pace with natural expression. "
        "The recording is clear audio, close, with no background noise.")
CHILD = ("{name} shouts happily and excitedly in a very high-pitched voice at a fast pace. The recording is very clear audio, very close, with no background noise.")

# What is called. Malayalam for Kerala, Tamil for the stations whose boards are Tamil.
CALLS = {
    "chaya":   ("ml", "ചായ, ചായ, ചായേ! കാപ്പി, കാപ്പി!"),
    "chaya2":  ("ml", "ചായ ചായ ചായ! ചൂടു ചായ!"),
    "kaapi":   ("ml", "കാപ്പി, കാപ്പി, കാപ്പീ!"),
    "vada":    ("ml", "വട, വട, വടേ! ഉഴുന്നുവട, പരിപ്പുവട!"),
    "pazham":  ("ml", "പഴംപൊരി, പഴംപൊരി! ചൂടു പഴംപൊരി!"),
    "vellam":  ("ml", "വെള്ളം, വെള്ളം! കുപ്പിവെള്ളം, തണുത്ത വെള്ളം!"),
    "pathram": ("ml", "പത്രം, പത്രം! ഇന്നത്തെ പത്രം!"),
    "kadala":  ("ml", "കടല, കടല, ചൂടു കടല!"),
    "biriyani":("ml", "ബിരിയാണി, ബിരിയാണി! ഊണ്, ഊണ്!"),
    "tea_ta":  ("ta", "டீ, டீ, டீ! காபி, காபி!"),
    "vadai_ta":("ta", "வடை, வடை! சூடான வடை!"),
    "thanni_ta":("ta", "தண்ணி, தண்ணி பாட்டில்! கூல் தண்ணி!"),
}
SHOUTS = {
    "vazhi":   ("ml", "വഴി, വഴി! മാറി നിൽക്കൂ!"),
    "side":    ("ml", "സൈഡ്, സൈഡ്! വഴി തരൂ!"),
    "vazhi_ta":("ta", "வழி, வழி! ஓரமா நில்லுங்க!"),
}
KIDS = {
    "tata":    ("ml", "ടാറ്റാ! ടാറ്റാ! ടാറ്റാ!"),
    "tata2":   ("ml", "ഹേയ്! ടാറ്റാ! ബൈ ബൈ!"),
}
BABBLE = {
    "ml": ["വണ്ടി എപ്പോഴാ വരുന്നത്? ഇന്ന് കുറച്ച് വൈകുമെന്ന് തോന്നുന്നു, നമുക്ക് ഇവിടെ ഇരിക്കാം.",
           "നീ ചായ കുടിച്ചോ? എനിക്ക് ഒരു ചായ വേണം, പിന്നെ ഒരു വടയും വാങ്ങിക്കോ.",
           "അമ്മ വിളിച്ചിരുന്നു, വീട്ടിൽ എത്തിയാൽ ഉടനെ വിളിക്കണം എന്ന് പറഞ്ഞു.",
           "ബാഗ് എവിടെ വെച്ചു? സീറ്റിന്റെ അടിയിൽ ഉണ്ട്, പേടിക്കണ്ട, ഞാൻ നോക്കിക്കോളാം.",
           "നാളെ രാവിലെ ഓഫീസിൽ പോകണം, അതുകൊണ്ട് ഇന്ന് തന്നെ തിരിച്ചു വരണം.",
           "മഴ വരുമെന്ന് തോന്നുന്നു, കുട എടുത്തിട്ടുണ്ടോ? ഇല്ലെങ്കിൽ നനയും.",
           "കുട്ടികൾക്ക് പരീക്ഷ കഴിഞ്ഞു, ഇനി അവധിക്ക് നാട്ടിൽ പോകാം എന്ന് വിചാരിക്കുന്നു.",
           "ഈ വണ്ടി എവിടെ വരെ പോകും? അടുത്ത സ്റ്റേഷനിൽ എത്ര നേരം നിർത്തും?"],
    "ta": ["வண்டி எப்போ வரும்? இன்னிக்கு கொஞ்சம் லேட்டா வரும் போல இருக்கு, இங்கேயே உட்காரலாம்.",
           "நீ டீ குடிச்சியா? எனக்கு ஒரு டீ வேணும், அப்புறம் ஒரு வடையும் வாங்கிக்கோ.",
           "அம்மா போன் பண்ணாங்க, வீட்டுக்கு போனதும் உடனே கூப்பிடு என்று சொன்னாங்க."],
    "hi": ["गाड़ी कब आएगी? आज थोड़ी देर से आएगी लगता है, चलो यहीं बैठ जाते हैं।",
           "तुमने चाय पी ली? मुझे एक चाय चाहिए, और एक समोसा भी ले लेना।"],
    "en": ["When does the train come? I think it is a little late today, let us sit here and wait.",
           "Did you keep the bag under the seat? Do not worry, I will look after it."],
}
MEN = {"ml": ["Harish"], "ta": ["Prakash"], "hi": ["Rohit", "Aman"], "en": ["Thoma"]}
WOMEN = {"ml": ["Anjali", "Anju"], "ta": ["Jaya", "Kavitha"], "hi": ["Divya"], "en": ["Mary"]}

jobs = []
def add(kind, cid, lang, text, speaker, desc, seed):
    jobs.append({"kind": kind, "id": cid, "lang": lang, "text": text, "speaker": speaker, "desc": desc.format(name=speaker), "seed": seed,
                 "path": os.path.join(OUT, cid + ".wav")})
for cid, (lang, text) in CALLS.items():
    # Vendors come from everywhere: the language's own man, and two others for more voices.
    men = MEN[lang] + (["Rohit", "Prakash"] if lang == "ml" else ["Harish"])
    for m, man in enumerate(men):
        for seed in (11, 23):
            add("call", "call_%s_%s_%d" % (cid, man.lower(), seed), lang, text, man, VENDOR, seed)
for cid, (lang, text) in SHOUTS.items():
    for man in MEN[lang] + ["Rohit"]:
        for seed in (11, 23):
            add("shout", "shout_%s_%s_%d" % (cid, man.lower(), seed), lang, text, man, SHOUT, seed)
for cid, (lang, text) in KIDS.items():
    for woman in WOMEN["ml"]:
        for seed in (11, 23, 37):
            add("kids", "kids_%s_%s_%d" % (cid, woman.lower(), seed), lang, text, woman, CHILD, seed)
for lang, lines in BABBLE.items():
    for n, text in enumerate(lines):
        for who in MEN[lang] + WOMEN[lang]:
            add("babble", "babble_%s_%d_%s" % (lang, n, who.lower()), lang, text, who, CHAT, 11 + n)

os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, "tts-jobs.json"), "w", encoding="utf-8") as f:
    json.dump(jobs, f, ensure_ascii=False, indent=1)
todo = [j for j in jobs if not os.path.exists(j["path"]) and (not only or j["kind"] in only)]
print("%d jobs, %d to speak" % (len(jobs), len(todo)), flush=True)
if not todo or "list" in args:
    sys.exit(0)

def playing():
    """The packaged game running for a player (not a development capture)."""
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          "Get-CimInstance Win32_Process -Filter \"Name='TrainGame.exe'\" | ForEach-Object { 'CMD ' + $_.CommandLine }"],
                         capture_output=True, text=True).stdout
    lines = [l.strip() for l in out.splitlines() if l.startswith("CMD ")]
    return any("--dev-" not in l for l in lines)

if playing():
    print("TrainGame.exe is running: not taking the GPU"); sys.exit(3)

import torch, soundfile as sf
from parler_tts import ParlerTTSForConditionalGeneration
from transformers import AutoTokenizer
repo = "ai4bharat/indic-parler-tts"
model = ParlerTTSForConditionalGeneration.from_pretrained(repo).to("cuda").eval()
tok = AutoTokenizer.from_pretrained(repo)
dtok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
rate = model.config.sampling_rate
todo.sort(key=lambda j: (j["seed"], j["speaker"], len(j["text"])))
start = time.time(); done = 0
at = 0
while at < len(todo):
    part = [todo[at]]
    while at + len(part) < len(todo) and len(part) < batch and todo[at + len(part)]["seed"] == part[0]["seed"]:
        part.append(todo[at + len(part)])
    at += len(part)
    if playing():
        print("TrainGame.exe started: stopping"); sys.exit(3)
    d = dtok([j["desc"] for j in part], return_tensors="pt", padding=True).to("cuda")
    p = tok([j["text"] for j in part], return_tensors="pt", padding=True).to("cuda")
    torch.manual_seed(part[0]["seed"])
    with torch.no_grad():
        out = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask, prompt_input_ids=p.input_ids,
                             prompt_attention_mask=p.attention_mask, return_dict_in_generate=True)
    for k, j in enumerate(part):
        wav = out.sequences[k, : out.audios_length[k]].cpu().numpy()
        sf.write(j["path"], wav, rate)
        done += 1
    print("%d/%d in %.0f s" % (done, len(todo), time.time() - start), flush=True)
