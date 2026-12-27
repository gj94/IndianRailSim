"""Speaks the gang's, the lookout's and the drover's shouts for chaos mode with AI4Bharat Indic Parler-TTS
(Apache-2.0, the installed model the announcements and vendors use; docs/life-sound.md). Synthetic voices only.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/chaos-sound/render_shouts.py

Raw takes: .local/chaos-sound/tts/. The usable ones (length fits the text, mostly voiced), trimmed, raised a little and
hardened as a shouted voice is, go to .local/chaos-sound/spoken/, where synth_chaos.py takes them up. Needs the
graphics card (about 4 GB): not while someone plays.
"""
import os, subprocess, sys
import numpy as np, soundfile as sf, librosa
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, ".local", "chaos-sound", "tts"); OUT = os.path.join(ROOT, ".local", "chaos-sound", "spoken")
SR = 32000
SHOUT = "{name} shouts very loudly and urgently, straining the voice, like a man calling across a noisy work site. The recording is very clear audio, very close, with no background noise."
# work: at the bars, the rocks, the trunk. train: the lookout's warning. drover: behind the cattle.
LINES = {
    "work": [("Harish", "ഐലസാ! ഐലസാ!"), ("Harish", "പിടി, പിടി! വലിക്ക്!"), ("Rohit", "ഹേയ്! അവിടെ പിടിക്ക്! പൊക്ക്!"), ("Prakash", "ശരി, വിട്! മതി, മതി!"), ("Prakash", "புடி, புடி! தூக்கு!")],
    "train": [("Harish", "വണ്ടി വരുന്നു! മാറ്, മാറ്!"), ("Rohit", "വണ്ടി, വണ്ടി! മാറി നിൽക്ക്!"), ("Prakash", "வண்டி வருது! தள்ளி நில்லு!")],
    "drover": [("Harish", "ഹോയ്! ഹോയ്! നട, നട!"), ("Rohit", "ഹേയ്! ഹോയ്! പോ, പോ!")],
}


def playing():
    out = subprocess.run(["tasklist"], capture_output=True, text=True).stdout
    return "TrainGame.exe" in out


def main():
    os.makedirs(RAW, exist_ok=True); os.makedirs(OUT, exist_ok=True)
    jobs = [("%s-%d-%d" % (kind, n, seed), who, text, seed) for kind, lines in LINES.items() for n, (who, text) in enumerate(lines) for seed in (11, 23, 37)]
    todo = [j for j in jobs if not os.path.exists(os.path.join(RAW, j[0] + ".wav"))]
    if todo:
        if playing(): print("TrainGame.exe is running: not taking the graphics card"); sys.exit(3)
        import torch
        from parler_tts import ParlerTTSForConditionalGeneration
        from transformers import AutoTokenizer
        repo = "ai4bharat/indic-parler-tts"
        model = ParlerTTSForConditionalGeneration.from_pretrained(repo).to("cuda").eval()
        tok = AutoTokenizer.from_pretrained(repo); dtok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
        for seed in (11, 23, 37):
            part = [j for j in todo if j[3] == seed]
            if not part: continue
            if playing(): print("TrainGame.exe started: stopping"); sys.exit(3)
            d = dtok([SHOUT.format(name=j[1]) for j in part], return_tensors="pt", padding=True).to("cuda")
            p = tok([j[2] for j in part], return_tensors="pt", padding=True).to("cuda")
            torch.manual_seed(seed)
            with torch.no_grad():
                out = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask, prompt_input_ids=p.input_ids, prompt_attention_mask=p.attention_mask, return_dict_in_generate=True)
            for k, j in enumerate(part): sf.write(os.path.join(RAW, j[0] + ".wav"), out.sequences[k, : out.audios_length[k]].cpu().numpy(), model.config.sampling_rate)
    count = {}
    for name, who, text, seed in jobs:
        y, sr = sf.read(os.path.join(RAW, name + ".wav")); y = librosa.resample(y, orig_sr=sr, target_sr=SR)
        y, _ = librosa.effects.trim(y, top_db=34, frame_length=1024, hop_length=256)
        f0, voiced, _ = librosa.pyin(y, fmin=80, fmax=600, sr=SR, frame_length=1024)
        per = len(y) / SR / len(text); ok = .04 < per < .24 and np.mean(voiced) > .35
        print("%-14s %.2f s, voiced %.0f %%, pitch %.0f Hz %s" % (name, len(y) / SR, 100 * np.mean(voiced), np.nanmedian(f0), "" if ok else "LEFT OUT"))
        if not ok: continue
        kind = name.split("-")[0]
        y = librosa.effects.pitch_shift(y, sr=SR, n_steps=2.0)
        y = signal.sosfilt(signal.butter(2, 170, btype="high", fs=SR, output="sos"), y)
        y = y + 1.6 * signal.sosfilt(signal.butter(2, [1100, 3600], btype="band", fs=SR, output="sos"), y)
        y = np.concatenate([y, np.zeros(int(.4 * SR))]); wet = signal.sosfilt(signal.butter(2, 1800, btype="low", fs=SR, output="sos"), y); rng = np.random.default_rng(seed + len(text))
        for k in range(6):                                  # out of doors: the bank and the trees
            i = int(rng.uniform(.04, .32) * SR); y[i:] += wet[:-i] * .14 * .75 ** k
        edge = int(.012 * SR); y[:edge] *= np.linspace(0, 1, edge)
        if count.get(kind, 0) >= {"work": 9, "train": 5, "drover": 4}[kind]: continue
        sf.write(os.path.join(OUT, "shout-%s-%d.wav" % (kind, count.get(kind, 0))), y / np.abs(y).max() * .9, SR); count[kind] = count.get(kind, 0) + 1
    print(count)


if __name__ == "__main__": main()
