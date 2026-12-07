import sys, numpy as np, time
sys.path.insert(0, '.')
from analyse import load as _l, band, envelope
def load(p):
    for i in range(40):
        try: return _l(p)
        except Exception: time.sleep(.5)
def tail(x, rate, times, lo=8000, hi=20000):
    e = envelope(band(x, rate, lo, hi), rate, 3)
    marks = [0, 5, 10, 20, 30, 45, 60, 80]
    m = np.array([[e[int((t + k / 1000) * rate)] for k in marks] for t in times]).mean(axis=0)
    return [round(float(20 * np.log10(v / m.max())), 1) for v in m]
rec, r = load('clip.wav')
print('treble 8-20 kHz after the hit, ms [0, 5, 10, 20, 30, 45, 60, 80]')
print('  recording loco ', tail(rec, r, [1.007, 1.077, 1.161, 1.419, 1.506, 1.576]))
print('  recording coach', tail(rec, r, [1.753, 1.866, 2.331, 2.447, 2.627, 2.740]))
for name in sys.argv[1:]:
    g, rate = load(name + '.wav'); t = [float(v) for v in open(name + '.times').read().split()]
    print('  %s loco ' % name, tail(g, rate, t[:6])); print('  %s coach' % name, tail(g, rate, t[6:12]))
