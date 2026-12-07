"""Loco clacks against coach clacks: level over the rolling per third octave, the
median peak/energy/fall, for the recording and for game captures (clack times from
the axle layout: first six are the loco)."""
import sys, numpy as np
sys.path.insert(0, '.')
from analyse import load, envelope, thirds, THIRDS
from compare2 import strongest
KEYS = [125, 250, 500, 1000, 2000, 4000, 6300, 8000, 10000, 12500]

def groups(x, rate, times, roll_rms, roll_bands):
    out = {}
    env = envelope(x, rate, 2)
    seg = int(.06 * rate)
    for name, ts in [('loco', times[:6]), ('coach', times[6:])]:
        segs = [x[int((t - .005) * rate):int((t - .005) * rate) + seg] for t in ts]
        segs = [s for s in segs if len(s) == seg]
        c = thirds(segs, rate)
        peaks = [20 * np.log10(np.abs(x[int(t * rate):int((t + .02) * rate)]).max() / roll_rms) for t in ts]
        ens = [20 * np.log10(np.sqrt(np.mean(x[int(t * rate):int((t + .04) * rate)] ** 2)) / roll_rms) for t in ts]
        falls = []
        for t in ts:
            e = env[int(t * rate):int((t + .15) * rate)]; top = e.argmax(); below = e[top:] < e[top] / np.sqrt(10)
            falls.append((np.argmax(below) if below.any() else len(e) - top) / rate * 1000)
        k1 = THIRDS.index(1000)
        out[name] = dict(peak=round(float(np.median(peaks)), 1), energy=round(float(np.median(ens)), 1), fall=round(float(np.median(falls)), 1),
                         over_roll=[round(float(10 * np.log10(c[THIRDS.index(k)] / roll_bands[THIRDS.index(k)])), 1) for k in KEYS],
                         shape=[round(float(10 * np.log10(c[THIRDS.index(k)] / c[k1])), 1) for k in KEYS])
    return out

def report(label, g):
    print(label)
    for n in ['loco', 'coach']:
        print('  %-5s peak %5.1f energy %5.1f fall %5.1f ms' % (n, g[n]['peak'], g[n]['energy'], g[n]['fall']))
        print('        over roll', g[n]['over_roll']); print('        shape    ', g[n]['shape'])
    print('  loco - coach (over roll)', [round(a - b, 1) for a, b in zip(g['loco']['over_roll'], g['coach']['over_roll'])])

# Recording: rolling from quiet windows between clacks.
x, rate = load('clip.wav')
times = [1.007, 1.077, 1.161, 1.419, 1.506, 1.576, 1.753, 1.866, 2.331, 2.447, 2.627, 2.740, 3.207, 3.323, 3.503, 3.619]
clear = np.ones(len(x), bool)
for t in times: clear[int((t - .01) * rate):int((t + .09) * rate)] = False
seg = int(.06 * rate)
quiet = [x[i:i + seg] for i in range(int(times[0] * rate), int(times[-1] * rate) - seg, seg // 2) if clear[i:i + seg].all()]
report('RECORDING', groups(x, rate, times, np.sqrt(np.mean(np.concatenate(quiet) ** 2)), thirds(quiet, rate)))
for name in sys.argv[1:]:
    mix, rate = load(f'{name}.wav'); roll, _ = load(f'{name}-railrolling.wav'); imp, _ = load(f'{name}-railimpacts.wav')
    ts = strongest(imp, rate, 16)
    a, b = int(ts[0] * rate), int(ts[-1] * rate)
    report(name.upper(), groups(mix, rate, ts, np.sqrt(np.mean(roll[a:b] ** 2)), thirds([roll[i:i + seg] for i in range(a, b - seg, seg)], rate)))
