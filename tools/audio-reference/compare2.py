"""Second pass: drop rates and high-passed balance for rain inside and wipers; ring level of knocks; stereo check."""
import sys, os
sys.path.insert(0, os.environ.get('KERALA_ROUTE_PYTHON', os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '.local', 'kerala-route', 'python')))
import numpy as np
from scipy.io import wavfile
from scipy import signal
GAME, REFS, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
LOG = open(os.path.join(OUT, 'report2.txt'), 'w', encoding='utf-8')
def say(*a):
    s = ' '.join(str(v) for v in a); print(s); LOG.write(s + '\n')
def load(p, chan=None, max_s=None):
    sr, x = wavfile.read(p); x = x.astype(np.float64) / 32768.0
    if x.ndim > 1: x = x[:, chan] if chan is not None else x.mean(axis=1)
    if max_s: x = x[:int(max_s * sr)]
    return sr, x
def hp(sr, x, fc=300):
    b, a = signal.butter(4, fc / (sr / 2), 'high'); return signal.filtfilt(b, a, x)
def bal(name, sr, x):
    x = hp(sr, x)
    f, p = signal.welch(x, sr, nperseg=8192)
    sel = (f > 300) & (f < 12000); f = f[sel]; p = p[sel]
    cen = (f * p).sum() / p.sum(); c = np.cumsum(p) / p.sum(); roll = f[np.searchsorted(c, .85)]
    e = lambda lo, hi: 10 * np.log10(p[(f >= lo) & (f < hi)].sum() / p.sum() + 1e-12)
    say('  %-44s (above 300 Hz) centroid %5.0f Hz  85%% rolloff %5.0f Hz  300-1k %5.1f  1-4k %5.1f  4-12k %5.1f dB' % (name[:44], cen, roll, e(300, 1000), e(1000, 4000), e(4000, 12000)))
def drops(name, sr, x):
    """Impacts per second: peaks of the 1-8 kHz envelope standing 8 dB over its local median."""
    b, a = signal.butter(4, [1000 / (sr / 2), 8000 / (sr / 2)], 'band'); y = signal.filtfilt(b, a, x)
    n = int(sr * .002); env = 20 * np.log10(np.sqrt(np.convolve(y * y, np.ones(n) / n, 'same')) + 1e-9)
    env = env[::n]; base = signal.medfilt(env, 151)
    pk, props = signal.find_peaks(env - base, height=8, distance=5)
    dur = len(x) / sr
    say('  %-44s impacts %5.1f /s  (median height %4.1f dB over the bed)' % (name[:44], len(pk) / dur, np.median(props['peak_heights']) if len(pk) else 0))

say('RAIN HEARD INSIDE, above 300 Hz (car recordings carry engine and road rumble below that)')
for n in ['cab-glass', 'cab-glass-dense', 'cab-roof', 'coach-roof']:
    sr, x = load(os.path.join(GAME, 'weather', n + '.wav')); bal('game ' + n, sr, x); drops('game ' + n, sr, x)
for n, lab in [('833923_15636277-hq', 'rec moderate rain on car windscreen'), ('339489_772944-hq', 'rec heavy rain in the car'), ('658646_12571852-hq', 'rec rain in car'), ('Dion-Bouton,_regen_op_het_linnen_autodak_-_SoundCloud_-_Beeld_en_Geluid', 'rec rain on a canvas car roof')]:
    p = os.path.join(REFS, n + '.wav')
    if os.path.exists(p): sr, x = load(p, max_s=120); bal(lab, sr, x); drops(lab, sr, x)
say('')
say('STEREO CHECK: cab-glass left channel alone vs the mono sum (a comb in the sum means the channels carry the same drop at a delay)')
sr, l = load(os.path.join(GAME, 'weather', 'cab-glass.wav'), chan=0); sr, rr = load(os.path.join(GAME, 'weather', 'cab-glass.wav'), chan=1)
c = signal.correlate(l[:sr * 3], rr[:sr * 3], 'full'); lag = np.argmax(np.abs(c)) - (sr * 3 - 1)
say('  inter-channel correlation peak %.2f at lag %d samples (%.2f ms)' % (np.max(np.abs(c)) / np.sqrt(np.sum(l[:sr*3] ** 2) * np.sum(rr[:sr*3] ** 2)), lag, lag / sr * 1000))
say('')
say('WIPERS above 300 Hz')
for n in ['wiper-swish', 'wiper-motor', 'wiper-squeak-0', 'wiper-flip-0']:
    sr, x = load(os.path.join(GAME, 'weather', n + '.wav')); bal('game ' + n, sr, x)
for n in ['327389_5569519-hq', '668988_14100561-hq', '818302_13610145-hq', '635928_12740013-hq', '171371_3065829-hq']:
    p = os.path.join(REFS, n + '.wav'); sr, x = load(p, max_s=60); bal('rec ' + n, sr, x)
say('')
say('KNOCK RING: strongest narrow line 100-300 ms after the hit, relative to the hit spectrum peak')
def ring(name, sr, x):
    i = int(np.argmax(np.abs(x)))
    hit = x[max(0, i - 256): i + 2048]; tail = x[i + int(.1 * sr): i + int(.3 * sr)]
    if len(tail) < 2048: say('  %-44s too short' % name); return
    fh, ph = signal.welch(hit, sr, nperseg=min(2048, len(hit))); ft, pt = signal.welch(tail, sr, nperseg=2048)
    hit_db = 10 * np.log10(ph.max() + 1e-20); tdb = 10 * np.log10(pt + 1e-20)
    k = np.argmax(tdb[(ft > 200) & (ft < 8000)]); fk = ft[(ft > 200) & (ft < 8000)][k]
    say('  %-44s strongest tail line %5.0f Hz at %5.1f dB under the hit' % (name[:44], fk, hit_db - tdb[(ft > 200) & (ft < 8000)][k]))
for n in ['clank-buffer-%d' % i for i in range(6)] + ['clank-buffer-dull-%d' % i for i in range(3)] + ['clank-0', 'clank-1']:
    p = os.path.join(GAME, 'stopping', n + '.wav')
    if os.path.exists(p): sr, x = load(p); ring(n + (' (old BBC, removed)' if 'buffer' not in n else ''), sr, x)
for n, lab in [('198605_2214556-hq', 'rec train car coupling (first hit)'), ('750751_15119557-hq', 'rec rail cars slam and couple')]:
    sr, x = load(os.path.join(REFS, n + '.wav')); ring(lab, sr, x)
LOG.close()
