"""What is wrong at the bridges that carry the railway: reads tools/survey_rail_bridges.gd's lines.
   python rail_bridge_faults.py <file.jsonl> [--list=<fault>] [--table]
"""
import json, math, sys
from collections import Counter, defaultdict
sys.stdout.reconfigure(encoding="utf-8")

def load(path):
    return [json.loads(l) for l in open(path, encoding="utf-8")]

def cross(a, b, c, d):
    r = (b[0]-a[0], b[1]-a[1]); s = (d[0]-c[0], d[1]-c[1]); den = r[0]*s[1]-r[1]*s[0]
    if abs(den) < 1e-9: return None
    t = ((c[0]-a[0])*s[1]-(c[1]-a[1])*s[0])/den; u = ((c[0]-a[0])*r[1]-(c[1]-a[1])*r[0])/den
    return (t, u) if 0 <= t <= 1 and 0 <= u <= 1 else None

def ways_through(row):
    """Every road and stream that crosses a track between the bridge's ends: where, at what angle, how low."""
    out = []; lo, hi = row["span"]["start"], row["span"]["end"]
    for w in row["ways"]:
        if w["kind"] == "water": continue
        tags = w["tags"] or {}
        for t in row["tracks"]:
            p = t["points"]
            for i in range(1, len(p)):
                a, b = p[i-1], p[i]
                for j in range(1, len(w["points"])):
                    c, d = w["points"][j-1], w["points"][j]
                    if math.dist(c[:2], d[:2]) > 60 and w["kind"] == "road": continue
                    hit = cross((a[1], a[3]), (b[1], b[3]), c, d)
                    if not hit: continue
                    ch = a[0]+(b[0]-a[0])*hit[0]
                    ang = abs(math.degrees(math.atan2(b[3]-a[3], b[1]-a[1])-math.atan2(d[1]-c[1], d[0]-c[0]))) % 180
                    ang = min(ang, 180-ang)
                    y = None if w["kind"] != "road" else c[2]+(d[2]-c[2])*hit[1]
                    out.append(dict(kind=w["kind"], id=w["id"], hw=tags.get("highway", tags.get("waterway")), tags=tags, track=t["edge"], ch=ch, inside=lo <= ch <= hi,
                                    angle=ang, rail=a[2], y=y, width=w["width"], flag=c[3] if w["kind"] == "road" else 0))
    return out

def describe(row):
    s = row["span"]; L = s["end"]-s["start"]; t0 = max(row["tracks"], key=lambda t: len(t["points"]))
    mid = min(t0["points"], key=lambda p: abs(p[0]-(s["start"]+s["end"])/2))
    ins = [(p, t) for t in row["tracks"] for p in t["points"] if s["start"]+.5 <= p[0] <= s["end"]-.5]
    main = [p for p in t0["points"] if s["start"] <= p[0] <= s["end"]] or [mid]
    room = min(p[2]-p[4] for p, _ in ins) if ins else mid[2]-mid[4]
    mean = sum(p[2]-p[4] for p, _ in ins)/len(ins) if ins else room
    w = s.get("water_height"); air = mid[2]-w if w is not None else None
    ws = ways_through(row)
    return dict(start=s["start"], L=L, xz=(mid[1], mid[3]), mapped=s.get("mapped_bridge", True), water=w, air=air, room=room, mean=mean, ground=mid[2]-mid[4], natural=mid[2]-mid[5],
                style=s.get("style", ""), decks=[(t["edge"], t["spec"].get("deck", "slab")) for t in row["tracks"]], ways=ws, tris=row["tris"])

if __name__ == "__main__":
    works = {}
    for a in sys.argv[2:]:
        if a.startswith("--rows="): works = {round(b["start"]): b for b in json.load(open(a[7:], encoding="utf-8"))["bridges"]}
    rows = load(sys.argv[1]); D = [describe(r) for r in rows]
    print(len(D), "spans; length classes:", Counter("<6" if d["L"] < 6 else "<15" if d["L"] < 15 else "<40" if d["L"] < 40 else "<100" if d["L"] < 100 else "100+" for d in D))
    print("mapped", Counter(d["mapped"] for d in D), "water", Counter(d["water"] is not None for d in D), "styled", Counter(bool(d["style"]) for d in D))
    if "--table" in sys.argv:
        for d in sorted(D, key=lambda d: d["start"]):
            rd = {(w["id"], w["hw"], round(w["rail"]-w["y"], 1), round(w["angle"])) for w in d["ways"] if w["kind"] == "road" and w["inside"] and w["rail"]-w["y"] > -1}
            st = {(w["hw"], round(w["angle"])) for w in d["ways"] if w["kind"] == "stream" and w["inside"]}
            print("%.0f L%.0f xz:%.0f,%.0f %s w%s air%s ground%.1f natural%.1f tr%d %s | %s | %s" % (d["start"], d["L"], *d["xz"], "" if d["mapped"] else "GUESS", d["water"], "-" if d["air"] is None else round(d["air"], 1), d["mean"], d["natural"], len(d["decks"]), ",".join(sorted({x[1] for x in d["decks"]})), sorted(rd)[:3], sorted(st, key=str)[:2]))
    F = defaultdict(list)
    for r, d in zip(rows, D):
        w = works.get(round(d["start"]), {})
        if works: d["water"] = w.get("water"); d["air"] = None if d["water"] is None else d["ground"]*0+[p for p in r["tracks"][0]["points"]][len(r["tracks"][0]["points"])//2][2]-d["water"]
        need = 1.9; s = r["span"]; n = len(r["tracks"])
        if any(x[1] == "slab" for x in d["decks"]) and not works: F["plank deck and wall piers, no type"].append((d["L"], d))
        if d["mean"] < need: F["deck lies in the ground"].append((need-d["mean"], d))
        if d["air"] is not None and d["air"] < need: F["deck lies in the water"].append((need-d["air"], d))
        roads = [w for w in d["ways"] if w["kind"] == "road" and w["inside"] and w["y"] is not None and w["y"] < w["rail"]+1.5 and w["tags"].get("tunnel", "no") == "no"]
        low = [w for w in roads if .9 < w["rail"]-w["y"] < 4.3]; level = [w for w in roads if w["rail"]-w["y"] <= .9]
        if level: F["road runs through the deck"].append((1, d))
        elif low: F["no headroom for the road below"].append((4.3-min(w["rail"]-w["y"] for w in low), d))
        if any(w["angle"] < 65 for w in roads): F["road crosses askew"].append((90-min(w["angle"] for w in roads), d))
        st = [w for w in d["ways"] if w["kind"] == "stream" and w["inside"]]
        if st and min(w["angle"] for w in st) < 65 and not (works and "turn" in works.get(round(d["start"]), {})): F["stream crosses askew, piers square"].append((90-min(w["angle"] for w in st), d))
        if not st and not roads and d["water"] is None: F["nothing passes below"].append((d["L"], d))
        # abutments: a beam as wide as the section, 3 m long
        ab = [p for p in r["parts"] if p[1] == "b" and p[0] == "concrete" and p[4] >= 8.0 and p[5] > 2.0]
        if works: ab = [1]*sum(v >= .5 for v in works.get(round(d["start"]), {}).get("wall", [3, 3]))
        if len(ab) < 2: F["an end without abutment"].append((2-len(ab), d))
        long = [t for t in r["tracks"]]
        piers = [p for p in r["parts"] if p[1] == "x" and p[0] in ("concrete", "bridge_masonry") and p[3][1] > 1.6 and p[3][0] >= .9]
        if works: piers = works.get(round(d["start"]), {}).get("joints", [])
        if d["L"] > 32 and not piers: F["over 32 m without a pier"].append((d["L"], d))
    for k, v in sorted(F.items(), key=lambda kv: -len(kv[1])):
        print("%4d  %s" % (len(v), k))
        want = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--list=")]
        for amount, d in sorted(v, key=lambda x: -x[0])[: (400 if k in want else 5)]:
            print("        %.1f  at %.0f L%.0f tr%d xz:%.0f,%.0f ground %.1f air %s" % (amount, d["start"], d["L"], len(d["decks"]), *d["xz"], d["mean"], d["air"] and round(d["air"], 1)))
