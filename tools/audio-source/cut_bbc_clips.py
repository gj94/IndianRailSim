"""Cut short buffer/coupler clank clips for the game from BBC Sound Effects
07006097 "Coupling trucks in a steam railway goods yard" (RemArc licence,
personal use; see docs/assets.md). The source WAV stays in .local/bbc-sfx.

Picks isolated transients (no other event within 0.6 s, SNR >= 28 dB) found by
mine_bbc_clanks.py, spread across spectral centroid so the set has light and
heavy clanks, and writes mono 44.1 kHz 16-bit clips with a 6 ms pre-roll and a
smooth fade.

Usage (numpy): python tools/audio-source/cut_bbc_clips.py .local/bbc-sfx assets/sounds/stopping
"""
import json, sys, wave
from pathlib import Path
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from mine_bbc_clanks import candidates, load

SOURCE = '07006097.wav'
COUNT = 10
LENGTH = 1.4
PRE = .006


def main(source_dir, target_dir):
    source = Path(source_dir) / SOURCE
    target = Path(target_dir); target.mkdir(parents=True, exist_ok=True)
    rows = candidates(str(source))
    times = [r['time'] for r in rows]
    isolated = [r for r in rows if r['snr_db'] >= 28 and all(abs(r['time'] - t) >= .6 or t == r['time'] for t in times)
                and r['time'] + LENGTH < 69]
    isolated.sort(key=lambda r: r['centroid_hz'])
    # Even spread across brightness: heavy, dull thumps through to sharp clinks.
    picks = [isolated[round(i * (len(isolated) - 1) / (COUNT - 1))] for i in range(COUNT)]
    rate, mono = load(str(source))
    manifest = []
    for index, row in enumerate(picks):
        start = int((row['time'] - PRE) * rate)
        clip = mono[start:start + int(LENGTH * rate)].copy()
        clip -= np.mean(clip[:int(PRE * rate * .8)] if PRE > 0 else 0)
        fade_in = int(.002 * rate)
        clip[:fade_in] *= np.linspace(0, 1, fade_in)
        tail = int(.5 * rate)
        clip[-tail:] *= np.cos(np.linspace(0, np.pi / 2, tail)) ** 2
        peak = float(np.max(np.abs(clip)))
        clip *= .89 / max(peak, 1e-6)
        name = f'clank-{index}.wav'
        with wave.open(str(target / name), 'wb') as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
            w.writeframes((clip * 32767).astype('<i2').tobytes())
        manifest.append(dict(file=name, source_time=row['time'], centroid_hz=row['centroid_hz'],
                             snr_db=row['snr_db'], original_peak_dbfs=round(20 * np.log10(peak), 1)))
    (target / 'clanks.json').write_text(json.dumps(manifest, indent=1))
    print(json.dumps(manifest))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
