"""The filled weekday, checked from the files alone:  python test_fill.py --before=<plan of the weekday> --before-rows= --after=<plan filled> --after-rows= --weekday=Fr [--push=5]
and the small functions of weekday.py on made cases. Published times are not in the repository, so the plans stay in the scratch folder."""
import collections, json, sys
import weekday as W

arg = dict(a[2:].split("=", 1) for a in sys.argv[1:]); bad = 0


def ok(name, right, more=""):
    global bad
    if not right:
        bad += 1; print("FAILED", name, more)


row = lambda **k: {"key": "1", "evidence": "pattern", "times": {"A": "00:10", "B": "23:50"}, "why": "", **k}
r = W.published(row(why="35 minutes later than published, clear of another that shares its path on other days"))
ok("a shifted train gets its own times back, across midnight too", r["times"] == {"A": "23:35", "B": "23:15"} and r["evidence"] == "published", r)
r = W.published(row(why="Pilgrim special. 20 minutes earlier than published, clear of another that shares its path on other days"))
ok("the other way round, and the rest of the note stays", r["times"] == {"A": "00:30", "B": "00:10"} and r["why"].startswith("Pilgrim special"), r)
x = row(why="The real train ends at Dindigul, which has no depot: carried on to Tiruchirappalli"); ok("one that was not merely shifted is left as it is", W.published(x) is x)
if "after" in arg:
    J = lambda f: json.load(open(f, encoding="utf-8")); A, B = J(arg["before"])["trains"], J(arg["after"])["trains"]; RA, RB = ({r["key"]: r for r in J(arg[k])["services"]} for k in ("before-rows", "after-rows"))
    ok("every row has a plan", all(k in B for k in RB), [k for k in RB if k not in B]); lost = [k for k in A if k not in B]; ok("nobody of the weekday is lost", not lost, lost)
    ok("no row of the weekday was changed", all({**RB[k]} == {**RA[k]} for k in RA if k in A), [k for k in RA if k in A and RB[k] != RA[k]][:5])
    twice = [k for k, n in collections.Counter(r["forms"] for r in RB.values() if r.get("forms")).items() if n > 1]; ok("no train is formed by two", not twice, twice)
    new = [RB[k] for k in RB if k not in RA and RB[k]["why"] != "The train of the evening before, on the way when the day begins"]; ok("what was added is real, with its days read, and does not run on this weekday", all(r["evidence"] != "invented" and r["runs"]["days"] and arg["weekday"] not in r["runs"]["days"] and r["runs"]["days"] != "daily" for r in new), [r["key"] for r in new if r["evidence"] == "invented"])
    real = [k for k in A if RA[k]["evidence"] == "published" and k in B]; moved = {k: max(abs(B[k]["stands"][0][3] - A[k]["stands"][0][3]), abs(B[k]["stands"][-1][2] - A[k]["stands"][-1][2])) / 60 for k in real}; far = {k: round(v) for k, v in moved.items() if v > 10}
    print("%d added; of %d real trains %d start or end elsewhere than before, %d by more than 10 min: %s" % (len(new), len(real), sum(v > 0 for v in moved.values()), len(far), far))
print("%d FAILED" % bad if bad else "ALL PASSED"); sys.exit(bad > 0)
