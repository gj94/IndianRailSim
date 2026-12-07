"""Find isolated metallic transients (buffer/coupler clanks, brake-rigging knocks)
in long BBC Sound Effects recordings and list them with their quality.

The recordings are RemArc-licensed (personal use) and live only in .local/bbc-sfx;
see docs/assets.md. This script only analyses; cut_bbc_clips.py writes game clips.

Usage (needs numpy; the codex runtime Python has it):
  python tools/audio-source/mine_bbc_clanks.py .local/bbc-sfx/07006097.wav [more.wav]
Prints one JSON line per candidate: file, time, peak dBFS, SNR over the preceding
background, decay time and spectral centroid.
"""
import json, sys, wave
import numpy as np


def load(path):
    with wave.open(path, 'rb') as w:
        rate, channels, width = w.getframerate(), w.getnchannels(), w.getsampwidth()
        raw = w.readframes(w.getnframes())
    data = np.frombuffer(raw, dtype='<i2').astype(np.float32) / 32768.0
    return rate, data.reshape(-1, channels).mean(axis=1)


def highpass(x, rate):
    # First difference: a gentle +6 dB/octave tilt that suppresses engine rumble
    # and wind so metallic attacks stand out. Vectorised (recordings are long).
    return np.diff(x, prepend=x[:1])


def candidates(path):
    rate, mono = load(path)
    hp = highpass(mono, rate)
    hop = int(rate * .01)
    frames = len(hp) // hop
    energy = np.sqrt(np.mean(hp[:frames * hop].reshape(frames, hop) ** 2, axis=1)) + 1e-7
    db = 20 * np.log10(energy)
    found = []
    i = 30
    while i < frames - 120:
        background = np.median(db[i - 30:i - 3])
        if db[i] - background > 14 and db[i] >= db[i - 1] and db[i] >= np.max(db[i:i + 4]):
            peak = db[i]
            # Decay: frames until 20 dB below the peak.
            tail = np.where(db[i:i + 150] < peak - 20)[0]
            decay = (tail[0] if len(tail) else 150) * .01
            segment = mono[i * hop:(i + 25) * hop]
            spectrum = np.abs(np.fft.rfft(segment * np.hanning(len(segment))))
            freqs = np.fft.rfftfreq(len(segment), 1 / rate)
            centroid = float(np.sum(freqs * spectrum) / max(1e-9, np.sum(spectrum)))
            found.append(dict(file=path.replace('\\', '/').split('/')[-1], time=round(i * .01, 2),
                              peak_db=round(float(peak), 1), snr_db=round(float(peak - background), 1),
                              decay_s=round(float(decay), 2), centroid_hz=round(centroid)))
            i += 25
        else:
            i += 1
    return found


if __name__ == '__main__':
    for path in sys.argv[1:]:
        for row in candidates(path):
            print(json.dumps(row))
