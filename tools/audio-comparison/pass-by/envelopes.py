"""Average envelope of loco and coach clacks, 0-120 ms after onset, in a low band
(<800 Hz) and a high band (>1.5 kHz), dB relative to each group's own high-band peak."""
import sys, numpy as np
sys.path.insert(0, '.')
from analyse import load, envelope, band
from compare2 import strongest

def env_groups(x, rate, times):
    lo = envelope(band(x, rate, 40, 800), rate, 4); hi = envelope(band(x, rate, 1500, 16000), rate, 4)
    out = {}
    n = int(.12 * rate)
    times = [t for t in times if int(t * rate) + n <= len(x)]
    for name, ts in [("loco", times[:6]), ("coach", times[6:16])]:
        L = np.mean([lo[int(t * rate):int(t * rate) + n] for t in ts], axis=0)
        H = np.mean([hi[int(t * rate):int(t * rate) + n] for t in ts], axis=0)
        ref = H.max()
        out[name] = (20 * np.log10(L / ref), 20 * np.log10(H / ref))
    return out

def show(label, g, rate):
    marks = [0, 5, 10, 20, 30, 45, 60, 80, 100, 115]
    print(label, ' ms:', marks)
    for n in ['loco', 'coach']:
        L, H = g[n]
        print('  %-5s low ' % n, [round(float(L[int(m / 1000 * rate)]), 1) for m in marks])
        print('  %-5s high' % n, [round(float(H[int(m / 1000 * rate)]), 1) for m in marks])

x, rate = load('clip.wav')
show('RECORDING', env_groups(x, rate, [1.007, 1.077, 1.161, 1.419, 1.506, 1.576, 1.753, 1.866, 2.331, 2.447, 2.627, 2.740, 3.207, 3.323, 3.503, 3.619]), rate)
for name in sys.argv[1:]:
    x, rate = load(name + '.wav'); imp, _ = load(name + '-railimpacts.wav')
    show(name.upper(), env_groups(x, rate, strongest(imp, rate, 16)), rate)
