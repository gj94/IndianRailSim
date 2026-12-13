"""make_long_haul.py: writes tools/timetables/kerala_long_haul.gd, the long-haul day's
definitions (11 Dec 2026). Run from the repository root: python -I tools/timetables/make_long_haul.py

The day: every mail, superfast and Vande Bharat runs a believable long route, most of
them to or from beyond the map (north of Kozhikode, east of Coimbatore, south of
Nagercoil), as the real long-distance trains of these lines do; only the real short
expresses stay inside. Locals do the short work. Real trains guide the groups and many
of the names and times; the day itself is newly authored, not a published timetable."""
import itertools

KE = lambda o: o + ["KYJ", "KTYM", "ERN", "TCR", "PGT", "@C"]
AE = lambda o: o + ["KYJ", "ALLP", "ERS", "TCR", "PGT", "@C"]
KN = lambda o: o + ["KYJ", "KTYM", "ERN", "TCR", "SRR", "CLT", "@N"]
AN = lambda o: o + ["KYJ", "ALLP", "ERS", "TCR", "SRR", "CLT", "@N"]
S, T, N = ["@S", "NCJ", "TVC"], ["TVC"], ["TVCN"]
rows = []
def add(cls, name, stock, route, stops, out, ret, first="", last=""):
    rows.append([cls, name, stock, route, stops, [out] if out else [""], [ret] if ret else [""], first, last])
COAST_KEEP = {"AE": 5, "AN": 7}   # through expresses a day each way left on the single coast line
def coast(tag, by_coast, by_kottayam, origins, names, outs, rets, sf_every, far, souths):
    """The first COAST_KEEP[tag] by the coast, the rest by Kottayam: the real split is two to
    one for Kottayam, and with 31 expresses each way by the coast the trial day locked
    between Ernakulam and Alappuzha by mid-morning (LH1, 11 Dec 2026)."""
    k = COAST_KEEP[tag]
    group(by_coast, origins, names[:k], outs[:k], rets[:k], sf_every, far, souths)
    group(by_kottayam, origins, names[k:], outs[k:], rets[k:], sf_every, far, souths)
def group(route_of, origins, names, outs, rets, sf_every, far, souths):
    """names: (name, far end). sf_every: every nth is a superfast."""
    for k, (o, (name, end), out, ret) in enumerate(zip(itertools.cycle(origins), names, outs, rets)):
        sf = k % sf_every == 0
        add("superfast" if sf else "mail", name, "lhb" if sf or k % 2 == 0 else "icf", route_of(list(o)),
            "superfast" if sf else "mail", out, ret, souths[k % len(souths)] if o[0] == "@S" else "", end)

# South to east by Kottayam (the Chennai, Bengaluru, Hyderabad and northern flagships).
group(KE, [T, N, S], [("Kerala Express", "New Delhi"), ("Yesvantpur Express", "Yesvantpur"), ("Island Express", "KSR Bengaluru"),
    ("Chennai Mail", "Chennai Central"), ("Korba Express", "Korba"), ("Pune Express", "Pune"),
    ("Sabari Express", "Secunderabad"), ("Visakhapatnam Express", "Visakhapatnam"), ("Vivek Express", "Dibrugarh"),
    ("Chennai Superfast", "Chennai Central"), ("Garib Rath", "Yesvantpur"), ("Gurudev Express", "Shalimar"),
    ("Aronai Express", "Silchar"), ("Humsafar Express", "SMVT Bengaluru"), ("Himsagar Express", "Katra"),
    ("Coimbatore Express", "Coimbatore"), ("Amrit Bharat Express", "Charlapalli"), ("Hyderabad Express", "Hyderabad"),
    ("Bengaluru Express", "KSR Bengaluru"), ("Tirupati Express", "Tirupati"), ("Madras Express", "Chennai Egmore"),
    ("Mumbai Express", "Mumbai"), ("Patna Express", "Patna"), ("Hubballi Express", "Hubballi")],
    ["12:15", "12:50", "10:10", "15:00", "06:15", "08:45", "06:45", "10:05", "17:25", "17:15", "17:40", "14:25",
     "16:25", "18:20", "03:10", "05:25", "19:30", "00:45", "20:05", "21:40", "01:55", "08:10", "22:35", "13:35"],
    ["12:20", "20:10", "02:45", "02:15", "16:20", "23:25", "09:00", "07:25", "18:05", "23:00", "03:35", "10:05",
     "13:30", "00:50", "15:10", "14:30", "04:45", "05:30", "19:20", "21:10", "17:05", "06:10", "11:20", "21:30"],
    3, "", ["Kanniyakumari", "Tirunelveli", "Madurai"])
# South to east by Alappuzha.
coast("AE", AE, KE, [N, T, T, N, S], [("Mysuru Express", "Mysuru"), ("Swarna Jayanti Express", "H. Nizamuddin"), ("Shalimar Express", "Shalimar"),
    ("Raptisagar Express", "Gorakhpur"), ("Bilaspur Express", "Bilaspur"), ("Ahilyanagari Express", "Indore"),
    ("Chennai AC Express", "Chennai Central"), ("Mumbai Mail", "Mumbai"), ("Dhanbad Express", "Dhanbad"), ("Howrah Express", "Howrah")],
    ["16:45", "14:15", "11:30", "06:35", "02:40", "09:40", "19:15", "04:25", "21:20", "22:45"],
    ["00:15", "22:15", "13:10", "15:40", "08:20", "18:30", "23:40", "05:40", "03:05", "10:50"], 3, "", ["Tirunelveli"])
# South to north by Kottayam (Mangaluru, the Konkan and beyond).
group(KN, [T, T, S, N], [("Malabar Express", "Mangaluru"), ("Mangaluru Express", "Mangaluru"), ("Parasuram Express", "Mangaluru"),
    ("Garib Rath", "Mumbai"), ("Nizamuddin Express", "H. Nizamuddin"), ("Kannur Express", "Kannur"), ("Amrit Bharat Express", "Mangaluru"),
    ("Antyodaya Express", "Mangaluru"), ("Veraval Express", "Veraval"), ("Jan Shatabdi Express", "Kannur"), ("Gandhidham Express", "Gandhidham"),
    ("Bhavnagar Express", "Bhavnagar"), ("Sri Ganganagar Express", "Sri Ganganagar"), ("Lokmanya Tilak Express", "Mumbai")],
    ["18:40", "20:55", "04:10", "09:10", "00:50", "07:40", "11:20", "17:15", "13:15", "14:50", "02:30", "16:10", "21:50", "23:20"],
    ["22:15", "18:10", "08:15", "11:05", "19:00", "05:55", "09:40", "02:10", "14:10", "04:40", "12:30", "16:15", "00:20", "20:40"],
    4, "", ["Nagercoil", "Tirunelveli"])
# South to north by Alappuzha.
coast("AN", AN, KN, [T, T, N, S], [("Rajdhani Express", "H. Nizamuddin"), ("Maveli Express", "Mangaluru"), ("Sampark Kranti Express", "Chandigarh"),
    ("Humsafar Express", "Gandhidham"), ("Ernad Express", "Mangaluru"), ("Netravati Express", "Mumbai"), ("Antyodaya Express", "Mangaluru"),
    ("Jamnagar Express", "Jamnagar"), ("Nizamuddin Superfast", "H. Nizamuddin"), ("Amritsar Express", "Amritsar"),
    ("Porbandar Express", "Porbandar"), ("Rishikesh Express", "Yog Nagari Rishikesh")],
    ["19:15", "19:25", "09:10", "08:05", "03:40", "09:15", "21:25", "10:55", "14:40", "12:20", "16:35", "22:20"],
    ["15:05", "21:20", "03:00", "10:25", "11:00", "07:55", "23:10", "13:20", "06:30", "17:20", "19:45", "01:35"],
    4, "", ["Tirunelveli"])
# East to north, never south of Shoranur.
for k, ((name, a, b, cbe), out, ret) in enumerate(zip([("West Coast Express", "Mangaluru", "Chennai Central", 0), ("Chennai Mail", "Mangaluru", "Chennai Central", 0),
        ("Yesvantpur Express", "Kannur", "Yesvantpur", 0), ("Intercity Express", "Mangaluru", "", 1), ("Egmore Express", "Mangaluru", "Chennai Egmore", 0),
        ("Coimbatore Express", "Kannur", "", 1), ("Superfast Express", "Mangaluru", "Chennai Central", 0), ("Puducherry Express", "Mangaluru", "Puducherry", 0),
        ("Fast Passenger Express", "Mangaluru", "", 1), ("Kacheguda Express", "Mangaluru", "Kacheguda", 0), ("Vivek Express", "Mangaluru", "Santragachi", 0),
        ("Jabalpur Express", "Madgaon", "Jabalpur", 0), ("Tiruchirappalli Express", "Mangaluru", "Tiruchirappalli", 0), ("Night Express", "Kannur", "KSR Bengaluru", 0)],
        ["01:15", "17:15", "19:15", "14:05", "10:20", "07:30", "20:15", "11:50", "13:20", "16:45", "22:05", "02:50", "06:25", "09:05"],
        ["21:15", "03:15", "02:05", "05:45", "09:35", "13:35", "23:30", "07:35", "07:50", "11:40", "14:55", "16:35", "18:45", "00:30"])):
    sf = k % 3 == 0
    add("superfast" if sf else "mail", name, "lhb" if k % 2 == 0 else "icf", ["@N", "CLT", "SRR", "PGT", "CBE" if cbe else "@C"],
        "superfast" if sf else "mail", out, "07:50" if name == "Fast Passenger Express" else ret, a, b)
# Ernakulam and Alappuzha to the east.
for k, ((name, o, end), out, ret) in enumerate(zip([("Bengaluru Intercity", "ERS", "KSR Bengaluru"), ("Dhanbad Express", "ALLP", "Dhanbad"), ("Tatanagar Express", "ERS", "Tatanagar"),
        ("Chennai Superfast", "ALLP", "Chennai Central"), ("Karaikal Express", "ERS", "Karaikal"), ("Patna Express", "ERS", "Patna"),
        ("Antyodaya Express", "ERS", "Howrah"), ("Barauni Express", "ERS", "Barauni"), ("Bilaspur Express", "ERS", "Bilaspur"),
        ("Hatia Express", "ERS", "Hatia"), ("SMVT Bengaluru Express", "ERS", "SMVT Bengaluru"), ("Coimbatore Express", "ALLP", "Coimbatore")],
        ["09:05", "06:00", "07:15", "15:20", "22:25", "17:25", "23:25", "11:10", "13:05", "19:40", "21:05", "01:05"],
        ["12:45", "07:50", "21:25", "03:45", "01:10", "10:35", "22:45", "14:20", "16:05", "18:15", "20:25", "06:00"])):
    sf = k % 3 == 0
    add("superfast" if sf else "mail", name, "lhb" if k % 2 == 0 else "icf", ([o] if o == "ERS" else ["ALLP", "ERS"]) + ["TCR", "PGT", "@C"],
        "superfast" if sf else "mail", out, ret, "", end)
# Ernakulam, Alappuzha and Thrissur to the north.
for k, ((name, o, end), out, ret) in enumerate(zip([("Mangala Lakshadweep Express", "ERS", "H. Nizamuddin"), ("Kannur Intercity", "ERS", "Kannur"), ("Executive Express", "ALLP", "Kannur"),
        ("Millennium Express", "ERS", "H. Nizamuddin"), ("Kannur Express", "TCR", "Kannur"), ("Poorna Express", "ERS", "Pune"),
        ("Marusagar Express", "ERS", "Ajmer"), ("Okha Express", "ERS", "Okha"), ("Madgaon Express", "ERS", "Madgaon"), ("Pune Superfast", "ERS", "Pune")],
        ["13:25", "06:00", "15:50", "08:30", "07:05", "17:40", "19:50", "21:40", "10:40", "23:50"],
        ["01:50", "15:55", "06:40", "11:35", "13:55", "03:45", "08:55", "18:20", "20:05", "22:40"])):
    sf = k % 3 == 0
    add("superfast" if sf else "mail", name, "lhb" if k % 2 == 0 else "icf", {"ERS": ["ERS"], "ALLP": ["ALLP", "ERS"], "TCR": []}[o] + ["TCR", "SRR", "CLT", "@N"],
        "superfast" if sf else "mail", out, ret, "", end)
# The short expresses that really stay inside the map, one of each.
add("superfast", "Jan Shatabdi Express", "lhb", ["TVC", "KYJ", "ALLP", "ERS", "TCR", "SRR", "CLT"], "superfast", "05:55", "13:45")
add("mail", "Venad Express", "lhb", ["TVC", "KYJ", "KTYM", "ERS!", "TCR", "SRR"], "mail", "05:20", "14:20")
add("mail", "Vanchinad Express", "icf", ["ERS", "KTYM", "KYJ", "TVC"], "mail", "05:00", "17:45")
add("mail", "Guruvayur Intercity", "icf", ["TVC", "KYJ", "ALLP", "ERS", "TCR", "GUV"], "mail", "17:30", "03:25")
add("mail", "Rajya Rani Express", "icf", ["TVCN", "KYJ", "KTYM", "ERN", "TCR", "SRR", "NIL"], "mail", "21:00", "20:00")
add("mail", "Nilambur Express", "icf", ["KTYM", "ERN", "TCR", "SRR", "NIL"], "mail", "05:15", "15:15")
add("mail", "Guruvayur Express", "lhb", ["@S", "NCJ", "TVC", "KYJ", "ALLP", "ERS", "TCR", "GUV"], "mail", "22:20", "23:15", "Chennai Egmore", "")
add("mail", "Amritha Express", "icf", ["TVC", "KYJ", "KTYM", "ERN", "TCR", "SRR!", "PGT"], "mail", "20:30", "22:10")
# From beyond Nagercoil to Thiruvananthapuram and Kollam.
for (name, a, qln), out, ret in zip([("Tiruchirappalli Intercity", "Tiruchirappalli", 0), ("Anantapuri Express", "Chennai Egmore", 1), ("Madurai Express", "Madurai", 0),
        ("Tambaram Express", "Tambaram", 0), ("Punalur Express", "Madurai", 1), ("Tirunelveli Express", "Tirunelveli", 0)],
        ["12:50", "07:05", "04:10", "06:50", "16:40", "19:00"], ["11:35", "14:55", "18:20", "21:30", "05:10", "15:10"]):
    add("superfast" if "Intercity" in name else "mail", name, "icf", ["@S", "NCJ", "TVC"] + (["QLN"] if qln else []), "mail", out, ret, a, "")
# Vande Bharats: three real routes and five in their manner.
VBS = [("vb16", ["TVC", "KYJ", "KTYM", "ERN", "TCR", "SRR", "CLT", "@N"], ["QLN", "KTYM", "ERN", "TCR", "SRR", "CLT"], "05:15", "16:15", "", "Kasaragod"),
    ("vb16", ["TVC", "KYJ", "ALLP", "ERS", "TCR", "SRR", "CLT", "@N"], ["QLN", "ALLP", "ERS", "TCR", "SRR", "CLT"], "16:05", "08:45", "", "Mangaluru"),
    ("vb16", ["ERS", "TCR", "PGT", "@C"], "vb", "14:20", "10:00", "", "KSR Bengaluru"),
    ("vb8", ["TVC", "KYJ", "KTYM", "ERN", "TCR", "PGT", "CBE"], ["QLN", "KTYM", "ERN", "TCR", "PGT"], "06:30", "15:00", "", ""),
    ("vb8", ["@S", "NCJ", "TVC", "KYJ", "ALLP", "ERS", "TCR", "SRR", "CLT", "@N"], ["NCJ", "TVC", "QLN", "ALLP", "ERS", "TCR", "SRR", "CLT"], "09:30", "11:30", "Madurai", "Mangaluru"),
    ("vb8", ["@N", "CLT", "SRR", "PGT", "@C"], ["CLT", "SRR", "PGT", "CBE"], "06:00", "14:30", "Mangaluru", "Chennai Central"),
    ("vb8", ["@S", "NCJ", "TVC", "KYJ", "KTYM", "ERN", "TCR", "SRR", "CLT", "@N"], ["NCJ", "TVC", "QLN", "KTYM", "ERN", "TCR", "SRR", "CLT"], "13:10", "05:30", "Tirunelveli", "Kannur"),
    ("vb16", ["TVC", "KYJ", "KTYM", "ERN", "TCR", "PGT", "@C"], ["QLN", "KTYM", "ERN", "TCR", "PGT", "CBE"], "13:40", "07:00", "", "KSR Bengaluru")]
for stock, route, stops, out, ret, a, b in VBS:add("vb", "Vande Bharat", stock, route, stops, out, ret, a, b)
express = len(rows)
def gd(v):
    if isinstance(v, list):return "[" + ",".join(gd(x) for x in v) + "]"
    return '"%s"' % v
body = ",\n".join("\t" + gd(r) for r in rows)
open("tools/timetables/kerala_long_haul.gd", "w", encoding="utf-8", newline="\n").write('''extends RefCounted
## Kerala Long Haul (11 Dec 2026): an operating day planned from scratch for the whole map.
## GENERATED by tools/timetables/make_long_haul.py: change that, not this.
##
## Every mail, superfast and Vande Bharat runs a believable long route, most to or from
## beyond the map, as the real long-distance trains of these lines do (in the Round the
## Clock day 64 of 152 mails and 26 of 56 superfasts ran only Thiruvananthapuram-Ernakulam,
## starting and ending at the two busiest terminals). Two in three of the trains between
## the south and Ernakulam go by Kottayam and Ernakulam Town, as in life. Locals do the
## short work. Punctuality aimed at, by class: Vande Bharat 10 min, superfast 20, mail 30.
## Not a published Indian Railways timetable.
const Base := preload("res://tools/timetables/kerala_round_the_clock.gd")
const TERMINALS := {"TVC": 3, "ERS": 4, "QLN": 4}
const HOLDS_AS_SLACK := {"coast_line": false, "nagercoil_line": false, "double_line": false}
const STAND_CAPS := {"halt": [0, 0, 0], "wayside": [0, 0, 0], "loop": [15, 10, 5], "major": [30, 15, 10]}
const BOOKING := {"physics": true, "allowance": .07, "phase_precedence": 50,
	"planner": {"signal_headway": true, "hold_once": true, "leg_margin_out": 120.0,
		"stand_caps": STAND_CAPS, "cap_retime": true, "cap_journey": true, "fresh_holds": 50.0, "shared_run_holds": true, "caught_start": true,
		"cap_journey_per": 1800.0, "cap_cost": 4.0, "single_face_limits": true, "vb_clear_more": 270.0, "dispatch_loops": true, "loop_capacity": true, "cap_retime_wide": true, "drop_long_hold": 1860.0}}
const PLANNER := {}
## The two full-length locals, Kozhikode to Nagercoil Jn by Kottayam: by day south from
## Kozhikode, overnight north from Nagercoil Jn (the user, 9 Dec 2026: "a couple of local
## services running full map length"). Planned last, as the trains the expresses pass, with
## the long local's settings of the Round the Clock day (path_planner.gd long_budget_per,
## seek_passes, long_cap_tolerance); left out if they cannot be had within the caps.
const DAY_CAPACITY := "full"
const CAPACITY := {"full": {"routes": [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["10:20"],["18:30"],"",""]],
	"planner": {"drop_optional": true, "long_budget_per": 10800.0, "seek_passes": 1800.0, "long_cap_tolerance": 420.0}}}
const MOVES := {}
const SINGLE_LEGS := []
const FREE := []
const CUT := []
const GENERAL_TERMINALS := {"SRR": 5, "PGT": 3, "CBE": 4, "NIL": 2, "GUV": 2}
## The locals of the lines of the Round the Clock day (its rows of local classes; the
## first row's first southbound train is K1, the default playable service).
const PATTERN := [
	["local","ERS","NCJ",["07:05"],["16:05"]],
	["local","ERS","QLN",["04:35","06:55","10:05","13:55","17:05"],["05:25","08:25","11:55","15:35","18:35"]],
	["local","ALLP","QLN",["04:45","08:05","12:25","17:15"],["05:50","09:05","13:35","18:25"]],
	["local","QLN","NCJ",["06:25","10:15","14:35","20:25"],["07:15","11:25","16:05","21:15"]],
	["local","ALLP","QLN",["05:55","12:55"],["06:35","14:15"]],
	["k_local","KTYM","QLN",["09:35","16:15","19:25"],["11:10","17:35","21:10"]],
	["local","QLN","TVC",["05:25","06:45","07:35","09:15","11:05","13:25","15:05","16:55","18:15","21:05"],["05:15","06:55","08:15","09:55","12:15","14:05","16:35","17:55","19:35","22:05"]],
	["local","TVC","NCJ",["04:55","06:15","07:45","09:25","11:15","13:05","14:55","16:45","18:55","21:25"],["05:05","06:35","08:25","10:15","12:05","14:25","16:15","18:05","19:45","22:15"]],
	["local","ERS","ALLP",["05:35","07:25","10:55","13:35","16:45","19:55"],["06:15","08:55","12:35","15:25","18:15","21:35"]],
	["k_local","ERS","KTYM",["05:05","07:35","10:25","13:45","17:35","20:25"],["06:05","08:45","11:35","15:05","18:55","21:45"]],
	["k_local","KTYM","QLN",["05:55","09:05","14:35","18:35"],["06:55","11:05","16:05","19:55"]],
	["k_local","ERS","KYJ",["08:15","12:05","15:55"],["07:35","11:25","16:35"]],
	["n_local","CLT","SRR",["04:55","06:45","09:05","12:05","15:05","17:25","20:15"],["05:25","07:35","10:15","13:25","16:05","18:15","21:05"]],
	["n_local","SRR","ERS",["04:45","06:35","08:55","11:55","15:25","17:35","20:05"],["05:45","07:55","10:35","13:15","16:15","18:45","21:25"]],
	["n_local","TCR","ERS",["05:55","08:15","13:55","18:05","21:15"],["06:55","11:05","15:35","19:55","22:05"]],
	["local","QLN","TVC",["19:35","22:35","20:45"],["20:55","23:25","21:35"]],
	["local","QLN","TVC",["22:05","03:55","19:15","23:15"],["23:05","04:15","20:15","22:45"]],
	["k_local","ERS","KTYM",["22:15"],["22:55"]],
	["n_local","SRR","ERS",["22:35","03:45"],["23:15","04:05"]],
	["n_local","CLT","SRR",["22:45"],["23:35"]]]
const EXTRA_PATTERN := [
	["n_local","CLT","SRR",["10:35","18:55"],["11:45","19:35"]],
	["n_local","SRR","ERS",["13:45","19:05"],["09:25","14:45"]],
	["n_local","TCR","ERS",["10:45","16:25"],["09:05","17:25"]],
	["k_local","ERS","KTYM",["12:15","15:45"],["13:25","16:55"]]]
## %d express rows (each a pair, out and back), then the stopping trains of the further lines
## (the full-length locals wait until the day is stable: the planner could not thread them).
const ROUTES := [
%s,
	["local","MEMU","memu3",["ERS","TCR","SRR!","PGT"],"all",["05:50","15:40"],["09:20","19:15"],"",""],
	["local","Passenger","icf",["SRR","PGT","CBE"],"all",["10:05"],["14:15"],"",""],
	["local","MEMU","memu3",["SRR","PGT","CBE"],"all",["05:35","12:20","17:45"],["07:50","13:05","19:30"],"",""],
	["local","MEMU","memu3",["PGT","SRR","NIL"],"all",["05:30"],["17:05"],"",""],
	["local","MEMU","memu3",["SRR","NIL"],"all",["09:10","14:20","16:30","18:00","20:35"],["03:10","05:30","07:00","12:00","18:45"],"",""],
	["local","Passenger","icf",["TCR","GUV"],"all",["06:10","12:40","18:35"],["03:25","09:15","13:40"],"",""],
	["local","Passenger","icf",["ERS","TCR","GUV"],"all",["07:20","17:25"],["10:30","20:05"],"",""]]
''' % (express, body))
import collections
c = collections.Counter(r[0] for r in rows)
print("express rows", express, dict(c), "-> trains", 2 * express)
