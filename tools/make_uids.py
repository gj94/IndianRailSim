"""Gives every script and shader of the project that has none its .uid file, in the engine's own
format (a random 63-bit number, base 34: a-y and 0-8, no z and no 9), without an import. Used
where --import must not run (shared .godot folders). An import may rewrite them.
    python tools/make_uids.py [--check]     --check only lists what has none
"""
import pathlib, re, secrets, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIGITS = "abcdefghijklmnopqrstuvwxy012345678"
listed = subprocess.run(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split("\n")
used = set()
for name in listed:
    if name.endswith((".uid", ".import", ".tscn", ".tres", ".godot")):
        used.update(re.findall(r"uid://[a-y0-8]+", (ROOT / name).read_text(encoding="utf-8", errors="ignore")))
here = set(listed)
for name in listed:
    if not name.endswith((".gd", ".gdshader")) or name + ".uid" in here or not (ROOT / name).exists():
        continue
    print(name)
    if "--check" in sys.argv:
        continue
    while True:
        n, text = secrets.randbits(63), ""
        while n:
            n, digit = divmod(n, len(DIGITS))
            text = DIGITS[digit] + text
        if "uid://" + text not in used:
            break
    used.add("uid://" + text)
    (ROOT / (name + ".uid")).write_bytes(("uid://" + text + "\n").encode())
