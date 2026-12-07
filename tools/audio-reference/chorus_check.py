"""Night chorus check: carrier, call rate, band balance, gaps in the croak band, and a spectrogram of
the game file over the Kerala recording. usage: chorus_check.py <night-chorus.wav> <kerala.wav> <out.png>"""
import sys, os
sys.path.insert(0, os.environ.get('KERALA_ROUTE_PYTHON', os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '.local', 'kerala-route', 'python')))
import numpy as np
from scipy.io import wavfile
from scipy import signal
from PIL import Image, ImageDraw, ImageFont
sys.stdout.reconfigure(encoding='utf-8')
def load(p, max_s=None):
    sr, x = wavfile.read(p); x = x.astype(np.float64) / 32768.0
    if x.ndim > 1: x = x.mean(axis=1)
    return sr, (x[:int(max_s * sr)] if max_s else x)
def summary(name, sr, x):
    f, p = signal.welch(x, sr, nperseg=8192); sel = (f > 300) & (f < 8000)
    car = f[sel][np.argmax(p[sel])]
    b, a = signal.butter(4, [max(200, car * .7) / (sr / 2), min(sr / 2 - 1, car * 1.4) / (sr / 2)], 'band'); y = signal.filtfilt(b, a, x)
    env = np.abs(signal.hilbert(y)); env = signal.decimate(env, 48); esr = sr / 48
    fe, pe = signal.welch(env - env.mean(), esr, nperseg=min(4096, len(env))); s2 = (fe > 1) & (fe < 60); rate = fe[s2][np.argmax(pe[s2])]
    n = int(sr * .02); e = 20 * np.log10(np.sqrt(np.convolve(y * y, np.ones(n) / n, 'same')) + 1e-9)[::n]
    gaps = np.mean(e < np.percentile(e, 95) - 12)
    P = lambda lo, hi: p[(f >= lo) & (f < hi)].sum()
    tot = P(50, 12800)
    db = lambda v: 10 * np.log10(v / tot + 1e-12)
    print('%-34s carrier %.2f kHz  call rate %.1f Hz  frames >12 dB under the loud calls %3.0f %%  energy 50-200 %5.1f  200-1600 %5.1f  1.6-12.8k %5.1f dB  2.5-3.2k %5.1f dB' % (name[:34], car / 1000, rate, 100 * gaps, db(P(50, 200)), db(P(200, 1600)), db(P(1600, 12800)), db(P(2500, 3200))))
items = []
for p in sys.argv[1:3]:
    sr, x = load(p, 60); summary(os.path.basename(p), sr, x); items.append((os.path.basename(p), sr, x))
W, H = 1100, 230
img = Image.new('RGB', (W, H * len(items) + 10), 'white'); d = ImageDraw.Draw(img)
try: font = ImageFont.truetype('arial.ttf', 15)
except Exception: font = ImageFont.load_default()
for k, (lab, sr, x) in enumerate(items):
    x = x[:int(10 * sr)]; f, t, S = signal.spectrogram(x, sr, nperseg=2048, noverlap=1536)
    S = 10 * np.log10(S + 1e-20)[f <= 8000]; top = np.percentile(S, 99.5); S = np.clip((S - (top - 70)) / 70, 0, 1)
    img.paste(Image.fromarray((255 * (1 - S[::-1])).astype(np.uint8)).resize((W - 20, H - 40)).convert('RGB'), (10, 10 + k * H + 22))
    d.text((10, 10 + k * H + 3), lab + '  (0-10 s, 0-8 kHz)', fill='black', font=font)
img.save(sys.argv[3])
