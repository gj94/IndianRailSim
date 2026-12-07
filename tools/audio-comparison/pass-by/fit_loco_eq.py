"""Fit the locomotive clack EQ (LOCO_EQ in game/platform_audio.gd) to the recording.

    python fit_loco_eq.py <capture name> [--apply]

Compares the six loco clacks (5 ms before each hit to 70 ms after) of the recorded
pass-by and of a lockstep game capture in 1/6-octave bands, both relative to their own
1 kHz region, and moves each EQ21 band by 80% of the remaining difference there."""
import sys, re, numpy as np
sys.path.insert(0, '.')
import time
from analyse import load as _load

def load(path):
    # E: sometimes refuses a file just written for a moment.
    for attempt in range(40):
        try:return _load(path)
        except (OSError, EOFError):time.sleep(.5)
    return _load(path)

GAME_FILE = '../../game/platform_audio.gd'
EQ21 = [22, 32, 44, 63, 90, 125, 175, 250, 350, 500, 700, 1000, 1400, 2000, 2800, 4000, 5600, 8000, 11000, 16000, 22000]
REC_TIMES = [1.007, 1.077, 1.161, 1.419, 1.506, 1.576]
CENTRES = [50 * 2 ** (i / 6) for i in range(50) if 50 * 2 ** (i / 6) <= 15000]

def clack_bands(x, rate, times):
    n = 8192
    acc = np.zeros(n // 2 + 1)
    for t in times:
        seg = x[int((t - .005) * rate):int((t + .07) * rate)]
        pad = np.zeros(n); pad[:len(seg)] = seg * np.hanning(len(seg))
        acc += np.abs(np.fft.rfft(pad)) ** 2
    f = np.fft.rfftfreq(n, 1 / rate)
    out = np.array([acc[(f >= c / 2 ** (1 / 12)) & (f < c * 2 ** (1 / 12))].mean() for c in CENTRES])
    db = 10 * np.log10(out)
    ref = np.mean([db[i] for i, c in enumerate(CENTRES) if 800 <= c <= 1250])
    return db - ref

def current_eq(text):
    m = re.search(r'const LOCO_EQ := \[([^\]]*)\]', text)
    return [float(v) for v in m.group(1).split(',')]

if __name__ == '__main__':
    name = sys.argv[1]
    x, rate = load('clip.wav'); rec = clack_bands(x.mean(axis=1) if x.ndim > 1 else x, rate, REC_TIMES)
    g, grate = load(name + '.wav')
    # Lockstep captures put each clack on its axle's time (capture_game.gd writes them).
    times = [float(v) for v in open(name + '.times').read().split()][:6]
    game = clack_bands(g, grate, times)
    diff = game - rec
    logc = np.log(CENTRES)
    text = open(GAME_FILE, encoding='utf-8', newline='').read()
    old = current_eq(text)
    new = []
    for band, fc in enumerate(EQ21):
        if fc > 16000: new.append(old[band]); continue
        d = float(np.interp(np.log(max(fc, CENTRES[0])), logc, diff))
        new.append(round(float(np.clip(old[band] - .8 * d, -24, 18)), 1))
    rms = float(np.sqrt(np.mean(diff ** 2)))
    worst = sorted(zip(CENTRES, diff), key=lambda p: -abs(p[1]))[:5]
    print('loco clack times', [round(t, 3) for t in times])
    print('residual (game - recording) rms %.1f dB; worst: %s' % (rms, ', '.join('%.0f Hz %+.1f' % w for w in worst)))
    print('per 1/6 octave:', ' '.join('%.0f:%+.1f' % (c, d) for c, d in zip(CENTRES, diff)))
    print('new LOCO_EQ', new)
    if '--apply' in sys.argv:
        text = re.sub(r'const LOCO_EQ := \[[^\]]*\]', 'const LOCO_EQ := [' + ', '.join('%.1f' % v for v in new) + ']', text)
        open(GAME_FILE, 'w', encoding='utf-8', newline='').write(text)
        print('applied')
