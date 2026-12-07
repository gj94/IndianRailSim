"""Synthesised pass-by sounds for meeting and overtaking trains.

Writes mono 48 kHz 16-bit WAVs (deterministic seeds) to the folder given:
  pass-pulse.wav  nose pressure wave: low thump plus a broadband blast (0.7 s)
  pass-suck.wav   tail suction as the last vehicle clears (0.6 s)
  rail-hiss.wav   high 'singing' of the rails ahead of a fast train (loop, 3 s)

These are authored approximations of the physical cues (bow pressure pulse,
wake suction, rail-borne high-frequency noise), not recordings or measurements.
Usage: py tools/audio-source/pass_by_sounds.py assets/sounds/journey
"""
import math, random, struct, sys, wave
from pathlib import Path

RATE = 48000


def write(path, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.89 / peak
    with wave.open(str(path), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, s * scale)) * 32767)) for s in samples))


class OnePole:
    def __init__(self, cutoff):
        self.a = math.exp(-2 * math.pi * cutoff / RATE); self.y = 0.0
    def low(self, x):
        self.y = (1 - self.a) * x + self.a * self.y
        return self.y


def band(noise, low_hz, high_hz):
    lp1, lp2, hp = OnePole(high_hz), OnePole(high_hz), OnePole(low_hz)
    out = []
    for x in noise:
        y = lp2.low(lp1.low(x))
        out.append(y - hp.low(y))
    return out


def pulse(seed=7):
    rng = random.Random(seed)
    n = int(.7 * RATE)
    noise = band([rng.uniform(-1, 1) for _ in range(n)], 160, 2200)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        # Pressure thump: a short low-frequency push that falls in pitch.
        f = 30 + 26 * math.exp(-t / .09)
        phase += 2 * math.pi * f / RATE
        attack = min(1.0, t / .006)
        thump = math.sin(phase) * attack * math.exp(-t / .11)
        # Body/window flex thud.
        flex = math.sin(2 * math.pi * 118 * t) * min(1.0, t / .004) * math.exp(-t / .045) * .35
        # Broadband blast of displaced air.
        blast = noise[i] * min(1.0, t / .012) * math.exp(-t / .14) * 2.2
        out.append(thump + flex + blast)
    return out


def suck(seed=11):
    rng = random.Random(seed)
    n = int(.6 * RATE)
    noise = band([rng.uniform(-1, 1) for _ in range(n)], 120, 1400)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        swell = (t / .08) ** 2 if t < .08 else math.exp(-(t - .08) / .16)
        phase += 2 * math.pi * 24 / RATE
        dip = -math.sin(phase) * swell * .6
        out.append(dip + noise[i] * swell * 1.8)
    return out


def hiss(seed=23, seconds=3.0):
    rng = random.Random(seed)
    n = int(seconds * RATE)
    noise = band([rng.uniform(-1, 1) for _ in range(n)], 2600, 9000)
    out = []
    for i in range(n):
        t = i / RATE
        # Faint 'singing' partials with slow, loop-periodic shimmer.
        sing = (math.sin(2 * math.pi * 1240 * t) * (.5 + .5 * math.sin(2 * math.pi * t / seconds * 2))
                + math.sin(2 * math.pi * 2710 * t) * (.5 + .5 * math.sin(2 * math.pi * t / seconds * 3 + 1))) * .05
        out.append(noise[i] * 3.0 + sing)
    # Crossfade the ends so the loop is seamless.
    fade = int(.25 * RATE)
    for i in range(fade):
        w = i / fade
        out[i] = out[i] * w + out[n - fade + i] * (1 - w)
    return out[:n - fade]


if __name__ == '__main__':
    target = Path(sys.argv[1] if len(sys.argv) > 1 else '.')
    target.mkdir(parents=True, exist_ok=True)
    write(target / 'pass-pulse.wav', pulse())
    write(target / 'pass-suck.wav', suck())
    write(target / 'rail-hiss.wav', hiss())
    print('wrote', [p.name for p in sorted(target.glob('*.wav'))])
