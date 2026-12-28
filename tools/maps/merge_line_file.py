"""Joins two branches' changes to one line file. The files under data/routes/kerala_coast/lines are
a single line of JSON each, so git sees any two changes as a conflict; this compares them value by
value (stations and the like by their code) and takes what either side changed.

    python tools/maps/merge_line_file.py <ours> <theirs> data/routes/kerala_coast/lines/dindigul.json

<ours>, <theirs>: branches or commits; the base is their merge base. Writes the file in the working
tree; stops, naming the place, where both changed the same value to different things.
"""
import json, subprocess, sys

MISSING = object()


def git(*args):
    return subprocess.run(('git',)+args, capture_output=True, check=True).stdout.decode('utf-8')


def keyed(rows):
    """Rows by their code (or id), when every row has one and none twice."""
    for key in ('code', 'id'):
        if rows and all(isinstance(r, dict) and key in r for r in rows):
            names = [r[key] for r in rows]
            if len(set(map(str, names))) == len(names): return key
    return None


def same(a, b):
    return a is b or (a is not MISSING and b is not MISSING and json.dumps(a) == json.dumps(b))


def merge(base, ours, theirs, where, faults):
    if same(ours, theirs) or same(theirs, base): return ours
    if same(ours, base): return theirs
    if all(isinstance(v, dict) for v in (base, ours, theirs)):
        out = {}
        for k in list(ours)+[k for k in theirs if k not in ours]:
            v = merge(base.get(k, MISSING), ours.get(k, MISSING), theirs.get(k, MISSING), f'{where}/{k}', faults)
            if v is not MISSING: out[k] = v
        return out
    if all(isinstance(v, list) for v in (base, ours, theirs)):
        key = keyed(ours)
        if key and keyed(theirs) == key and keyed(base) == key:
            b, o, t = ({str(r[key]): r for r in rows} for rows in (base, ours, theirs))
            order = [str(r[key]) for r in (theirs if [str(r[key]) for r in ours] == [str(r[key]) for r in base] else ours)]
            order += [k for k in list(o)+list(t) if k not in order]
            rows = [merge(b.get(k, MISSING), o.get(k, MISSING), t.get(k, MISSING), f'{where}/{k}', faults) for k in order]
            return [r for r in rows if r is not MISSING]
        if len(base) == len(ours) == len(theirs):
            return [merge(b, o, t, f'{where}/{i}', faults) for i, (b, o, t) in enumerate(zip(base, ours, theirs))]
    faults.append(where)
    return ours


def main():
    ours, theirs, path = sys.argv[1:4]
    base = git('merge-base', ours, theirs).strip()
    texts = [git('show', f'{rev}:{path}') for rev in (base, ours, theirs)]
    faults = []
    out = merge(*[json.loads(t) for t in texts], '', faults)
    if faults: sys.exit('Both sides changed: '+', '.join(faults))
    text = json.dumps(out, ensure_ascii=False, separators=(',', ':'))+('\n' if texts[1].endswith('\n') else '')
    with open(path, 'w', encoding='utf-8', newline='') as f: f.write(text)
    print(path, 'joined:', ours, '+', theirs)


if __name__ == '__main__': main()
