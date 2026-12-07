"""Old-against-new SVG traces from tools/ride_trace.gd output (docs/ride-dynamics.md).

    py tools/ride_trace_svg.py <old folder> <new folder> <svg folder>

For every <scenario>__<family>__<eye>.csv found in the new folder: one SVG with panels
for lateral and vertical displacement (mm) and roll (mrad) of the viewpoint against
distance (or against time, for the slack runs: fore-aft instead of roll). The old model is
drawn in grey, the new in colour. Also writes summary.csv and summary.md (peak and RMS of
each channel, old and new) beside the SVGs, and families__<scenario>.svg: the stock families' viewpoints overlaid
(after only). Plain text only: no plotting library.
"""
import csv
import math
import os
import sys

COLOURS = {"lat": "#d1495b", "vert": "#2e86ab", "roll": "#3b8b5a", "long": "#8a5a9b", "yaw": "#c07b12"}
LABELS = {"lat": "lateral (mm)", "vert": "vertical (mm)", "roll": "roll (mrad)", "long": "fore-aft (mm)", "yaw": "yaw (mrad)"}
SCALE = {"lat": 1000.0, "vert": 1000.0, "roll": 1000.0, "long": 1000.0, "yaw": 1000.0}


def read(path):
    if not os.path.exists(path):
        return None
    with open(path, newline="") as f:
        rows = list(csv.DictReader(f))
    if not rows:
        return None
    return {k: [float(r[k]) for r in rows] for k in rows[0].keys()}


def stats(values):
    if not values:
        return 0.0, 0.0
    peak = max(abs(v) for v in values)
    rms = math.sqrt(sum(v * v for v in values) / len(values))
    return peak, rms


def accel(data, key):
    """Peak and RMS acceleration (m/s²) of a channel: second differences over the frame
    times, smoothed over five frames (what is felt rather than single-frame steps)."""
    t, x = data["t"], data[key]
    raw = []
    for i in range(1, len(x) - 1):
        h1, h2 = t[i] - t[i - 1], t[i + 1] - t[i]
        if h1 <= 0 or h2 <= 0 or h1 > 0.05 or h2 > 0.05:
            continue
        raw.append(2 * ((x[i + 1] - x[i]) / h2 - (x[i] - x[i - 1]) / h1) / (h1 + h2))
    smooth = [sum(raw[i:i + 5]) / 5 for i in range(max(0, len(raw) - 4))]
    return stats(smooth)


def panel(out, x0, y0, w, h, xs_old, ys_old, xs_new, ys_new, key, xmin, xmax, xlabel):
    values = [abs(v) for v in (ys_old or []) + (ys_new or [])]
    top = max(values) if values else 1.0
    top = max(top, 0.5)
    # A round scale.
    for step in (0.5, 1, 2, 5, 10, 20, 50, 100):
        if top <= step * 2:
            top = step * 2 if top > step else step
            break
    out.append(f'<rect x="{x0}" y="{y0}" width="{w}" height="{h}" fill="#fbfbf8" stroke="#c8c8c0"/>')
    mid = y0 + h / 2
    out.append(f'<line x1="{x0}" y1="{mid}" x2="{x0 + w}" y2="{mid}" stroke="#d8d8d0"/>')
    out.append(f'<text x="{x0 - 6}" y="{y0 + 10}" font-size="10" text-anchor="end" fill="#555">+{top:g}</text>')
    out.append(f'<text x="{x0 - 6}" y="{y0 + h}" font-size="10" text-anchor="end" fill="#555">-{top:g}</text>')
    out.append(f'<text x="{x0 + 6}" y="{y0 + 13}" font-size="11" fill="#333">{LABELS[key]}</text>')
    # Distance ticks.
    span = xmax - xmin
    tick = 10 ** math.floor(math.log10(max(span, 1e-6)))
    if span / tick < 4:
        tick /= 2
    t = math.ceil(xmin / tick) * tick
    while t <= xmax:
        x = x0 + (t - xmin) / span * w
        out.append(f'<line x1="{x:.1f}" y1="{y0 + h}" x2="{x:.1f}" y2="{y0 + h + 4}" stroke="#999"/>')
        out.append(f'<text x="{x:.1f}" y="{y0 + h + 15}" font-size="9" text-anchor="middle" fill="#666">{t:g}</text>')
        if abs(t) < 1e-9 and xlabel.startswith("metres"):
            out.append(f'<line x1="{x:.1f}" y1="{y0}" x2="{x:.1f}" y2="{y0 + h}" stroke="#f0a020" stroke-dasharray="3,3"/>')
        t += tick

    def line(xs, ys, colour, width, opacity):
        if not xs:
            return
        pts = []
        for xv, yv in zip(xs, ys):
            if xv < xmin or xv > xmax:
                continue
            px = x0 + (xv - xmin) / span * w
            py = mid - max(-1.0, min(1.0, yv / top)) * h / 2
            pts.append(f"{px:.1f},{py:.1f}")
        if pts:
            out.append(f'<polyline fill="none" stroke="{colour}" stroke-width="{width}" stroke-opacity="{opacity}" points="{" ".join(pts)}"/>')

    line(xs_old, ys_old, "#8a8a8a", 1.0, 0.9)
    line(xs_new, ys_new, COLOURS[key], 1.3, 1.0)


def draw(path, title, old, new, keys, xkey, xlabel):
    w, h, left, gap = 900, 120, 70, 34
    height = 60 + len(keys) * (h + gap) + 20
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{left + w + 30}" height="{height}" font-family="Segoe UI, Arial, sans-serif">',
           f'<rect width="100%" height="100%" fill="white"/>',
           f'<text x="{left}" y="22" font-size="15" font-weight="600" fill="#222">{title}</text>',
           f'<text x="{left}" y="40" font-size="11" fill="#555">grey: before (R112 model) · colour: after · x: {xlabel}</text>']
    xs = (new or old)[xkey]
    xmin, xmax = min(xs), max(xs)
    if old:
        xmin = min(xmin, min(old[xkey])); xmax = max(xmax, max(old[xkey]))
    for i, key in enumerate(keys):
        y0 = 55 + i * (h + gap)
        ys_old = [v * SCALE[key] for v in old[key]] if old else None
        ys_new = [v * SCALE[key] for v in new[key]] if new else None
        panel(out, left, y0, w, h, old[xkey] if old else None, ys_old, new[xkey] if new else None, ys_new, key, xmin, xmax, xlabel)
    out.append("</svg>")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out))


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    old_dir, new_dir, svg_dir = sys.argv[1:4]
    os.makedirs(svg_dir, exist_ok=True)
    summary = []
    for name in sorted(os.listdir(new_dir)):
        if not name.endswith(".csv"):
            continue
        scenario, family, eye = name[:-4].split("__")
        new = read(os.path.join(new_dir, name))
        old = read(os.path.join(old_dir, name))
        if new is None:
            print("no samples:", name)
            continue
        timed = scenario.startswith("brake") or scenario.startswith("start")
        keys = ["long", "vert", "lat"] if timed else ["lat", "vert", "roll", "yaw"]
        xkey = "t" if timed else "s"
        plain = scenario.startswith("plain") or scenario.startswith("branch")
        xlabel = "seconds" if timed else ("metres travelled" if plain else "metres past the reference switch")
        title = f"{scenario.replace('_', ' ')} · {family.upper()} · {eye.replace('_', ' ')}"
        draw(os.path.join(svg_dir, name[:-4] + ".svg"), title, old, new, keys, xkey, xlabel)
        row = {"scenario": scenario, "family": family, "eye": eye}
        for key in ["lat", "vert", "roll", "yaw", "long"]:
            for label, data in (("old", old), ("new", new)):
                peak, rms = stats([v * SCALE[key] for v in data[key]]) if data else (0.0, 0.0)
                row[f"{key}_{label}_peak"] = round(peak, 2)
                row[f"{key}_{label}_rms"] = round(rms, 2)
        for key in ["lat", "vert"]:
            for label, data in (("old", old), ("new", new)):
                peak, rms = accel(data, key) if data else (0.0, 0.0)
                row[f"{key}acc_{label}_peak"] = round(peak, 3)
                row[f"{key}acc_{label}_rms"] = round(rms, 3)
        summary.append(row)
    with open(os.path.join(svg_dir, "summary.csv"), "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(summary[0].keys()))
        writer.writeheader()
        writer.writerows(summary)
    lines = ["| scenario | stock | eye | lateral mm peak/RMS old → new | vertical mm | roll mrad | yaw mrad | fore-aft mm | lateral m/s² peak/RMS | vertical m/s² |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    for r in summary:
        cells = []
        for key in ["lat", "vert", "roll", "yaw", "long"]:
            cells.append(f"{r[key + '_old_peak']:.1f}/{r[key + '_old_rms']:.1f} → {r[key + '_new_peak']:.1f}/{r[key + '_new_rms']:.1f}")
        for key in ["latacc", "vertacc"]:
            cells.append(f"{r[key + '_old_peak']:.2f}/{r[key + '_old_rms']:.2f} → {r[key + '_new_peak']:.2f}/{r[key + '_new_rms']:.2f}")
        lines.append(f"| {r['scenario']} | {r['family']} | {r['eye']} | " + " | ".join(cells) + " |")
    with open(os.path.join(svg_dir, "summary.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    families(new_dir, svg_dir)
    print("\n".join(lines))


FAMILY_EYES = [("icf", "coach3_headout", "ICF coach door", "#d1495b"), ("lhb", "coach3_headout", "LHB coach door", "#2e86ab"),
               ("vb8", "coach2_headout", "Vande Bharat car 2", "#3b8b5a"), ("memu3", "cab_headout", "MEMU cab", "#8a5a9b"),
               ("icf", "wap7_cab_headout", "WAP-7 cab", "#c07b12")]


def families(new_dir, svg_dir):
    """One SVG per scenario with the families' viewpoints overlaid (after only)."""
    scenarios = sorted({n.split("__")[0] for n in os.listdir(new_dir) if n.endswith(".csv")})
    for scenario in scenarios:
        if scenario.startswith("brake") or scenario.startswith("start"):
            continue
        series = []
        for family, eye, label, colour in FAMILY_EYES:
            data = read(os.path.join(new_dir, f"{scenario}__{family}__{eye}.csv"))
            if data:
                series.append((label, colour, data))
        if not series:
            continue
        keys = ["lat", "vert", "roll"]
        w, h, left, gap = 900, 130, 70, 34
        height = 80 + len(keys) * (h + gap)
        plain = scenario.startswith("plain") or scenario.startswith("branch")
        out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{left + w + 30}" height="{height}" font-family="Segoe UI, Arial, sans-serif">',
               '<rect width="100%" height="100%" fill="white"/>',
               f'<text x="{left}" y="22" font-size="15" font-weight="600" fill="#222">{scenario.replace("_", " ")} · after, by stock</text>']
        x = left
        for label, colour, _ in series:
            out.append(f'<rect x="{x}" y="32" width="14" height="4" fill="{colour}"/><text x="{x + 18}" y="38" font-size="11" fill="#333">{label}</text>')
            x += 150
        xmin = min(min(d["s"]) for _, _, d in series)
        xmax = max(max(d["s"]) for _, _, d in series)
        for i, key in enumerate(keys):
            y0 = 55 + i * (h + gap)
            values = [abs(v) * SCALE[key] for _, _, d in series for v in d[key]]
            top = max(max(values), 0.5)
            for step in (0.5, 1, 2, 5, 10, 20, 50, 100):
                if top <= step * 2:
                    top = step * 2 if top > step else step
                    break
            mid = y0 + h / 2
            out.append(f'<rect x="{left}" y="{y0}" width="{w}" height="{h}" fill="#fbfbf8" stroke="#c8c8c0"/>')
            out.append(f'<line x1="{left}" y1="{mid}" x2="{left + w}" y2="{mid}" stroke="#d8d8d0"/>')
            out.append(f'<text x="{left - 6}" y="{y0 + 10}" font-size="10" text-anchor="end" fill="#555">+{top:g}</text>')
            out.append(f'<text x="{left - 6}" y="{y0 + h}" font-size="10" text-anchor="end" fill="#555">-{top:g}</text>')
            out.append(f'<text x="{left + 6}" y="{y0 + 13}" font-size="11" fill="#333">{LABELS[key]}</text>')
            span = xmax - xmin
            tick = 10 ** math.floor(math.log10(max(span, 1e-6)))
            if span / tick < 4:
                tick /= 2
            t = math.ceil(xmin / tick) * tick
            while t <= xmax:
                px = left + (t - xmin) / span * w
                out.append(f'<text x="{px:.1f}" y="{y0 + h + 15}" font-size="9" text-anchor="middle" fill="#666">{t:g}</text>')
                if abs(t) < 1e-9 and not plain:
                    out.append(f'<line x1="{px:.1f}" y1="{y0}" x2="{px:.1f}" y2="{y0 + h}" stroke="#f0a020" stroke-dasharray="3,3"/>')
                t += tick
            for _, colour, d in series:
                pts = []
                for xv, yv in zip(d["s"], d[key]):
                    px = left + (xv - xmin) / span * w
                    py = mid - max(-1.0, min(1.0, yv * SCALE[key] / top)) * h / 2
                    pts.append(f"{px:.1f},{py:.1f}")
                out.append(f'<polyline fill="none" stroke="{colour}" stroke-width="1.2" points="{" ".join(pts)}"/>')
        out.append(f'<text x="{left}" y="{height - 8}" font-size="11" fill="#555">x: {"metres travelled" if plain else "metres past the reference switch (dashed)"}</text>')
        out.append("</svg>")
        with open(os.path.join(svg_dir, f"families__{scenario}.svg"), "w", encoding="utf-8") as f:
            f.write("\n".join(out))


if __name__ == "__main__":
    main()
