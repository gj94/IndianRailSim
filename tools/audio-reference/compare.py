"""Compare the game's sound files with real recordings: spectra, tones, transients, rhythm.

usage: compare.py <game sounds dir> <decoded refs dir> <out dir>
Writes report.txt and side-by-side spectrogram PNGs into <out dir>.
"""
import sys, os, glob, math
sys.path.insert(0, os.environ.get('KERALA_ROUTE_PYTHON', os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '.local', 'kerala-route', 'python')))
import numpy as np
from scipy.io import wavfile
from scipy import signal
from PIL import Image, ImageDraw, ImageFont

GAME, REFS, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)
LOG = open(os.path.join(OUT, 'report.txt'), 'w', encoding='utf-8')
def say(*a):
    s = ' '.join(str(x) for x in a); print(s); LOG.write(s + '\n')

def load(path, max_s=None):
    sr, x = wavfile.read(path)
    x = x.astype(np.float64)
    if x.ndim > 1: x = x.mean(axis=1)
    if np.issubdtype(np.asarray(wavfile.read(path)[1]).dtype, np.integer): x /= 32768.0
    if max_s: x = x[: int(max_s * sr)]
    return sr, x

BANDS = [50 * 2 ** (i / 3) for i in range(0, 25)]  # 50 Hz .. ~12.8 kHz, third octaves
def ltas(sr, x):
    f, p = signal.welch(x, sr, nperseg=min(8192, len(x)))
    out = []
    for lo in BANDS:
        hi = lo * 2 ** (1 / 3)
        m = (f >= lo) & (f < hi)
        out.append(p[m].sum() if m.any() else 1e-20)
    out = np.array(out); out /= out.sum()
    cen = (f * p).sum() / p.sum()
    c = np.cumsum(p) / p.sum(); roll = f[np.searchsorted(c, .85)]
    sel = (f > 100) & (f < 12000)
    flat = np.exp(np.mean(np.log(p[sel] + 1e-30))) / np.mean(p[sel])
    return 10 * np.log10(out + 1e-12), cen, roll, flat

def band_summary(name, sr, x):
    b, cen, roll, flat = ltas(sr, x)
    lo = 10 * np.log10(np.sum(10 ** (b[:7] / 10)))    # 50-200 Hz
    mid = 10 * np.log10(np.sum(10 ** (b[7:16] / 10))) # 200-1600 Hz
    hi = 10 * np.log10(np.sum(10 ** (b[16:] / 10)))   # 1.6-12.8 kHz
    say('  %-46s centroid %6.0f Hz  85%%-rolloff %6.0f Hz  flatness %.2f  energy low/mid/high %5.1f %5.1f %5.1f dB' % (name[:46], cen, roll, flat, lo, mid, hi))
    return b

def tones(sr, x, fmin=800, fmax=10000, thr=18):
    """Frames with a narrow peak standing thr dB over its +-300 Hz neighbourhood: their peak frequencies."""
    f, t, S = signal.spectrogram(x, sr, nperseg=4096, noverlap=3072)
    S = 10 * np.log10(S + 1e-20)
    sel = (f >= fmin) & (f <= fmax); fs = f[sel]; Ss = S[sel]
    w = max(3, int(300 / (f[1] - f[0])) | 1)
    base = signal.medfilt2d(Ss, (w, 1)) if Ss.shape[0] > w else Ss
    prom = Ss - base
    peaks = []
    for j in range(Ss.shape[1]):
        i = int(np.argmax(prom[:, j]))
        if prom[i, j] >= thr and Ss[i, j] > np.max(S[:, j]) - 25: peaks.append((t[j], fs[i], prom[i, j]))
    return peaks, (t[1] - t[0]) if len(t) > 1 else 0

def tone_summary(name, sr, x):
    peaks, dt = tones(sr, x)
    if not peaks:
        say('  %-46s no tonal squeal frames' % name[:46]); return []
    fr = np.array([p[1] for p in peaks]); pr = np.array([p[2] for p in peaks])
    hist, edges = np.histogram(fr, bins=np.arange(800, 10001, 100))
    top = np.argsort(hist)[::-1][:4]
    tl = ', '.join('%.2f kHz (%d)' % ((edges[i] + 50) / 1000, hist[i]) for i in top if hist[i] > 0)
    say('  %-46s tonal frames %4d (%.1f s)  prominence median %4.1f dB  main tones: %s' % (name[:46], len(peaks), len(peaks) * dt, np.median(pr), tl))
    return fr

def envelope(sr, x, ms=2):
    n = max(1, int(sr * ms / 1000))
    e = np.sqrt(np.convolve(x * x, np.ones(n) / n, mode='same'))
    return 20 * np.log10(e + 1e-9)

def transients(sr, x, top=6, min_gap=.25):
    env = envelope(sr, x)
    floor = np.percentile(env, 30)
    idx = []
    order = np.argsort(env)[::-1]
    gap = int(min_gap * sr)
    for i in order:
        if env[i] < floor + 15: break
        if all(abs(i - j) > gap for j in idx): idx.append(i)
        if len(idx) >= top: break
    res = []
    for i in sorted(idx):
        pk = env[i]
        after = env[i:i + int(2.0 * sr)]
        below = np.where(after < pk - 20)[0]
        t20 = below[0] / sr if len(below) else float('nan')
        seg = x[i:i + int(.05 * sr)]
        if len(seg) < 256: continue
        f, p = signal.welch(seg, sr, nperseg=min(1024, len(seg)))
        cen = (f * p).sum() / p.sum()
        # ring: narrow peaks 50-300 ms after the hit
        tail = x[i + int(.05 * sr): i + int(.3 * sr)]
        ring = 0.0
        if len(tail) > 2048:
            ft, pt = signal.welch(tail, sr, nperseg=2048); pdb = 10 * np.log10(pt + 1e-20)
            sel = (ft > 300) & (ft < 8000)
            base = signal.medfilt(pdb, 31)
            ring = float(np.max((pdb - base)[sel]))
        res.append((i / sr, pk - floor, t20 * 1000, cen, ring))
    return res

def transient_summary(name, sr, x):
    r = transients(sr, x)
    if not r: say('  %-46s no transients' % name[:46]); return
    t20 = np.nanmedian([a[2] for a in r]); cen = np.median([a[3] for a in r]); ring = np.median([a[4] for a in r]); rise = np.median([a[1] for a in r])
    say('  %-46s hits %d  over floor %4.1f dB  -20 dB decay %5.0f ms  centroid(first 50 ms) %5.0f Hz  ring peak %4.1f dB' % (name[:46], len(r), rise, t20, cen, ring))

def rhythm_summary(name, sr, x, lo=.3, hi=3.0, label='period'):
    env = envelope(sr, x, ms=20)
    step = int(sr * .01); e = env[::step]; e = e - e.mean()
    if len(e) < 400: say('  %-46s too short' % name[:46]); return
    ac = np.correlate(e, e, 'full')[len(e) - 1:]; ac /= ac[0]
    lags = np.arange(len(ac)) * .01
    sel = (lags >= lo) & (lags <= hi)
    if not sel.any(): return
    i = np.argmax(ac[sel]); per = lags[sel][i]; strength = ac[sel][i]
    say('  %-46s %s %.2f s (autocorrelation %.2f)' % (name[:46], label, per, strength))

def pulse_summary(name, sr, x):
    """Frog calls: dominant carrier and pulse rate."""
    f, p = signal.welch(x, sr, nperseg=8192)
    sel = (f > 300) & (f < 8000)
    car = f[sel][np.argmax(p[sel])]
    b, a = signal.butter(4, [max(200, car * .7) / (sr / 2), min(sr / 2 - 1, car * 1.4) / (sr / 2)], 'band')
    y = signal.filtfilt(b, a, x)
    env = np.abs(signal.hilbert(y)); env = signal.decimate(env, 48) if sr >= 48000 else env
    esr = sr / 48 if sr >= 48000 else sr
    fe, pe = signal.welch(env - env.mean(), esr, nperseg=min(4096, len(env)))
    sel2 = (fe > 1) & (fe < 60)
    rate = fe[sel2][np.argmax(pe[sel2])]
    # how many distinct carriers (peaks >10 dB over median in 300-8000)
    pdb = 10 * np.log10(p + 1e-20); base = signal.medfilt(pdb, 101)
    pk, _ = signal.find_peaks(pdb[sel] - base[sel], height=10, distance=int(150 / (f[1] - f[0])))
    cars = ', '.join('%.2f' % (f[sel][k] / 1000) for k in pk[:6])
    say('  %-46s main carrier %.2f kHz  pulse/call rate %.1f Hz  other carriers (kHz): %s' % (name[:46], car / 1000, rate, cars))

def spectro_png(items, out, fmax=12000, secs=10.0, title=''):
    """items: [(label, sr, x)], stacked spectrograms, same scale."""
    W, H = 1100, 230
    img = Image.new('RGB', (W, H * len(items) + 30), 'white'); d = ImageDraw.Draw(img)
    try: font = ImageFont.truetype('arial.ttf', 15)
    except Exception: font = ImageFont.load_default()
    d.text((8, 6), title, fill='black', font=font)
    for k, (lab, sr, x) in enumerate(items):
        x = x[: int(secs * sr)]
        f, t, S = signal.spectrogram(x, sr, nperseg=2048, noverlap=1536)
        S = 10 * np.log10(S + 1e-20); sel = f <= fmax; S = S[sel]
        top = np.percentile(S, 99.5); S = np.clip((S - (top - 70)) / 70, 0, 1)
        im = Image.fromarray((255 * (1 - S[::-1])).astype(np.uint8)).resize((W - 20, H - 40))
        y0 = 30 + k * H
        img.paste(im.convert('RGB'), (10, y0 + 22))
        d.text((10, y0 + 3), '%s   (0-%.0f s, 0-%d kHz)' % (lab, min(secs, len(x) / sr), fmax // 1000), fill='black', font=font)
    img.save(out)

def g(p): return os.path.join(GAME, p)
def r(p): return os.path.join(REFS, p)
def pick(pattern):
    return sorted(glob.glob(pattern))

def section(title): say(''); say('=' * 100); say(title); say('=' * 100)

# ---------- brake squeal
section('BRAKE SQUEAL: game bank vs train stops (tonal peaks standing >=18 dB over their neighbourhood)')
say('game:')
for p in pick(g('brake_squeal/*.wav')):
    sr, x = load(p); tone_summary(os.path.basename(p), sr, x)
say('recordings:')
SQ = ['51229_52655-hq', '181868_57789-hq', '23641_58-hq', '61009_15220-hq', '596501_13205924-hq', '94012_43-hq', '31950_205108-hq', 'GO_Train_arrives_at_Guildwood_GO_Station_(Freesound)']
for n in SQ:
    p = r(n + '.wav')
    if os.path.exists(p): sr, x = load(p); tone_summary(n, sr, x)
items = [('game tread-0', *load(g('brake_squeal/tread-0.wav'))), ('game disc-0', *load(g('brake_squeal/disc-0.wav')))]
for n, lab in [('181868_57789-hq', 'Freesound 181868 "train screech"'), ('51229_52655-hq', 'Freesound 51229 "long composition screeching"')]:
    if os.path.exists(r(n + '.wav')): sr, x = load(r(n + '.wav')); items.append((lab, sr, x))
spectro_png(items, os.path.join(OUT, '1_brake_squeal.png'), fmax=10000, title='Brake squeal: game bank (top) vs recordings')

# ---------- buffer knocks
section('BUFFER KNOCKS: game knocks vs coupling and slack recordings')
say('game:')
for p in pick(g('stopping/clank-buffer*.wav')) + pick(g('stopping/clank-[0-9].wav'))[:2]:
    sr, x = load(p); transient_summary(os.path.basename(p) + (' (old BBC clank, removed)' if 'clank-' in p and 'buffer' not in p else ''), sr, x)
say('recordings:')
for n in ['198605_2214556-hq', '750751_15119557-hq', '403888_7778467-hq']:
    p = r(n + '.wav')
    if os.path.exists(p): sr, x = load(p); transient_summary(n, sr, x); band_summary(n, sr, x)
for p in pick(g('stopping/clank-buffer-0.wav')) + pick(g('stopping/clank-buffer-dull-0.wav')):
    sr, x = load(p); band_summary(os.path.basename(p), sr, x)
items = [('game clank-buffer-0', *load(g('stopping/clank-buffer-0.wav'))), ('game clank-buffer-dull-0', *load(g('stopping/clank-buffer-dull-0.wav')))]
for n, lab in [('198605_2214556-hq', 'Freesound 198605 "train car coupling sounds" (first 4 s)'), ('750751_15119557-hq', 'Freesound 750751 "rail cars slam hard and couple" (first 4 s)')]:
    if os.path.exists(r(n + '.wav')): sr, x = load(r(n + '.wav')); items.append((lab, sr, x))
spectro_png(items, os.path.join(OUT, '2_buffer_knocks.png'), fmax=12000, secs=4, title='Buffer knocks: game (top two, 0.4 s each) vs recordings')

# ---------- rain outdoors
section('RAIN (outdoors): spectral balance')
say('game:')
for n in ['rain-hiss', 'rain-drops', 'rain-drips', 'rain-puddles', 'canopy-drum', 'canopy-drops', 'eave-drips']:
    p = g('weather/%s.wav' % n)
    if os.path.exists(p): sr, x = load(p); band_summary(n, sr, x)
say('recordings:')
for n in ['Heavy_rain_in_Glenshaw,_PA', 'Heavy_Rain_in_Summer', 'Rain_on_a_veranda_and_t', 'Night_Chorus_of_Frogs_and_Toads_in_Niger_Delta']:
    p = r(n + '.wav')
    if os.path.exists(p) and 'Chorus' not in n: sr, x = load(p, 120); band_summary(n, sr, x)
items = [('game rain-hiss', *load(g('weather/rain-hiss.wav'))), ('game canopy-drum', *load(g('weather/canopy-drum.wav')))]
for n, lab in [('Heavy_rain_in_Glenshaw,_PA', 'Commons "Heavy rain in Glenshaw, PA"'), ('Rain_on_a_veranda_and_t', 'Commons "Rain on a veranda"')]:
    if os.path.exists(r(n + '.wav')): sr, x = load(r(n + '.wav')); items.append((lab, sr, x))
spectro_png(items, os.path.join(OUT, '3_rain_outdoors.png'), title='Rain outdoors: game (top two) vs recordings')

# ---------- rain on glass / roofs (inside)
section('RAIN heard inside (windscreen, roofs)')
say('game:')
for n in ['cab-glass', 'cab-glass-dense', 'cab-roof', 'coach-roof']:
    sr, x = load(g('weather/%s.wav' % n)); band_summary(n, sr, x)
say('recordings:')
for n in ['339489_772944-hq', '833923_15636277-hq', '658646_12571852-hq', 'Dion-Bouton,_regen_op_het_linnen_autodak_-_SoundCloud_-_Beeld_en_Geluid']:
    p = r(n + '.wav')
    if os.path.exists(p): sr, x = load(p, 120); band_summary(n, sr, x)
items = [('game cab-glass', *load(g('weather/cab-glass.wav'))), ('game coach-roof', *load(g('weather/coach-roof.wav')))]
for n, lab in [('833923_15636277-hq', 'Freesound 833923 "moderate rain on car windscreen"'), ('339489_772944-hq', 'Freesound 339489 "heavy rain in the car"')]:
    if os.path.exists(r(n + '.wav')): sr, x = load(r(n + '.wav')); items.append((lab, sr, x))
spectro_png(items, os.path.join(OUT, '4_rain_inside.png'), title='Rain heard inside: game (top two) vs recordings')

# ---------- wipers
section('WIPERS: stroke rhythm and sound')
say('game:')
for n in ['wiper-swish', 'wiper-motor', 'wiper-squeak-0', 'wiper-park-0', 'wiper-flip-0']:
    p = g('weather/%s.wav' % n)
    if os.path.exists(p): sr, x = load(p); band_summary(n, sr, x); transient_summary(n, sr, x)
say('recordings:')
for n in ['327389_5569519-hq', '668988_14100561-hq', '818302_13610145-hq', '635928_12740013-hq', '171371_3065829-hq']:
    p = r(n + '.wav')
    if os.path.exists(p): sr, x = load(p, 60); band_summary(n, sr, x); rhythm_summary(n, sr, x, .4, 2.5, 'stroke period')
items = [('game wiper-swish', *load(g('weather/wiper-swish.wav'))), ('game wiper-motor', *load(g('weather/wiper-motor.wav')))]
for n, lab in [('327389_5569519-hq', 'Freesound 327389 "car windscreen wipers"'), ('635928_12740013-hq', 'Freesound 635928 "rhythmic windscreen wipers"')]:
    if os.path.exists(r(n + '.wav')): sr, x = load(r(n + '.wav')); items.append((lab, sr, x))
spectro_png(items, os.path.join(OUT, '5_wipers.png'), secs=8, title='Wipers: game (top two) vs recordings')

# ---------- thunder
section('THUNDER: crack, rumble, length')
def thunder_stats(name, sr, x):
    env = envelope(sr, x, ms=20); pk = int(np.argmax(env)); top = env[pk]
    floor = np.percentile(env, 10)
    rise = pk / sr - (np.where(env[:pk] < top - 20)[0][-1] / sr if (env[:pk] < top - 20).any() else 0)
    after = env[pk:]; b = np.where(after < top - 30)[0]
    decay = b[0] / sr if len(b) else len(after) / sr
    above = np.sum(env > floor + 10) / sr
    b_, cen, roll, flat = ltas(sr, x)
    sub = 10 * np.log10(np.sum(10 ** (b_[:4] / 10)))  # 50-100 Hz share
    say('  %-46s rise %4.2f s  decay to -30 dB %5.1f s  time >10 dB over floor %5.1f s  centroid %5.0f Hz  share 50-100 Hz %5.1f dB  peak/floor %4.1f dB' % (name[:46], rise, decay, above, cen, sub, top - floor))
say('game:')
for p in pick(g('weather/thunder-*.wav')):
    sr, x = load(p); thunder_stats(os.path.basename(p), sr, x)
say('recordings:')
for n in ['Very_close_thunder_cracks', 'Thunder_Small_Rumble-Car-Large_Crack-Rain']:
    p = r(n + '.wav')
    if os.path.exists(p):
        sr, x = load(p)
        thunder_stats(n + ' (whole)', sr, x)
        # each strike: split on the strongest events
        env = envelope(sr, x, ms=20); idx = []; loud = np.percentile(env, 50) + 20
        for i in np.argsort(env)[::-1]:
            if env[i] < loud: break
            if all(abs(i - j) > 8 * sr for j in idx): idx.append(i)
            if len(idx) >= 4: break
        for i in sorted(idx):
            s0 = max(0, i - int(1.5 * sr)); thunder_stats('   strike at %.0f s' % (i / sr), sr, x[s0:s0 + int(14 * sr)])
items = [('game thunder-near-0', *load(g('weather/thunder-near-0.wav'))), ('game thunder-far-0', *load(g('weather/thunder-far-0.wav')))]
if os.path.exists(r('Very_close_thunder_cracks.wav')): sr, x = load(r('Very_close_thunder_cracks.wav')); items.append(('Commons "Very close thunder cracks"', sr, x))
if os.path.exists(r('Thunder_Small_Rumble-Car-Large_Crack-Rain.wav')): sr, x = load(r('Thunder_Small_Rumble-Car-Large_Crack-Rain.wav')); items.append(('Commons "Thunder small rumble, large crack" (first 15 s)', sr, x))
spectro_png(items, os.path.join(OUT, '6_thunder.png'), fmax=4000, secs=15, title='Thunder: game (top two) vs recordings (0-4 kHz)')

# ---------- frogs
section('NIGHT CHORUS (frogs): carriers and call rates')
say('game:')
sr, x = load(g('weather/night-chorus.wav')); pulse_summary('night-chorus', sr, x); band_summary('night-chorus', sr, x)
say('recordings:')
for n in ['Frog_croaking_after_rain,_Kerala', 'Night_Chorus_of_Frogs_and_Toads_in_Niger_Delta']:
    p = r(n + '.wav')
    if os.path.exists(p): sr, x = load(p, 120); pulse_summary(n, sr, x); band_summary(n, sr, x)
items = [('game night-chorus', *load(g('weather/night-chorus.wav')))]
if os.path.exists(r('Frog_croaking_after_rain,_Kerala.wav')): sr, x = load(r('Frog_croaking_after_rain,_Kerala.wav'), 60); items.append(('Commons "Frog croaking after rain, Kerala" (first 10 s)', sr, x))
if os.path.exists(r('Night_Chorus_of_Frogs_and_Toads_in_Niger_Delta.wav')): sr, x = load(r('Night_Chorus_of_Frogs_and_Toads_in_Niger_Delta.wav')); items.append(('Commons "Night chorus of frogs and toads, Niger Delta"', sr, x))
spectro_png(items, os.path.join(OUT, '7_night_chorus.png'), fmax=8000, title='Night chorus: game (top) vs recordings')
LOG.close()
