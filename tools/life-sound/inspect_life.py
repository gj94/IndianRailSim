"""Looks at sounds nobody can listen to here: spectrogram sheets and numbers.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/inspect_life.py <out.png> <file.wav|ogg> [...]  [--max-hz=8000]

Prints for each file its length, RMS, peak, spectral centroid, the strongest pitch (median of
the voiced frames), its share of energy by band and how many onsets a second; draws them all
on one sheet (log-magnitude spectrograms, 0-max Hz).
"""
import sys, os
import numpy as np, soundfile as sf, librosa
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt

args = [a for a in sys.argv[1:] if not a.startswith("--")]
opts = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
top = float(opts.get("max-hz", "8000"))
out, files = args[0], args[1:]
cols = 2 if len(files) > 3 else 1
rows = (len(files) + cols - 1) // cols
fig, axes = plt.subplots(rows, cols, figsize=(8 * cols, 2.6 * rows), squeeze=False)
for k, path in enumerate(files):
    y, sr = sf.read(path, always_2d=True); y = y.mean(axis=1)
    rms = 20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12); peak = 20 * np.log10(np.abs(y).max() + 1e-12)
    S = np.abs(librosa.stft(y, n_fft=1024, hop_length=256)) ** 2
    freqs = librosa.fft_frequencies(sr=sr, n_fft=1024)
    total = S.sum() + 1e-20
    centroid = (S.sum(axis=1) * freqs).sum() / total
    bands = [(0, 300), (300, 1000), (1000, 3000), (3000, 8000), (8000, 16000)]
    share = ["%2.0f" % (100 * S[(freqs >= lo) & (freqs < hi)].sum() / total) for lo, hi in bands]
    try:
        f0, vf, vp = librosa.pyin(y, fmin=70, fmax=4000, sr=sr, frame_length=1024)
        pitch = np.nanmedian(f0) if np.any(vf) else float("nan"); voiced = 100 * np.mean(vf)
    except Exception:
        pitch = float("nan"); voiced = 0
    onsets = len(librosa.onset.onset_detect(y=y, sr=sr, hop_length=256)) / (len(y) / sr)
    print("%-34s %5.2f s rms %6.1f peak %5.1f centroid %5.0f Hz pitch %5.0f Hz voiced %3.0f%% onsets %4.1f/s  bands<300|1k|3k|8k|16k %s"
          % (os.path.basename(path), len(y) / sr, rms, peak, centroid, pitch, voiced, onsets, " ".join(share)), flush=True)
    ax = axes[k // cols][k % cols]
    D = 10 * np.log10(S + 1e-10); D -= D.max()
    ax.imshow(D, origin="lower", aspect="auto", extent=[0, len(y) / sr, 0, sr / 2], vmin=-70, vmax=0, cmap="magma")
    ax.set_ylim(0, min(top, sr / 2)); ax.set_title(os.path.basename(path), fontsize=9); ax.tick_params(labelsize=7)
for k in range(len(files), rows * cols): axes[k // cols][k % cols].axis("off")
fig.tight_layout(); os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True); fig.savefig(out, dpi=80)
