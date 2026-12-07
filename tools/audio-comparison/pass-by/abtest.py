import numpy as np, wave
def load(p):
    with wave.open(p) as w:
        r, c, n = w.getframerate(), w.getnchannels(), w.getnframes()
        x = np.frombuffer(w.readframes(n), '<i2').astype(np.float64).reshape(-1, c) / 32768
    return x, r
def to48(x, r):
    if r == 48000: return x
    t = np.arange(int(len(x) * 48000 / r)) * r / 48000
    return np.stack([np.interp(t, np.arange(len(x)), x[:, k]) for k in range(x.shape[1])], 1)
parts = []
for f, start, end in [('clip.wav', .8, 3.9), ('lock-before-eng.wav', .9, 4.0), ('lock-body3.wav', .9, 4.0)]:
    x, r = load(f); x = to48(x, r)[int(start * 48000):int(end * 48000)]
    x = x * (10 ** (-20 / 20) / np.sqrt(np.mean(x ** 2)))      # same average loudness, -20 dBFS
    x = x * min(1, .98 / np.abs(x).max())
    fade = np.minimum(1, np.minimum(np.arange(len(x)), np.arange(len(x))[::-1]) / 960)[:, None]
    parts += [x * fade, np.zeros((48000, 2))]
y = np.concatenate(parts)
with wave.open('ab-recording-old-new.wav', 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes((y * 32767).astype('<i2').tobytes())
print('ab-recording-old-new.wav', round(len(y) / 48000, 1), 's')
