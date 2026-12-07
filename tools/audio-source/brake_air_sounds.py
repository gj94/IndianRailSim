"""Synthesised air-brake and brake-block sounds (deterministic seeds).

  brake-release.wav  distributor/release valve exhausting brake-cylinder air:
                     a sharp 'pssh' onset, then a long falling hiss (2.6 s)
  brake-apply.wav    shorter hiss as the brake pipe vents to apply (1.1 s)
  brake-grind.wav    cast-iron block on tread at walking pace: stick-slip
                     groan and squeak with grit (loop, 3 s)

Authored approximations of the physical cues, not recordings.
Usage: py tools/audio-source/brake_air_sounds.py assets/sounds/stopping
"""
import math, random, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from pass_by_sounds import RATE, band, write, OnePole


def hiss(seconds, seed, attack, body_tau, bright=(1800, 9000), whump=0.0):
    rng = random.Random(seed)
    n = int(seconds * RATE)
    high = band([rng.uniform(-1, 1) for _ in range(n)], *bright)
    mid = band([rng.uniform(-1, 1) for _ in range(n)], 500, 2400)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / attack) * math.exp(-t / body_tau)
        # Pressure falls, so the jet loses its top end as it empties.
        tilt = math.exp(-t / (body_tau * 1.4))
        thump = whump * math.sin(2 * math.pi * 55 * t) * math.exp(-t / .05) * min(1, t / .003)
        out.append(env * (high[i] * (1.6 * tilt + .3) + mid[i] * .9) + thump)
    fade = int(.15 * RATE)
    for i in range(fade):
        out[n - fade + i] *= 1 - i / fade
    return out


def grind(seed=31, seconds=3.0):
    rng = random.Random(seed)
    n = int(seconds * RATE)
    grit = band([rng.uniform(-1, 1) for _ in range(n)], 700, 5000)
    out = []
    phase = 0.0; squeak_phase = 0.0
    slip = OnePole(6)
    for i in range(n):
        t = i / RATE
        # Stick-slip pulse train (~22 Hz groan) whose rate drifts loop-periodically.
        rate = 22 + 5 * math.sin(2 * math.pi * t / seconds)
        phase += rate / RATE
        stick = 1.0 if (phase % 1.0) < .18 else .25
        level = slip.low(stick)
        squeak_phase += 2 * math.pi * (2350 + 140 * math.sin(2 * math.pi * 2 * t / seconds)) / RATE
        squeak = math.sin(squeak_phase) * (.5 + .5 * math.sin(2 * math.pi * 3 * t / seconds + 1)) ** 3
        groan = math.sin(2 * math.pi * 180 * t + math.sin(2 * math.pi * rate * t)) * .25
        out.append(grit[i] * 1.2 * level + squeak * .22 * level + groan * level)
    fade = int(.25 * RATE)
    for i in range(fade):
        w = i / fade
        out[i] = out[i] * w + out[n - fade + i] * (1 - w)
    return out[:n - fade]


if __name__ == '__main__':
    target = Path(sys.argv[1] if len(sys.argv) > 1 else '.')
    target.mkdir(parents=True, exist_ok=True)
    write(target / 'brake-release.wav', hiss(2.6, 41, .012, .9, whump=.35))
    write(target / 'brake-apply.wav', hiss(1.1, 43, .04, .35, bright=(1400, 7000)))
    write(target / 'brake-grind.wav', grind())
    print('wrote', sorted(p.name for p in target.glob('brake-*.wav')))
