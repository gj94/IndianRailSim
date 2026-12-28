"""Writes docs/whats-new.md: every build with its date, one line and a link to its notes.

Run after a build's notes are written:  py tools/whats_new.py
Titles come from the notes' first line; where that has none, from docs/builds.md.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
DATE = r"\d{1,2} [A-Z][a-z]+ 20\d\d"
builds = {}
for line in (DOCS / "builds.md").read_text(encoding="utf8").splitlines():
    m = re.match(r"## R(\d+)\s*[—:-]+\s*(.+)", line)
    if m:
        date = re.search(DATE, m[2])
        builds[int(m[1])] = (re.sub(r"\s*\([^()]*20\d\d[^()]*\)\s*$", "", m[2]).strip(), date and date[0])
builds[47] = (builds.get(47, ("",))[0], "25 October 2026")  # the day its notes were written
rows = []
for path in DOCS.glob("r*-release-notes.md"):
    n = int(re.match(r"r(\d+)", path.name)[1])
    head = next(l for l in path.read_text(encoding="utf8").splitlines() if l.startswith("#"))
    date = re.search(DATE, head)
    title = re.sub(r"\s*\([^()]*20\d\d[^()]*\)\s*$", "", head.lstrip("# "))
    title = re.sub(rf"^R{n}\s*(release notes)?\s*[—:-]*\s*", "", title).strip()
    other = builds.get(n, ("", None))
    title = title or other[0] or "see the notes"
    rows.append((n, title[0].upper() + title[1:], (date and date[0]) or other[1] or "", path.name))
rows.sort(reverse=True)
out = ["# What's new", "", "Every build with notes, newest first. Each number opens that build's notes.", ""]
month = None
for n, title, date, name in rows:
    m = " ".join(date.split()[1:]) or month
    if m != month:
        out += ["", f"## {m}", "", "| Build | Date | What came |", "|---|---|---|"]
        month = m
    out.append(f"| [R{n}]({name}) | {' '.join(date.split()[:2])} | {title.rstrip('.')} |")
(DOCS / "whats-new.md").write_text("\n".join(out).replace("\n\n\n", "\n\n") + "\n", encoding="utf8", newline="\n")
print(len(rows), "builds;", "without a date:", [r[0] for r in rows if not r[2]], "without a title:", [r[0] for r in rows if r[1].startswith("See the")])
