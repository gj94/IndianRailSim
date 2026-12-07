"""Game against the recording, with the game's layers kept apart: rolling from the
rolling-only track, clack times from the impacts-only track (the strongest, one per axle
crossing the near joint), clacks measured on the mix against that clean rolling."""
import sys, json, numpy as np
sys.path.insert(0, '.')
from analyse import load, envelope, thirds, THIRDS, analyse

KEYS = [125, 250, 500, 1000, 2000, 4000, 6300, 8000, 10000, 12500]

def strongest(x, rate, count):
    e = envelope(x, rate, 1)
    peaks = []
    i = 1
    while i < len(e) - 1:
        if e[i] >= e[i - 1] and e[i] >= e[i + 1] and e[i] > .05 * e.max(): peaks.append((e[i], i))
        i += 1
    peaks.sort(reverse=True)
    chosen = []
    for v, i in peaks:
        if all(abs(i - j) > .045 * rate for j in chosen): chosen.append(i)
        if len(chosen) == count: break
    times = []
    for i in sorted(chosen):
        j = i
        while j > 0 and e[j] > .5 * e[i]: j -= 1
        if j / rate + .16 < len(x) / rate: times.append(j / rate)
    return times

def game(name):
    mix, rate = load(f'{name}.wav'); imp, _ = load(f'{name}-railimpacts.wav'); roll, _ = load(f'{name}-railrolling.wav')
    count = len(open('game-after.times').read().split()) - 1
    times = strongest(imp, rate, count)
    a, b = int(times[0] * rate), int(times[-1] * rate)
    roll_rms = np.sqrt(np.mean(roll[a:b] ** 2))
    seg = int(.06 * rate)
    clacks = [mix[int((t - .005) * rate):int((t - .005) * rate) + seg] for t in times if t > .01]
    clacks = [c for c in clacks if len(c) == seg]
    rolls = [roll[i:i + seg] for i in range(a, b - seg, seg)]
    c, r = thirds(clacks, rate), thirds(rolls, rate)
    k1 = THIRDS.index(1000)
    peaks, energies, falls = [], [], []
    env = envelope(mix, rate, 2)
    for t in times:
        i = int(t * rate)
        peaks.append(20 * np.log10(np.abs(mix[i:i + int(.02 * rate)]).max() / roll_rms))
        energies.append(20 * np.log10(np.sqrt(np.mean(mix[i:i + int(.04 * rate)] ** 2)) / roll_rms))
        e = env[i:i + int(.15 * rate)]; top = e.argmax(); below = e[top:] < e[top] / np.sqrt(10)
        falls.append((np.argmax(below) if below.any() else len(e) - top) / rate * 1000)
    pick = lambda d: [round(float(d[THIRDS.index(k)]), 1) for k in KEYS]
    return dict(n=len(times), median=dict(peak_over_roll_db=round(float(np.median(peaks)), 1), energy40_over_roll_db=round(float(np.median(energies)), 1), fall10_ms=round(float(np.median(falls)), 1)),
                roll_dbfs=round(float(20 * np.log10(roll_rms)), 1),
                over_roll=pick(10 * np.log10(c / r)), clack=pick(10 * np.log10(c / c[k1])), roll=pick(10 * np.log10(r / r[k1])))

rec = analyse('clip.wav', [1.007, 1.077, 1.161, 1.419, 1.506, 1.576, 1.753, 1.866, 2.331, 2.447, 2.627, 2.740, 3.207, 3.323, 3.503, 3.619])
rows = {'recording': dict(n=16, median=rec['median'], roll_dbfs=rec['roll_rms_dbfs'],
        over_roll=[rec['clack_over_roll_by_band_db'][k] for k in KEYS], clack=[rec['clack_thirds_db'][k] for k in KEYS], roll=[rec['roll_thirds_db'][k] for k in KEYS])}
for name in sys.argv[1:]: rows[name] = game(name)
print('bands       ', ['125', '250', '500', '1k', '2k', '4k', '6.3k', '8k', '10k', '12.5k'])
for k, s in rows.items():
    print(k, 'n', s['n'], s['median'], 'roll dBFS', s['roll_dbfs'])
    for f in ['over_roll', 'clack', 'roll']: print('   %-9s' % f, [float(v) for v in s[f]])
    if k != 'recording':
        print('   %-9s' % 'diff', [round(float(a) - float(b), 1) for a, b in zip(s['clack'], rows['recording']['clack'])], '(clack - recording)')
        print('   %-9s' % 'rdiff', [round(float(a) - float(b), 1) for a, b in zip(s['roll'], rows['recording']['roll'])], '(roll - recording)')
