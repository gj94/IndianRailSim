"""Measure a pass-by recording's joint clacks against its rolling sound.

    python analyse.py <wav> [onset seconds ...]    (no onsets: found from the 1.5-10 kHz envelope)

Reports, for each axle clack: peak and 0-40 ms energy over the rolling background, the
time its envelope takes to fall 20 dB, and the third-octave spectra of clacks and of
the rolling sound between them (both relative to their own 1 kHz band).
"""
import sys, wave, json
import numpy as np

def load(path):
    with wave.open(path, 'rb') as w:
        rate, ch, n = w.getframerate(), w.getnchannels(), w.getnframes()
        x = np.frombuffer(w.readframes(n), '<i2').astype(np.float64) / 32768
    return x.reshape(-1, ch).mean(axis=1), rate

def band(x, rate, lo, hi):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / rate)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, len(x))

def envelope(x, rate, ms=2.0):
    k = max(1, int(rate * ms / 1000))
    p = np.convolve(x * x, np.ones(k) / k, 'same')
    return np.sqrt(p + 1e-20)

def onsets(x, rate):
    hi = envelope(band(x, rate, 1500, 10000), rate, 3)
    floor = np.median(hi)
    found, last = [], -1
    for i in range(1, len(hi) - 1):
        if hi[i] > 2.2 * floor and hi[i] >= hi[i - 1] and hi[i] >= hi[i + 1] and (last < 0 or i - last > 0.05 * rate):
            # walk back to where it rose
            j = i
            while j > 0 and hi[j] > 0.5 * hi[i]: j -= 1
            found.append(j / rate); last = i
    return found

THIRDS = [125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000, 12500]

def thirds(segments, rate):
    """Mean power per third-octave band over a list of segments."""
    out = np.zeros(len(THIRDS))
    for s in segments:
        w = s * np.hanning(len(s))
        spec = np.abs(np.fft.rfft(w)) ** 2
        f = np.fft.rfftfreq(len(w), 1 / rate)
        for k, c in enumerate(THIRDS):
            m = (f >= c / 2 ** (1 / 6)) & (f < c * 2 ** (1 / 6))
            out[k] += spec[m].sum()
    return out / max(1, len(segments))

def guided(x, rate, guides):
    """The clack belonging to each guide time: the strongest rise of the 1.5-10 kHz envelope
    in the 160 ms before it to 30 ms after (the game sends impacts ahead of time to cover
    output latency), walked back to where it crossed half that height."""
    hi = envelope(band(x, rate, 1500, 10000), rate, 3)
    found = []
    for g in guides:
        a, b = int((g - .16) * rate), int((g + .03) * rate)
        if a < 0 or b + int(.16 * rate) > len(x): continue
        i = a + int(np.argmax(hi[a:b]))
        j = i
        while j > a and hi[j] > .5 * hi[i]: j -= 1
        if not found or j / rate - found[-1] > .03: found.append(j / rate)
    return found

def analyse(path, times=None, guide=False):
    x, rate = load(path)
    if guide: times = guided(x, rate, times)
    times = times or onsets(x, rate)
    env = envelope(x, rate, 2)
    # Background: the quietest 40 ms windows between clacks (the rolling sound).
    clear = np.ones(len(x), bool)
    for t in times:
        a, b = int((t - .01) * rate), int((t + .09) * rate)
        clear[max(0, a):b] = False
    win = int(.04 * rate)
    quiet = []
    start = int(min(times) * rate) if times else 0
    end = int(max(times) * rate) if times else len(x)
    for i in range(start, end - win, win // 2):
        if clear[i:i + win].all(): quiet.append(x[i:i + win])
    roll_rms = np.sqrt(np.mean(np.concatenate(quiet) ** 2)) if quiet else np.nan
    rows = []
    clacks = []
    for t in times:
        i = int(t * rate)
        seg = x[i:i + int(.04 * rate)]
        clacks.append(x[max(0, i - int(.005 * rate)):i + int(.06 * rate)])
        peak = np.abs(x[i:i + int(.02 * rate)]).max()
        energy = np.sqrt(np.mean(seg ** 2))
        e = env[i:i + int(.15 * rate)]
        top = e.argmax()
        target = e[top] / np.sqrt(10)   # 10 dB down
        fall = np.argmax(e[top:] < target) if (e[top:] < target).any() else len(e) - top
        rows.append(dict(t=round(t, 3), peak_over_roll_db=round(20 * np.log10(peak / roll_rms), 1),
                         energy40_over_roll_db=round(20 * np.log10(energy / roll_rms), 1), fall10_ms=round(fall / rate * 1000, 1)))
    seg_len = int(.06 * rate)
    c = thirds([s[:seg_len] for s in clacks if len(s) >= seg_len], rate)
    r = thirds([q[:int(.04 * rate)] for q in quiet], rate) * (seg_len / int(.04 * rate))
    k1 = THIRDS.index(1000)
    result = dict(file=path, rate=rate, seconds=round(len(x) / rate, 2), overall_rms_dbfs=round(20 * np.log10(np.sqrt(np.mean(x ** 2))), 1),
                  peak_dbfs=round(20 * np.log10(np.abs(x).max()), 1), roll_rms_dbfs=round(20 * np.log10(roll_rms), 1),
                  clacks=rows,
                  median=dict(peak_over_roll_db=float(np.median([r_['peak_over_roll_db'] for r_ in rows])),
                              energy40_over_roll_db=float(np.median([r_['energy40_over_roll_db'] for r_ in rows])),
                              fall10_ms=float(np.median([r_['fall10_ms'] for r_ in rows]))),
                  clack_thirds_db={f: round(10 * np.log10(v / c[k1]), 1) for f, v in zip(THIRDS, c)},
                  roll_thirds_db={f: round(10 * np.log10(v / r[k1]), 1) for f, v in zip(THIRDS, r)},
                  clack_over_roll_by_band_db={f: round(10 * np.log10(a / b), 1) for f, a, b in zip(THIRDS, c, r)})
    return result

if __name__ == '__main__':
    path = sys.argv[1]
    guide = len(sys.argv) > 2 and sys.argv[2] == 'guide'
    times = [float(t) for t in sys.argv[(3 if guide else 2):]] or None
    res = analyse(path, times, guide)
    print(json.dumps(res, indent=1))
