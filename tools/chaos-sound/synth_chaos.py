"""Synthesises the sounds of chaos mode (docs/chaos-nature.md): bars, hammers and shovels on ballast, the
tamper, the generator, the chain saw and the axe, a branch breaking, a log let down, rocks, trickling earth,
running water, wheels in water, frogs, cattle bells and lowing, the warning detonators, the lookout's whistle,
a maintainer's spanner. numpy and scipy only, seeded: no recordings, no downloads.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/chaos-sound/synth_chaos.py [name ...] [--sheet]

Writes assets/sounds/chaos/<name>.wav (mono, 16 bit, 32 kHz; dull ones 16 kHz) and bank.json. Every sound is
levelled to -20 dBFS over its sounding part, peak at most -1.5 dBFS, as assets/sounds/life/ is;
game/chaos/sounds.gd sets the levels in the world. Shouts: tools/chaos-sound/render_shouts.py.
--sheet: spectrograms of all in .local/chaos-sound/sheet.png, and their measures.
"""
import json, os, sys
import numpy as np
from scipy import signal
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "life-sound"))
from synth_life import SR, bp, lp, hp, reson, formants, env, harmonics, pulses, place, echoes, loopable, bell_partials, whistle, phase_of

DEST = os.path.join(ROOT, "assets", "sounds", "chaos")
SPOKEN = os.path.join(ROOT, ".local", "chaos-sound", "spoken")
LOOPS = {"tamper", "generator", "crank", "blades", "saw-idle", "water-run", "water-lap", "wheels-water", "frogs", "earth-run"}
LOW = {"generator", "tamper"}      # nothing above 7 kHz worth keeping: 16 kHz


def noise(rng, seconds):
    return rng.standard_normal(int(seconds * SR))


def decay(n, d):
    return np.exp(-np.arange(n) / (SR * d))


def wrapped(fn, x):
    """A filter run round the loop: no seam."""
    n = len(x)
    return fn(np.tile(x, 3))[n: 2 * n]


# ------------------------------------------------------------------ stone, steel

def stone(rng, size=1.0):
    """One stone against another: a dry click of a few short modes, lower the larger it is."""
    n = int(.09 * SR * max(1.0, size)); y = np.zeros(n)
    base = rng.uniform(1500, 2700) / size ** .8
    for ratio, d, a in [(1, .006, 1), (1.62, .0045, .8), (2.41, .003, .55), (3.6, .002, .35)]:
        f = min(base * ratio * rng.uniform(.93, 1.07), 13000)
        y += a * np.sin(2 * np.pi * f * np.arange(n) / SR + rng.uniform(0, 6)) * decay(n, d * size ** .6 * rng.uniform(.7, 1.3))
    return y + .8 * bp(rng.standard_normal(n), 900 / size ** .5, 9000) * decay(n, .0035 * size)


def crunch(rng, seconds, grains, size=(.7, 1.3), shape=None):
    """Ballast pushed about: many stones, thickest where `shape` (0..1 over its length) is high."""
    out = np.zeros(int((seconds + .15) * SR))
    for k in range(grains):
        u = rng.random()
        if shape is not None:
            for _ in range(12):
                if rng.random() < shape(u): break
                u = rng.random()
        place(out, stone(rng, rng.uniform(*size)), u * seconds, rng.lognormal(-1.1, .75))
    return out


def steel(rng, f0, length, d=.12, bright=1.0):
    """A free steel bar struck: the bending modes of a bar."""
    n = int(length * SR); y = np.zeros(n)
    for ratio, a in [(1, .5), (2.756, 1.0), (5.404, .8 * bright), (8.933, .5 * bright), (13.34, .3 * bright)]:
        f = f0 * ratio * rng.uniform(.99, 1.01)
        if f > SR * .46: continue
        for beat in (1.0, 1.0 + rng.uniform(.0015, .005)):
            y += .5 * a * np.sin(2 * np.pi * f * beat * np.arange(n) / SR + rng.uniform(0, 6)) * decay(n, d / ratio ** .45)
    return y


def bar(rng):
    """A crowbar driven into the ballast under a sleeper: the bar rings short in the hands, the stones give."""
    out = np.zeros(int(1.0 * SR))
    place(out, steel(rng, rng.uniform(190, 260), .5, .055), .012, .55)
    place(out, stone(rng, 1.8), .010, 1.4)
    place(out, crunch(rng, .20, 26, (.8, 1.6), lambda u: 1 - u), .015, .9)
    place(out, lp(rng.standard_normal(int(.12 * SR)), 260) * decay(int(.12 * SR), .022), .01, 2.4)
    if rng.random() < .7: place(out, crunch(rng, .28, 16, (.6, 1.1)), .34, .5)   # levered
    return echoes(out, rng, .35, .10, 3200)


def hammer(rng):
    """A keying hammer on a rail clip: one bright blow, the rail singing a moment."""
    out = np.zeros(int(1.5 * SR))
    n = int(.03 * SR)
    place(out, bp(rng.standard_normal(n), 1200, 11000) * decay(n, .003), .01, 1.6)
    place(out, steel(rng, rng.uniform(430, 520), .8, .10, 1.1), .01, .8)     # the hammer's head
    rail = np.zeros(int(1.2 * SR)); t = np.arange(len(rail)) / SR
    for f, a, d in [(505, .3, .26), (1130, .5, .34), (1890, .45, .30), (2730, .35, .22), (3870, .25, .16), (5200, .14, .10)]:
        rail += a * np.sin(2 * np.pi * f * rng.uniform(.98, 1.02) * t) * np.exp(-t / d)
    place(out, rail, .012, .42)
    return echoes(out, rng, .45, .16, 4200)


def shovel(rng):
    """A shovel run into loose stone, lifted, thrown."""
    out = np.zeros(int(1.9 * SR))
    n = int(.34 * SR)
    scrape = bp(rng.standard_normal(n), 1700, 7500) * (.4 + .6 * np.abs(lp(rng.standard_normal(n), 55) * 12)).clip(0, 2.2)
    scrape = scrape * .6 + reson(scrape, rng.uniform(1900, 2500), 9) * .5
    place(out, scrape * env(n, .05, .10), .02, .33)
    place(out, crunch(rng, .32, 34, (.6, 1.2), lambda u: .3 + .7 * u), .03, .8)
    place(out, crunch(rng, .30, 44, (.7, 1.4), lambda u: np.exp(-3 * u)), .98 + rng.uniform(0, .12), 1.0)
    return echoes(out, rng, .35, .10, 3000)


def spanner(rng):
    """The signal maintainer in his case: a spanner turned, set down, the case's door."""
    out = np.zeros(int(2.6 * SR)); at = .02
    for k in range(rng.integers(4, 7)):
        place(out, steel(rng, rng.uniform(900, 1250), .25, .018), at, rng.uniform(.3, .6)); at += rng.uniform(.12, .22)
    place(out, steel(rng, rng.uniform(520, 640), .5, .05), at + .25, .9)
    n = int(.5 * SR)
    door = bell_partials(n, rng.uniform(150, 190), [1, 1.63, 2.4, 3.3, 4.7, 6.6], [.06, .05, .045, .03, .02, .015], [1, .9, .7, .5, .3, .2], rng)
    place(out, door, at + .75, .45)
    return echoes(out, rng, .3, .12, 3500)


def crank(rng, seconds=6.0):
    """The crank handle of a point machine: the pawl over its teeth, a turn a second and heavier at every push,
    the gears' dry whirr behind it in an iron box. Loops."""
    n = int(seconds * SR); x = np.zeros(n); t = np.arange(n) / n; turns = 6; teeth = 9
    ang = turns * t + .05 * np.sin(2 * np.pi * turns * t) + .03 * np.sin(2 * np.pi * 2 * t)
    for k in range(turns * teeth):
        at = np.searchsorted(ang, k / teeth); click = steel(rng, rng.uniform(1150, 1350), .12, .010) * .7
        m = int(.012 * SR); click[:m] += bp(rng.standard_normal(m), 1500, 8000) * decay(m, .002) * 1.2
        idx = (at + np.arange(len(click))) % n; x[idx] += click * rng.uniform(.55, 1.0) * (1.0 if k % teeth else 1.5)
    push = .55 + .45 * np.sin(2 * np.pi * turns * t - .6)
    whirr = wrapped(lambda y: bp(y, 260, 1900), rng.standard_normal(n)) * (.5 + .5 * np.sin(2 * np.pi * turns * 28 * ang / turns)) * push
    box = wrapped(lambda y: bp(y, 180, 420), x) * 1.6
    return x + .16 * whirr + box


def blades(rng, seconds=5.0):
    """Two point blades creeping over their slide chairs: iron groaning in short pulls, one a second. Loops."""
    n = int(seconds * SR); t = np.arange(n) / SR; pulls = int(seconds)
    pull = np.clip(np.sin(2 * np.pi * pulls * np.arange(n) / n), 0, 1) ** .7
    slip = np.zeros(n); at = 0.0
    while at < seconds:
        i = int(at * SR); m = int(.03 * SR); idx = (i + np.arange(m)) % n
        slip[idx] += np.exp(-np.arange(m) / SR / .006) * rng.uniform(.4, 1) * pull[i % n]; at += rng.uniform(.006, .016)
    rough = wrapped(lambda y: bp(y, 300, 2600), rng.standard_normal(n)) * pull
    ring = sum(wrapped(lambda y, f=f: bp(y, f * .985, f * 1.015), slip * rng.standard_normal(n)) * a for f, a in [(212, 3.0), (487, 3.0), (905, 2.2), (1610, 1.6), (2480, 1.0)])
    return ring + .22 * rough


def clamp(rng):
    """The clamp put over blade and rail, its screw run up, the padlock snapped to."""
    out = np.zeros(int(4.2 * SR)); place(out, steel(rng, 610, .9, .08, 1.0), .05, 1.0); place(out, steel(rng, 660, .5, .05), .22, .5)
    at = .7
    for k in range(4):
        n = int(.30 * SR); t = np.arange(n) / SR; f = rng.uniform(720, 860)
        squeak = np.sin(2 * np.pi * np.cumsum(f * (1 + .10 * np.sin(np.pi * t / t[-1]))) / SR + .8 * np.sin(2 * np.pi * 47 * t)) * np.hanning(n)
        place(out, squeak, at, .16); place(out, bp(rng.standard_normal(n), 900, 4500) * np.hanning(n), at, .22); at += rng.uniform(.42, .52)
    place(out, steel(rng, 1750, .2, .02), at + .25, .6); place(out, steel(rng, 2300, .25, .025), at + .33, .9)
    return echoes(out, rng, .3, .12, 3800)


def rod_tap(rng):
    """A hammer tapped on a stretcher rod: two or three light blows, listening between them."""
    out = np.zeros(int(2.4 * SR)); at = .02
    for k in range(int(rng.integers(2, 4))):
        n = int(.012 * SR); place(out, bp(rng.standard_normal(n), 900, 8000) * decay(n, .002), at, 1.1)
        place(out, steel(rng, rng.uniform(640, 700), .7, .13, .9), at, .7); at += rng.uniform(.34, .55)
    return echoes(out, rng, .35, .13, 4000)


# ------------------------------------------------------------------ engines

def firing(rng, seconds, rate, jitter, width, missing=0.0, every=1, soft=.75):
    """Exhaust pulses round a loop: a whole number of them."""
    n = int(seconds * SR); fires = round(seconds * rate / every) * every
    x = np.zeros(n); m = int(width * SR); shape = np.hanning(m) ** 1.5
    for k in range(fires):
        amp = rng.uniform(soft, 1.0) * (.35 if rng.random() < missing else 1.0) * (1.0 if k % every == 0 else .72)
        idx = (int((k / fires + rng.normal(0, jitter)) * n) + np.arange(m)) % n
        x[idx] += shape * amp
    return x


def generator(rng, seconds=6.0):
    """A small petrol generator for the flood lamps: 3000 turns, one cylinder, 25 bangs a second behind a
    tin silencer, the fan's air and the frame's rattle. Even: it runs all night."""
    x = firing(rng, seconds, 25.0, .00035, .011)
    n = len(x)
    y = wrapped(lambda v: formants(v, [(88, 2.0, .45), (178, 2.5, .9), (330, 2.5, 1.0), (640, 2.5, .8), (1250, 2.5, .5), (2400, 2.5, .2)]), x)
    fan = wrapped(lambda v: bp(v, 260, 2600), rng.standard_normal(n)) * (1 + .25 * np.sin(2 * np.pi * 50 * np.arange(n) / SR))
    tin = wrapped(lambda v: reson(v, 940, 14) + .7 * reson(v, 1490, 18) + .5 * reson(v, 2210, 16), x * rng.standard_normal(n))
    y = y / np.sqrt(np.mean(y ** 2)); fan = fan / np.sqrt(np.mean(fan ** 2)); tin = tin / np.sqrt(np.mean(tin ** 2))
    return y + .30 * fan + .26 * tin


def tamper(rng, seconds=6.0):
    """An off-track tamper: its engine working hard, the tine beating the ballast some 27 times a second, moved
    from one side of the sleeper to the other twice in the loop."""
    n = int(seconds * SR); t = np.arange(n) / seconds / SR
    engine = wrapped(lambda v: formants(v, [(105, 2.0, .5), (215, 2.5, .9), (430, 2.5, .9), (900, 2.5, .7), (1900, 2, .35)]), firing(rng, seconds, 46.0, .0003, .008))
    bite = np.clip(1.15 - np.abs(((t * 2 + .12) % 1.0) - .5) * 2.6, 0, 1) ** .5     # in the stones, and lifted
    blows = np.zeros(n)
    count = round(seconds * 27.0)
    for k in range(count):
        i = int((k + rng.normal(0, .04)) / count * n)
        hit = stone(rng, rng.uniform(1.2, 2.2)) * rng.uniform(.5, 1.0)
        thump = lp(rng.standard_normal(int(.03 * SR)), 330) * decay(int(.03 * SR), .008) * 3.0
        level = bite[i % n]
        for piece, g in ((hit, .8), (thump, 1.0)):
            idx = (i + np.arange(len(piece))) % n
            blows[idx] += piece * g * (.12 + .88 * level)
    engine /= np.sqrt(np.mean(engine ** 2)); blows /= np.sqrt(np.mean(blows ** 2))
    return engine * (1 - .22 * bite) + .85 * blows


def chain(rng, seconds, turns, load, loop=False):
    """A chain saw: a two-stroke, one bang a turn (`turns` a second, an array), the chain's teeth over the wood."""
    n = int(seconds * SR); f = np.broadcast_to(turns, n).astype(float); load = np.broadcast_to(load, n).astype(float)
    if loop: f = np.full(n, round(f.mean() * seconds) / seconds)
    else: f = f * (1 + .012 * lp(rng.standard_normal(n), 18) * 14)
    src = pulses(f, .045) * (1 + .22 * signal.sawtooth(phase_of(f * .5)))      # short pulses: a two-stroke rasps
    y = formants(src, [(240, 1.6, .45), (520, 2, .8), (1100, 2.2, 1.3), (2100, 2.4, 1.2), (3400, 2.5, .8)])
    air = bp(rng.standard_normal(n), 700, 5200) * (.5 + .5 * (np.sin(phase_of(f)) > 0))
    teeth = bp(rng.standard_normal(n), 1500, 8500) * (.6 + .4 * np.sin(phase_of(f * 3.5)))
    y /= np.sqrt(np.mean(y ** 2)); air /= np.sqrt(np.mean(air ** 2)); teeth /= np.sqrt(np.mean(teeth ** 2))
    return y + .22 * air + .40 * teeth * load


def saw_cut(rng, seconds=6.0):
    """The throttle opened, the bar let into the trunk, the pitch sagging under it, through, let go."""
    n = int(seconds * SR); x = np.arange(n) / SR
    up = np.clip((x - .15) / .35, 0, 1); down = np.clip((seconds - .15 - x) / .7, 0, 1)
    load = np.clip((x - .9) / .4, 0, 1) * np.clip((seconds - 1.1 - x) / .15, 0, 1)
    load = load * (.75 + .25 * np.clip(lp(rng.standard_normal(n), 1.2) * 60, -1, 1))
    turns = 44 + (158 - 44) * np.minimum(up, down) ** .7 - 46 * load
    y = chain(rng, seconds, turns, load) * (.42 + .58 * np.minimum(up, down)) * env(n, .10, .25)
    return echoes(y, rng, .4, .14, 2600)


def saw_idle(rng, seconds=4.0):
    return chain(rng, seconds, 44.0, 0.0, True) * (1 + .0 * rng.random())


def axe(rng):
    """An axe into green wood: a thud with a woody knock, chips."""
    out = np.zeros(int(.9 * SR)); n = int(.25 * SR); t = np.arange(n) / SR
    f = rng.uniform(165, 215)
    y = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / d) for r, a, d in [(1, 1, .035), (2.3, .8, .022), (3.9, .55, .014), (6.1, .35, .009)])
    place(out, y, .01, 1.0)
    place(out, bp(rng.standard_normal(n), 700, 5200) * decay(n, .007), .01, 1.3)
    for k in range(rng.integers(2, 5)): place(out, stone(rng, .9) * .5, .12 + rng.uniform(0, .25), rng.uniform(.05, .16))
    return echoes(out, rng, .4, .2, 2200)


def branch(rng):
    """A branch giving way: fibres going one after another, then the leaves coming down."""
    out = np.zeros(int(2.6 * SR)); at = .03
    for k in range(rng.integers(7, 12)):
        n = int(.05 * SR); snap = bp(rng.standard_normal(n), 500, 8000) * decay(n, rng.uniform(.002, .007))
        place(out, snap, at, rng.uniform(.25, .8)); at += rng.exponential(.055) + .012
    n = int(.12 * SR); place(out, bp(rng.standard_normal(n), 200, 6000) * decay(n, .014), at, 2.1)
    m = int(1.5 * SR); u = np.linspace(0, 1, m)
    place(out, bp(rng.standard_normal(m), 1300, 6500, 1) * (.4 + np.abs(lp(rng.standard_normal(m), 24) * 20)).clip(0, 2) * np.sin(np.pi * u ** .55) ** 1.4, at + .05, .13)
    return echoes(out, rng, .3, .12, 3000)


def log_down(rng):
    """A cut length of trunk rolled over a rail and let down on the stones."""
    out = np.zeros(int(2.4 * SR)); at = .02
    for k, g in enumerate([1.0, .75, .5, .28]):
        n = int(.3 * SR); t = np.arange(n) / SR; f = rng.uniform(70, 96)
        y = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / d) for r, a, d in [(1, 1, .075), (2.2, .7, .04), (3.7, .4, .022), (5.5, .25, .012)])
        place(out, y + .7 * lp(rng.standard_normal(n), 700) * decay(n, .018), at, g)
        place(out, crunch(rng, .2, 18, (.8, 1.6), lambda u: 1 - u), at, .35 * g)
        if k == 1: place(out, steel(rng, 480, .6, .12), at, .10)
        at += rng.uniform(.24, .4) * (1 - .12 * k)
    return echoes(out, rng, .35, .14, 1800)


# ------------------------------------------------------------------ rocks, earth, water

def rock(rng):
    """A boulder levered over and rolling to a stop beside the track."""
    out = np.zeros(int(3.0 * SR)); at = .03; g = rng.uniform(.6, .9); gap = rng.uniform(.34, .46)
    for k in range(rng.integers(4, 7)):
        n = int(.22 * SR)
        place(out, lp(rng.standard_normal(n), 190) * decay(n, .035), at, 3.4 * g)
        place(out, stone(rng, rng.uniform(3.0, 4.6)), at + rng.uniform(0, .008), 1.5 * g)
        place(out, crunch(rng, .24, 26, (.7, 1.9), lambda u: 1 - u), at, .8 * g)
        at += gap * rng.uniform(.8, 1.15); g *= rng.uniform(.66, .9); gap *= .93
    place(out, crunch(rng, .6, 14, (.6, 1.0), lambda u: 1 - u), at, .3)
    return echoes(out, rng, .4, .16, 1900)


def earth_run(rng, seconds=7.0):
    """Loose earth and small stones still trickling down a fresh scar. Loops."""
    n = int(seconds * SR); y = np.zeros(n)
    for k in range(int(seconds * 34)):
        burst = .25 + .75 * (.5 + .5 * np.sin(2 * np.pi * (k / (seconds * 34) * 2 + .1)))
        s = stone(rng, rng.uniform(.4, .9)); idx = (rng.integers(n) + np.arange(len(s))) % n
        if rng.random() < burst: y[idx] += s * rng.lognormal(-1.6, .8)
    bed = wrapped(lambda v: bp(v, 900, 6000), rng.standard_normal(n)) * (1 + .5 * np.sin(2 * np.pi * np.arange(n) / n * 2 + .6))
    return y / np.sqrt(np.mean(y ** 2)) + .28 * bed / np.sqrt(np.mean(bed ** 2))


def bubbles(rng, seconds, rate, low, high, d=(.004, .022)):
    """Air let go under water: each a short tone rising a little (what running water is made of). Loops."""
    n = int(seconds * SR); y = np.zeros(n)
    for k in range(int(seconds * rate)):
        f = np.exp(rng.uniform(np.log(low), np.log(high))); dd = rng.uniform(*d) * (900 / f) ** .4
        m = int(dd * 7 * SR); t = np.arange(m) / SR
        s = np.sin(2 * np.pi * (f * t + f * rng.uniform(.5, 5) * t * t)) * np.exp(-t / dd) * np.minimum(t / .0012, 1)
        y[(rng.integers(n) + np.arange(m)) % n] += s * rng.lognormal(-1.0, .8) * (600 / f) ** .35
    return y


def water_run(rng, seconds=9.0):
    """Brown water running over the ballast's edge and through a culvert: gurgle over a soft rush."""
    n = int(seconds * SR); t = np.arange(n) / n
    gurgle = bubbles(rng, seconds, 210, 330, 2600)
    deep = bubbles(rng, seconds, 26, 170, 420, (.015, .05))
    rush = wrapped(lambda v: bp(v, 380, 3600), rng.standard_normal(n)) * (1 + .22 * np.sin(2 * np.pi * 3 * t + 1) + .16 * np.sin(2 * np.pi * 5 * t))
    unit = lambda v: v / np.sqrt(np.mean(v ** 2))
    return unit(gurgle) + .55 * unit(deep) + .50 * unit(rush)


def water_lap(rng, seconds=11.0):
    """Still water at a flood's edge: small laps against sleepers and grass, now and then a deeper one."""
    n = int(seconds * SR); y = np.zeros(n)
    for k in range(int(seconds * 1.7)):
        d = rng.uniform(.25, .7); m = int(d * SR); u = np.linspace(0, 1, m)
        s = (bubbles(rng, d, 90, 260, 1500)[:m] * .5 + bp(rng.standard_normal(m), 300, 2200) * .35) * np.sin(np.pi * u ** .6) ** 2
        y[(rng.integers(n) + np.arange(m)) % n] += s * rng.uniform(.25, 1.0)
    bed = wrapped(lambda v: bp(v, 200, 1500), rng.standard_normal(n))
    return y / np.sqrt(np.mean(y ** 2)) + .13 * bed / np.sqrt(np.mean(bed ** 2))


def wheels_water(rng, seconds=6.0):
    """Wheels at walking pace through water over the sleepers: the wash off the treads, the slap of each axle."""
    n = int(seconds * SR); t = np.arange(n) / n
    wash = wrapped(lambda v: bp(v, 420, 6500), rng.standard_normal(n))
    swell = 1 + .5 * np.sin(2 * np.pi * 4 * t) + .3 * np.sin(2 * np.pi * 9 * t + 2)
    y = wash / np.sqrt(np.mean(wash ** 2)) * swell
    for k in range(int(seconds * 5)):
        m = int(.22 * SR); s = bp(rng.standard_normal(m), 220, 2600) * decay(m, .05)
        y[(int(k / (seconds * 5) * n) + rng.integers(1600) + np.arange(m)) % n] += s * rng.uniform(.8, 2.6)
    b = bubbles(rng, seconds, 150, 300, 1900)
    return y + .7 * b / np.sqrt(np.mean(b ** 2))


def frogs(rng, seconds=12.0):
    """Bush frogs and a bullfrog or two round standing water on a wet night: each its own pitch and time."""
    n = int(seconds * SR); y = np.zeros(n)
    for who in range(9):
        deep = who < 2
        f = rng.uniform(210, 330) if deep else rng.uniform(1500, 2900)
        period = seconds / rng.integers(4, 8) if deep else seconds / rng.integers(9, 21)
        at = rng.uniform(0, period); g = rng.uniform(.25, 1.0) * (.9 if deep else .6)
        while at < seconds:
            pulses_n = rng.integers(9, 14) if deep else rng.integers(2, 5)
            for p in range(pulses_n):
                m = int((.022 if deep else .035) * SR); u = np.arange(m) / SR
                s = (np.sin(2 * np.pi * f * u) + .5 * np.sin(4 * np.pi * f * u) + (.5 * np.sin(6 * np.pi * f * u) if deep else 0)) * np.sin(np.pi * np.arange(m) / m) ** (1.2 if deep else .7)
                y[(int((at + p * (.028 if deep else .058)) * SR) + np.arange(m)) % n] += s * g
            at += period * rng.uniform(.92, 1.08)
    return y


# ------------------------------------------------------------------ cattle, warnings

def cowbell(rng):
    """A cow's bell of folded sheet iron with a wooden clapper: dull, two or three clonks as she steps."""
    out = np.zeros(int(1.9 * SR)); f0 = rng.uniform(430, 640); at = .02
    for k in range(rng.integers(2, 5)):
        n = int(.6 * SR)
        hit = bell_partials(n, f0 * rng.uniform(.995, 1.005), [1, 1.47, 2.09, 2.76, 3.9, 5.2], [.11, .09, .07, .05, .03, .02], [1, .8, .65, .5, .25, .15], rng)
        knock = bp(rng.standard_normal(n), 400, 2400) * decay(n, .004)
        place(out, hit + knock * .8, at, rng.uniform(.4, 1.0)); at += rng.uniform(.16, .42)
    return echoes(out, rng, .35, .12, 2500)


def low(rng):
    """A cow lowing: starts closed and nasal, opens, breaks a little near the top, sags; breath in it."""
    d = rng.uniform(1.7, 2.6); n = int(d * SR); x = np.linspace(0, 1, n)
    f0 = rng.uniform(105, 140)
    f = f0 * (.88 + .42 * np.sin(np.pi * x ** .8) ** 1.3 - .10 * x ** 4) * (1 + .010 * lp(rng.standard_normal(n), 22) * 7)
    src = pulses(f, .10) * (1 + .20 * np.sin(phase_of(f * .5)) * np.clip((x - .4) * 3, 0, 1)) + .06 * rng.standard_normal(n)
    o = np.clip((x - .15) / .25, 0, 1) * np.clip((1.02 - x) / .22, 0, 1)
    shut = formants(src, [(240, 3, 1.0), (520, 4, .25), (1050, 5, .10)])
    wide = formants(src, [(410, 2.6, 1.0), (790, 3.2, .95), (1650, 4, .32), (2500, 5, .22), (3500, 5, .10)])
    return echoes((shut * (1 - o) + wide * o) * env(n, .14, .40), rng, .7, .24, 1500)


def detonator(rng, far=False):
    """A fog signal under the first wheel: gunpowder in a tin on the rail. The crack, the wheel's knock through
    the frame, and the bang coming back off the trees and the bank."""
    out = np.zeros(int(3.2 * SR)); n = int(.9 * SR); t = np.arange(n) / SR
    blast = -np.exp(-t / .0022) * (1 - t / .0030) * 1.0                       # the pressure wave
    crack = bp(rng.standard_normal(n), 350, 13000) * decay(n, .0075)
    body = bp(rng.standard_normal(n), 60, 620) * decay(n, .055)
    knock = sum(a * np.sin(2 * np.pi * fr * t) * np.exp(-t / dd) for fr, a, dd in [(96, .8, .07), (171, .6, .05), (640, .22, .06), (1130, .18, .09)])
    place(out, 2.2 * blast + 1.5 * crack + 1.7 * body + .55 * knock, .012)
    hit = out.copy()
    m = int(2.2 * SR); u = np.arange(m) / SR                                   # back off the trees: a soft roll, darker as it goes
    roll = sum(lp(rng.standard_normal(m), hz) / hz ** .5 * np.exp(-((u - c) / w) ** 2) * g for hz, c, w, g in
        [(3200, .10, .05, 1.0), (1900, .24, .09, .8), (1300, .45, .12, .55), (800, .80, .22, .42), (450, 1.3, .35, .30)])
    place(out, roll, .03, 11.0)
    return lp(out, 1600) if far else out


def lookout(rng, kind):
    """The lookout: long blasts, harder blown than a guard's."""
    y = whistle(rng, "long")
    if kind == 1: y = np.concatenate([y[: int(1.36 * SR)], np.zeros(int(.14 * SR)), whistle(rng, "long")])
    return y


SOUNDS = {}


def reg(name, fn, seed, *a, **k): SOUNDS[name] = (fn, seed, a, k)


for i in range(4): reg("bar-%d" % i, bar, 700 + i)
for i in range(3): reg("hammer-%d" % i, hammer, 710 + i)
for i in range(3): reg("shovel-%d" % i, shovel, 720 + i)
for i in range(2): reg("spanner-%d" % i, spanner, 730 + i)
reg("generator", generator, 740)
reg("tamper", tamper, 741)
reg("saw-idle", saw_idle, 742)
for i in range(3): reg("saw-cut-%d" % i, saw_cut, 744 + i, [6.0, 4.6, 7.5][i])
for i in range(3): reg("axe-%d" % i, axe, 750 + i)
for i in range(2): reg("branch-%d" % i, branch, 756 + i)
for i in range(2): reg("log-%d" % i, log_down, 760 + i)
for i in range(4): reg("rock-%d" % i, rock, 764 + i)
reg("earth-run", earth_run, 770)
reg("water-run", water_run, 771)
reg("water-lap", water_lap, 772)
reg("wheels-water", wheels_water, 773)
reg("frogs", frogs, 774)
for i in range(4): reg("cowbell-%d" % i, cowbell, 780 + i)
for i in range(3): reg("low-%d" % i, low, 786 + i)
reg("crank", crank, 810); reg("blades", blades, 811); reg("clamp", clamp, 812)
for i in range(2): reg("rod-tap-%d" % i, rod_tap, 813 + i)
for i in range(2): reg("detonator-%d" % i, detonator, 790 + i)
for i in range(2): reg("lookout-%d" % i, lookout, 794 + i, i)


def active_rms(y):
    frame = 1024; n = max(1, len(y) // frame)
    p = (y[: n * frame].reshape(n, -1) ** 2).mean(axis=1)
    return float(np.sqrt(p[p > p.max() * 1e-3].mean()) + 1e-12)


def level(y, target=-20.0, ceiling=-1.5):
    y = y - y.mean(); y = y * (10 ** (target / 20) / active_rms(y)); top = 10 ** (ceiling / 20)
    if np.abs(y).max() > top:
        knee = top * .5; over = np.abs(y) > knee
        y[over] = np.sign(y[over]) * (knee + (top - knee) * np.tanh((np.abs(y[over]) - knee) / (top - knee)))
    return y


def finish(name, y, loop):
    y = np.asarray(y, dtype=np.float64)
    y = np.tile(y, 3) if loop else y
    y = signal.sosfilt(signal.butter(2, 45, btype="high", fs=SR, output="sos"), y)
    if loop: y = y[len(y) // 3: 2 * len(y) // 3]
    else:
        keep = np.nonzero(np.abs(y) > 1e-3 * np.abs(y).max())[0]
        y = y[: keep[-1] + 1]; m = min(len(y) // 4, int(.02 * SR)); y[-m:] *= np.linspace(1, 0, m)
    return level(y)


def main():
    os.makedirs(DEST, exist_ok=True)
    want = [a for a in sys.argv[1:] if not a.startswith("-")]
    made = {n: (lambda n=n: SOUNDS[n][0](np.random.default_rng(SOUNDS[n][1]), *SOUNDS[n][2], **SOUNDS[n][3])) for n in SOUNDS}
    if os.path.isdir(SPOKEN):
        for f in sorted(os.listdir(SPOKEN)):
            if f.endswith(".wav"): made[f[:-4]] = lambda f=f: sf.read(os.path.join(SPOKEN, f))[0]
    files = {}
    for name, fn in made.items():
        path = os.path.join(DEST, name + ".wav"); loop = name in LOOPS; rate = 16000 if name in LOW else SR
        if not want or any(name.startswith(w) for w in want):
            y = finish(name, fn(), loop)
            if rate != SR:
                y = signal.resample_poly(np.tile(y, 3) if loop else y, 1, SR // rate)
                if loop: y = y[len(y) // 3: 2 * len(y) // 3]
            sf.write(path, y.astype(np.float32), rate, subtype="PCM_16")
        if not os.path.exists(path): continue
        y, r = sf.read(path)
        f, p = signal.welch(y, r, nperseg=2048); c = np.cumsum(p) / p.sum()
        files[name] = {"seconds": round(len(y) / r, 3), "rate": r, "loop": loop}
        jump = abs(y[-1] - y[0]) / (np.percentile(np.abs(np.diff(y)), 99.9) + 1e-9) if loop else 0
        print("%-16s %5.2f s  rms %6.1f  peak %5.1f dB  half its power under %5.0f Hz, 90 %% under %5.0f%s" % (name, len(y) / r, 20 * np.log10(active_rms(y)), 20 * np.log10(np.abs(y).max()), f[np.searchsorted(c, .5)], f[np.searchsorted(c, .9)], "  seam %.2f" % jump if loop else ""), flush=True)
    groups = {}
    for name in files:
        g = name.rsplit("-", 1)[0] if name.rsplit("-", 1)[-1].isdigit() else name
        groups.setdefault(g, []).append(name)
    with open(os.path.join(DEST, "bank.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"level_db": -20.0, "groups": groups, "files": files}, f, indent=1)
    if "--sheet" in sys.argv:
        import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
        cols = 6; rows = -(-len(files) // cols)
        fig, ax = plt.subplots(rows, cols, figsize=(cols * 3.2, rows * 1.9)); ax = np.ravel(ax)
        for a in ax: a.axis("off")
        for a, name in zip(ax, files):
            y, r = sf.read(os.path.join(DEST, name + ".wav")); f, t, s = signal.spectrogram(y, r, nperseg=1024, noverlap=768)
            a.pcolormesh(t, f / 1000, 10 * np.log10(s + 1e-12), vmin=-110, vmax=-40, shading="auto", rasterized=True); a.set_ylim(0, min(12, r / 2000)); a.set_title(name, fontsize=8); a.axis("on"); a.tick_params(labelsize=6)
        os.makedirs(os.path.join(ROOT, ".local", "chaos-sound"), exist_ok=True)
        plt.tight_layout(); plt.savefig(os.path.join(ROOT, ".local", "chaos-sound", "sheet.png"), dpi=80)


if __name__ == "__main__": main()
