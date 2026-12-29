"""What a run was made of: map, dispatcher and pack, written beside it as made_of.json so that runs of different
makes are never compared by mistake. day_pieces.py and disturbed_days.py write it; trial_board.py reads it.

  py -I tools/whole_map/made_of.py <run folder> [<run folder> ...]        what they were made of

A part is known by its content (the hash git has for the files); the commit beside it is the last that touched
them, for reading. Files changed and not committed are said so."""
import hashlib
import json
import os
import subprocess
import sys

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# The map is what is laid out; the dispatcher is the rest of the simulation, with its native library.
PARTS = {"map": ["data/routes", "sim/layouts"], "dispatcher": ["sim", "tools/native", "disruptions", ":(exclude)sim/layouts"]}


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True, encoding="utf-8").stdout.strip()


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()[:12] if os.path.exists(path) else "none"


def now(pack, environment=None, at="HEAD", library=None):
    """`at`, `library`: for a run started from an earlier commit, written down afterwards."""
    out = {"commit": git("log", "-1", "--format=%h", at)}
    for part, paths in PARTS.items():
        listed = git("ls-tree", "-r", at, "--", *[p for p in paths if not p.startswith(":")]).splitlines()
        if part == "dispatcher":
            listed = [x for x in listed if "\tsim/layouts/" not in x]
        changed = git("status", "--porcelain", "--", *paths) if at == "HEAD" else ""
        out[part] = {"commit": git("log", "-1", "--format=%h", at, "--", *paths) + ("+changed" if changed else ""),
                     "content": hashlib.sha256(("\n".join(listed) + changed).encode()).hexdigest()[:12]}
    out["dispatcher"]["library"] = library or sha(os.path.join(ROOT, ".local", "native_bin", "railcore.dll"))
    pack = os.path.abspath(pack)
    inside = os.path.normcase(pack).startswith(os.path.normcase(ROOT))
    made = git("log", "-1", "--format=%h", "--", pack) if inside else ""
    if made and git("status", "--porcelain", "--", pack):
        made += "+changed"
    out["pack"] = {"commit": made or "not in git", "content": sha(pack), "file": os.path.basename(pack)}
    out["map"]["signature"] = (json.load(open(pack, encoding="utf-8")).get("layout_signature") or "")[:8]
    out["map"]["environment"] = environment or {}
    return out


def write(folder, pack, environment=None, at="HEAD", library=None):
    json.dump(now(pack, environment, at, library), open(os.path.join(folder, "made_of.json"), "w", encoding="utf-8"), indent=1)


def read(path):
    path = os.path.join(path if os.path.isdir(path) else os.path.dirname(path), "made_of.json")
    return json.load(open(path, encoding="utf-8")) if os.path.exists(path) else None


def key(made, part):
    """What must be equal for two runs to be of one make."""
    if made is None:
        return None
    return tuple(str(made[part].get(k)) for k in ("content", "library", "signature", "environment"))


def words(made, part):
    if made is None:
        return "not noted"
    if part == "pack" and made[part]["commit"] == "not in git":     # a copy given to a run: its content says which
        return f"{made[part]['file']} {made[part]['content']}"
    return made[part]["commit"] + (f" ({made[part]['signature']})" if part == "map" else "")


if __name__ == "__main__":
    for p in sys.argv[1:]:
        m = read(p)
        print(f"{p}: " + ", ".join(f"{part} {words(m, part)}" for part in ("map", "dispatcher", "pack")))
