extends RefCounted
## Kerala Round the Clock (3 Dec 2026): a new authored operating day of 356
## services for the whole map (Kozhikode to beyond Nagercoil, and the Kottayam
## line), planned from scratch by tools/timetables/kerala_overtakes.gd's path
## planner in free mode. Not a published Indian Railways timetable.
##
## Not derived from the Coastal Overtakes day: every departure here is new (all on
## :05/:15/:25/:35/:45/:55). The night is far busier than in that day: long-distance
## mail, superfast and via-Kottayam trains run through it in both directions, and
## the first locals start before 05:00 with the last after 22:00.
##
## Rows: [pattern, first, last, southbound departures, northbound departures], as
## in kerala_overtakes.gd. Departures are at the first point in the running
## direction (portal entry times for NORTH/SOUTH). A southbound via-Kottayam time
## ("kottayam", "kottayam_sf") is the time at Kayamkulam; the generator moves its
## Ernakulam departure earlier by the running time over the Kottayam line.
## The first local row's first southbound train is K1, the default playable service.
## Terminals whose platforms the planner fills (4 Dec 2026): code -> most trains
## on its platforms at once, counting a starting rake from 12 minutes before it
## leaves and an arriving one for 8 minutes after (path_planner.gd
## terminal_capacity). Thiruvananthapuram Central has five platforms but in the
## made day its depot rakes waited (up to an hour) whenever four were booked at
## once; Ernakulam's starters waited at five or six.
## Kollam (10 Dec 2026, the hub pass): 40 trains start there, and all were booked on platforms
## 3 and 4 of its six; as a terminal its platforms are filled like the other two's.
const TERMINALS := {"TVC": 3, "ERS": 4, "QLN": 4}
## Where each planned hold is booked as time in hand before its call rather than
## as dwell (kerala_overtakes.gd holds_as_slack): a train on time still stands
## until its booked departure, but a late one leaves after its passenger dwell
## instead of standing a hold whose crossing or overtake has already gone by.
## "coast_line" and "nagercoil_line": calls with single line on either side,
## Ernakulam-Ambalappuzha and Thiruvananthapuram Central southwards, where the
## holds are crossings: in the made day late trains stood 177 such holds
## (16.7 h). "double_line": the overtake loops, where a late train standing its
## hold was still overtaken in 144 of 259 such stands.
## All off (4 Dec 2026): in trial days slack on every line took 66 overtakes
## away; with slack on both single lines the normal day stopped at 00:12 in a
## standoff at Thiruvananthapuram Central (S019 waiting for the single line
## south, which L078 held while it waited for a platform there); and with slack
## on the coast line K1's ten-minute delay at 07:30 was absorbed at Ezhupunna,
## so the delayed day was the normal day again from 08:58.
const HOLDS_AS_SLACK := {"coast_line": false, "nagercoil_line": false, "double_line": false}
## Caps on one booked hold by kind of station and class of train (minutes beyond the
## dwell: local, mail, superfast and Vande Bharat), from docs/timetable-realism.md
## (being overtaken: loop 15/10/5, major 20/15/10; never held at a halt or a wayside
## station). Used by the planner's stand_caps when BOOKING.planner names them.
const STAND_CAPS := {"halt": [0, 0, 0], "wayside": [0, 0, 0], "loop": [15, 10, 5], "major": [20, 15, 10]}
## Running times (7 Dec 2026, docs/new-day.md, "Running times from physics"): each
## run from one stop to the next booked at the train's technical minimum running
## time (the sim's own physics and driver, as the timetable checks work it out,
## tools/timetables/physics_booking.gd) plus `allowance`, a share of it for recovery
## (7 %: the checks' recommendation, about a typical stop's passenger overrun on a
## typical run between stops). With it, the planner (path_planner.gd) keeps trains
## the same way apart at the block signals of the plain line as the checks do
## (signal_headway), holds a train for one ahead once, at a call (hold_once), and
## lets a train run out over a single leg two minutes after one has come in
## (leg_margin_out). Empty: the share of line speed of kerala_overtakes.gd
## RUNNING_SHARE, as before.
## The halts pass (8 Dec 2026, docs/new-day.md "Realistic halts"): the new day's mails and
## superfasts planned among the day's own by precedence (phase_precedence), each hold under
## the caps of its kind of station (stand_caps, STAND_CAPS), a train still over a cap tried
## up to 30 min earlier or later (cap_retime), stale holds dropped for locals (fresh_holds),
## holds only where two trains' ways have met (shared_run_holds), and a train caught before
## any loop started behind the other (caught_start).
const BOOKING := {"physics": true, "allowance": .07, "phase_precedence": 50,
	"planner": {"signal_headway": true, "hold_once": true, "leg_margin_out": 120.0,
		"stand_caps": STAND_CAPS, "cap_retime": true, "cap_journey": true, "fresh_holds": 50.0, "shared_run_holds": true, "caught_start": true}}
## Named variants of the day (8-9 Dec 2026, the capacity pass; the author tool's
## --capacity=<name>, never the pack until adopted): route rows added after the day's own
## (ids follow theirs), moves / free / cut on top of the day's, BOOKING and planner
## settings over the day's.
## Full-length locals: the map's two farthest termini a local's stock can run between,
## from the stations' own kilometres: Coimbatore Jn to Nagercoil Jn via Shoranur (where it
## changes ends) and Alappuzha, 482 km; Kozhikode to Nagercoil Jn via Kottayam, 469 km.
## They call at every station but the railway's halts (the pack takes 64 stops a train),
## and at Mannanur and Kaniyapuram, where the checks find no through route from the
## call before (the road it is received on there).
const FULL_LENGTH := [
	["local","Passenger","icf",["CBE","PGT","MNY","SRR!","TCR","ERS","ALLP","KYJ","KXP","TVC","NCJ"],"stations",["04:40"],["05:10"],"",""],
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20"],["06:00"],"",""]]
## More services where the line is quiet (y4's trains an hour at each station, both ways,
## by hour): Ernakulam-Thrissur 3-6 from 10:00 to 17:00, Kozhikode-Shoranur 2-6 at
## Tirur, the Palakkad line 0-3 at Palakkad.
const QUIET_GAPS := [
	["local","MEMU","memu3",["ERS","TCR"],"all",["11:40","13:20","15:00"],["12:50","14:30","16:10"],"",""],
	["local","MEMU","memu3",["CLT","SRR"],"all",["09:40","13:40"],["11:50","15:50"],"",""],
	["local","MEMU","memu3",["SRR","PGT"],"all",["08:30","16:20"],["09:40","17:30"],"",""]]
## The Coimbatore pair by Kottayam too: by Alappuzha the coast single line booked it
## 125 min of crossings northbound (z3).
const FULL_LENGTH_K := [
	["local","Passenger","icf",["CBE","PGT","MNY","SRR!","TCR","ERN","KTYM","KYJ","KXP","TVC","NCJ"],"stations",["04:40"],["05:10"],"",""],
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20"],["06:00"],"",""]]
## Kozhikode-Nagercoil Jn both ways round (no change of ends): by Alappuzha and by Kottayam.
## The Coimbatore pair changes ends at Shoranur and is then received at two stations on a
## road the checks find no way on from (no_route).
const FULL_LENGTH_CLT := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERS","ALLP","KYJ","TVC","NCJ"],"stations",["04:40"],["05:10"],"",""],
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20"],["06:00"],"",""]]
## The same with more candidate departures: drop_optional keeps those that fit the caps.
const FULL_LENGTH_TRY := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERS","ALLP","KYJ","TVC","NCJ"],"stations",["04:40","10:40"],["05:10","11:10"],"",""],
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20","09:20","12:20"],["06:00","10:00","13:00"],"",""]]
## More candidates for quiet hours (left out by drop_optional where they do not fit).
const QUIET_MORE := [
	["local","Passenger","icf",["TCR","GUV"],"all",["10:30","15:30"],["11:30","16:30"],"",""],
	["local","MEMU","memu3",["SRR","NIL"],"all",["11:30"],["13:00"],"",""],
	["local","MEMU","memu3",["CLT","SRR"],"all",["07:30","18:30"],["08:20","19:40"],"",""],
	["local","MEMU","memu3",["ERS","TCR"],"all",["19:30"],["20:40"],"",""],
	["local","MEMU","memu3",["PGT","CBE"],"all",["11:00"],["12:30"],"",""],
	["local","MEMU","memu3",["KYJ","QLN"],"all",["13:10"],["14:20"],"",""]]
## The variant the day is authored with ("": none, the day as above).
const DAY_CAPACITY := "z22"
## z10's full-length locals by Kottayam with the northbound one moved off the morning at
## the south end (z6/z10's delayed days: from Nagercoil at 06:20 it met the morning's
## starters at the Central and Kollam, and the expresses it delayed there held L015 30 min
## at Varkala); southbound as z10.
const FULL_LENGTH_A := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20","09:20","12:20"],["05:00","",""],"",""]]
const FULL_LENGTH_B := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["05:20","09:20","12:20"],["07:30","",""],"",""]]
## QUIET_MORE without the evening Ernakulam Jn-Thrissur MEMU (z10's K1-held days: its depot
## run at Ernakulam Jn crossed L087's start route at 19:20, 35 min).
const QUIET_MORE_B := [
	["local","Passenger","icf",["TCR","GUV"],"all",["10:30","15:30"],["11:30","16:30"],"",""],
	["local","MEMU","memu3",["SRR","NIL"],"all",["11:30"],["13:00"],"",""],
	["local","MEMU","memu3",["CLT","SRR"],"all",["07:30","18:30"],["08:20","19:40"],"",""],
	["local","MEMU","memu3",["PGT","CBE"],"all",["11:00"],["12:30"],"",""],
	["local","MEMU","memu3",["KYJ","QLN"],"all",["13:10"],["14:20"],"",""]]
## The density pass (9 Dec 2026, evening; the user: the full-length locals to meet more
## overtakes, two full-length mails, one of each overnight). Candidates to read from the
## plan (z20x: every one that fits the caps is kept, on top of z16's day unchanged).
const MAIL_TRY := [
	["mail","Express","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"mail",["06:10","13:10","20:10","22:40"],["05:40","12:40","19:40","22:10"],"",""],
	["mail","Express","icf",["CLT","SRR","TCR","ERS","ALLP","KYJ","TVC","NCJ"],"mail",["08:40","15:40","21:20"],["08:10","15:10","20:50"],"",""]]
const LOCAL_TRY := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["11:30","14:30","17:30","19:30","21:30","23:00"],["10:30","13:30","16:30","18:30","20:30","22:30"],"",""]]
## The picks from z20x (e1): the day mail south at 13:10 and the night mail north at 22:10 (the
## daytime northbound mails all came out over the caps); the locals offered by day south and by
## night north, planned last, with a budget of waiting for their length (long_budget_per).
const MAIL_PICK := [
	["mail","Express","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"mail",["13:10"],["22:10"],"",""]]
const LOCAL_PICK := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["09:20","11:30"],["18:30","20:30"],"",""]]
## The full-length locals where the expresses pass them (e3's slot table): by day south from
## Kozhikode about 10:20, overnight north from Nagercoil Jn about 18:30; planned last.
const LOCAL_FINAL := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["10:20"],["18:30"],"",""]]
## The spacing pass (10 Dec 2026; the user: "space things better, increase overtakes but not club
## them together; waiting is less of an issue if spread out"): shorter stands (a loop 10 min for
## a local or a mail, a major station 15), as many of them as the journey takes, and the
## overnight full-length local offered at three times.
const STAND_CAPS_SHORT := {"halt": [0, 0, 0], "wayside": [0, 0, 0], "loop": [10, 10, 5], "major": [15, 15, 10]}
const LOCAL_SPACED := [
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",["10:20"],["18:30"],"",""],
	["local","Passenger","icf",["CLT","SRR","TCR","ERN","KTYM","KYJ","TVC","NCJ"],"stations",[""],["20:30"],"",""]]
## The user's limits (10 Dec 2026, 11:40): a local may stand 30 min at a major station and 15 at
## a minor one (20 where 15 cannot be had); the count matters: no stand for more than two trains
## to pass unless it is within those limits. Mails and faster trains as before.
const STAND_CAPS_USER := {"halt": [0, 0, 0], "wayside": [0, 0, 0], "loop": [15, 10, 5], "major": [30, 15, 10]}
const CAPACITY := {
	"z1": {"routes": FULL_LENGTH, "planner": {"cap_journey_per": 10800.0}},
	"z2": {"routes": FULL_LENGTH + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0}},
	"z3": {"routes": FULL_LENGTH, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0}},
	"z4": {"routes": FULL_LENGTH + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0}},
	"z6": {"routes": FULL_LENGTH_K + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z7": {"routes": FULL_LENGTH_CLT + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z8": {"routes": FULL_LENGTH_TRY + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z9": {"routes": FULL_LENGTH_TRY + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z10": {"routes": FULL_LENGTH_TRY + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z11": {"routes": FULL_LENGTH_TRY + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z12": {"routes": FULL_LENGTH_TRY + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true, "cap_retime_passes": 120.0}},
	"z13": {"routes": FULL_LENGTH_TRY + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true, "cap_retime_passes": 30.0}},
	"z14": {"routes": FULL_LENGTH_A + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z15": {"routes": FULL_LENGTH_B + QUIET_GAPS + QUIET_MORE, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z16": {"routes": FULL_LENGTH_B + QUIET_GAPS + QUIET_MORE_B, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z17": {"routes": FULL_LENGTH_A + QUIET_GAPS + QUIET_MORE_B, "booking": {"optional_slots": true}, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z18": {"routes": FULL_LENGTH_B + QUIET_GAPS + QUIET_MORE_B, "booking": {"optional_slots": true}, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z20x": {"routes": FULL_LENGTH_B + QUIET_GAPS + QUIET_MORE_B + MAIL_TRY + LOCAL_TRY, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
	"z21x": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_PICK, "planner": {"cap_journey_per": 7200.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 14400.0}},
	"z22": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_FINAL, "planner": {"cap_journey_per": 7200.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 10800.0, "seek_passes": 1800.0, "long_cap_tolerance": 420.0}},
	"z23": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_SPACED, "planner": {"stand_caps": STAND_CAPS_SHORT, "cap_journey_per": 1800.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 7200.0, "seek_passes": 1800.0, "long_cap_tolerance": 420.0}},
	"z24": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_SPACED, "planner": {"stand_caps": STAND_CAPS_USER, "cap_journey_per": 1800.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 7200.0, "seek_passes": 1800.0, "long_cap_tolerance": 300.0}},
	# z26 (11 Dec 2026): z24 with a slower train kept three minutes further ahead of a faster
	# one (ahead_margin): on the trial days fast trains spent 20 hours a day close behind a
	# slower train at low speed, two thirds of it running up to the booked overtake.
	# Not for use: 41 h more booked waiting, both full-length locals left out, 11 single-line
	# meetings booked, and all six trial days locked at Aroor by 15:40 (trial P3).
	"z26": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_SPACED, "planner": {"ahead_margin": 180.0, "stand_caps": STAND_CAPS_USER, "cap_journey_per": 1800.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 7200.0, "seek_passes": 1800.0, "long_cap_tolerance": 300.0}},
	# z27 (11 Dec 2026): z24 with a passed train in its loop four minutes before its passer (pass_lead).
	"z27": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_SPACED, "planner": {"pass_lead": 240.0, "stand_caps": STAND_CAPS_USER, "cap_journey_per": 1800.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 7200.0, "seek_passes": 1800.0, "long_cap_tolerance": 300.0}},
	"z25": {"routes": QUIET_GAPS + QUIET_MORE_B + MAIL_PICK + LOCAL_SPACED, "planner": {"origin_spread": true, "stand_caps": STAND_CAPS_USER, "cap_journey_per": 1800.0, "cap_cost": 4.0, "drop_optional": true, "long_budget_per": 7200.0, "seek_passes": 1800.0, "long_cap_tolerance": 300.0}},
	"z5": {"routes": FULL_LENGTH + QUIET_GAPS, "planner": {"cap_journey_per": 10800.0, "cap_cost": 4.0, "drop_optional": true}},
}
## Planner settings for this day, set by name on the path planner
## (kerala_overtakes.gd planner_tuning), e.g. {"face_limits": true} to count
## every booked stop, technical ones included, against the platform faces.
## Empty: as every day was planned before.
const PLANNER := {}
const PATTERN := [
	# Vande Bharat: daytime, whole map, both ends beyond the railway.
	["vb","NORTH","SOUTH",["05:15","07:55","10:25","13:05","15:35","18:05","20:15"],["04:55","07:25","09:45","12:35","15:05","17:35","20:05"]],
	# Superfast: long-distance, much of it through the night.
	["superfast","NORTH","TVC",["23:05","00:55","02:25","06:35","12:55","19:45"],["05:35","08:55","14:35","18:25","20:25","23:55"]],
	["superfast","NORTH","SOUTH",["00:15","04:05","09:15","16:45"],["02:45","05:05","11:05","17:15"]],
	# Mail / express.
	["mail","NORTH","TVC",["23:35","01:25","04:45","07:15","11:35","15:15","17:55","21:05"],["00:25","03:35","05:55","09:25","13:05","16:25","19:15","22:35"]],
	["mail","NORTH","SOUTH",["02:05","14:05","23:55"],["00:45","12:15","22:15"]],
	["mail","TVC","SOUTH",["01:05","04:35","10:05","14:45","19:05"],["00:05","03:15","07:05","12:45","17:25"]],
	# Via Kottayam (southbound times are at Kayamkulam).
	["kottayam","ERS","TVC",["01:55","03:35","05:15","06:55","08:25","09:55","11:25","13:05","14:45","16:25","18:05","19:45","21:35","23:25"],["01:15","03:05","04:55","06:45","08:35","10:25","12:05","13:55","15:35","17:05","18:45","20:35","22:25","23:45"]],
	["kottayam_sf","ERS","TVC",["02:45","06:25","10:15","13:45","17:15","20:55","23:55"],["00:55","05:25","09:05","12:55","16:35","19:25","22:45"]],
	["kottayam","ERS","SOUTH",["03:05","11:55","18:55"],["02:15","10:45","21:25"]],
	["intercity","ERS","TVC",["05:05","08:35","12:35","16:55","20:25"],["04:35","08:05","13:35","17:55","21:05"]],
	# Locals and MEMUs (all stations). This row's southbound train is K1.
	["local","ERS","NCJ",["07:05"],["16:05"]],
	# The hub pass (10 Dec 2026): the stopping trains turn at Kollam (the MEMU shed) and
	# Alappuzha, as the real ones do, not at Kayamkulam, where 26 started across the junction.
	["local","ERS","QLN",["04:35","06:55","10:05","13:55","17:05"],["05:25","08:25","11:55","15:35","18:35"]],
	["local","ALLP","QLN",["04:45","08:05","12:25","17:15"],["05:50","09:05","13:35","18:25"]],
	["local","QLN","NCJ",["06:25","10:15","14:35","20:25"],["07:15","11:25","16:05","21:15"]],
	["local","ALLP","QLN",["05:55","12:55"],["06:35","14:15"]],
	["k_local","KTYM","QLN",["09:35","16:15","19:25"],["11:10","17:35","21:10"]],
	["local","QLN","TVC",["05:25","06:45","07:35","09:15","11:05","13:25","15:05","16:55","18:15","21:05"],["05:15","06:55","08:15","09:55","12:15","14:05","16:35","17:55","19:35","22:05"]],
	["local","TVC","NCJ",["04:55","06:15","07:45","09:25","11:15","13:05","14:55","16:45","18:55","21:25"],["05:05","06:35","08:25","10:15","12:05","14:25","16:15","18:05","19:45","22:15"]],
	["local","ERS","ALLP",["05:35","07:25","10:55","13:35","16:45","19:55"],["06:15","08:55","12:35","15:25","18:15","21:35"]],
	# The Kottayam line's own trains.
	["k_intercity","ERS","TVC",["07:05","16:35"],["06:25","15:25"]],
	["k_local","ERS","KTYM",["05:05","07:35","10:25","13:45","17:35","20:25"],["06:05","08:45","11:35","15:05","18:55","21:45"]],
	["k_local","KTYM","QLN",["05:55","09:05","14:35","18:35"],["06:55","11:05","16:05","19:55"]],
	["k_local","ERS","KYJ",["08:15","12:05","15:55"],["07:35","11:25","16:35"]],
	# The line north of Ernakulam.
	["n_local","CLT","SRR",["04:55","06:45","09:05","12:05","15:05","17:25","20:15"],["05:25","07:35","10:15","13:25","16:05","18:15","21:05"]],
	["n_local","SRR","ERS",["04:45","06:35","08:55","11:55","15:25","17:35","20:05"],["05:45","07:55","10:35","13:15","16:15","18:45","21:25"]],
	["n_local","TCR","ERS",["05:55","08:15","13:55","18:05","21:15"],["06:55","11:05","15:35","19:55","22:05"]],
	["n_intercity","CLT","ERS",["05:55","10:25","16:35","20:45"],["06:25","12:35","17:15","21:55"]],
	# The busier night, on double line: via-Kottayam expresses and superfasts,
	# northern mails that end at Ernakulam, Kozhikode intercities, and locals on the
	# double line south of Kayamkulam (the two single lines, Ernakulam-Ambalappuzha
	# and Thiruvananthapuram-Eraniel, carry about as much as in Coastal Overtakes).
	["kottayam","ERS","TVC",["04:05","15:35","22:35","02:25","04:45","20:25","21:05","22:05","23:55","07:35","12:25"],["02:35","09:45","19:55","00:15","01:45","03:45","21:15","22:55","23:25","05:45","11:15"]],
	["kottayam_sf","ERS","TVC",["04:55","11:55","03:25","21:45","22:25","08:55"],["03:55","14:25","00:35","02:05","21:55","07:55"]],
	["mail","NORTH","ERS",["21:25","23:45","01:45"],["00:35","02:55","04:15"]],
	["n_intercity","CLT","ERS",["19:15","22:15"],["19:55","22:55"]],
	["local","QLN","TVC",["19:35","22:35","20:45"],["20:55","23:25","21:35"]],
	["local","QLN","TVC",["22:05","03:55","19:15","23:15"],["23:05","04:15","20:15","22:45"]],
	["k_local","ERS","KTYM",["22:15"],["22:55"]],
	["n_local","SRR","ERS",["22:35","03:45"],["23:15","04:05"]],
	["n_local","CLT","SRR",["22:45"],["23:35"]]]
## The new day (5 Dec 2026, docs/new-day.md): the railway with the Palakkad line to
## Coimbatore, the Nilambur and Guruvayur branches and the Shoranur and Ernakulam
## chords. Everything above keeps its numbers and is planned first, as before;
## these are numbered after it and planned after it, around it.
## More trains on the lines of the day, in the PATTERN form.
const EXTRA_PATTERN := [
	["n_local","CLT","SRR",["10:35","18:55"],["11:45","19:35"]],
	["n_local","SRR","ERS",["13:45","19:05"],["09:25","14:45"]],
	["n_local","TCR","ERS",["10:45","16:25"],["09:05","17:25"]],
	["k_local","ERS","KTYM",["12:15","15:45"],["13:25","16:55"]],
	["n_intercity","CLT","ERS",["13:15"],["08:45"]]]
## Trains over the new lines, as kerala_overtakes.gd route rows: [class, label,
## stock, waypoints in the outward direction, other calls, outward departures,
## return departures (at the first waypoint of each direction; "" none), name of
## the first end, of the last end ("" the station's)]. Waypoints: "X" calls,
## "~X" passes, "X!" calls and reverses, "@N"/"@S"/"@C" the portals beyond
## Kozhikode, Nagercoil and Coimbatore Jn. Real trains guide the patterns
## (docs/rest-of-map-stations.md); times are newly authored.
const ROUTES := [
	# Thiruvananthapuram Central's platforms are full (TERMINALS; its depot rakes
	# waited up to an hour for one in the trials): all but the Kerala and Sabari
	# Expresses start at Kochuveli (TVCN), as many real long-distance trains do.
	# Kerala to Chennai, Bengaluru and the north over the Shoranur chord, not
	# calling at Shoranur; from the Kottayam line over the Ernakulam chord, calling
	# at Ernakulam Town, not Ernakulam Jn.
	["superfast","Kerala Express","lhb",["TVC","KYJ","KTYM","ERN","TCR","PGT","@C"],"superfast",["11:25"],["06:05"],"","New Delhi"],
	["mail","Sabari Express","icf",["TVC","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["06:40"],["04:50"],"","Secunderabad"],
	["superfast","Trivandrum Mail","lhb",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"superfast",["14:50"],["01:40"],"","Chennai Central"],
	["mail","Raptisagar Express","lhb",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["16:40"],["02:15"],"","Gorakhpur"],
	["mail","Island Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["09:35"],["20:40"],"","KSR Bengaluru"],
	["vb","Vande Bharat","vb8",["ERS","TCR","PGT","@C"],"vb",["14:20"],["10:25"],"","KSR Bengaluru"],
	["superfast","Intercity Express","lhb",["ERS","TCR","PGT","@C"],"superfast",["09:10"],["18:35"],"","KSR Bengaluru"],
	# Thrissur side to Palakkad calling at Shoranur: in, change ends, out.
	["mail","Amritha Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR!","PGT"],"mail",["20:35"],["23:05"],"",""],
	["mail","Palaruvi Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR!","PGT"],"mail",["19:10"],["16:05"],"",""],
	["local","MEMU","memu3",["ERS","TCR","SRR!","PGT"],"all",["05:50","15:40"],["09:20","19:15"],"",""],
	# Kottayam line to the north calling at Ernakulam Jn: in, change ends, out.
	["mail","Venad Express","lhb",["TVCN","KYJ","KTYM","ERS!","TCR","SRR"],"mail",["05:05"],["14:35"],"",""],
	["mail","Intercity Express","icf",["TVCN","KYJ","KTYM","ERS!","TCR","GUV"],"mail",["15:30"],["06:25"],"",""],
	# Kozhikode side to Palakkad, straight through Shoranur.
	["mail","West Coast Express","lhb",["@N","CLT","SRR","PGT","@C"],"mail",["16:45"],["18:25"],"Mangaluru","Chennai Central"],
	["superfast","Chennai Mail","lhb",["@N","CLT","SRR","PGT","@C"],"superfast",["19:25"],["02:35"],"Mangaluru","Chennai Central"],
	["superfast","Superfast Express","lhb",["@N","CLT","SRR","PGT","@C"],"superfast",["21:50"],["23:35"],"Mangaluru","Chennai Central"],
	["mail","Intercity Express","lhb",["@N","CLT","SRR","PGT","CBE"],"mail",["07:20"],["14:40"],"Mangaluru",""],
	["mail","Express","icf",["@N","CLT","SRR","PGT","CBE"],"mail",["11:15"],["06:35"],"Kannur",""],
	# The Palakkad line's own stopping trains.
	["local","Passenger","icf",["SRR","PGT","CBE"],"all",["10:05"],["14:15"],"",""],
	["local","MEMU","memu3",["SRR","PGT","CBE"],"all",["05:35","12:20","17:45"],["07:50","13:05","19:30"],"",""],
	# The Nilambur branch (about 8 a day each way; crossings at Angadippuram,
	# Melattur and Vaniyambalam).
	["local","MEMU","memu3",["PGT","SRR","NIL"],"all",["05:30"],["17:05"],"",""],
	["mail","Rajya Rani Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR","NIL"],"mail",["22:50"],["20:00"],"",""],
	["mail","Express","icf",["KTYM","ERN","TCR","SRR","NIL"],"mail",["07:05"],["15:15"],"",""],
	["local","MEMU","memu3",["SRR","NIL"],"all",["09:10","14:20","16:30","18:00","20:35"],["03:10","05:30","07:00","12:00","18:45"],"",""],
	# The Guruvayur branch (about 7 a day each way).
	["local","Passenger","icf",["TCR","GUV"],"all",["06:10","12:40","18:35"],["03:25","09:15","13:40"],"",""],
	["local","Passenger","icf",["ERS","TCR","GUV"],"all",["07:20","17:25"],["10:30",""],"",""],
	["mail","Express","lhb",["TVCN","KYJ","KTYM","ERN","TCR","GUV"],"mail",["20:55"],["23:15"],"",""],
	["mail","Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","GUV"],"mail",["13:35"],["05:45"],"",""],
	# The waits pass (5 Dec 2026): the evening Guruvayur passenger (L226, last
	# among the locals, so the id stays) ends at Thrissur. Southbound from Thrissur
	# 20:40-22:00 four locals ran ahead of five expresses; on to Ernakulam it stood
	# 25 min, 52 min with its hold re-planned, 50 at Aluva moved 75 min later. The
	# branch keeps its train. The retiming pass (6 Dec 2026) runs it to Ernakulam Jn
	# again, 20 min later (MOVES): on the re-laid map with the dispatch pass's fixes
	# it ran through with 19 min of booked holds and no wait over 20 min.
	["local","Passenger","icf",["ERS","TCR","GUV"],"all",[""],["20:05"],"",""]]
## Terminals of the new lines whose platforms the planner fills for the trains above.
const GENERAL_TERMINALS := {"SRR": 5, "PGT": 3, "CBE": 4, "NIL": 2, "GUV": 2}
## The waits pass (5 Dec 2026, docs/new-day.md). Every train of the new day is
## planned from a fixed time (tools/timetables/round_the_clock_fixed_departures.json:
## the times the planner chose for the 448-service day, so a hand move stays a
## move of that train alone); MOVES shifts a train from there by whole minutes,
## its holds re-planned. Each move is for a wait named in docs/new-day.md.
const MOVES := {
	# The halts pass (8 Dec 2026): the Ernakulam Jn-D cabin leg (M093, M057, M136, M041;
	# L115 above) and Shoranur (M145, back near its R118 time: the B cabin stand-off).
	"M093": -4, "M057": -10, "M136": 8, "M041": -9, "M145": 35,
	# Four locals left Thrissur southbound within 21 min (20:39-21:00) ahead of five
	# expresses; L196 stood 61 min at Aluva. (L226, the fourth, ended at Thrissur
	# from then until the retiming pass: see its row in ROUTES and below.)
	"L196": -45,
	# Its 22-minute reversal at Ernakulam Jn fell in the 16:00-17:20 crush on the
	# D cabin leg (46 min outside Ernakulam Jn; M121 39 min behind it).
	"M134": -60,
	# Shoranur's single Thrissur leg (B cabin): opposing trains booked onto it within
	# a few minutes waited for each other once one ran late. M132 (reverses at
	# Shoranur) was booked out at 17:27 as V008 came in (17:22): 48.6 min each way.
	# The retiming pass on the re-laid map (6 Dec 2026): 20 min more. From Kollam
	# to Thiruvananthapuram North it was booked 2 h of holds (12-24 min at Kollam,
	# Paravur, Varkala, Kadakavur, Perunguzhi, Murukkampuzha) inside the evening's
	# southbound stream, and was left caught by M103 (1,370 s unresolved); it held
	# a route at Chirayinkeezhu 18 min with M101 behind it. Now 44 min of holds,
	# ahead of the stream, 134 min earlier into Thiruvananthapuram North.
	"M132": -40,
	# M015 out at 22:30 and L171 at 22:45 met V012 in (22:28; 11 min late in the
	# trial): 40.0 and 39.9 min.
	"M015": -10,
	"L171": 10,
	# The retiming pass on the re-laid map (6 Dec 2026, docs/new-day.md, "The
	# retiming pass"); each for a wait over 20 min of the baseline days.
	# L223 (Ernakulam Jn-Guruvayur) was booked to stand 36 min at Angamaly and 24 at
	# Karukutty for M122 and S051, and stood 42 min there: 15 min later it runs
	# ahead of them (booked holds 87 -> 19 min, 53 min earlier at Guruvayur).
	# The retime of 7 Dec 2026 (docs/new-day.md, "The retime after the yards"): at
	# 08:05 it ran just ahead of V002 and S002, late off the coast single line most
	# mornings, and stood 31-33 min at Angamaly or Thrissur on the delayed day (at
	# 08:32 S002 still overtook it: 32.5 min at Angamaly). An hour after the fixed
	# time it leaves at 09:15 with no hold, behind them; L186 (Ernakulam Jn-Thrissur)
	# then leaves at 09:42 instead of 09:20.
	"L223": 60,
	# Murukkampuzha has two roads; northbound trains overtaken there stand on
	# road 1, the southbound road, which the evening's southbound stream needs.
	# M147 (Thiruvananthapuram North-Guruvayur) was booked 37 min at Kazhakuttam and
	# 59 at Murukkampuzha from 21:08; an hour later it has 40 min of holds in all.
	"M147": 60,
	# M129 (Amritha) stood 33 min on Murukkampuzha's road 1 from 21:20: 12 min now.
	"M129": 15,
	# M131 (Palaruvi, northbound) was booked 61 min at Varkala, 16 at Kappil and 13
	# at Kadakavur from 19:10: an hour later, 61 min of holds in all.
	"M131": 60,
	# L225 (Ernakulam Jn-Guruvayur) ran among the evening's northbound expresses:
	# 47.7 min at Chalakudi (V010, M020, M149) and 29.7 at Thrissur (M125, M118).
	"L225": 30,
	# L144 (Ernakulam Jn-Shoranur, 21:35) stood 37.5 min at Angamaly for S020,
	# M088 and M135.
	"L144": 15,
	# L176 (Shoranur-Kozhikode, 23:15) waited 32 min to start for S020, M088, S008.
	"L176": 30,
	# Restored (cut or shortened in the waits pass), each tried alone first:
	# L226 to Ernakulam Jn again, leaving Guruvayur 20:45 (at 20:12 it waited 23-33
	# min there for a late M149 on the branch); L188 back, 20 min earlier (17:20).
	"L226": 20,
	# L188: the retime of 7 Dec 2026 moves it after L225 (one of the retiming pass's
	# untried ideas): at 17:22 it left just ahead of S006, M010 and S049 and stood
	# 22.5 min at Angamaly (38-39 min at its start on a delayed day); at 18:15 it is
	# booked 15 min at Karukutty, 60 min later into Thrissur.
	"L188": 35,
	# The retime of 7 Dec 2026 on the yards' code (docs/new-day.md, "The retime after
	# the yards"); each for a wait over 20 min of that baseline pair.
	# L068 (Nagercoil-Thiruvananthapuram Central) was booked 43 min on one of Nemom's
	# two roads (13:38-14:21): on the delayed day M020 stood 35.6 min at Balaramapuram
	# for a road there. 30 min later it has one 14-min stand (Nemom free; L069's
	# 16 min there moves to Neyyattinkara).
	"L068": 30,
	# M144 (Nilambur Road-Thiruvananthapuram North) was booked 15 min on Shoranur's
	# platform 1 from 20:49, where S011 is booked at 20:53: S011 and S053 stood 20-24
	# min outside Shoranur on the Kozhikode side. 20 min later it has no hold (L215,
	# Shoranur-Nilambur Road, crosses it on the branch and leaves 20 min later).
	"M144": 20,
	# L140 (Ernakulam Jn-Shoranur, 17:00) left among L195, M086, M010, L188 and S006
	# and stood 30.2 min at Chalakudi for M010 and S006: 10 min earlier it runs ahead
	# of them with no hold, 24 min earlier into Shoranur.
	"L140": -10,
	# M135 (Thiruvananthapuram North-Guruvayur) was booked 20 min on Murukkampuzha's
	# road 1 (the southbound main) and 12 at Chirayinkeezhu: 7 min later, no hold
	# but its reversal at Ernakulam Jn, 22 min earlier at Guruvayur.
	"M135": 15,
	# L015 (Kayamkulam-Thiruvananthapuram Central, 06:40) was booked out ahead of
	# S050, M003, S023 and M039, four southbound expresses in 15 min, with stands at
	# Karunagapalli and Sasthamkotta for them; the dispatcher held it at its start
	# instead, 30.1 min on both days. 15 min later (07:00) it runs behind them with
	# no hold. Alone, that move stalled the delayed day at 08:57 on the coast single
	# line (V001 and K1 on Mararikulam's roads, M068 let into Kalavur, V002 behind
	# it: the dispatcher's three-station gridlock, docs/new-day.md); with L005 moved
	# (below) the coast morning holds.
	"L015": 15,
	# L005 (Ernakulam Jn-Kayamkulam, 05:59) was booked 74 min at Mararikulam, 29 at
	# Kalavur and 15 at Thumpoly in the coast single line's busiest hour, a road of
	# each taken while V001, K1, M068, V002 and S002 cross there. 30 min after the
	# fixed time it leaves at 07:08 behind K1 and stands 11-21 min at Turavur,
	# Vayalar, Cherthala and Tiruvizha instead, 2 min later into Kayamkulam.
	# Running times from physics (7 Dec 2026): from 06:25 the planner now books it out at
	# 06:34, ahead of K1, with 60 min at Turavur and 40 at Vayalar (the coast morning
	# that sets off the single line's gridlock): at 07:08 it leaves behind K1 again.
	"L005": 73,
	# L012 (Kayamkulam-Ernakulam Jn, 19:25) was booked 172 min of stands on the coast
	# single line (41 at Cherthala, 32 at Turavur, 22 at Ezhupunna ...), the crossings
	# that held L089 (31.1, 41.3 min in one trial), S008 and V012 in the evening.
	# 40 min later it leaves at 20:05 with one 18-min stand at Haripad before the
	# single line, 96 min earlier into Ernakulam. L089 is then booked 48 min at
	# Mararikulam and 22 at Kalavur (it stood longer outside them before).
	"L012": 40,
	# S056 (Chennai Central-Mangaluru) was booked 11 min at Shoranur at 01:19; M014
	# was held there up to 32 min at 01:00 for it and V014. 15 min later, no hold.
	"S056": 15,
	# Running times from physics (7 Dec 2026, docs/new-day.md, "Running times from
	# physics"): the moves that clear the timetable checks' conflicts on the new timings.
	# K1 keeps 06:50 (the delayed day holds it at its booked departure, 24600): S015
	# (Shoranur-Tuticorin, from the Kozhikode portal) now reaches Ernakulam Jn 5 min
	# sooner, just ahead of K1 onto the coast single line, and K1 was planned out behind
	# it at 07:11; S014 came off the single line at 06:49:30, 30 s too late for K1.
	"S015": 5,
	"S014": -2,
	# The Ernakulam Jn-D cabin single leg: trains starting at Ernakulam Jn booked out
	# over it as one came in (the checks' single-line meets, 16 s to 2 min): out before
	# the other reaches D cabin, or after it is in.
	"M063": -3,
	"M077": -3,
	"S045": -3,
	"S043": -3,
	"M101": 8,
	"S029": 10,
	"L115": 22,
	# S048 (Kerala Express, New Delhi-Thiruvananthapuram Central) ran 2 min ahead of
	# S007 from Thrissur to Aluva (it caught S048, 44-50 s inside the block signals'
	# headway); 10 min earlier it is clear of it. S049 (Thiruvananthapuram North-Chennai
	# Central) was caught by V010 between Aluva and Thrissur after 24 min at Kottayam
	# behind L116: 30 min earlier, and free (below), it runs ahead of both.
	"S048": -10,
	"S049": -30,
	# L081 (Ernakulam Jn-Alappuzha, 07:30) was booked 48 min at Kumbalam and 25 at Aroor
	# from 07:45, with L005 standing at Kumbalam for L080: three stopping trains for its two
	# platform faces, and in the first trial L080 stood 65 min at Aroor for one (L081 and
	# L005 waiting there for it in turn; V002 50 min late into Shoranur, where the day
	# stopped at 11:30 with B cabin's leg locked). 45 min later it has 18 min at Kumbalam
	# on its own.
	"L081": 45,
	# The Nilambur branch, evening: L216 (Nilambur Road-Shoranur) left at 19:25 behind L213
	# and was booked 65 min at Angadippuram to let M144 by on the single line; M144 stood
	# 52 min at Melattur in both trials for a road there. 70 min after its fixed time it
	# leaves at 20:17, behind M144, still into Shoranur at 22:05.
	"L216": 70,
	# L180 (Shoranur-Kozhikode) and L087 (Ernakulam Jn-Alappuzha) left 13 and 26 min sooner
	# than in R115 and were held 29-45 min at Tanur (V010, M138) and 37 min at Cherthala
	# (M011, S019) on the trials' days: back near their R115 times (19:49, 18:47).
	"L180": 13,
	"L087": 26,
	# The retime pass on these timings (7 Dec 2026, evening): L033 (Kayamkulam-Kollam,
	# 11:58) was held 36 min at its start for M007 and M069 to overtake it (the plan books
	# it 19 min at Ochira for them). 20 min later it leaves behind them with no hold. Of the
	# sets tried (docs/new-day.md, "The retime pass on these timings") only this move kept
	# the delayed day off the coast single line's afternoon stand at Tumboli.
	"L033": 20,
	# The overnight pass (8 Dec 2026): with the dispatcher's overtake_loss L191
	# (Ernakulam Jn-Kottayam, 16:11) stood 36 min at its start: 3 min behind L115 on the
	# D cabin leg, with L098 holding the leg the other way, then M053 and M079 went
	# first. 25 min later (16:36) it leaves behind M079; nothing else re-timed.
	"L191": 25}
## Single legs across a junction where opposing trains are booked apart (6 Dec
## 2026, docs/new-day.md): Ernakulam Jn-D cabin, which every train between
## Ernakulam Jn and the Kottayam line runs over. It was booked as double line.
## Since 7 Dec 2026 the legs are read from the layout (kerala_overtakes.layout_legs,
## which finds exactly this one); this list only adds legs the layout does not show.
const SINGLE_LEGS := []
## Trains planned around their fixed time (up to 30 min either way, a move costing
## two minutes of waiting a minute, no credit for being passed), where the fixed
## time no longer fits after the moves around it.
const FREE := [
	# Running times from physics (7 Dec 2026): newer trains whose fixed time no longer
	# fits on the new timings, each behind or among a train it may not pass (S052 behind
	# L153 from Thrissur, 55 min booked at Thrissur and Chalakudi; S050 alongside S005
	# from Thrissur to Aluva; M126 a minute ahead of M107 over the Kottayam line; M149
	# out of Ernakulam Town with L142), and S049 (above).
	"S052", "S049", "S050", "M126", "M149",
	# The halts pass (8 Dec 2026): planned among the day's own by precedence, M143 and
	# M015 met only faster trains with no loop between; L158 at the Central's platforms.
	"M143", "M015", "L158"]
## Trains left out of the day where the line is overloaded (ids keep their numbers).
const CUT := [
	# Northbound out of Ernakulam 17:15-18:25 ran four locals among six expresses;
	# L188 (Ernakulam-Thrissur, all stations, 20 min behind L225 over the same
	# stations) stood 49 min at Angamaly (60 delayed). Moved 80 min earlier it left
	# in the Kottayam leg's busy 16:00-16:30 instead. Restored in the retiming pass
	# (6 Dec 2026) 20 min earlier, ahead of L225 (moved 30 min later): no wait over
	# 20 min on the normal day, 30.7 at its start on the delayed day.
	# The Ernakulam Jn-D cabin single leg carries ten trains an hour 15:45-21:00;
	# the two Ernakulam-Kottayam MEMUs added in the new day crossed it at 16:05
	# and 18:45, in the hours its trains stood up to 46 min at D cabin. Tried back in
	# the retiming pass (6 Dec 2026): no wait near them, but that day's longest wait
	# grew to 37.7 min (M014 at Shoranur at 01:00); left cut.
	# Restored in the retime of 7 Dec 2026 (docs/new-day.md, "The retime after the
	# yards"): alone on the yards' code the normal day went from 15 / 3 waits over
	# 20 / 30 min to 13 / 1, nothing near them; with the moves both days were better
	# than the baseline. 448 services again.
	# The halts pass (8 Dec 2026): L089 (Ernakulam-Alappuzha, the coast single line's
	# evening: 125 min of booked holds in R118, and with the caps it could not be pathed
	# without meets). 447 services.
	"L089"]
