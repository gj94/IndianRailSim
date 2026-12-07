import sys, numpy as np
sys.path.insert(0, '.')
from analyse import load, envelope
x, rate = load(sys.argv[1] + '-railimpacts.wav')
e = envelope(x, rate, 1)
top = e.max()
peaks = []
for i in range(1, len(e) - 1):
    if e[i] > .03 * top and e[i] >= e[i-1] and e[i] >= e[i+1]:
        if peaks and i - peaks[-1][0] < .012 * rate:
            if e[i] > peaks[-1][1]: peaks[-1] = (i, e[i])
            continue
        peaks.append((i, e[i]))
print('clacks heard (time s, level dB below loudest):')
prev = None
for i, v in peaks:
    t = i / rate
    print('  %.3f  %5.1f dB  gap %s' % (t, 20 * np.log10(v / top), '' if prev is None else '%d ms' % round((t - prev) * 1000)))
    prev = t
exp = [float(v) for v in open('game-after.times').read().split()]
print('expected axle times at the near joint:', ' '.join('%.3f' % t for t in exp))
print('expected gaps ms:', [round((b - a) * 1000) for a, b in zip(exp, exp[1:])])
