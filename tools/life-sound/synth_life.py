"""Synthesises the sounds of the inhabited world (docs/life-sound.md): crows, a koel, dogs,
sparrows, pigeons, the level-crossing bell, road horns and idling engines, a bicycle bell,
the platform trolley, tea glasses, the guard's whistle, a ceiling fan, tube lights, a phone,
a baby, snoring, a cough, a pressure cooker, a temple bell and a church bell, and a neutral
loudspeaker melody. No recordings, no downloads: numpy and scipy only, seeded.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/life-sound/synth_life.py [name ...]

Writes 32 kHz mono WAVs to .local/life/soundlife/wav/; tools/life-sound/build_life_bank.py
levels and encodes them into assets/sounds/life/.
"""
import os, sys
import numpy as np
from scipy import signal
import soundfile as sf

SR = 32000
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, ".local", "life", "soundlife", "wav")


def t_of(seconds):
    return np.arange(int(seconds * SR)) / SR


def bp(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, min(hi, SR * .49)], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lp(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, btype="low", fs=SR, output="sos"), x)


def hp(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, btype="high", fs=SR, output="sos"), x)


def reson(x, hz, q):
    b, a = signal.iirpeak(hz, q, fs=SR)
    return signal.lfilter(b, a, x)


def formants(x, spec):
    """Parallel resonators: [(hz, q, gain)]."""
    return sum(g * reson(x, f, q) for f, q, g in spec)


def env(n, attack, release, hold=None):
    e = np.ones(n)
    a = max(1, int(attack * SR)); r = max(1, int(release * SR))
    e[:a] = np.linspace(0, 1, a) ** 1.5
    e[-r:] *= np.linspace(1, 0, r) ** 1.5
    return e


def phase_of(freq):
    return 2 * np.pi * np.cumsum(freq) / SR


def harmonics(freq, weights):
    ph = phase_of(freq)
    out = np.zeros(len(freq))
    for k, w in enumerate(weights, 1):
        ok = freq * k < SR * .45
        out += w * np.sin(k * ph) * ok
    return out


def pulses(freq, width=.12):
    """A glottal-like pulse train: bright, for voices and reeds."""
    ph = (np.cumsum(freq) / SR) % 1.0
    return np.where(ph < width, np.sin(np.pi * ph / width) ** 2, 0.0) - width * .5


def place(buf, x, at, gain=1.0):
    i = int(at * SR)
    if i >= len(buf): return
    n = min(len(x), len(buf) - i)
    buf[i:i + n] += gain * x[:n]


def echoes(x, rng, tail=.6, amount=.25, bright=2500):
    """A few outdoor reflections (walls, trees): the thing is somewhere, not in the head."""
    out = np.concatenate([x, np.zeros(int(tail * SR))])
    wet = lp(x, bright)
    for k in range(7):
        place(out, wet, rng.uniform(.03, tail * .8), amount * rng.uniform(.3, 1.0) * (.75 ** k))
    return out


def loopable(x, fade=.25):
    """Crossfades the tail into the head so the file loops without a seam."""
    n = int(fade * SR)
    head = x[:n]; body = x[n:-n]; tail = x[-n:]
    w = np.linspace(0, 1, n)
    mixed = tail * np.sqrt(1 - w) + head * np.sqrt(w)
    return np.concatenate([mixed, body])


# ---------------------------------------------------------------- birds and animals

def crow_caw(rng, f0=None, dur=None):
    """House crow: a harsh 'kaa', a harmonic stack on 480-650 Hz, strongest 1-2.5 kHz, rough
    (period doubling), arching up a little then falling."""
    f0 = f0 or rng.uniform(480, 640); dur = dur or rng.uniform(.24, .40)
    n = int(dur * SR); x = np.linspace(0, 1, n)
    contour = f0 * (1 + .10 * np.sin(np.pi * np.minimum(x * 1.6, 1)) - .14 * x ** 2)
    contour *= 1 + .012 * lp(rng.standard_normal(n), 60) * 8
    src = pulses(contour, .18)
    rough = 1 + .55 * np.sin(phase_of(contour * .5) + .7) + .4 * lp(rng.standard_normal(n), 400) * 6
    src = src * rough + .4 * bp(rng.standard_normal(n), 900, 4500) * (.6 + .4 * np.abs(src) / (np.abs(src).max() + 1e-9))
    y = formants(src, [(1250 * rng.uniform(.93, 1.07), 5, 1.0), (1900 * rng.uniform(.95, 1.05), 6, .8), (2900, 7, .45), (4200, 6, .15)])
    return hp(y, 500) * env(n, .018, .09)


def crows(rng, count=3, far=False):
    out = np.zeros(int((count * .62 + 1.2) * SR)); at = .05
    f0 = rng.uniform(500, 620)
    for k in range(count):
        place(out, crow_caw(rng, f0 * rng.uniform(.96, 1.04)), at, rng.uniform(.75, 1.0))
        at += rng.uniform(.42, .62)
    return echoes(out, rng, .5, .22 if not far else .4)[: int((at + .9) * SR)]


def koel(rng):
    """Asian koel (male): 'ku-oo, ku-oo', a clear whistle sliding up from about 700 Hz to
    1.1-1.4 kHz, each call a little higher and louder than the last."""
    calls = rng.integers(5, 8)
    out = np.zeros(int((calls * .78 + 1.5) * SR)); at = .05
    for k in range(calls):
        rise = 1 + .055 * k
        n1 = int(.11 * SR); n2 = int(rng.uniform(.30, .36) * SR)
        f = np.concatenate([np.full(n1, 760 * rise), 760 * rise + (1180 * rise - 760 * rise) * np.minimum(np.linspace(0, 1.6, n2), 1) ** .7])
        f *= 1 + .004 * np.sin(2 * np.pi * 6 * np.arange(len(f)) / SR)
        tone = harmonics(f, [1, .16, .05])
        e = np.concatenate([env(n1, .015, .03) * .55, env(n2, .03, .10)])
        place(out, tone * e, at, .45 + .55 * (k + 1) / calls)
        at += rng.uniform(.66, .8) - .012 * k
    return echoes(out, rng, .7, .3, 2200)[: int((at + 1.0) * SR)]


def bark(rng, f0=None, dur=None):
    f0 = f0 or rng.uniform(330, 470); dur = dur or rng.uniform(.13, .2)
    n = int(dur * SR); x = np.linspace(0, 1, n)
    contour = f0 * (1.12 - .5 * x) * (1 + .02 * lp(rng.standard_normal(n), 80) * 6)
    src = pulses(contour, .22) * (1 + .4 * np.sin(phase_of(contour * .5)))
    src = src + .5 * bp(rng.standard_normal(n), 400, 5000) * (1 - x) ** .5
    y = formants(src, [(620 * rng.uniform(.9, 1.1), 4, 1.0), (1250 * rng.uniform(.9, 1.1), 5, .9), (2400, 6, .45), (3600, 6, .15)])
    return hp(y, 250) * env(n, .008, .07)


def dog(rng, far=False):
    """A street dog: two or three barks, a gap, some more."""
    out = np.zeros(int(6.0 * SR)); at = .05
    f0 = rng.uniform(340, 460)
    for group in range(rng.integers(2, 4)):
        for k in range(rng.integers(1, 4)):
            place(out, bark(rng, f0 * rng.uniform(.95, 1.06)), at, rng.uniform(.7, 1.0))
            at += rng.uniform(.26, .40)
        at += rng.uniform(.5, 1.1)
        if at > 4.6: break
    return echoes(out, rng, .6, .45 if far else .25, 1800 if far else 2600)[: int((at + .6) * SR)]


def sparrows(rng, seconds=4.0):
    """House sparrows and mynas under a shed's roof: short chirps, chips and a few rolls."""
    out = np.zeros(int(seconds * SR))
    for k in range(int(seconds * rng.uniform(4, 7))):
        d = rng.uniform(.035, .09); n = int(d * SR); x = np.linspace(0, 1, n)
        base = rng.uniform(3000, 5200)
        f = base * (1 + rng.uniform(-.25, .35) * x + .12 * np.sin(2 * np.pi * rng.uniform(1, 3) * x))
        chirp = harmonics(f, [1, .25, .08]) * env(n, .006, .02)
        at = rng.uniform(0, seconds - .2)
        for rep in range(rng.choice([1, 1, 2, 3])):
            place(out, chirp, at + rep * rng.uniform(.09, .13), rng.uniform(.3, 1.0))
    # A myna's fuller notes, lower.
    for k in range(rng.integers(2, 5)):
        d = rng.uniform(.12, .22); n = int(d * SR); x = np.linspace(0, 1, n)
        f = rng.uniform(1700, 2600) * (1 + .18 * np.sin(2 * np.pi * rng.uniform(.5, 1.5) * x))
        note = harmonics(f, [1, .5, .3, .12]) * (1 + .3 * np.sin(2 * np.pi * 40 * x * d)) * env(n, .01, .05)
        place(out, note, rng.uniform(0, seconds - .4), rng.uniform(.5, .9))
    return loopable(echoes(out, rng, .3, .2, 5000)[: len(out)], .2)


def pigeons(rng):
    """Rock pigeons in the shed's trusses: a low 'gu-gu-grooo'."""
    out = np.zeros(int(5.0 * SR)); at = .1
    for k in range(rng.integers(2, 4)):
        for part, (d, f0) in enumerate([(.16, 430), (.16, 450), (.55, 400)]):
            n = int(d * SR); x = np.linspace(0, 1, n)
            f = f0 * rng.uniform(.97, 1.03) * (1 + .06 * np.sin(np.pi * x))
            y = harmonics(f, [1, .35, .1]) * (1 + .5 * np.sin(2 * np.pi * 28 * x * d)) * env(n, .03, .08)
            place(out, y, at, .7 if part < 2 else 1.0)
            at += d + .05
        at += rng.uniform(.5, .9)
    return lp(out, 1500)[: int((at + .3) * SR)]


def rooster(rng):
    """A cock crowing at first light: three short rising notes and a long one that climbs,
    holds and falls away hoarse."""
    base = rng.uniform(520, 600)
    notes = [(.13, 1.0, 1.15, .05), (.11, 1.1, 1.25, .04), (.2, 1.25, 1.5, .03), (rng.uniform(.85, 1.1), 1.5, .85, 0)]
    out = np.zeros(int(2.6 * SR)); at = .03
    for k, (d, a, b, gap) in enumerate(notes):
        n = int(d * SR); x = np.linspace(0, 1, n)
        if k < 3: f = base * (a + (b - a) * x)
        else: f = base * (a + .22 * np.sin(np.pi * np.minimum(x * 2.2, 1) * .5) - (a + .22 - b) * np.maximum(0, (x - .45) / .55) ** 1.4)
        f = f * (1 + .01 * lp(rng.standard_normal(n), 50) * 6)
        src = pulses(f, .16)
        hoarse = 1 + .5 * np.sin(phase_of(f * .5)) * (x > .6 if k == 3 else 0)
        src = src * hoarse + .1 * bp(rng.standard_normal(n), 1500, 6000) * (x if k == 3 else .3)
        y = formants(src, [(1250, 5, 1.0), (2300, 6, .8), (3400, 6, .5), (4600, 6, .2)])
        place(out, hp(y, 400) * env(n, .015, .05 if k < 3 else .25), at, .7 if k < 3 else 1.0)
        at += d + gap
    return echoes(out, rng, .5, .28, 2800)[: int((at + .6) * SR)]


def cow(rng):
    """A cow lowing: 'mmm-ooo-uh', a low nasal note that opens, rises a little and sags."""
    d = rng.uniform(1.5, 2.1); n = int(d * SR); x = np.linspace(0, 1, n)
    f0 = rng.uniform(115, 150)
    f = f0 * (.9 + .35 * np.sin(np.pi * x ** .7) ** 1.5) * (1 + .012 * lp(rng.standard_normal(n), 30) * 6)
    src = pulses(f, .22) + .05 * rng.standard_normal(n)
    opened = np.clip((x - .12) / .2, 0, 1)
    closed = formants(src, [(260, 3, 1.0), (1000, 4, .1)])
    wide = formants(src, [(380, 3, 1.0), (850, 4, .8), (2200, 5, .3), (3000, 5, .12)])
    y = closed * (1 - opened) + wide * opened
    return echoes(y * env(n, .12, .35), rng, .6, .25, 1500)


def goat(rng):
    """A goat bleating: 'meh-eh-eh', a nasal note shaking nine or ten times a second."""
    out = np.zeros(int(3.0 * SR)); at = .03
    for k in range(rng.integers(1, 3)):
        d = rng.uniform(.6, 1.0); n = int(d * SR); x = np.linspace(0, 1, n)
        rate = rng.uniform(9, 11)
        shake = np.sin(2 * np.pi * rate * x * d)
        f = rng.uniform(380, 480) * (1.05 - .15 * x) * (1 + .07 * shake)
        src = pulses(f, .2) * (1 + .45 * shake) + .08 * bp(rng.standard_normal(n), 1000, 5000)
        y = formants(src, [(950, 4, 1.0), (1750, 5, .8), (2900, 6, .45)])
        place(out, hp(y, 300) * env(n, .03, .12), at, rng.uniform(.7, 1.0))
        at += d + rng.uniform(.5, .9)
    return echoes(out, rng, .4, .2, 2500)[: int((at) * SR)]


def kite(rng):
    """A black kite wheeling over a town: a shrill whistle that breaks into a falling,
    quavering whinny."""
    out = np.zeros(int(2.4 * SR))
    n = int(rng.uniform(.4, .6) * SR); x = np.linspace(0, 1, n)
    f = rng.uniform(3300, 3700) * (1 - .06 * x)
    place(out, harmonics(f, [1, .2, .06]) * env(n, .05, .05), .03, .8)
    at = .03 + n / SR + .02
    base = f[-1]
    for k in range(rng.integers(9, 14)):
        m = int(rng.uniform(.045, .06) * SR); xx = np.linspace(0, 1, m)
        fk = base * (1 - .022 * k) * (1.04 - .1 * xx)
        place(out, harmonics(fk, [1, .25, .08]) * env(m, .008, .02), at, .9 * (.97 ** k))
        at += rng.uniform(.062, .075)
    return echoes(out, rng, .5, .25, 5000)[: int((at + .6) * SR)]


def songbird(rng, kind):
    """The small birds of a Kerala morning, a phrase each. robin: the oriental magpie-robin's
    clear whistled phrase, five to eight notes sliding between 2.2 and 4.6 kHz. bulbul: a
    red-whiskered bulbul's quick, lively three or four notes. tailor: a tailorbird's loud
    'towit-towit-towit', the same two-note chip again and again."""
    out = np.zeros(int(3.2 * SR)); at = .03
    def note(f0, f1, d, bend=0.0, gain=1.0, rich=.12):
        n = int(d * SR); x = np.linspace(0, 1, n)
        f = (f0 + (f1 - f0) * x ** rng.uniform(.6, 1.6)) * (1 + bend * np.sin(np.pi * x)) * (1 + .006 * np.sin(2 * np.pi * rng.uniform(18, 30) * x * d))
        return harmonics(f, [1, rich, rich * .3]) * env(n, min(.012, d * .2), min(.03, d * .4)) * gain
    if kind == "robin":
        for k in range(rng.integers(5, 9)):
            f0 = rng.uniform(2300, 4200); f1 = f0 * rng.choice([.72, .85, 1.0, 1.18, 1.35])
            d = rng.uniform(.08, .22)
            place(out, note(f0, f1, d, rng.uniform(-.05, .08), rng.uniform(.6, 1.0)), at)
            at += d + rng.uniform(.03, .1)
    elif kind == "bulbul":
        for k in range(rng.integers(3, 5)):
            f0 = rng.uniform(1900, 2900); d = rng.uniform(.07, .13)
            place(out, note(f0, f0 * rng.choice([.8, 1.25, 1.4]), d, .06, rng.uniform(.7, 1.0), .3), at)
            at += d + rng.uniform(.02, .06)
    else:
        f0 = rng.uniform(4200, 5000)
        for k in range(rng.integers(7, 12)):
            place(out, note(f0 * .78, f0, .045, 0, .8, .2), at)
            place(out, note(f0, f0 * .9, .05, 0, 1.0, .2), at + .05)
            at += rng.uniform(.16, .19)
    return echoes(out, rng, .35, .2, 5000)[: int((at + .5) * SR)]


def wings(rng):
    """Pigeons going up from the shed's trusses: wingbeats clapping, ten a second, thinning."""
    out = np.zeros(int(2.6 * SR))
    for bird in range(rng.integers(2, 5)):
        at = rng.uniform(0, .5); rate = rng.uniform(9, 12); gain = rng.uniform(.5, 1.0)
        for k in range(rng.integers(8, 16)):
            n = int(rng.uniform(.035, .055) * SR)
            clap = bp(rng.standard_normal(n), 500, 4500) * np.hanning(n) ** 2
            clap += .6 * lp(rng.standard_normal(n), 400) * np.hanning(n)
            place(out, clap, at, gain * (.96 ** k))
            at += 1 / rate * rng.uniform(.92, 1.08)
    last = np.nonzero(np.abs(out) > 1e-4)[0][-1]
    return echoes(out[: last + 200], rng, .3, .2, 3000)


def crickets(rng, seconds=8.0):
    """A dry night by the line: a few field crickets near, each chirping its own three or four
    pulses again and again around 4.5-5 kHz, and the shimmer of many more far off. (The wet
    night's frogs and crickets are the weather's, game/weather_audio.gd.)"""
    n = int(seconds * SR); out = np.zeros(n)
    for c in range(5):
        f = rng.uniform(4300, 5200); pulse_rate = rng.uniform(26, 34); pulses_n = rng.integers(3, 5)
        chirps = max(1, round(seconds * rng.uniform(1.6, 2.6))); period = seconds / chirps
        gain = rng.uniform(.25, 1.0); phase = rng.uniform(0, period)
        for k in range(chirps):
            for q in range(pulses_n):
                m = int(.018 * SR); tt = np.arange(m) / SR
                pulse = np.sin(2 * np.pi * f * tt) * np.hanning(m) ** 1.5
                i = int((phase + k * period + q / pulse_rate) * SR) % n
                idx = (i + np.arange(m)) % n
                out[idx] += gain * pulse * (.6 + .4 * q / pulses_n)
    far = bp(np.tile(rng.standard_normal(n), 3), 3800, 6200, 3)[n: 2 * n]
    t = np.arange(n) / SR
    far *= .5 + .5 * np.sin(2 * np.pi * round(seconds * 31) / seconds * t) ** 2
    return out + .05 * far / (np.abs(far).max() + 1e-9)


def melam(rng, seconds=16.0):
    """Drums from a festival ground far across the fields: a line of chenda (a hard, high
    crack on a stretched skin), a bass side, hand cymbals on the beat; the beat quickening.
    A rhythm only: no tune, no words."""
    n = int(seconds * SR); out = np.zeros(n)
    def stroke(f0, d, crack):
        m = int(d * 8 * SR); tt = np.arange(m) / SR
        tone = np.sin(2 * np.pi * f0 * (1 + .25 * np.exp(-tt * 60)) * tt) * np.exp(-tt / d) + .5 * np.sin(2 * np.pi * f0 * 1.59 * tt) * np.exp(-tt / (d * .6))
        click = hp(rng.standard_normal(m), 1800) * np.exp(-tt / .004) * crack
        return tone + click
    def cymbal():
        m = int(.5 * SR); tt = np.arange(m) / SR
        y = sum(np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) for f in [2900, 3470, 4210, 5380, 6150]) * np.exp(-tt / .09)
        return y + hp(rng.standard_normal(m), 3000) * np.exp(-tt / .03) * 2
    at = .1; beat = .52
    while at < seconds - .6:
        pattern = [(0, 1.0), (.25, .5), (.5, .8), (.625, .45), (.75, .7)]
        for off, g in pattern:
            for drummer in range(4):
                place(out, stroke(rng.uniform(430, 520), .045, 1.0), at + off * beat + rng.uniform(-.012, .012), g * rng.uniform(.5, 1.0))
        place(out, stroke(rng.uniform(95, 110), .11, .2), at, .55)
        place(out, stroke(rng.uniform(95, 110), .11, .2), at + .5 * beat, .35)
        place(out, cymbal(), at, .28); place(out, cymbal(), at + .5 * beat, .2)
        at += beat
        beat = max(.3, beat * .985)
    y = echoes(lp(out, 5000), rng, 1.0, .4, 1500)[:n]
    return y * np.minimum(1, np.minimum(np.arange(n), n - np.arange(n)) / (1.5 * SR))


# ---------------------------------------------------------------- road and crossing

def bell_partials(n, f0, ratios, decays, amps, rng=None):
    t = np.arange(n) / SR
    y = np.zeros(n)
    for r, d, a in zip(ratios, decays, amps):
        y += a * np.sin(2 * np.pi * f0 * r * t + (rng.uniform(0, 6.28) if rng is not None else 0)) * np.exp(-t / d)
    return y


def crossing_bell(rng, seconds=4.0):
    """The gate's electric warning bell: a hammer on a steel gong about nine times a second."""
    out = np.zeros(int(seconds * SR))
    rate = 9.0; n = int(.5 * SR)
    for k in range(int(seconds * rate)):
        hit = bell_partials(n, 1180, [1, 2.32, 3.9, 5.43, 7.1], [.22, .12, .07, .04, .025], [1, .7, .5, .35, .2])
        click = hp(rng.standard_normal(200), 2500) * np.exp(-np.arange(200) / 30)
        hit[:200] += .5 * click
        place(out, hit, k / rate + rng.uniform(-.004, .004), rng.uniform(.85, 1.0))
    # Wrap the ring of the last strokes into the start: a seamless loop.
    tail = np.zeros(len(out))
    for k in range(-4, 0):
        hit = bell_partials(n, 1180, [1, 2.32, 3.9, 5.43, 7.1], [.22, .12, .07, .04, .025], [1, .7, .5, .35, .2])
        i = int((k / rate) * SR)
        seg = hit[-i:] if -i < n else np.zeros(0)
        tail[: len(seg)] += seg * .9
    return out + tail


def horn_tone(n, f0, rng, bright=3000, two=None, buzz=.1):
    """A disc or air horn: a narrow pulse train (the diaphragm slapping), strongest around
    2-4 kHz, two notes a third apart on cars and buses."""
    f = np.full(n, f0) * (1 + .004 * lp(rng.standard_normal(n), 30) * 5)
    start = int(.03 * SR)
    f[:start] *= np.linspace(.86, 1, start)
    y = pulses(f, buzz)
    if two: y = y + .9 * pulses(f * two, buzz)
    y = formants(y, [(bright, 2.2, 1.0), (bright * .45, 2.5, .6), (f0 * 2, 6, .5)]) + .15 * y
    return hp(y, f0 * .8)


def horn(rng, kind):
    spec = {
        "bike": dict(f0=rng.uniform(410, 470), bright=3300, two=None, buzz=.09, beeps=[(.16, .10), (.34, 0)]),
        "bike2": dict(f0=rng.uniform(380, 430), bright=3000, two=None, buzz=.1, beeps=[(.10, .08), (.10, .08), (.28, 0)]),
        "auto": dict(f0=rng.uniform(560, 640), bright=3600, two=None, buzz=.14, beeps=[(.12, .09), (.12, .22), (.20, 0)]),
        "car": dict(f0=rng.uniform(400, 430), bright=2800, two=1.26, buzz=.1, beeps=[(.45, .15), (.25, 0)]),
        "car2": dict(f0=rng.uniform(340, 370), bright=2600, two=1.25, buzz=.11, beeps=[(.9, 0)]),
        "bus": dict(f0=rng.uniform(300, 325), bright=1900, two=1.19, buzz=.16, beeps=[(.55, .2), (1.1, 0)]),
        "lorry": dict(f0=rng.uniform(250, 275), bright=1700, two=1.2, buzz=.18, beeps=[(1.4, 0)]),
    }[kind]
    total = sum(d + g for d, g in spec["beeps"]) + .5
    out = np.zeros(int(total * SR)); at = .02
    for d, gap in spec["beeps"]:
        n = int(d * SR)
        place(out, horn_tone(n, spec["f0"], rng, spec["bright"], spec["two"], spec["buzz"]) * env(n, .012, .035), at)
        at += d + gap
    return echoes(out, rng, .35, .18, 2500)[: int((at + .45) * SR)]


def idle(rng, kind, seconds=5.0):
    """A waiting engine: a motorcycle's single thumping at idle, an autorickshaw's putter, a
    bus's diesel clatter. Firing pulses through an exhaust's resonances."""
    spec = {"bike": (11.0, [(95, 3, 1.0), (190, 3, .7), (420, 2, .35), (1300, 2, .08)], .25),
            "auto": (17.0, [(120, 3, 1.0), (260, 3, .8), (650, 2, .4), (1800, 2, .1)], .30),
            "bus": (27.0, [(70, 3, 1.0), (140, 3, .8), (330, 2, .5), (900, 2, .2), (2200, 2, .08)], .45)}[kind]
    rate, fm, noise = spec
    n = int(seconds * SR)
    # A whole number of firings in the loop.
    fires = round(seconds * rate); rate = fires / seconds
    src = np.zeros(n)
    for k in range(fires):
        i = int((k / rate) * SR + rng.uniform(-.0015, .0015) * SR) % n
        amp = rng.uniform(.75, 1.0) * (1.0 if kind != "bus" else (1.0 if k % 3 == 0 else .8))
        m = int(.012 * SR); seg = np.hanning(m) * amp
        idx = (i + np.arange(m)) % n
        src[idx] += seg
    burst = rng.standard_normal(n) * (lp(np.abs(src), 300) * 3 + .05)
    x = src + noise * burst
    y = formants(np.tile(x, 3), fm)[n: 2 * n]
    y += .04 * bp(np.tile(rng.standard_normal(n), 3), 800, 5000)[n: 2 * n]
    return y


def cycle_bell(rng):
    """A bicycle's thumb bell: 'tring-tring', the striker rattling round the dome."""
    out = np.zeros(int(1.6 * SR)); at = .02
    for ring in range(2):
        for k in range(rng.integers(7, 10)):
            n = int(.5 * SR)
            hit = bell_partials(n, 2150 * rng.uniform(.998, 1.002), [1, 2.63, 4.2, 5.9], [.28, .14, .08, .04], [1, .6, .4, .2])
            place(out, hit, at + k * .028, .5 + .5 * rng.uniform(.6, 1))
        at += .42
    return out[: int((at + .8) * SR)]


# ---------------------------------------------------------------- platform

def trolley(rng, seconds=7.0):
    """A luggage or parcel trolley on iron wheels: the rumble on the platform's paving, the
    click of each joint in the slabs, the frame and its load rattling. It comes and goes."""
    n = int(seconds * SR)
    rumble = bp(rng.standard_normal(n), 60, 420) * (1 + .5 * lp(rng.standard_normal(n), 6) * 3)
    rattle = np.zeros(n)
    modes = [(rng.uniform(600, 3800), rng.uniform(.012, .05)) for _ in range(14)]
    speed = 1.4; slab = .6
    k = 0
    at = rng.uniform(0, slab / speed)
    while at < seconds - .2:
        for wheel in range(2):
            for m in rng.choice(len(modes), 4, replace=False):
                f, d = modes[m]; ln = int(d * 6 * SR); tt = np.arange(ln) / SR
                place(rattle, np.sin(2 * np.pi * f * tt) * np.exp(-tt / d), at + wheel * .31 + rng.uniform(0, .01), rng.uniform(.2, 1.0))
            thump = lp(rng.standard_normal(int(.05 * SR)), 300) * np.exp(-np.arange(int(.05 * SR)) / (SR * .012))
            place(rattle, thump, at + wheel * .31, 2.5)
        at += slab / speed * rng.uniform(.92, 1.08)
    squeak = np.zeros(n)
    for k in range(int(seconds * 1.1)):
        d = rng.uniform(.08, .16); ln = int(d * SR); x = np.linspace(0, 1, ln)
        f = rng.uniform(2300, 3100) * (1 + .08 * np.sin(np.pi * x))
        place(squeak, harmonics(f, [1, .4, .2]) * env(ln, .02, .04), rng.uniform(0, seconds - .3), rng.uniform(.05, .22))
    y = rumble * .9 + rattle * .45 + squeak * .5
    x = np.linspace(0, 1, n)
    return y * np.sin(np.pi * x) ** .7


def glasses(rng, kind):
    """The tea stall: a spoon in a glass, glasses set down on steel, the urn's tap and lid."""
    out = np.zeros(int(2.6 * SR))
    def ting(f, d, bright=1.0):
        n = int(d * 7 * SR)
        return bell_partials(n, f, [1, 2.71, 5.15, 8.2], [d, d * .55, d * .3, d * .18], [1, .6 * bright, .35 * bright, .15 * bright], rng)
    if kind == "stir":
        f = rng.uniform(2300, 2900); at = .02
        for k in range(rng.integers(7, 12)):
            place(out, ting(f * rng.uniform(.985, 1.015), .05), at, rng.uniform(.5, 1.0)); at += rng.uniform(.085, .12)
        place(out, ting(f * 1.02, .09), at + .12, 1.0); place(out, ting(f * 1.02, .09), at + .25, .8)
    elif kind == "set":
        at = .02
        for k in range(rng.integers(3, 6)):
            place(out, ting(rng.uniform(1900, 3400), .035), at, rng.uniform(.5, 1.0))
            thud = lp(rng.standard_normal(int(.04 * SR)), 500) * np.exp(-np.arange(int(.04 * SR)) / (SR * .008))
            place(out, thud, at, 1.2); at += rng.uniform(.18, .5)
    else:  # urn: the steel drum's lid and tap, lower and duller, then tea running into a glass
        at = .02
        for k in range(2):
            n = int(.5 * SR)
            place(out, bell_partials(n, rng.uniform(520, 700), [1, 1.59, 2.14, 2.92, 3.6, 4.7], [.07, .06, .05, .04, .03, .02], [1, .8, .7, .5, .4, .3], rng), at, 1.0)
            at += rng.uniform(.22, .4)
        n = int(1.1 * SR); x = np.linspace(0, 1, n)
        pour = bp(rng.standard_normal(n), 900 + 1400 * x.mean(), 5200) * env(n, .08, .15)
        pour = reson(pour, 1500, 3) * .6 + pour * .4
        gl = harmonics(1200 + 1500 * x ** 1.5, [1, .3]) * .12 * env(n, .1, .1)
        place(out, pour * .5 + gl, at + .1, .7)
        at += 1.3
    last = np.nonzero(np.abs(out) > 1e-4)[0]
    return out[: (last[-1] if len(last) else SR) + int(.05 * SR)]


def whistle(rng, kind):
    """The guard's pea whistle: about 3 kHz, the pea trilling it some 40 times a second."""
    pattern = {"long": [(1.3, 0)], "two": [(.35, .18), (.9, 0)], "short": [(.55, 0)]}[kind]
    total = sum(d + g for d, g in pattern) + .5
    out = np.zeros(int(total * SR)); at = .02
    f0 = rng.uniform(2850, 3150)
    for d, gap in pattern:
        n = int(d * SR); x = np.linspace(0, 1, n)
        trill = 1 + .32 * signal.sawtooth(2 * np.pi * rng.uniform(36, 44) * np.arange(n) / SR + rng.uniform(0, 6), .5)
        f = f0 * (1 + .025 * (trill - 1)) * (1 - .05 * np.exp(-x * 40)) * (1 - .03 * x ** 6)
        tone = harmonics(f, [1, .22, .08]) * trill
        air = bp(rng.standard_normal(n), 2200, 7000) * .22
        place(out, (tone + air) * env(n, .02, .05), at)
        at += d + gap
    return echoes(out, rng, .45, .2, 4000)[: int((at + .5) * SR)]


def tube_hum(rng, seconds=4.0):
    """Fluorescent tubes' chokes: 100 Hz and its harmonics, a faint buzz."""
    n = int(seconds * SR); t = np.arange(n) / SR
    y = np.zeros(n)
    for k, a in zip(range(1, 14), [1, .55, .7, .35, .4, .2, .22, .12, .12, .07, .07, .04, .04]):
        y += a * np.sin(2 * np.pi * 100 * k * t + rng.uniform(0, 6.28))
    buzz = bp(rng.standard_normal(n), 1500, 6000) * (.5 + .5 * np.abs(np.sin(2 * np.pi * 50 * t))) ** 4
    return y + buzz * .5


# ---------------------------------------------------------------- inside the coach

def fan(rng, seconds=6.0):
    """A coach's ceiling fans: the air they push, each blade passing the cage's stays, the
    motor's hum, and a cage that ticks."""
    n = int(seconds * SR); t = np.arange(n) / SR
    turns = round(seconds * 6.5) / seconds          # 390 rpm
    blade = 3 * turns
    air = bp(np.tile(rng.standard_normal(n), 3), 90, 900)[n: 2 * n]
    air *= 1 + .45 * np.sin(2 * np.pi * blade * t) + .2 * np.sin(2 * np.pi * 2 * blade * t + 1)
    hum = .5 * np.sin(2 * np.pi * 100 * t) + .25 * np.sin(2 * np.pi * 200 * t + 1) + .12 * np.sin(2 * np.pi * 300 * t + 2)
    wob = .35 * np.sin(2 * np.pi * turns * t) * np.sin(2 * np.pi * 47 * t)
    tick = np.zeros(n)
    for k in range(int(seconds * turns)):
        ln = int(.02 * SR); tt = np.arange(ln) / SR
        place(tick, np.sin(2 * np.pi * 1900 * tt) * np.exp(-tt / .004), k / turns, .5 * rng.uniform(.6, 1))
    hiss = bp(np.tile(rng.standard_normal(n), 3), 900, 3500)[n: 2 * n] * .12
    return air + .14 * hum + .1 * wob + .25 * tick + hiss


def phone(rng, kind):
    """A phone ringing: an invented marimba figure (no real ringtone), or a plain trill."""
    if kind == "trill":
        out = np.zeros(int(4.2 * SR))
        for ring in range(2):
            n = int(1.0 * SR); t = np.arange(n) / SR
            y = (np.sin(2 * np.pi * 1400 * t) + np.sin(2 * np.pi * 1750 * t)) * (np.sin(2 * np.pi * 21 * t) > 0) * env(n, .01, .02)
            place(out, y, .05 + ring * 2.0)
        return out
    notes = {"a": [0, 4, 7, 12, 7, 4, 9, 5], "b": [7, 4, 0, 4, 7, 11, 12, 12]}[kind]
    base = {"a": 880.0, "b": 698.5}[kind]
    out = np.zeros(int(4.6 * SR)); at = .03
    for rep in range(2):
        for k, st in enumerate(notes):
            n = int(.45 * SR); f = base * 2 ** (st / 12)
            y = bell_partials(n, f, [1, 3.9, 9.2], [.16, .05, .02], [1, .35, .12])
            place(out, y, at, .9); at += .14 if k % 4 != 3 else .28
        at += .55
    return out[: int((at + .2) * SR)]


def baby(rng):
    """A baby crying: breath-length wails on 420-560 Hz, rising then falling, breaking and
    hoarse at the top, a gasp between."""
    out = np.zeros(int(8.0 * SR)); at = .05
    for k in range(rng.integers(4, 7)):
        d = rng.uniform(.7, 1.35); n = int(d * SR); x = np.linspace(0, 1, n)
        f0 = rng.uniform(430, 540)
        f = f0 * (.82 + .34 * np.sin(np.pi * x ** .8)) * (1 + .03 * np.sin(2 * np.pi * rng.uniform(7, 10) * x * d))
        src = pulses(f, .3)
        src = src * (1 + .35 * np.sin(phase_of(f * .5)) * (x > .35) * (x < .8)) + .12 * bp(rng.standard_normal(n), 1500, 6000)
        y = formants(src, [(1050, 4, 1.0), (1800, 5, .5), (3100, 5, .6), (4300, 6, .25)])
        place(out, y * env(n, .08, .2), at, rng.uniform(.6, 1.0))
        at += d
        g = int(rng.uniform(.18, .3) * SR)
        gasp = bp(rng.standard_normal(g), 900, 3800) * env(g, .04, .05) * .035
        place(out, gasp, at); at += g / SR + rng.uniform(.05, .3)
        if at > 6.4: break
    return out[: int((at + .2) * SR)]


def snore(rng, seconds=8.0):
    """Someone asleep on a berth: the soft palate fluttering on the breath in, a sigh out."""
    n = int(seconds * SR); out = np.zeros(n)
    period = seconds / 2
    for k in range(2):
        d = rng.uniform(1.25, 1.5); m = int(d * SR); x = np.linspace(0, 1, m)
        rate = rng.uniform(26, 34) * (1 + .15 * np.sin(np.pi * x))
        flut = pulses(rate, .35)
        src = (flut + .12) * bp(rng.standard_normal(m), 80, 1800)
        y = formants(src, [(190, 2, 1.0), (520, 3, .7), (1250, 3, .25)]) + .6 * lp(flut, 300)
        place(out, y * np.sin(np.pi * x) ** .8, k * period + .2, 1.0)
        e = int(1.3 * SR); xe = np.linspace(0, 1, e)
        sigh = bp(rng.standard_normal(e), 300, 2200) * np.sin(np.pi * xe) ** 1.5
        place(out, sigh, k * period + .25 + d + .25, .16)
    return out


def cough(rng):
    out = np.zeros(int(1.6 * SR)); at = .02
    for k in range(rng.integers(2, 4)):
        d = rng.uniform(.14, .22); n = int(d * SR); x = np.linspace(0, 1, n)
        src = rng.standard_normal(n) * np.exp(-x * 5) + .4 * pulses(np.full(n, rng.uniform(110, 150)) * (1 - .3 * x), .3) * np.exp(-x * 3)
        y = formants(src, [(650, 2, 1.0), (1500, 3, .7), (2800, 3, .35)])
        place(out, y * env(n, .004, .06), at, 1.0 if k == 0 else .7); at += d + rng.uniform(.06, .14)
    return out[: int((at + .15) * SR)]


# ---------------------------------------------------------------- village

def cooker(rng):
    """A pressure cooker's whistle from a kitchen: the weight lifts, a rising hiss and shriek
    for a second or two, sputtering down."""
    d = rng.uniform(2.2, 3.0); n = int(d * SR); x = np.linspace(0, 1, n)
    amp = np.minimum(x * 6, 1) * (1 - np.maximum(0, (x - .75) / .25)) ** 1.2
    sput = 1 - .5 * (x > .7) * (np.sin(2 * np.pi * 14 * x * d) > 0)
    hiss = bp(rng.standard_normal(n), 2500, 9000)
    f = rng.uniform(3300, 3900) * (.9 + .1 * np.minimum(x * 4, 1)) * (1 + .01 * lp(rng.standard_normal(n), 40) * 6)
    tone = harmonics(f, [1, .3]) * (1 + .3 * lp(rng.standard_normal(n), 200) * 4)
    return echoes((hiss * .8 + tone * .45) * amp * sput, rng, .3, .15, 5000)


def temple_bell(rng):
    """A brass hand bell rung steadily and a hanging bell struck now and then: no words, no
    tune."""
    out = np.zeros(int(9.0 * SR)); at = .05
    f = rng.uniform(1650, 1900)
    while at < 7.4:
        n = int(.9 * SR)
        hit = bell_partials(n, f * rng.uniform(.999, 1.001), [1, 2.4, 3.86, 5.3, 6.9], [.35, .22, .12, .07, .04], [1, .7, .5, .3, .15])
        place(out, hit, at, rng.uniform(.55, .9)); at += rng.uniform(.19, .24)
    for k, when in enumerate([.4, 3.3, 6.1]):
        n = int(3.2 * SR)
        big = bell_partials(n, rng.uniform(560, 600), [.5, 1, 1.19, 1.5, 2, 2.51, 3.01], [2.2, 1.6, 1.0, .8, .6, .4, .25], [.5, 1, .55, .35, .6, .3, .2])
        place(out, big, when + rng.uniform(0, .2), 1.3)
    return echoes(out, rng, .8, .3, 3000)[: int(8.6 * SR)]


def church_bell(rng):
    """A church's single bell tolling: hum, prime, tierce, quint, nominal."""
    out = np.zeros(int(12.0 * SR))
    f = rng.uniform(410, 450)
    for k in range(5):
        n = int(5.0 * SR)
        hit = bell_partials(n, f, [.5, 1, 1.2, 1.5, 2, 2.5, 3, 4.1], [4.5, 3.0, 2.0, 1.4, 1.1, .7, .5, .3], [.7, 1, .7, .35, .8, .3, .25, .15])
        clap = hp(rng.standard_normal(600), 1500) * np.exp(-np.arange(600) / 90)
        hit[:600] += .6 * clap
        place(out, hit, .05 + k * 2.05 + rng.uniform(-.03, .03), rng.uniform(.85, 1.0))
    return echoes(out, rng, .9, .25, 2500)[: int(11.5 * SR)]


def loudspeaker_melody(rng, seconds=22.0):
    """A village loudspeaker heard across the fields: an invented, slow pentatonic line on a
    reed-like voice over a drone and a soft two-beat hand drum, through a horn speaker. It
    quotes no song, hymn or prayer and carries no words."""
    scale = [0, 2, 4, 7, 9, 12, 14, 16]
    n = int(seconds * SR); out = np.zeros(n)
    beat = .52; base = 293.7  # D
    at = .2; deg = 3
    while at < seconds - 2.5:
        step = rng.choice([-2, -1, -1, 0, 1, 1, 2]); deg = int(np.clip(deg + step, 0, len(scale) - 1))
        length = beat * rng.choice([1, 1, 2, 2, 3, 4])
        m = int(length * SR); x = np.linspace(0, 1, m)
        f1 = base * 2 ** (scale[deg] / 12)
        # A slide into the note from the last one and a slow shake on long notes (gamaka-like).
        f = f1 * (1 - .06 * np.exp(-x * length * 9) * rng.choice([-1, 1])) * (1 + .012 * np.sin(2 * np.pi * 5.5 * x * length) * np.minimum(x * 3, 1))
        reed = pulses(f, .2)
        y = formants(reed, [(f1 * 2, 4, .8), (1300, 3, 1.0), (2600, 4, .6)]) + .2 * reed
        place(out, y * env(m, .05, .12), at, rng.uniform(.7, 1.0))
        at += length
    t = np.arange(n) / SR
    drone = harmonics(np.full(n, base / 2), [1, .5, .6, .3, .3, .15]) + harmonics(np.full(n, base * .75), [.6, .3, .3, .1])
    drone *= .5 + .1 * np.sin(2 * np.pi * .21 * t)
    drum = np.zeros(n); k = 0
    while k * beat < seconds - 1:
        for off, f0, g in [(0, 110, 1.0), (.5, 220, .5), (.75, 220, .35)]:
            ln = int(.25 * SR); tt = np.arange(ln) / SR
            hit = np.sin(2 * np.pi * f0 * (1 + .5 * np.exp(-tt * 40)) * tt) * np.exp(-tt / .06)
            place(drum, hit, (k + off) * beat, g * rng.uniform(.8, 1.0))
        k += 1
    y = out + .22 * drone + .5 * drum
    # The horn speaker and the distance: no bass, no top, a little overdrive, the fields' echo.
    y = bp(np.tanh(y * 1.6 / (np.abs(y).max() + 1e-9) * 1.4), 380, 3200, 2)
    y = echoes(y, rng, 1.2, .35, 1800)[:n]
    return loopable(y, .8)


def murmur_fallback(rng, seconds=10.0):
    """Used only if the spoken babble is not there: shaped noise with speech's syllable
    rhythm and formants, many voices deep. Not as good as layered speech."""
    n = int(seconds * SR); y = np.zeros(n)
    for v in range(28):
        f0 = rng.uniform(100, 230); t = np.arange(n) / SR
        syll = np.clip(lp(np.tile(rng.standard_normal(n), 2), rng.uniform(2.5, 4.5))[n:] * 14 + .2, 0, 1.6)
        f = f0 * (1 + .12 * lp(np.tile(rng.standard_normal(n), 2), 3)[n:] * 8)
        src = pulses(np.clip(f, 70, 400), .3) + .1 * rng.standard_normal(n)
        fm = [(rng.uniform(350, 800), 4, 1.0), (rng.uniform(1000, 2100), 5, .6), (rng.uniform(2400, 3200), 6, .25)]
        y += formants(src, fm) * syll * rng.uniform(.4, 1.0)
    return loopable(lp(y, 3500), .5)


SOUNDS = {}
def reg(name, fn, seed, *args, **kw):
    SOUNDS[name] = (fn, seed, args, kw)

for i in range(4): reg("crow-%d" % i, crows, 100 + i, count=[2, 3, 4, 3][i], far=i == 3)
for i in range(2): reg("koel-%d" % i, koel, 120 + i)
for i in range(3): reg("dog-%d" % i, dog, 130 + i, far=i == 2)
for i in range(2): reg("sparrows-%d" % i, sparrows, 140 + i)
reg("pigeons-0", pigeons, 150)
reg("wings-0", wings, 152); reg("wings-1", wings, 153)
for i in range(2): reg("kite-%d" % i, kite, 430 + i)
for i, k in enumerate(["robin", "robin", "robin", "bulbul", "bulbul", "tailor"]): reg("song-%d" % i, songbird, 440 + i, k)
for i in range(2): reg("rooster-%d" % i, rooster, 400 + i)
for i in range(2): reg("cow-%d" % i, cow, 410 + i)
for i in range(2): reg("goat-%d" % i, goat, 420 + i)
reg("crickets", crickets, 155)
reg("melam", melam, 157)
reg("crossing-bell", crossing_bell, 160)
for i, k in enumerate(["bike", "bike2", "auto", "car", "car2", "bus", "lorry"]): reg("horn-" + k, horn, 170 + i, k)
for i, k in enumerate(["bike", "auto", "bus"]): reg("idle-" + k, idle, 180 + i, k)
reg("cycle-bell", cycle_bell, 190)
for i in range(2): reg("trolley-%d" % i, trolley, 200 + i)
for i, k in enumerate(["stir", "set", "urn"]): reg("glass-" + k, glasses, 210 + i, k)
for i, k in enumerate(["long", "two", "short"]): reg("whistle-" + k, whistle, 220 + i, k)
reg("tube-hum", tube_hum, 230)
reg("fan", fan, 240)
for i, k in enumerate(["a", "b", "trill"]): reg("phone-" + k, phone, 250 + i, k)
for i in range(2): reg("baby-%d" % i, baby, 260 + i)
reg("snore", snore, 270)
for i in range(2): reg("cough-%d" % i, cough, 280 + i)
for i in range(2): reg("cooker-%d" % i, cooker, 290 + i)
reg("temple-bell", temple_bell, 300)
reg("church-bell", church_bell, 310)
reg("loudspeaker-melody", loudspeaker_melody, 320)
reg("murmur-fallback", murmur_fallback, 330)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    want = [a for a in sys.argv[1:] if not a.startswith("-")]
    for name, (fn, seed, args, kw) in SOUNDS.items():
        if want and not any(name.startswith(w) for w in want): continue
        y = np.asarray(fn(np.random.default_rng(seed), *args, **kw), dtype=np.float64)
        y = y - y.mean()
        y = y / (np.abs(y).max() + 1e-12) * .9
        sf.write(os.path.join(OUT, name + ".wav"), y.astype(np.float32), SR, subtype="PCM_16")
        rms = 20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12)
        print("%-22s %5.2f s  rms %6.1f dB" % (name, len(y) / SR, rms), flush=True)
