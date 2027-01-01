"""One weekday made ready to be filled with real trains of other days (fill.mjs):
  weekday.py own  --model= --day=<rows of the weekday> --all=<rows of all days> --out=<rows> --more=<candidates> --weekday=Fr
      a train that was moved to be clear of another day's train gets its published times back; the candidates: real trains whose running days were read and do not have this weekday
  weekday.py copies --model= --day=<rows> --plan=<plan> --out=<rows> --weekday=Fr
      trains of the evening before that are on the way at midnight get a copy that starts where they are then (key + Y), on every line; only those that ran on that evening's weekday"""
import argparse, json, re
import chennai as C

MOVED = re.compile(r"[.;,]? ?(\d+) minutes (later|earlier) than published(, clear of another that shares its path on other days)?")


def published(row):
    """The row at its published times, if all that was done to it was a shift."""
    f = MOVED.search(row["why"]) if row["evidence"] == "pattern" else None
    if not f:
        return row
    by = int(f.group(1)) * (-1 if f.group(2) == "later" else 1)
    t = {k: (int(v[:2]) * 60 + int(v[3:]) + by) % 1440 for k, v in row["times"].items()}
    return {**row, "times": {k: "%02d:%02d" % (v // 60, v % 60) for k, v in t.items()}, "evidence": "published", "why": (MOVED.sub("", row["why"]) or "The real train, at its published times")}


def main():
    p = argparse.ArgumentParser(); p.add_argument("do", choices=("own", "copies"))
    for a in ("model", "day", "all", "plan", "out", "more", "weekday"):
        p.add_argument("--" + a)
    a = p.parse_args(); data = json.load(open(a.day, encoding="utf-8")); rows = data["services"]; have = {r["key"] for r in rows}
    if a.do == "own":
        new = [published(r) for r in rows]; print("%d of %d back at their published times" % (sum(x is not r for x, r in zip(new, rows)), len(rows)))
        more, unread = [], []
        for r in json.load(open(a.all, encoding="utf-8"))["services"]:
            if r["key"] in have or r["evidence"] == "invented" or r["key"].endswith("Y"):
                continue
            days = (r.get("runs") or {}).get("days")
            if not days or a.weekday in days.split() or days == "daily":
                unread.append(r["key"]); continue
            r = published(r); r.pop("forms", None); more.append(r)
        print("%d candidates; left out, their days are not known or have this one: %s" % (len(more), " ".join(unread) or "none"))
        json.dump({**data, "services": more}, open(a.more, "w", encoding="utf-8")); data["services"] = new
    else:
        m = C.Map(a.model)
        laid = json.load(open(a.plan, encoding="utf-8"))["trains"]; before = C.WEEK[C.WEEK.index(a.weekday) - 1]; new = []
        for r in rows:
            days = (r.get("runs") or {}).get("days")
            if r["key"] not in laid or r["key"] + "Y" in have or r["key"].endswith("Y") or r["evidence"] != "published" or r["stock"] == C.EMU or not days or days != "daily" and before not in days.split():
                continue
            c = C.under_way(m, r, laid[r["key"]]["stands"], True)
            if c:
                new.append(c)
        print("%d on the way when the day begins: %s" % (len(new), " ".join(c["key"] for c in new))); data["services"] = rows + new
    json.dump(data, open(a.out, "w", encoding="utf-8"))


if __name__ == "__main__":
    main()
