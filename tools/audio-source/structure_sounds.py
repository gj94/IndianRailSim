"""The sounds of trains on bridges and level crossings (docs/structure-sounds.md), synthesised.

    python tools/audio-source/structure_sounds.py assets/sounds/structure

numpy only, seeded; no recordings, no downloads. game/structure_audio.gd plays them.

Beds (6 s, left and right decorrelated, each a stereo file with the other channel silent, as the
rolling bank's are, so that each bogie can be placed by its own two gains):
  girder   an open-deck steel plate girder under a train: no ballast between the rail and the
           steel, so the webs and flanges radiate. A roar, 60 Hz to 1 kHz, falling above.
  truss    a through truss: the same with the lattice's thinner members rattling, brighter.
  concrete a ballasted concrete deck (girder, box or slab): a dull hollow rumble, 40 to 250 Hz.
  panels   a level crossing's precast panels and the filled track under the wheels: a hollow,
           grainy clatter, 150 Hz to 1.5 kHz.
A bed is made in the frequency domain (a magnitude, random phases), so it is periodic: the end
runs into the start exactly. What drives a real deck is the wheels' broad-band force, so the
result is noise through many broad, overlapping resonances. No resonance may stand out: the user
has twice had ringing sounds taken out of the game (docs/train-sounds.md, "History").
One-shots (stereo files with the other channel silent, too), the deck's answer to a wheel
striking a rail joint on it:
  boom-0..3   steel: a short low thud, 20 dB down in 0.15 to 0.25 s
  thud-0..2   concrete: lower and shorter
"""
import json, hashlib, os, sys, wave
import numpy as np

RATE = 32000
SECONDS = 6.0
LEVEL_DB = -20.0


def third_octave_shape(f, points):
    """dB at frequencies f from [(Hz, dB), ...], straight lines over log frequency."""
    x = np.log2(np.maximum(f, 1.0))
    return np.interp(x, [np.log2(p[0]) for p in points], [p[1] for p in points])


def resonances(f, rng, lo, hi, count, prominence, width):
    """Broad overlapping modes: `count` between lo and hi, each up to `prominence` dB, `width` of its frequency."""
    total = np.zeros_like(f)
    centres = np.exp(np.linspace(np.log(lo), np.log(hi), count) + rng.uniform(-.5, .5, count) * np.log(hi / lo) / count)
    for c in centres:
        w = c * width * rng.uniform(.8, 1.5)
        total += prominence * rng.uniform(.4, 1.0) / (1.0 + ((f - c) / w) ** 2)
    return total


def bed(rng, shape_db, flutter, flutter_hz):
    """One channel: periodic noise of that spectrum, its level wandering `flutter` dB (rms) at flutter_hz."""
    n = int(RATE * SECONDS)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    spectrum = 10 ** (shape_db(f) / 20) * np.exp(2j * np.pi * rng.random(len(f)))
    spectrum[f < 25] = 0
    x = np.fft.irfft(spectrum, n)
    # The wander, periodic too: a few slow partials that fit the loop.
    slow = np.zeros(len(f), complex)
    band = (f > flutter_hz[0]) & (f < flutter_hz[1])
    slow[band] = np.exp(2j * np.pi * rng.random(band.sum()))
    w = np.fft.irfft(slow, n)
    x *= 10 ** (flutter * w / np.std(w) / 20)
    return x / np.sqrt(np.mean(x ** 2)) * 10 ** (LEVEL_DB / 20)


def grains(rng, x, per_second, lo, hi, amount):
    """Small knocks strewn round the loop (loose panels, lattice bars), wrapped at its end."""
    n = len(x)
    out = np.zeros(n)
    for _ in range(int(per_second * SECONDS)):
        c = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        m = int(RATE * rng.uniform(.006, .02))
        t = np.arange(m) / RATE
        g = np.sin(2 * np.pi * c * t + rng.uniform(0, 6.28)) * np.exp(-t / (m / RATE / 5)) * rng.lognormal(0, .3)
        at = rng.integers(0, n)
        out[(at + np.arange(m)) % n] += g
    out *= np.std(x) * amount / np.std(out)
    y = x + out
    return y / np.sqrt(np.mean(y ** 2)) * 10 ** (LEVEL_DB / 20)


def beds():
    out = {}
    for name in ["girder", "truss", "concrete", "panels"]:
        structure = np.random.default_rng({"girder": 1101, "truss": 1201, "concrete": 1301, "panels": 1401}[name])
        n = int(RATE * SECONDS)
        f = np.fft.rfftfreq(n, 1.0 / RATE)
        # The same steel is heard by both ears: one set of resonances, two sets of phases.
        if name == "girder":
            modes = resonances(f, structure, 60, 950, 26, 5.0, .10)
            curve = [(25, -34), (45, -18), (63, -8), (100, -1), (200, -1), (400, -2), (700, -4), (1000, -8), (2000, -18), (4000, -30), (8000, -44), (16000, -60)]
        elif name == "truss":
            modes = resonances(f, structure, 80, 2600, 34, 5.0, .09)
            curve = [(25, -34), (50, -16), (80, -6), (125, -2), (250, 0), (500, -1), (1000, -4), (2000, -10), (4000, -21), (8000, -36), (16000, -55)]
        elif name == "concrete":
            modes = resonances(f, structure, 45, 420, 12, 4.0, .20)
            curve = [(25, -18), (40, -7), (63, -2), (100, 0), (160, -1), (250, -4), (400, -10), (800, -20), (1600, -33), (4000, -52), (16000, -80)]
        else:
            modes = resonances(f, structure, 150, 1500, 14, 4.0, .16)
            curve = [(25, -40), (80, -18), (150, -6), (250, 0), (500, 0), (900, -3), (1500, -8), (3000, -18), (6000, -32), (16000, -55)]
        shape = lambda q, c=curve, m=modes: third_octave_shape(q, c) + m
        for side in range(2):
            rng = np.random.default_rng(structure.integers(1 << 31))
            x = bed(rng, shape, {"girder": 1.2, "truss": 1.6, "concrete": 1.0, "panels": 1.5}[name], (1.0, 9.0))
            if name == "truss": x = grains(rng, x, 70, 500, 2400, .35)
            if name == "panels": x = grains(rng, x, 90, 220, 1100, .6)
            out["%s-%s" % (name, "left" if side == 0 else "right")] = x
    return out


def shots():
    out = {}
    for i in range(4):
        out["boom-%d" % i] = shot(np.random.default_rng(2100 + i), [(50, -9), (70, -2), (110, 0), (220, -3), (450, -8), (900, -16), (1800, -27), (4000, -42)], .075)
    for i in range(3):
        out["thud-%d" % i] = shot(np.random.default_rng(2200 + i), [(40, -4), (60, 0), (110, -1), (200, -8), (400, -18), (900, -32), (4000, -60)], .045)
    return out


def shot(rng, curve, tau):
    """A deck struck once: bands of noise a third of an octave wide, each dying away at its own rate
    (`tau` seconds at 100 Hz, faster above). Noise and not sine waves, so that nothing can ring."""
    n = int(RATE * .55)
    t = np.arange(n) / RATE
    f = np.fft.rfftfreq(2 * n, 1.0 / RATE)
    x = np.zeros(n)
    for c in 40 * 2 ** (np.arange(0, 21) / 3.0):
        band = np.exp(-.5 * (np.log2(np.maximum(f, 1) / c) / .16) ** 2) * np.exp(2j * np.pi * rng.random(len(f)))
        y = np.fft.irfft(band, 2 * n)[:n]
        y /= np.sqrt(np.mean(y ** 2))
        x += y * 10 ** ((third_octave_shape(np.array([c]), curve)[0] + rng.normal(0, 1.0)) / 20) * np.exp(-t / (tau * (100.0 / c) ** .35))
    x *= np.minimum(t / .003, 1) * (1 - np.clip((t - .45) / .1, 0, 1))
    return x / np.max(np.abs(x)) * 10 ** (-3 / 20)


def write(path, x, channel=None):
    data = np.zeros((len(x), 2 if channel is not None else 1))
    data[:, channel or 0] = x
    dither = np.random.default_rng(7).uniform(-.5, .5, len(x)) + np.random.default_rng(8).uniform(-.5, .5, len(x))
    data[:, channel or 0] += dither / 32768
    pcm = np.clip(np.round(data * 32767), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(data.shape[1]); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(pcm.tobytes())


def main(folder):
    os.makedirs(folder, exist_ok=True)
    listing = {}
    hits = {"%s-%s" % (name, side): x for name, x in shots().items() for side in ("left", "right")}
    for name, x in {**beds(), **hits}.items():
        path = os.path.join(folder, name + ".wav")
        write(path, x, {"left": 0, "right": 1}.get(name.split("-")[-1]))
        power = np.abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / RATE)
        listing[name] = {"rms_db": round(10 * np.log10(np.mean(x ** 2)), 2), "peak_db": round(20 * np.log10(np.max(np.abs(x))), 2),
                         "centroid_hz": round(float((power * f).sum() / power.sum())), "seconds": round(len(x) / RATE, 3),
                         "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest()}
    with open(os.path.join(folder, "provenance.json"), "w", newline="\n") as out:
        json.dump({"by": "tools/audio-source/structure_sounds.py (synthesised, seeded; gj94)", "rate": RATE, "sounds": listing}, out, indent=1)
    for k, v in listing.items(): print(k, v["rms_db"], v["peak_db"], v["centroid_hz"])


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/sounds/structure")
