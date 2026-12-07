"""Background between clacks in three spans: the approach, the loco passing, the coaches
passing. Level (dBFS) and third-octave shape, plus loco minus coach per band."""
import sys, numpy as np
sys.path.insert(0, '.')
from analyse import load, thirds, THIRDS
KEYS = [63, 125, 250, 500, 1000, 2000, 4000, 8000, 12500]
ALL = [63, 80, 100] + THIRDS

def bands(segs, rate):
    out = np.zeros(len(ALL))
    for s in segs:
        w = s * np.hanning(len(s)); spec = np.abs(np.fft.rfft(w)) ** 2; f = np.fft.rfftfreq(len(w), 1 / rate)
        for k, c in enumerate(ALL):
            m = (f >= c / 2 ** (1 / 6)) & (f < c * 2 ** (1 / 6)); out[k] += spec[m].sum()
    return out / max(1, len(segs))

def spans(x, rate, clacks, ranges):
    clear = np.ones(len(x), bool)
    for t in clacks: clear[max(0, int((t - .01) * rate)):int((t + .07) * rate)] = False
    seg = int(.04 * rate); res = {}
    for name, (a, b) in ranges.items():
        segs = [x[i:i + seg] for i in range(int(a * rate), int(b * rate) - seg, seg // 2) if clear[i:i + seg].all()]
        rms = np.sqrt(np.mean(np.concatenate(segs) ** 2)) if segs else float('nan')
        res[name] = (20 * np.log10(rms), bands(segs, rate), len(segs))
    return res

def show(label, res):
    print(label)
    for name, (db, b, n) in res.items():
        print('  %-8s %5.1f dBFS  (%d windows)  bands %s' % (name, db, n, [round(float(10 * np.log10(b[ALL.index(k)] + 1e-20)), 1) for k in KEYS]))
    l, c = res['loco'][1], res['coaches'][1]
    print('  loco - coaches  level %+.1f dB  per band %s' % (res['loco'][0] - res['coaches'][0], [round(float(10 * np.log10(l[ALL.index(k)] / c[ALL.index(k)])), 1) for k in KEYS]))

if __name__ == '__main__':
    print('bands', KEYS)
    x, rate = load('clip.wav')
    clacks = [1.007, 1.077, 1.161, 1.419, 1.506, 1.576, 1.753, 1.866, 2.331, 2.447, 2.627, 2.740, 3.207, 3.323, 3.503, 3.619]
    show('RECORDING', spans(x, rate, clacks + [.644], {'approach': (.15, .95), 'loco': (.95, 1.70), 'coaches': (1.75, 3.7)}))
    for name in sys.argv[1:]:
        x, rate = load(name + '.wav')
        t = [float(v) for v in open(name + '.times').read().split()]
        # the game's clacks land on the axle times: the loco passes 1.1-1.75 s here
        show(name.upper(), spans(x, rate, t, {'approach': (.2, 1.05), 'loco': (1.05, 1.80), 'coaches': (1.85, 3.9)}))
