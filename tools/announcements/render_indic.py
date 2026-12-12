"""Speaks the announcement clips with AI4Bharat Indic Parler-TTS (docs/station-announcements.md).

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/announcements/render_indic.py [--only=ml,hi] [--limit=N] [--batch=8]

Reads .local/announcements/indic-jobs.json (written by build_bank.py --jobs) and writes each
clip's WAV where the job says; clips already there are skipped, so it can be stopped and run
again. Needs the GPU (about 4 GB of VRAM) and a Hugging Face login that accepted the model's
terms. Run it when nobody is playing: it takes the GPU.
"""
import json, os, sys, time
import torch, soundfile as sf
from parler_tts import ParlerTTSForConditionalGeneration
from transformers import AutoTokenizer

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
args = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
only = [l for l in args.get("only", "").split(",") if l]
limit = int(args.get("limit", "0"))
batch = int(args.get("batch", "8"))
with open(os.path.join(ROOT, ".local", "announcements", "indic-jobs.json"), encoding="utf-8") as f:
    jobs = [j for j in json.load(f) if not os.path.exists(j["path"]) and (not only or j["lang"] in only)]
if limit:
    jobs = jobs[:limit]
print("%d clips to speak" % len(jobs), flush=True)
if not jobs:
    sys.exit(0)
repo = "ai4bharat/indic-parler-tts"
model = ParlerTTSForConditionalGeneration.from_pretrained(repo).to("cuda").eval()
tok = AutoTokenizer.from_pretrained(repo)
dtok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
rate = model.config.sampling_rate

def describe(name):
    return (f"{name} speaks in a clear, calm and formal voice, like a railway station announcer, at a measured and slightly slow pace "
            "with even intonation and little expression. The recording is very clear audio, very close, with no background noise.")

# One speaker and similar lengths in a batch: less padding, steadier voice.
jobs.sort(key=lambda j: (j["speaker"], len(j["text"])))
start = time.time(); spoken = 0.0; done = 0
for at in range(0, len(jobs), batch):
    group = [j for j in jobs[at:at + batch] if j["speaker"] == jobs[at]["speaker"]]
    rest = [j for j in jobs[at:at + batch] if j["speaker"] != jobs[at]["speaker"]]
    for part in (group, rest):
        if not part:
            continue
        d = dtok([describe(j["speaker"]) for j in part], return_tensors="pt", padding=True).to("cuda")
        p = tok([j["text"] for j in part], return_tensors="pt", padding=True).to("cuda")
        torch.manual_seed(int(args.get("seed", "11")))
        with torch.no_grad():
            out = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask, prompt_input_ids=p.input_ids,
                                 prompt_attention_mask=p.attention_mask, return_dict_in_generate=True)
        for k, j in enumerate(part):
            wav = out.sequences[k, : out.audios_length[k]].cpu().numpy()
            os.makedirs(os.path.dirname(j["path"]), exist_ok=True)
            sf.write(j["path"], wav, rate)
            spoken += len(wav) / rate; done += 1
    took = time.time() - start
    print("%d/%d  %.0f s of speech in %.0f s  (about %.0f min left)" % (done, len(jobs), spoken, took, (len(jobs) - done) * took / max(1, done) / 60), flush=True)
