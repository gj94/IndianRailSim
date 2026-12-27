extends RefCounted
## Coastal Overtakes (26 Nov 2026): an authored, overtake-led operating day for
## the predictive (V2) dispatcher. Not a published Indian Railways timetable.
## Every Vande Bharat runs the whole map, beyond ERS to beyond NCJ. Long-distance
## trains are night-heavy, locals run in day peaks, and slower trains carry
## booked waits wherever the path planner books a faster train past them.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Pack := preload("res://sim/service_pack.gd")
const Clock := preload("res://sim/world_clock.gd")
const Network := preload("res://sim/timetables/kerala_network.gd")
const Planner := preload("res://tools/timetables/path_planner.gd")
const PhysicsBooking := preload("res://tools/timetables/physics_booking.gd")
const MAIL := ["ERS","SRTL","ALLP","AMPA","HAD","KYJ","KPY","QLN","PVU","VAK","KZK","TVCN","TVC","NYY","PASA","KZT","ERL","NCJ"]
const INTERCITY := ["ERS","TUVR","SRTL","ALLP","AMPA","HAD","KYJ","KPY","STKT","QLN","PVU","VAK","KVU","KZK","TVCN","TVC"]
const SUPERFAST := ["ERS","ALLP","KYJ","QLN","VAK","TVC","KZT","NCJ"]
const VB := ["ERS","ALLP","KYJ","QLN","TVC","NCJ"]
## Where a southbound train joins the day when it cannot leave Kozhikode after midnight.
const NORTH_ORIGINS := ["CLT", "SRR", "TCR", "AWY"]
## Journey names that are stations of the line north of Ernakulam.
const NORTH_TERMINALS := {"Kozhikode": "CLT", "Shoranur": "SRR", "Thrissur": "TCR"}
## Calls north of Ernakulam (R73, the line continued to Kozhikode), by class.
const N_MAIL := ["CLT","FK","PGI","TIR","KTU","PTB","SRR","WKI","TCR","IJK","CKI","AFK","AWY","ERN"]
const N_SUPERFAST := ["CLT","TIR","SRR","TCR","AWY"]
const N_VB := ["CLT","SRR","TCR"]
const PRIORITIES := {local=30,mail=55,superfast=75,vb=95}
## Booked running-time factor by class (R62 calibration with curves and work
## sites, 35-train trial): the shared allowance gave median actual/booked of
## VB .98, superfast 1.01, mail .95, local .88. These factors leave about 5%
## recovery margin for Vande Bharats (clear road) and 8% for everything else.
const PACE := {vb=1.035, superfast=1.095, mail=1.04, local=.96}
const KOTTAYAM := ["Kottayam","Chengannur","Thiruvalla","Guruvayur","Thrissur","Palakkad","Coimbatore","Chennai"]
const Frames := preload("res://sim/line_frames.gd")
## Via Kottayam (R71: the line is on the map). Calls north of Kayamkulam; the
## coast calls of the same class apply south of it.
const K_MAIL := ["ERS","TRTR","PVRD","ETM","KTYM","CGY","TRVL","CNGR","MVLK","KYJ"]
const K_SUPERFAST := ["ERS","KTYM","TRVL","CNGR","KYJ"]
const K_PATTERNS := ["kottayam","kottayam_sf","k_intercity","k_local"]
## Off (R72 and earlier maps) leaves out the trains of the line north of Ernakulam.
static var north_services := false
const N_UNITS := {"CLT-SRR": ["memu3","memu3","demu","memu3","memu3","memu3"], "SRR-ERS": ["memu3","demu","memu3","memu3","memu3","demu"], "TCR-ERS": ["memu3","memu3","demu","memu3"]}
const N_INTERCITY := ["ddeck", "lhb_wap5", "tejas"]
## False builds the R70 pattern on the two-line map: nothing runs the Kottayam
## line and "via Kottayam" trains start or end at Kayamkulam. A fallback day.
static var via_kottayam := true
## True (R71's shipped day) keeps every coast train exactly on its R70 booked
## times, which the dispatcher is proven against, and attaches the Kottayam
## line to them: the 38 "via Kottayam" trains gain a leg between Ernakulam and
## their unchanged Kayamkulam times, and the line's own trains are booked last.
static var pinned := false

## Fleet variety (R72, the gj94 passenger stock). `stock` is the train that
## runs; `booked` is the family its path is timed for, and in the day it runs
## to that family's performance (`booked` in the pack, sim/service_pack.gd).
## Another locomotive on the same rake performs identically anyway. The named
## rakes and the Kottayam units run to the timings of the heavier rake they
## replace, so every train keeps the booked times, and the running behaviour,
## the dispatcher is proven against. `units_as_built` lets the units use
## their own acceleration between the same booked times.
static var units_as_built := false
const LHB_FLEET := ["lhb","lhb_wap5","lhb_wap4","lhb","lhb_wdp4d","lhb_wap5","lhb","lhb_wap4","lhb_wdp4b","lhb_vista","lhb_wap5","lhb_wdp4"]
const ICF_FLEET := ["icf","icf","icf_wdm3a","icf","icf","icf_wdm3d","icf","icf_wdm3a"]
## Named rakes: [pattern, first, last, departure index] -> family, both directions.
const NAMED := [
	["superfast","NORTH","TVC",1,"tejas"], ["superfast","NORTH","SOUTH",2,"humsafar"], ["superfast","NORTH","TVC",3,"garibrath"],
	["mail","NORTH","TVC",2,"antyodaya"], ["mail","NORTH","SOUTH",1,"humsafar"], ["mail","TVC","SOUTH",1,"garibrath"],
	["intercity","ERS","TVC",0,"ddeck"], ["intercity","ERS","TVC",2,"tejas"], ["kottayam_sf","ERS","TVC",2,"humsafar"],
	["kottayam","ERS","TVC",4,"antyodaya"], ["kottayam","ERS","TVC",8,"ddeck"]]
const NAMED_LABELS := {tejas="Tejas Express", humsafar="Humsafar Express", garibrath="Garib Rath Express", antyodaya="Antyodaya Express", ddeck="Double Decker Express"}
## The Kottayam line's own stopping trains are units: [first, last] -> families by departure.
const K_UNITS := {"ERS-KTYM": ["memu3","memu3","demu","memu3","memu3"], "KTYM-QLN": ["memu3","demu","memu3","memu3"], "ERS-KYJ": ["memu3","demu","memu3"]}

## The rake profile a family is formed and timed with.
static func _rake(row: Dictionary, family: String) -> String:
	return "fixed" if Stock.profiles(family) == ["fixed"] else ("passenger" if row.category == "local" else "express")

static func _via(row: Dictionary) -> bool:
	return via_kottayam and row.pattern in K_PATTERNS and row.first != "KYJ"
## Minutes a southbound via-Kottayam train now needs from Ernakulam to its old
## starting point at Kayamkulam: its Ernakulam departure is that much earlier.
const K_LEAD_MINUTES := {kottayam=105, kottayam_sf=90}
const NAMES := {
	north=["Mangaluru","Kannur","Kozhikode","Shoranur","Thrissur","Bengaluru","Chennai","Mumbai","Pune","New Delhi","Hyderabad","Ahmedabad"],
	south=["Kanniyakumari","Tirunelveli","Madurai","Tuticorin","Rameswaram","Tiruchirappalli"]}

## Rows: [category, first, last, southbound departures, northbound departures].
## Departures are at the first point in the running direction (portal entry
## times for NORTH/SOUTH). Direction 1 runs ERS -> NCJ.
const PATTERN := [
	# Vande Bharat: daytime, whole map, both ends beyond the railway.
	# R62: six pairs. New pairs are appended so the first eight keep their numbers.
	["vb","NORTH","SOUTH",["05:25","09:55","13:40","17:10","07:40","19:30"],["05:00","08:40","12:50","16:30","10:40","19:10"]],
	# Superfast: long-distance, mostly overnight arrivals and evening departures.
	["superfast","NORTH","TVC",["00:30","02:10","03:40","22:30"],["06:20","19:00","20:50","23:30"]],
	["superfast","NORTH","SOUTH",["01:20","04:30","08:20","20:30"],["03:10","07:00","16:00","21:40"]],
	# Mail / express.
	["mail","NORTH","TVC",["00:00","01:45","03:00","04:20","14:30"],["04:40","11:40","18:10","20:10","21:50"]],
	["mail","NORTH","SOUTH",["02:40","22:00"],["01:30","19:20"]],
	["mail","TVC","SOUTH",["03:30","11:00","15:30","20:00"],["02:20","06:20","13:10","18:00"]],
	# Via Kottayam: these join the coast line at Kayamkulam (the Kottayam line is
	# off the map), so they start or end at KYJ and share the double line.
	["kottayam","ERS","TVC",["01:10","04:00","06:20","07:30","09:40","10:50","12:40","15:20","18:20","19:10","23:00"],["03:30","05:50","08:00","10:00","13:20","14:20","16:40","18:50","20:00","21:20","23:50"]],
	["kottayam_sf","ERS","TVC",["02:40","07:10","11:20","14:00","20:20"],["06:40","11:30","15:45","17:50","22:10"]],
	["kottayam","ERS","SOUTH",["05:00","17:00"],["08:10","20:00"]],
	["intercity","ERS","TVC",["05:40","08:50","13:00","17:50"],["05:20","09:10","14:50","17:00"]],
	# Locals and MEMUs (all stations). The first row's southbound train is K1.
	["local","ERS","NCJ",["06:00"],["15:40"]],
	["local","ERS","KYJ",["04:50","07:30","15:20"],["10:05","08:40","16:00"]],
	
	["local","KYJ","TVC",["05:10","07:50","09:30","11:40","13:20","15:40","17:30"],["06:10","08:20","10:30","12:10","14:40","15:50","19:40"]],
	["local","KYJ","QLN",["06:15","11:10","16:10"],["07:40","12:40","18:30"]],
	["local","QLN","TVC",["06:40","07:25","08:10","10:20","12:00","14:10","16:30","17:40","18:40"],["07:20","08:35","09:50","11:00","13:40","15:20","17:20","18:55","20:30"]],
	["local","TVC","NCJ",["05:50","12:40","17:30","19:30"],["06:30","10:00","13:50","17:40"]],
	# R62 additions, appended so existing train numbers stay put: a midday
	# superfast pair across the map, Alappuzha MEMUs (possible once every
	# single-line halt became a crossing station) and more Kollam and Nagercoil
	# locals.
	["superfast","NORTH","SOUTH",["11:30"],["10:20"]],
	["local","ERS","ALLP",["09:30","14:00","16:20"],["08:10","11:30","17:00"]],
	["local","KYJ","QLN",["09:00","13:50"],["10:10","15:00"]],
	["local","TVC","NCJ",["08:30","14:40"],["08:00","15:30"]],
	# R62 (130 km/h line): daytime long-distance trains for slower trains to
	# step aside for, and more locals between them.
	["mail","NORTH","TVC",["08:00","16:40"],["07:30","15:10"]],
	["superfast","NORTH","TVC",["12:20"],["13:30"]],
	["kottayam","ERS","TVC",["08:40"],["17:20"]],
	["local","ERS","KYJ",["10:30","13:30"],["11:20","14:20"]],
	["local","TVC","NCJ",["10:30"],["11:50"]],
	# Denser single lines (every halt is now a crossing station): more
	# Alappuzha MEMUs and Nagercoil locals, and a midday express each way on
	# both single-line sections.
	["local","ERS","ALLP",["07:05","12:10"],["09:40","15:10"]],
	["local","TVC","NCJ",["07:15","13:30"],["09:10","16:40"]],
	["mail","NORTH","TVC",["10:10"],["12:30"]],
	["mail","TVC","SOUTH",["09:00"],["16:20"]],
	# R71: the Kottayam line. Via-Kottayam trains above now run it from
	# Ernakulam; these are its own intercities and all-stations MEMUs.
	["k_intercity","ERS","TVC",["06:50","16:10"],["06:00","15:00"]],
	["k_local","ERS","KTYM",["06:10","09:20","13:10","17:20","19:40"],["06:30","08:20","12:20","16:30","18:40"]],
	["k_local","KTYM","QLN",["05:40","08:30","14:10","18:10"],["06:20","10:40","15:40","19:10"]],
	["k_local","ERS","KYJ",["07:40","11:40","15:10"],["07:00","11:00","16:10"]],
	# R73: the line continued to Kozhikode. Its own stopping trains and
	# intercities; long-distance trains reach it as legs of the trains above.
	["n_local","CLT","SRR",["05:30","07:10","09:20","12:30","15:20","17:40"],["05:50","07:50","10:30","13:40","16:10","18:30"]],
	["n_local","SRR","ERS",["05:10","06:50","09:10","12:10","15:40","17:50"],["06:00","08:10","10:50","13:30","16:30","19:00"]],
	["n_local","TCR","ERS",["06:20","08:30","14:10","18:20"],["07:10","11:20","15:50","20:10"]],
	["n_intercity","CLT","ERS",["06:10","10:40","16:50"],["06:40","12:50","17:30"]]]

## Another day's pattern in the same row form (kerala_round_the_clock.gd); empty: PATTERN.
static var pattern_override: Array = []
## Terminal stations whose platforms the planner fills (code -> most trains at
## once; see path_planner.gd terminal_capacity). Empty: as before.
static var terminals: Dictionary = {}
## Book each planned hold as time in hand before its call instead of as dwell
## there (see service()). False: as before.
static var holds_as_slack := false
## With holds_as_slack, where: at calls with single line on either side, on the
## coast line (Ernakulam-Ambalappuzha) or on the Nagercoil line (Thiruvananthapuram
## Central southwards), where the holds are crossings and a late train's crossing
## has usually gone by; and at calls with double line both sides, where the holds
## are overtakes, which a late train standing its hold often still gets. False
## keeps that kind as dwell.
static var slack_coast_line := true
static var slack_nagercoil_line := true
static var slack_double_line := true
## Planner settings for this day, set by name on the path planner (path_planner.gd
## face_limits, terminal_lead, terminal_clear). Empty: as before.
static var planner_tuning: Dictionary = {}
static var _origin_turn := {}
## The new day (5 Dec 2026, docs/new-day.md). Empty: as before.
## More rows in the PATTERN form, numbered after it and planned after every row of
## it (phase 1), so the trains of the pattern keep the plan they had.
static var extra_pattern: Array = []
## Route rows over any lines (kerala_round_the_clock.gd ROUTES), numbered after the
## extra rows and planned with them in phase 1: [category, label, stock, waypoints,
## stops, outward departures, return departures, first end's name, last end's name].
static var routes: Array = []
## Route rows from this index on are optional (the author tool's --capacity variants): with
## path_planner.drop_optional a row that cannot be planned within the caps is left out.
static var optional_from := 1 << 30
## Terminal platforms counted for route rows only (code -> most trains at once).
static var general_terminals: Dictionary = {}
## Single legs across a junction ([code, code]) on which opposing trains are booked
## apart after planning (path_planner.gd separate_legs): Ernakulam Jn-D cabin on the new day.
static var single_legs: Array = []
## Take the single legs from the layout instead (layout_legs), added to single_legs.
static var legs_from_layout := false

## The single legs the station model does not carry, read from the layout (7 Dec
## 2026): every single-track section, not one-way, between two stations that are
## not neighbours in the station list and not a junction section the planner
## already books as single (pair_single). On the new day's map: Ernakulam Jn-D cabin
## (the Kottayam line's section; the Ernakulam chord's two one-way sections beside
## it are not legs), as SINGLE_LEGS listed by hand.
static func layout_legs(w, pair_single: Dictionary) -> Array:
	var codes: Array = w.stations.map(func(s):return s.code)
	var out := []
	for sec: Dictionary in w.scenery.route.sections:
		if int(sec.tracks) != 1 or sec.get("one_way", false):continue
		var a: int = codes.find(str(sec.a)); var b: int = codes.find(str(sec.b))
		if a < 0 or b < 0 or absi(a - b) == 1 or pair_single.has("%d|%d" % [mini(a, b), maxi(a, b)]):continue
		var leg := [str(sec.a), str(sec.b)]
		if not out.has(leg):out.append(leg)
	return out
## Departures to keep (id -> "HH:MM"): a phase-0 train listed here is planned from
## that time (PINNED_SLOTS around it) and its holds anew, so the day's own
## trains keep their times on a changed railway. Empty: as before.
static var pinned_departures: Dictionary = {}
## Slots tried around a kept departure (minutes): it moves only where the changed
## railway leaves its old path no good (a booked stand far longer than before).
const PINNED_SLOTS := [0, 5, -5, 10, -10, 15, -15, 20, -20, 30, -30]
## Departures fixed by hand (id -> "HH:MM", any phase; the waits pass, 5 Dec 2026,
## docs/new-day.md): a train listed is planned from exactly that time (no slot
## search) with its holds anew. Empty: as before.
static var fixed_departures: Dictionary = {}
## After plan(): the time each train was planned from (id -> seconds: the requested
## departure plus the slot the planner chose), the form fixed_departures takes.
static var chosen_departures: Dictionary = {}
## Services left out of the day (ids), after numbering, so the others keep theirs.
static var cut: Array = []
## Trains of fixed_departures planned from that time with PINNED_SLOTS tried around
## it (a move costing two minutes of waiting a minute), where a fixed time no
## longer fits after the changes around it.
static var free: Array = []

static func definitions() -> Array:
	var rows := []
	var counts := {}
	var pattern: Array = (PATTERN if pattern_override.is_empty() else pattern_override)
	var first_extra := pattern.size()
	pattern = pattern + extra_pattern
	for k in pattern.size():
		var p: Array = pattern[k]
		var category: String = {intercity="mail", kottayam="mail", kottayam_sf="superfast", k_intercity="mail", k_local="local", n_local="local", n_intercity="mail"}.get(p[0], p[0])
		if not via_kottayam and p[0].begins_with("k_"):continue
		if not north_services and p[0].begins_with("n_"):continue
		for i in p[3].size():
			for direction in [1, -1]:
				var prefix: String = {local="L",mail="M",superfast="S",vb="V"}[category]
				counts[prefix] = counts.get(prefix, 0) + 1
				var id := "%s%03d" % [prefix, counts[prefix]]
				if category == "local" and rows.filter(func(r):return r.category == "local").is_empty():id = "K1"
				var n: int = counts[prefix]
				var first: String = p[1]
				if not via_kottayam and p[0].begins_with("kottayam"):first = "KYJ"
				var north: String = NAMES.north[n % NAMES.north.size()] if p[1] == "NORTH" else first
				if not via_kottayam and p[0].begins_with("kottayam"):north = KOTTAYAM[n % KOTTAYAM.size()]
				var departure: String = p[3][i] if direction > 0 else p[4][i]
				if via_kottayam and direction > 0 and K_LEAD_MINUTES.has(p[0]):
					# The authored time was at Kayamkulam; keep that slot.
					var at: int = maxi(5, int(Clock.parse_time(departure) / 60.0) - int(K_LEAD_MINUTES[p[0]]))
					departure = "%02d:%02d" % [at / 60, at % 60]
				var south: String = NAMES.south[n % NAMES.south.size()] if p[2] == "SOUTH" else p[2]
				var stock := "vb16" if category == "vb" else ("icf" if category == "local" or (category == "mail" and n % 3 == 1) else "lhb")
				# The Kottayam intercities are Amrit Bharat push-pull rakes.
				if p[0] == "k_intercity":stock = "ab2"
				var booked := stock
				if id != "K1" and stock == "lhb":stock = LHB_FLEET[n % LHB_FLEET.size()]
				elif id != "K1" and stock == "icf":stock = ICF_FLEET[n % ICF_FLEET.size()]
				if booked == "lhb":
					for named in NAMED:
						if named[0] == p[0] and named[1] == p[1] and named[2] == p[2] and named[3] == i:stock = named[4]
				if p[0] == "k_local" and K_UNITS.has(p[1] + "-" + p[2]):
					# Units keep the booked times of the stopping rake they replace.
					var units: Array = K_UNITS[p[1] + "-" + p[2]]
					stock = units[i % units.size()]
				if p[0] == "n_local":
					# The line north of Ernakulam is new: its units are timed as themselves.
					var units: Array = N_UNITS[p[1] + "-" + p[2]]
					stock = units[i % units.size()]; booked = stock
				elif p[0] == "n_intercity":
					stock = N_INTERCITY[i % N_INTERCITY.size()]; booked = "lhb"
				rows.append({id=id, category=category, pattern=p[0], first=first, last=p[2], direction=direction,
					origin=north if direction > 0 else south, destination=south if direction > 0 else north,
					departure=departure, stock=stock, booked=booked, phase=0 if k < first_extra else 1})
	for ri in routes.size():
		var r: Array = routes[ri]
		var category: String = r[0]
		for i in r[5].size():
			for direction in [1, -1]:
				var departure: String = r[5][i] if direction > 0 else r[6][i]
				if departure.is_empty():continue
				var prefix: String = {local="L",mail="M",superfast="S",vb="V"}[category]
				counts[prefix] = counts.get(prefix, 0) + 1
				var n: int = counts[prefix]
				var booked: String = r[2]
				var stock: String = booked
				if booked == "lhb":stock = LHB_FLEET[n % LHB_FLEET.size()]
				elif booked == "icf":stock = ICF_FLEET[n % ICF_FLEET.size()]
				var route: Array = r[3].duplicate()
				if direction < 0:route.reverse()
				var ends: Array = [r[7] if not str(r[7]).is_empty() else str(r[3][0]).trim_prefix("~").trim_suffix("!"), r[8] if not str(r[8]).is_empty() else str(r[3][-1]).trim_prefix("~").trim_suffix("!")]
				if direction < 0:ends.reverse()
				rows.append({id="%s%03d" % [prefix, n], category=category, pattern="route", label=r[1], route=route, stops=r[4],
					direction=direction, origin=ends[0], destination=ends[1], departure=departure, stock=stock, booked=booked, phase=1, optional=ri >= optional_from})
	return rows

static func world_stations(w) -> Array:
	# Roads a train can actually use when running through a station in each
	# direction: long enough for a 16-car train, reachable from the previous
	# station and leading on to the next. Loops without a platform still take
	# a crossing or overtaken train; a booked halt needs a platform face.
	var out := []
	var n: int = w.stations.size()
	for i in n:
		var st: Dictionary = w.stations[i]
		var roads := {1:0, -1:0}; var faces := {1:0, -1:0}; var loops := {1:0, -1:0}; var total := 0
		# Loops of the direction's own side only (path_planner.gd loop_capacity): a road of
		# the other line's side is that line's, and the dispatcher keeps a held train off it.
		var own_loops := {1:0, -1:0}
		var usable_any := {}
		var usable := {1:{}, -1:{}}
		for d in [1, -1]:
			for r in st.platform_tracks:
				var face: bool = st.platform_details[r].platform_width > 0 and Berth.capacity(w, r) >= 384.0
				if not face and (st.platform_details[r].platform_width > 0 or w.graph.edges[r].length < 420.0):continue
				if not w.graph.allows(r, d):continue
				var before: Dictionary = Frames.neighbour(w, st, -d); var after: Dictionary = Frames.neighbour(w, st, d)
				if not (before.is_empty() or _reachable(w, i - d, r, d, true)) or not (after.is_empty() or _reachable(w, i + d, r, d, false)):continue
				roads[d] += 1; usable_any[r] = true; usable[d][r] = true
				if face:
					faces[d] += 1
					if r != _main_road(st, d):loops[d] += 1
					if r != _main_road(st, d) and str(st.platform_details[r].get("lane", "D" if d == 1 else "U")) == ("D" if d == 1 else "U"):own_loops[d] += 1
		total = usable_any.size()
		# Station crossovers (Nov 2026) let both directions use the same roads:
		# then Up and Down trains draw on one shared pool, as at a single-line
		# crossing station, instead of two separate ones.
		var shared := false
		for r in usable[1]:
			if usable[-1].has(r):shared = true
		out.append({code=st.code, s=st.s, roads=roads, faces=faces, loops=loops, own_loops=own_loops, total=total, shared=shared, refuge=_refuge(w, st), pass_loop=_dispatch_loop(w, st), kind=station_kind(w, st)})
	return out

## A station's kind for the caps on one booked stand (path_planner.gd stand_caps, 8 Dec
## 2026; docs/timetable-realism.md): "major" where the railway marks the station major
## (with the booker, plan() takes physics_booking.majors() instead), "halt" at a through
## halt, "loop" where the dispatcher sidelines trains (_dispatch_loop), else "wayside"
## (two roads, each a running main). A station with fewer than two roads is set "halt"
## by plan().
static func station_kind(w, st: Dictionary) -> String:
	if bool(st.get("major", false)):return "major"
	if bool(st.get("through_halt", false)) or bool(st.get("cabin", false)):return "halt"
	return "loop" if _dispatch_loop(w, st) else "wayside"

## A station where the dispatcher sidelines a same-direction train for one behind it
## (priority_dispatch.next_loop: not a through halt, and three platform roads or more,
## or every road serving both directions). At a two-road double-line station the held
## train would stand on the other line's main; the dispatcher never looks to such a
## station when it decides whether a faster train catches a slower one before the
## next loop (path_planner.gd dispatch_loops).
static func _dispatch_loop(w, st: Dictionary) -> bool:
	if st.get("through_halt", false):return false
	return st.platform_tracks.size() >= 3 or preload("res://sim/priority_dispatch.gd")._single_both(w, st)

## A held train's refuges at a station by the dispatcher's tests (the rule
## refuge_road, priority_dispatch._refuge_wanted; path_planner.gd refuge_road):
## `double` where it applies (not a station whose every road serves both
## directions), and for each direction the longest loop with a platform face on
## either side (a U or D road that is not its side's main, the side's
## lowest-numbered road), the longest on its own side, and the other line's main.
static func _refuge(w, st: Dictionary) -> Dictionary:
	var out := {double=not st.get("north_join", false) and (Frames.tracks_beyond(w, st, -1) >= 2 or Frames.tracks_beyond(w, st, 1) >= 2)}
	var mains := {}; var low := {}
	for r: String in st.platform_tracks:
		var x: Dictionary = st.platform_details[r]
		var lane := str(x.get("lane", ""))
		if int(x.get("road", 99)) < int(low.get(lane, 99)):low[lane] = int(x.get("road", 99)); mains[lane] = r
	for d in [1, -1]:
		var own := "D" if d > 0 else "U"; var other := "U" if d > 0 else "D"
		var found := {loop=0.0, own_loop=0.0, other_main=0.0}
		for r: String in st.platform_tracks:
			var x: Dictionary = st.platform_details[r]
			if float(x.get("platform_width", 0.0)) <= 0.0 or x.get("storage", false) or not w.graph.allows(r, d):continue
			var lane := str(x.get("lane", ""))
			var room := Berth.capacity(w, r)
			if lane == other and r == str(mains.get(other, "")):found.other_main = maxf(found.other_main, room)
			elif lane in [own, other] and r != str(mains.get(lane, "")):
				found.loop = maxf(found.loop, room)
				if lane == own:found.own_loop = maxf(found.own_loop, room)
		out[d] = found
	return out

## The road choice's rule for the other line's main (refuge_road in planner_tuning):
## a held train is booked there only where the plan marks the stand clear
## (path_planner.gd refuge_clear), and then after any loop; otherwise after its own
## main too. Without the rule the other line's main, its side's lowest road, came
## before every loop on that side, for every hold of a minute or more.
static func _other_main_cost(st: Dictionary, r: String, direction: int, held: bool, clear: bool) -> int:
	if not held or not bool(planner_tuning.get("refuge_road", false)):return 0
	var other := "U" if direction > 0 else "D"
	if str(st.platform_details[r].get("lane", "")) != other:return 0
	var low := 99; var main := ""
	for x: String in st.platform_tracks:
		var p: Dictionary = st.platform_details[x]
		if str(p.get("lane", "")) == other and int(p.get("road", 99)) < low:low = int(p.get("road", 99)); main = x
	if r != main:return 0
	return 500 if clear else 2000

## Held calls booked on the other line's main as the pack was built (for the author
## tool's --refuges report): {train, station, dir, from, to}.
static var other_main_stands: Array = []
static func _note_stand(w, id: String, n: Dictionary, road: String, direction: int, held: bool, from: float, to: float) -> void:
	if not held or n.station < 0:return
	var st: Dictionary = w.stations[n.station]
	# Only where the dispatcher's rule applies (not a station whose roads serve both ways).
	if st.get("north_join", false) or (Frames.tracks_beyond(w, st, -1) < 2 and Frames.tracks_beyond(w, st, 1) < 2):return
	var other := "U" if direction > 0 else "D"
	var x: Dictionary = st.platform_details.get(road, {})
	if str(x.get("lane", "")) != other:return
	for r: String in st.platform_tracks:
		var p: Dictionary = st.platform_details[r]
		if str(p.get("lane", "")) == other and int(p.get("road", 99)) < int(x.get("road", 99)):return
	other_main_stands.append({train=id, station=int(n.station), code=str(st.code), dir=direction, from=from, to=to, road=road})

static func _main_road(st: Dictionary, direction: int) -> String:
	var lane := "D" if direction > 0 else "U"
	var best := ""; var low := 99
	for r in st.platform_tracks:
		var x: Dictionary = st.platform_details[r]
		if x.lane == lane and int(x.road) < low:low = int(x.road); best = r
	return best if not best.is_empty() else st.platform_tracks[0]

## Where a station has a pair of roads for each of two lines (Kayamkulam on its
## mapped track, docs/kayamkulam-junction.md), a road says whose pair it is
## (`serves`: a line id, "" the station's own line). A train that comes from or
## goes on to another line belongs on that line's pair, any other on the
## station's own: 50 for a road of the wrong pair (less than the wrong lane's
## 100, more than the choice of main or loop). Roads without `serves`: 0.
static func _off_line(w, st: Dictionary, x: Dictionary, previous: Dictionary, onward: Dictionary) -> int:
	if not x.has("serves"):return 0
	var own := str(st.get("line", ""))
	var other := own
	var neighbours := []
	if previous.has("block"):neighbours.append(preload("res://sim/line_frames.gd").platform_station(w, str(previous.block)))
	if onward.has("station") and int(onward.station) >= 0:neighbours.append(w.stations[int(onward.station)])
	for n: Dictionary in neighbours:
		if not n.is_empty() and str(n.get("line", "")) != own:other = str(n.get("line", ""))
	return 0 if str(x.serves) == other else 50

# Can a train reach road r from neighbour station j (before=true), or reach
# station j from road r (before=false), running in direction d?
static func _reachable(w, j: int, r: String, d: int, before: bool) -> bool:
	if j < 0 or j >= w.stations.size():return true
	var other: Dictionary = w.stations[j]
	for o in other.platform_tracks:
		if not w.graph.allows(o, d):continue
		var a: String = o if before else r
		var b: String = r if before else o
		var goal := {block=b, direction=d, s=w.graph.edges[b].length * .5}
		if is_finite(w._stop_distance(a, d, w.graph.edges[a].length * .5, goal, [])):return true
	return false
## Running times from the trains' own physics (7 Dec 2026, physics_booking.gd):
## {"physics": true, "allowance": share of the technical minimum}. Empty: every
## train is timed by RUNNING_SHARE of the line speed, as before.
static var booking: Dictionary = {}
## {"planner": {setting: value}} in `booking`: path_planner.gd settings set with it;
## {"mode": "floor"}: the booker's times only a floor under the share of line speed
## (physics_booking.gd `mode`; "replace" when absent).
## The booker of the last plan() with `booking` on (its failures and counts, for reports).
static var booker = null

## The sim's train for a row is booked on another family's timings (service() writes
## `booked` then).
static func _booked_as(row: Dictionary) -> bool:
	return Stock.base(row.stock) != row.booked and not (units_as_built and Stock.IR_UNITS.has(row.stock))

## A request timed by the booker: the Train the sim will run for the row.
static func _with_sim(request: Dictionary, row: Dictionary) -> Dictionary:
	var t := PhysicsBooking.sim_train(row.stock, _rake(row, row.stock), row.booked if _booked_as(row) else "", _rake(row, row.booked), SPEED_CAP[row.category])
	request.sim = t
	request.sim_key = PhysicsBooking.train_key(t)
	return request

static func planner_for(w) -> Planner:
	var single := []; var speeds := []; var lines := []
	var Layout := preload("res://sim/layouts/kerala_coast.gd")
	# One entry per section. With the second line the list runs on past the
	# coast: entry 55 is Ernakulam to its first station, the last one its final
	# section into Kayamkulam (see path_planner.gd).
	for i in w.scenery.route.sections.size():
		var tracks: int = w.scenery.route.sections[i].tracks
		single.append(tracks == 1)
		# R62: the allowance is a share of the section's line speed (130 double,
		# 110 single), scaled down for a train capped below it. The shares came
		# from the 26 Nov trial (0.867 of the 100 km/h double line, 0.80 of the
		# 90 km/h single line) and are recalibrated in RUNNING_SHARE.
		var line: float = (Layout.SINGLE_LINE_SPEED if tracks == 1 else Layout.DOUBLE_LINE_SPEED) / 3.6
		lines.append(line)
		speeds.append(line * (RUNNING_SHARE.single if tracks == 1 else RUNNING_SHARE.double))
	# Further lines (the new day): their stations follow the Kottayam line's in the
	# station list, but their sections no longer pair with it by index. From the
	# first such station each pair (i, i + 1) takes its section: the one between
	# them on their line, or the junction section into i + 1 (route rows only).
	var first_new := -1
	for i in w.stations.size():
		if str(w.stations[i].get("line", "")) not in ["", "kottayam"]:
			first_new = i; break
	var pair_single := {}
	if first_new > 0:
		var secs: Array = w.scenery.route.sections
		for i in range(first_new - 1, w.stations.size() - 1):
			var a: String = w.stations[i].code; var b: String = w.stations[i + 1].code
			var same: bool = w.stations[i].get("line", "") == w.stations[i + 1].get("line", "")
			var found := {}
			for sec: Dictionary in secs:
				if Frames.slot(float(sec.start)) < 2 or sec.b != b:continue
				if not same or sec.a == a:
					found = sec; break
			if found.is_empty():continue
			var tracks := int(found.tracks)
			if not same:
				var at: int = w.stations.map(func(s):return s.code).find(str(found.a))
				pair_single["%d|%d" % [mini(at, i + 1), maxi(at, i + 1)]] = tracks == 1
			if i < first_new:continue
			var line: float = minf((Layout.SINGLE_LINE_SPEED if tracks == 1 else Layout.DOUBLE_LINE_SPEED), float(found.get("line_speed", LINE_KMH.get(str(w.stations[i + 1].get("line", "")), 999.0)))) / 3.6
			single[i] = tracks == 1; lines[i] = line
			speeds[i] = line * (RUNNING_SHARE.single if tracks == 1 else RUNNING_SHARE.double)
	var planner := Planner.new(world_stations(w), single, speeds, lines)
	planner.pair_single = pair_single
	var all_legs: Array = single_legs.duplicate()
	if legs_from_layout:
		for leg in layout_legs(w, pair_single):
			if not all_legs.has(leg):all_legs.append(leg)
	for leg: Array in all_legs:
		var leg_codes: Array = w.stations.map(func(x):return x.code)
		if leg_codes.has(leg[0]) and leg_codes.has(leg[1]):planner.legs.append([leg_codes.find(leg[0]), leg_codes.find(leg[1])])
	if not Frames.of(w).is_empty():planner.axis_limit = float(Frames.of(w)[0].base) - 20000.0
	for i in w.stations.size():
		if general_terminals.has(w.stations[i].code):planner.general_terminals[i] = int(general_terminals[w.stations[i].code])
	# The Walayar ghat's elephant limits (docs/walayar-ghat.md), on line A's stretch of
	# the main axis; line B (Down, +1) is about 3 km longer. Planned at the
	# limits as they are (the frames are exact through line B since 5 Dec).
	for z: Dictionary in w.timed_limits:
		if not str(z.id).begins_with("elephant-A"):continue
		var lo := INF; var hi := -INF
		for id: String in z.edges:
			var ed: Dictionary = w.graph.edges[id]
			if Frames.slot(float(ed.chainage_start)) != 2:continue
			lo = minf(lo, minf(ed.chainage_start, ed.chainage_end)); hi = maxf(hi, maxf(ed.chainage_start, ed.chainage_end))
		var day := 0.0; var night := 0.0
		for v: Dictionary in z.variants:
			if v.variant == "day":day = float(v.limit)
			else:night = float(v.limit)
		if hi > lo:
			planner.timed[-1].append([lo, hi, day, night, 1.0])
			planner.timed[1].append([lo, hi, day, night, 1.12])
	for i in w.stations.size():
		if terminals.has(w.stations[i].code):planner.terminal_capacity[i] = int(terminals[w.stations[i].code])
	for key in planner_tuning:planner.set(key, planner_tuning[key])
	# Curves restrict both directions; a work site only its own line.
	for z in w.scenery.get("curve_zones", []):
		for d in [1, -1]:planner.restrictions[d].append([z.from, z.to, z.limit / 3.6])
	for z in w.scenery.get("works", []):
		for d in [1, -1]:
			if z.lane == "M" or z.lane == ("D" if d > 0 else "U"):planner.restrictions[d].append([z.from, z.to, z.limit / 3.6])
	return planner

## Booked running speed as a share of line speed (includes recovery margin).
## R62 calibration (35-train trial at 130/110): with .867/.80 trains ran their
## legs in a median 0.84-0.87 of booking (VB 0.93), so the shares rise by 1/0.935.
## Others keep about 8% recovery margin, Vande Bharats about 5%.
const RUNNING_SHARE := {double=.927, single=.856}
## Booked maximum permissible speeds (km/h) by class.
const SPEED_CAP := {vb=130.0, superfast=110.0, mail=110.0, local=110.0}

## Build calls for a row: codes, roads and chainage, without times.
static func calls(w, row: Dictionary, t: Train) -> Dictionary:
	var codes: Array = w.stations.map(func(s):return s.code)
	var via: bool = _via(row)
	var coast: Array = range(codes.size()).filter(func(i):return not w.stations[i].has("line"))
	# Stations in north-to-south running order along this train's route.
	var order: Array = coast
	if via:
		order = [codes.find("ERS")] + range(codes.size()).filter(func(i):return w.stations[i].get("line", "") == "kottayam") + coast.slice(coast.find(codes.find("KYJ")))
	var first: int = 0 if row.first == "NORTH" else order.find(codes.find(row.first))
	var last: int = order.size() - 1 if row.last == "SOUTH" else order.find(codes.find(row.last))
	var requested: Array = codes if row.category == "local" else ({mail=MAIL, intercity=INTERCITY, kottayam=K_MAIL + MAIL, kottayam_sf=K_SUPERFAST + SUPERFAST, k_intercity=K_MAIL + INTERCITY, superfast=SUPERFAST, vb=VB, n_intercity=["ERS"]}[row.pattern])
	if row.category != "local":requested = requested + {mail=N_MAIL, superfast=N_SUPERFAST, vb=N_VB}[row.category]
	var list := []
	var path := []
	var frames: Array = Frames.of(w)
	for position in range(first, last + 1):
		var i: int = order[position]
		var st: Dictionary = w.stations[i]
		if via:
			var passed := {station=i, s=st.s}
			if not st.has("line"):passed.s_k = Frames.seen(frames, st.s, float(frames[0].base))
			# Ernakulam is entered and left by its other (north) end, and a train
			# that starts or ends at Kayamkulam on the line only shares platforms
			# there: neither follows coast trains through the station.
			if st.code == "ERS" or (st.code == "KYJ" and position in [first, last]):passed.apart = true
			path.append(passed)
		if not st.passenger_open or (st.code not in requested and position not in [first, last]):continue
		var here: int = -row.direction if via and st.code == "ERS" else row.direction
		if not st.platform_tracks.any(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, here) and Berth.capacity(w, r) >= t.length):continue
		list.append(st.code)
	if row.direction < 0:path.reverse()
	if row.first == "NORTH":list.push_front("NORTH")
	if row.last == "SOUTH":list.append("SOUTH")
	if row.direction < 0:list.reverse()
	var out := []
	for i in list.size():
		var code: String = list[i]
		var boundary := ""
		if code in ["NORTH", "SOUTH"]:
			var road: String = str(w.stations[coast[0] if code == "NORTH" else coast[-1]].code) + "_PORTAL_" + ("D" if row.direction > 0 else "U")
			boundary = "entry" if i == 0 else "exit"
			var marker := Berth.marker(w, t, road, row.direction)
			var edge: Dictionary = w.graph.edges[road]
			out.append({code=code, station=-1, road=road, marker=marker, s=lerpf(edge.chainage_start, edge.chainage_end, marker / edge.length), boundary=boundary, dwell=0.0})
			continue
		var index: int = codes.find(code)
		var dwell := 0.0 if i == 0 or i == list.size() - 1 else (3.0 if code == "TVC" else (2.0 if code in ["ERS","ALLP","KYJ","QLN","TVCN","NCJ"] or row.category == "vb" else 1.0))
		if row.category in ["mail", "superfast"] and code in ["ERS", "QLN", "TVC"] and i > 0 and i < list.size() - 1:dwell = 5.0
		if via and code == "KTYM" and i > 0 and i < list.size() - 1:dwell = maxf(dwell, 3.0 if row.category != "local" else 2.0)
		out.append({code=code, station=index, s=w.stations[index].s, boundary="", dwell=dwell * 60.0})
	return {ok=true, calls=out, path=path}

## `direction` is the running direction at this station on its own line;
## `onward` is the next station on the train's route ({} when the route ends
## here) with the direction there.
static func choose_road(w, t: Train, code: String, direction: int, origin: bool, held: bool, previous: Dictionary, onward: Dictionary = {}, side: String = "", clear: bool = false) -> Dictionary:
	var index: int = w.stations.map(func(s):return s.code).find(code)
	var st: Dictionary = w.stations[index]
	var candidates: Array = st.platform_tracks.filter(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, direction) and Berth.capacity(w, r) >= t.length)
	var lane := "D" if direction > 0 else "U"
	if not side.is_empty():lane = side
	var score := func(r):
		var x: Dictionary = st.platform_details[r]
		var main: bool = r == _main_road(st, direction)
		return (0 if x.lane == lane else 100) + (0 if (origin or held) != main else 10) + (1000 if held and main else 0) + int(x.road) + _off_line(w, st, x, previous, onward) + (_other_main_cost(st, r, direction, held, clear) if side.is_empty() else 0)
	candidates.sort_custom(func(a, b):return score.call(a) < score.call(b))
	# origin_spread (planner_tuning; 10 Dec 2026): starting trains take the loops of their side
	# in turn, not always the lowest (Kollam: 40 starts on platforms 3 and 4 of six).
	if origin and bool(planner_tuning.get("origin_spread", false)):
		var loops: Array = candidates.filter(func(r):return st.platform_details[r].lane == lane and r != _main_road(st, direction))
		if loops.size() > 1:
			var key := "%s:%s" % [code, lane]
			var turn: int = int(_origin_turn.get(key, 0))
			_origin_turn[key] = turn + 1
			var pick: String = loops[turn % loops.size()]
			candidates.erase(pick); candidates.push_front(pick)
	for candidate in candidates:
		if origin and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w, st, candidate, direction):continue
		if not onward.is_empty() and not _leads_on(w, candidate, direction, onward.station, onward.direction):continue
		var goal := {block=candidate, direction=direction, s=Berth.marker(w, t, candidate, direction)}
		if not previous.is_empty() and is_inf(w._stop_distance(previous.block, previous.get("direction", direction), previous.position_m, goal, [])):continue
		return {road=candidate, marker=goal.s}
	return {}

## Can a train on road r (running `direction`) reach some road of a station
## in the direction it will have there?
static func _leads_on(w, r: String, direction: int, station: int, there: int) -> bool:
	for o in w.stations[station].platform_tracks:
		if not w.graph.allows(o, there):continue
		if is_finite(w._stop_distance(r, direction, w.graph.edges[r].length * .5, {block=o, direction=there, s=w.graph.edges[o].length * .5}, [])):return true
	return false

static func _entry(w, row: Dictionary) -> Dictionary:
	var t := Train.new(row.id, 1)
	Stock.configure(t, row.booked, _rake(row, row.booked))
	var built := calls(w, row, t)
	var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
	var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
	return {row=row, train=t, calls=built.calls, path=built.path, accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0}

static func _request(e: Dictionary, departure: float) -> Dictionary:
	var request := {id=e.row.id, direction=e.row.direction, priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6, accel=.55 if e.row.category == "vb" else .28,
		departure=departure, fixed=e.row.id == "K1", calls=e.calls, accel_s=e.accel_s, decel_s=e.decel_s, length=e.train.length}
	if not e.path.is_empty():request.path = e.path
	return request

static func _precedence(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = PRIORITIES[a.row.category]; var pb: int = PRIORITIES[b.row.category]
	if pa != pb:return pa > pb
	# K1, the default playable service, is booked first among locals (R62).
	if (a.row.id == "K1") != (b.row.id == "K1"):return a.row.id == "K1"
	return Clock.parse_time(a.row.departure) < Clock.parse_time(b.row.departure)

## Coast trains first, exactly as R70 planned them; then the Kottayam legs of
## the via-Kottayam trains, pinned to their Kayamkulam times; then the line's
## own trains. Nothing planned later can move anything planned earlier.
static func plan_pinned(w) -> Dictionary:
	var planner := planner_for(w)
	via_kottayam = false
	var base_rows := definitions()
	via_kottayam = true
	var full := {}
	for row in definitions():full[row.id] = row
	var entries := []; var plans := {}
	var base := []
	for row in base_rows:base.append(_entry(w, row))
	base.sort_custom(_precedence)
	for e in base:plans[e.row.id] = planner.add(_request(e, Clock.parse_time(e.row.departure)))
	# Kottayam legs. Southbound: arrive at Kayamkulam two minutes before the
	# pinned departure, with three minutes in hand. Northbound: leave two
	# minutes after the pinned arrival.
	var legs := base.filter(func(e):return e.row.pattern.begins_with("kottayam"))
	for e in legs:
		var row: Dictionary = full[e.row.id].duplicate()
		row.last = "KYJ"; row.id = e.row.id + "@K"
		var leg := _entry(w, row)
		var p: Dictionary = plans[e.row.id]
		var request := _request(leg, 0.0)
		request.slots = [0]; request.ignore = [e.row.id]; request.fixed = false
		var merged: Dictionary
		if row.direction > 0:
			var nodes: Array = planner._nodes(request)
			var free: Dictionary = planner._times(request, nodes, {}, 0.0)
			var target: float = p.dep[0] - 120.0
			request.departure = floorf((target - 180.0 - free.arr[-1]) / 60.0) * 60.0
			# Its Ernakulam departure would fall before the day begins: it stays
			# a train that joins at Kayamkulam, as in R70.
			if request.departure < 600.0:continue
			var k: Dictionary = planner.add(request)
			if k.arr[-1] > target:
				# Booked waits on the line used up the margin: start that much earlier.
				planner.planned.pop_back()
				request.departure = maxf(60.0, request.departure - ceilf((k.arr[-1] - target) / 60.0) * 60.0)
				k = planner.add(request)
			var count: int = k.nodes.size() - 1
			var holds := {}
			for i in k.holds:holds[i] = k.holds[i]
			for i in p.holds:
				if i > 0:holds[i + count] = p.holds[i]
			var join: Dictionary = p.nodes[0].duplicate(); join.call = true
			merged = {nodes=k.nodes.slice(0, count) + [join] + p.nodes.slice(1), arr=k.arr.slice(0, count) + [k.arr[-1]] + p.arr.slice(1),
				dep=k.dep.slice(0, count) + p.dep, holds=holds}
		else:
			request.departure = p.arr[-1] + 120.0
			var k: Dictionary = planner.add(request)
			var count: int = p.nodes.size() - 1
			var holds := {}
			for i in p.holds:holds[i] = p.holds[i]
			for i in k.holds:
				if i > 0:holds[i + count] = k.holds[i]
			if k.holds.has(0) or k.start_shift > 0.0:holds[count] = holds.get(count, 0.0) + k.holds.get(0, 0.0) + k.start_shift
			var join: Dictionary = p.nodes[-1].duplicate(); join.call = true
			merged = {nodes=p.nodes.slice(0, count) + [join] + k.nodes.slice(1), arr=p.arr.slice(0, count) + [p.arr[-1]] + k.arr.slice(1),
				dep=p.dep.slice(0, count) + k.dep, holds=holds}
		plans[e.row.id] = merged
		e.row = full[e.row.id]; e.calls = leg.calls + e.calls
	entries.append_array(base)
	# The line's own trains, booked last. The Amrit Bharat expresses turn back
	# at Kayamkulam here: booked last, they could not pass the coast's locals.
	var own := []
	for row in full.values():
		if not row.pattern.begins_with("k_"):continue
		if row.pattern == "k_intercity":
			if row.last == "TVC":row.last = "KYJ"
			if row.direction > 0:row.destination = "KYJ"
			else:
				row.origin = "KYJ"
				# Authored northbound times were Thiruvananthapuram departures.
				var at: int = int(Clock.parse_time(row.departure) / 60.0) + 110
				row.departure = "%02d:%02d" % [at / 60, at % 60]
		own.append(_entry(w, row))
	own.sort_custom(_precedence)
	for e in own:plans[e.row.id] = planner.add(_request(e, Clock.parse_time(e.row.departure)))
	entries.append_array(own)
	return {planner=planner, entries=entries, plans=plans}

static func plan(w) -> Dictionary:
	if pinned:return plan_pinned(w)
	var planner := planner_for(w)
	booker = null
	if booking.get("physics", false):
		var model: Dictionary = preload("res://tools/tt_builder/check/network.gd").model(true)
		# The model is of the shipped railway: it must be the railway planned on.
		if model.get("signature", "") != Pack.signature(w):
			return {ok=false, reason="Running times from physics: the railway's model (tools/tt_builder/check/network.gd) is not of the railway planned on"}
		booker = PhysicsBooking.new(w, model, float(booking.get("allowance", .07)))
		booker.mode = str(booking.get("mode", "replace"))
		# The recovery allowance placed as slack before major stations (physics_booking
		# set_slack, docs/timetable-realism.md) when BOOKING names it.
		if booking.has("slack"):booker.set_slack(booking.slack)
		planner.booker = booker
		# The planner's settings that go with it (path_planner.gd signal_headway, hold_once,
		# leg_margin_out), then any trial setting on top.
		for key in booking.get("planner", {}):planner.set(key, booking.planner[key])
		for key in planner_tuning:planner.set(key, planner_tuning[key])
		# The kinds of station for the caps: majors from the railway's road model.
		var majors: Dictionary = PhysicsBooking.majors(model)
		for st: Dictionary in planner.stations:
			if majors.has(st.code):st.kind = "major"
			elif st.kind == "major":st.kind = "loop" if bool(st.get("pass_loop", false)) else "wayside"
			if st.kind == "wayside" and int(st.total) < 2:st.kind = "halt"
	var entries := []
	var later := []
	for row in definitions():
		if row.pattern == "route":
			var r := _route_entry(w, row)
			if not r.ok:
				push_error(r.reason); dropped.append(row.id + ": " + r.reason)
				continue
			later.append(r.entry)
			continue
		var t := Train.new(row.id, 1)
		Stock.configure(t, row.booked, _rake(row, row.booked))
		var built := calls(w, row, t)
		var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
		var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
		(entries if row.get("phase", 0) == 0 else later).append({row=row, train=t, calls=built.calls, path=built.path, accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0})
	# Precedence order: VB, superfast, mail, local; earlier departures first.
	var order := func(a, b):
		var pa: int = PRIORITIES[a.row.category]; var pb: int = PRIORITIES[b.row.category]
		if pa != pb:return pa > pb
		# K1, the default playable service, is booked first among locals (R62).
		if (a.row.id == "K1") != (b.row.id == "K1"):return a.row.id == "K1"
		return Clock.parse_time(a.row.departure) < Clock.parse_time(b.row.departure)
	# BOOKING "phase_precedence" (a priority, 8 Dec 2026): the new day's trains ranked at
	# or above it are planned among the day's own by precedence, not after them. A mail
	# planned after the day's own locals may not pass them (path_planner overtake_earlier)
	# and was booked behind them: M132 75 min at Kadakavur, 101 min in all. 0: by phase.
	var merge_from := int(booking.get("phase_precedence", 0))
	if merge_from > 0:
		var kept := []
		for e in later:
			if PRIORITIES[e.row.category] >= merge_from:entries.append(e)
			else:kept.append(e)
		later = kept
	entries.sort_custom(order)
	# The new day's trains (phase 1) are planned after the day's own, around them.
	later.sort_custom(order)
	entries.append_array(later)
	var plans := {}
	chosen_departures = {}
	entries = entries.filter(func(e):return not cut.has(e.row.id))
	# Optional rows (a capacity variant's added services) are planned after every other
	# train, around them: the day's own plans are not moved by them.
	var own_rows: Array = entries.filter(func(e):return not e.row.get("optional", false))
	var optional_rows: Array = entries.filter(func(e):return e.row.get("optional", false))
	entries = own_rows + optional_rows
	for e in entries:
		if e.row.pattern == "route":
			var rr := _route_request(e, Clock.parse_time(e.row.departure))
			if booker != null:_with_sim(rr, e.row)
			if fixed_departures.has(e.row.id):
				rr.departure = Clock.parse_time(fixed_departures[e.row.id]); rr.slots = [0]
				if free.has(e.row.id):rr.slots = PINNED_SLOTS; rr.keep = true
			if e.row.get("optional", false):
				rr.optional = true
				# BOOKING optional_slots: an added row keeps within half an hour of its time.
				if bool(booking.get("optional_slots", false)):rr.slots = PINNED_SLOTS
			plans[e.row.id] = planner.add(rr)
			if plans[e.row.id].is_empty():
				# An optional row the planner could not fit within the caps, or (drop_long_hold)
				# a stopping train with no path within the hold limit: left out.
				dropped.append(e.row.id + (": over the caps (optional)" if e.row.get("optional", false) else ": held too long at one call"))
				plans.erase(e.row.id)
				continue
			chosen_departures[e.row.id] = rr.departure + plans[e.row.id].slot
			continue
		var request := {id=e.row.id, direction=e.row.direction, priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6, accel=.55 if e.row.category == "vb" else .28,
			departure=Clock.parse_time(e.row.departure), fixed=e.row.id == "K1", calls=e.calls, accel_s=e.accel_s, decel_s=e.decel_s, length=e.train.length}
		if not e.path.is_empty():request.path = e.path
		if booker != null:_with_sim(request, e.row)
		if e.row.get("phase", 0) == 0 and pinned_departures.has(e.row.id):
			request.departure = Clock.parse_time(pinned_departures[e.row.id]); request.slots = PINNED_SLOTS; request.keep = true
		if fixed_departures.has(e.row.id):
			request.departure = Clock.parse_time(fixed_departures[e.row.id]); request.slots = [0]; request.erase("keep")
			if free.has(e.row.id):request.slots = PINNED_SLOTS; request.keep = true
		plans[e.row.id] = planner.add(request)
		if plans[e.row.id].is_empty():
			# path_planner.gd drop_long_hold: no path within the hold limit.
			dropped.append(e.row.id + ": held too long at one call")
			plans.erase(e.row.id)
			continue
		chosen_departures[e.row.id] = request.departure + plans[e.row.id].slot
	# The single legs the plan does not carry: opposing trains booked apart (path_planner.gd).
	planner.separate_legs()
	entries = entries.filter(func(e):return plans.has(e.row.id))
	return {planner=planner, entries=entries, plans=plans}

static func pack(w, predictive: bool=true) -> Dictionary:
	var planned := plan(w)
	if not planned.get("ok", true):return planned
	var services := []
	other_main_stands = []
	for e in planned.entries:
		var result := route_service(w, e, planned.plans[e.row.id]) if e.row.pattern == "route" else service(w, e, planned.plans[e.row.id])
		if not result.ok:return result
		services.append(result.data)
	services.sort_custom(func(a, b):return a.id.naturalnocasecmp_to(b.id) < 0 if a.id != "K1" and b.id != "K1" else a.id == "K1")
	# Stands booked on the other line's main, each with the first opposing train
	# planned at the station in its window (REFUGE_MARGIN either side), if any.
	var stands := []
	for s: Dictionary in other_main_stands:
		var x := s.duplicate()
		x.opposing = planned.planner._opposing_at({id=s.train}, s.station, s.dir, s.from - Planner.REFUGE_MARGIN, s.to + Planner.REFUGE_MARGIN)
		stands.append(x)
	return {ok=true, dropped=dropped, refuges=stands, overtakes=planned.planner.overtakes(), unresolved=planned.planner.unresolved, log=planned.planner.log, data={format="train-game-services",version=1,layout="kerala_coast",boundary_network=true,layout_signature=Pack.signature(w),
		name="Coastal Overtakes · Predictive V2",world_start="00:00",day=1,
		dispatcher="predictive" if predictive else "classic",services=services,
		provenance={kind="authored representative operating day",notice="Not a published Indian Railways timetable. Portal times are corridor entry or exit times; distant journey names are off-map continuations. Vande Bharat through workings beyond Thiruvananthapuram and all frequencies are fictional. Booked waits come from an offline path plan in precedence order.",reference="Calling patterns informed by Southern Zone timetable 2018 tables 12-13; times are newly authored."}}}

static var dropped: Array = []
## Set while a train of the line north of Ernakulam is given its Ernakulam road.
static var north_road := ""

## R73: the day on the map continued to Kozhikode. `base` is the R72 pack.
## Every train keeps its booked times at and south of Ernakulam. A train that
## entered or left by the old portal north of Ernakulam now runs to or from the
## Kozhikode portal: its northern leg is booked against the other northern
## legs only (the continuation is double line), ending at its unchanged
## Ernakulam arrival or starting at its unchanged departure.
static func north_pack(w, base: Dictionary) -> Dictionary:
	var planner := planner_for(w)
	var rows := {}
	for row in definitions():rows[row.id] = row
	var legs := []
	for s: Dictionary in base.services:
		var inbound: bool = s.stops[0].get("boundary", "") == "entry" and str(s.stops[0].block).begins_with("ERS_PORTAL")
		var outbound: bool = s.stops[-1].get("boundary", "") == "exit" and str(s.stops[-1].block).begins_with("ERS_PORTAL")
		if not inbound and not outbound:continue
		var row: Dictionary = rows[s.id].duplicate()
		# A train named for Kozhikode, Shoranur or Thrissur starts or ends
		# there; the others run through to the portal beyond Kozhikode.
		var named: String = row.origin if row.direction > 0 else row.destination
		row.first = NORTH_TERMINALS.get(named, "NORTH"); row.last = "ERS"
		var e := _entry(w, row)
		e.service = s; e.inbound = inbound
		var at: Dictionary = s.stops[1] if inbound else s.stops[-2]
		if not str(at.block).begins_with("ERS_P"):return {ok=false, reason=s.id + ": no Ernakulam call beside the old portal"}
		# Seconds since midnight of its pinned Ernakulam arrival or departure.
		e.pinned = Clock.parse_time(s.departure) + (float(at.minutes_from_origin) + (0.0 if inbound else float(at.dwell_minutes))) * 60.0
		legs.append(e)
	legs.sort_custom(_precedence)
	var plans := {}; var late := []
	for e in legs:
		var request := _request(e, 0.0)
		request.slots = [0]; request.fixed = false
		if e.inbound:
			var free: Dictionary = planner._times(request, planner._nodes(request), {}, 0.0)
			request.departure = floorf((e.pinned - 60.0 - free.arr[-1]) / 60.0) * 60.0
			# It would have to pass Kozhikode before the day begins: it joins the
			# day at the furthest station it can leave after 00:10 instead.
			for origin: String in NORTH_ORIGINS.slice(NORTH_ORIGINS.find(e.row.first) + 1):
				if request.departure >= 600.0:break
				var shorter: Dictionary = e.row.duplicate(); shorter.first = origin
				var again := _entry(w, shorter)
				e.calls = again.calls; e.path = again.path; e.row = shorter
				request = _request(e, 0.0); request.slots = [0]; request.fixed = false
				free = planner._times(request, planner._nodes(request), {}, 0.0)
				request.departure = floorf((e.pinned - 60.0 - free.arr[-1]) / 60.0) * 60.0
			if request.departure < 600.0:
				e.from_ernakulam = true
				continue
			var k: Dictionary = planner.add(request)
			for attempt in 4:
				if k.arr[-1] <= e.pinned:break
				# Booked waits on the way used up the margin: start that much earlier.
				planner.planned.pop_back()
				request.departure -= ceilf((k.arr[-1] - e.pinned) / 60.0) * 60.0
				k = planner.add(request)
			if k.arr[-1] > e.pinned:late.append(e.row.id)
			plans[e.row.id] = k
		else:
			request.departure = e.pinned
			var k: Dictionary = planner.add(request)
			if k.dep[0] > e.pinned + 1.0:late.append(e.row.id)
			plans[e.row.id] = k
	var by_id := {}
	for e in legs:
		if e.get("from_ernakulam", false):
			# Its Ernakulam arrival is within minutes of midnight: it starts there.
			var starts: Dictionary = e.service.duplicate(true)
			var gone: float = float(starts.stops[1].minutes_from_origin) + float(starts.stops[1].dwell_minutes)
			var at: float = Clock.parse_time(starts.departure) + gone * 60.0
			starts.departure = "%02d:%02d" % [int(at / 3600.0), int(fposmod(at, 3600.0) / 60.0)]
			starts.stops = starts.stops.slice(1)
			for stop: Dictionary in starts.stops:stop.minutes_from_origin = snappedf(maxf(0.0, float(stop.minutes_from_origin) - gone), .1)
			starts.stops[0].dwell_minutes = 0.0
			by_id[starts.id] = starts
			continue
		var built := service(w, e, plans[e.row.id])
		if not built.ok:return built
		var s: Dictionary = e.service.duplicate(true)
		var leg: Array = built.data.stops
		var base_start: float = Clock.parse_time(s.departure)
		var leg_start: float = plans[e.row.id].dep[0]
		if e.inbound:
			var shift: float = snappedf((base_start - leg_start) / 60.0, .1)
			var stops: Array = leg.slice(0, leg.size() - 1)
			for stop: Dictionary in s.stops.slice(1):
				stop.minutes_from_origin = snappedf(float(stop.minutes_from_origin) + shift, .1); stops.append(stop)
			s.stops = stops; s.departure = built.data.departure
		else:
			var stops: Array = s.stops.slice(0, s.stops.size() - 1)
			var shift: float = snappedf((leg_start - base_start) / 60.0, .1)
			# The northern leg could not leave at the pinned minute: a longer stand.
			stops[-1].dwell_minutes = snappedf(maxf(float(stops[-1].dwell_minutes), shift - float(stops[-1].minutes_from_origin)), .1)
			for stop: Dictionary in leg.slice(1):
				stop.minutes_from_origin = snappedf(float(stop.minutes_from_origin) + shift, .1); stops.append(stop)
			s.stops = stops
		by_id[s.id] = s
	var services := []
	for s: Dictionary in base.services:services.append(by_id.get(s.id, s))
	# The continuation's own trains, booked last around everything above. At
	# Ernakulam they use the two bay-side roads the R72 day leaves free.
	north_services = true
	var own := []
	for row in definitions():
		if row.pattern.begins_with("n_"):own.append(_entry(w, row))
	north_services = false
	own.sort_custom(_precedence)
	var turn := 0
	for e in own:
		var k: Dictionary = planner.add(_request(e, Clock.parse_time(e.row.departure)))
		if e.row.last == "ERS":
			north_road = "ERS_P5" if turn % 2 == 0 else "ERS_P6"; turn += 1
		var built := service(w, e, k)
		north_road = ""
		if not built.ok:return built
		services.append(built.data)
	services.sort_custom(func(a, b):return a.id.naturalnocasecmp_to(b.id) < 0 if a.id != "K1" and b.id != "K1" else a.id == "K1")
	var data: Dictionary = base.duplicate(true)
	data.services = services; data.layout_signature = Pack.signature(w)
	return {ok=true, data=data, legs=legs.size(), late=late, overtakes=planner.overtakes(), unresolved=planner.unresolved, log=planner.log}

## Which kind of hold a call has (see slack_coast_line): "coast" or "nagercoil" at a
## station with single line on either side (its holds are crossings), north of
## Thiruvananthapuram Central or from it southwards; "double" elsewhere.
static func _hold_line(w, station: int, direction: int) -> String:
	if station < 0:return "double"
	var st: Dictionary = w.stations[station]
	if Frames.tracks_beyond(w, st, direction) != 1 and Frames.tracks_beyond(w, st, -direction) != 1:return "double"
	for other in w.stations:
		if other.code == "TVC" and not st.has("line"):return "nagercoil" if st.s >= other.s else "coast"
	return "coast"

static func service(w, e: Dictionary, p: Dictionary) -> Dictionary:
	var row: Dictionary = e.row; var t: Train = e.train
	var nodes: Array = p.nodes
	var stops := []
	var start: float = p.dep[0]
	var previous := {}
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if not n.call:continue
		var c: Dictionary = {}
		for x in e.calls:
			if x.station == n.station and (n.station >= 0 or absf(x.s - n.s) < 1.0):c = x
		if c.is_empty():c = {code=w.stations[n.station].code, station=n.station, s=n.s, boundary="", dwell=0.0}
		var held: float = p.holds.get(i, 0.0)
		var road := ""; var marker := 0.0
		var via: bool = _via(row)
		# Via Kottayam a train leaves Ernakulam northwards: the opposite sense
		# on the coast line's axis to the rest of its run.
		var here: int = -row.direction if via and c.code == "ERS" else row.direction
		if c.boundary.is_empty():
			var onward := {}
			if i + 1 < nodes.size() and nodes[i + 1].station >= 0:
				onward = {station=nodes[i + 1].station, direction=-row.direction if via and w.stations[nodes[i + 1].station].code == "ERS" else row.direction}
			elif not via:
				var beyond: Dictionary = Frames.neighbour(w, w.stations[n.station], row.direction)
				if not beyond.is_empty():onward = {station=w.stations.find(beyond), direction=row.direction}
			# At Ernakulam the Kottayam line joins the Up side of the north
			# throat: its trains use the Up-side platforms in both directions.
			var choice := choose_road(w, t, c.code, here, i == 0, held >= 60.0, previous, onward, "U" if via and c.code == "ERS" else "", n.get("refuge_clear", false))
			if c.code == "ERS" and not north_road.is_empty():choice = {road=north_road, marker=Berth.marker(w, t, north_road, here)}
			if choice.is_empty() and n.get("technical", false):
				dropped.append(row.id + "@" + c.code)
				continue
			if choice.is_empty():return {ok=false, reason=row.id + ": no passenger face for " + c.code}
			road = choice.road; marker = choice.marker
			if i > 0:_note_stand(w, row.id, n, road, here, held >= 60.0, p.arr[i], p.dep[i])
		else:
			road = c.road; marker = c.marker
		var arrival: float = p.arr[i]; var departure: float = p.dep[i]
		var minutes := 0.0 if stops.is_empty() else snappedf((arrival - start) / 60.0, .1)
		if not stops.is_empty():minutes = maxf(minutes, stops[-1].minutes_from_origin + stops[-1].dwell_minutes + .1)
		var dwell := 0.0 if stops.is_empty() or i == nodes.size() - 1 or not c.boundary.is_empty() else snappedf((departure - arrival) / 60.0, .1)
		var name: String = Network.station_name(w, c.code) if c.boundary.is_empty() else ("Enters railway north of %s" % w.stations[0].code if c.code == "NORTH" and c.boundary == "entry" else ("Continues north beyond %s" % w.stations[0].code if c.code == "NORTH" else ("Enters railway south of NCJ" if c.boundary == "entry" else "Continues south beyond NCJ")))
		var stop := {name=name, block=road, direction=here, position_m=marker, minutes_from_origin=minutes, dwell_minutes=dwell}
		if held >= 60.0 and i > 0:stop.booked_wait_minutes = snappedf(held / 60.0, .1)
		if holds_as_slack and stop.has("booked_wait_minutes") and {coast=slack_coast_line, nagercoil=slack_nagercoil_line, double=slack_double_line}[_hold_line(w, n.station, here)]:
			# The hold is booked as time in hand before the call, not as dwell:
			# the departure is unchanged and a train on time still stands until
			# it (the overtake or crossing happens as planned), but a late train
			# leaves after its normal dwell instead of standing the whole hold.
			var hold: float = minf(stop.booked_wait_minutes, dwell)
			stop.minutes_from_origin = snappedf(minutes + hold, .1); stop.dwell_minutes = snappedf(dwell - hold, .1)
		if n.get("technical", false):stop.technical = true
		if not c.boundary.is_empty():stop.boundary = c.boundary
		stops.append(stop); previous = {block=road, position_m=marker, direction=here}
	var origin := Network.station_name(w, row.origin); var destination := Network.station_name(w, row.destination)
	var suffix := ""
	if _via(row) and row.pattern != "k_local":suffix = " via Kottayam"
	if not _via(row) and row.pattern.begins_with("kottayam"):
		# Journey names say the train runs via Kottayam; its map end is KYJ.
		if row.direction > 0:origin += " (via Kottayam)"
		else:destination += " (via Kottayam)"
	var category: String = {local="Passenger", mail="Mail / Express", superfast="Superfast", vb="Vande Bharat"}[row.category]
	if row.pattern == "intercity":category = "Intercity Express"
	elif row.pattern == "k_intercity":category = "Amrit Bharat Express"
	elif row.pattern == "kottayam":category = "Express"
	elif row.pattern in ["k_local", "n_local"]:category = "DEMU" if row.stock == "demu" else "MEMU"
	elif row.pattern == "n_intercity":category = "Intercity Express"
	if NAMED_LABELS.has(row.stock):category = NAMED_LABELS[row.stock]
	category += suffix
	var hh := int(fposmod(start, 86400.0) / 3600.0); var mm := int(fposmod(start, 3600.0) / 60.0)
	var data := {id=row.id, name=origin + "–" + destination + " " + category, stock=row.stock, rake=_rake(row, row.stock),
		priority=PRIORITIES[row.category], speed_limit_kmh=SPEED_CAP[row.category], scheduled_entry=true, departure="%02d:%02d" % [hh, mm], day=1, stops=stops,
		journey={origin=origin, destination=destination, category=row.category, representative=true}}
	if _booked_as(row):
		data.booked = row.booked; data.booked_rake = _rake(row, row.booked)
	return {ok=true, data=data}

# ---------------------------------------------------------------------------
# Route rows (the new day, 5 Dec 2026, docs/new-day.md): trains over any of the
# lines, given as waypoints. "CODE" calls there, "~CODE" passes it, "CODE!" calls
# and reverses there (docs/reversing.md), "@N"/"@S"/"@C" are the portals beyond
# Kozhikode, Nagercoil and Coimbatore Jn. Between waypoints the train takes the
# shortest way over the station graph: each line's stations in order, and the
# junction links below. `stops` names the other calls: "all", a class ("mail",
# "superfast", "vb") or a list of codes.

## Line speed caps (km/h) of the further lines whose sections carry none.
const LINE_KMH := {palakkad=110.0, nilambur=85.0, guruvayur=90.0, dindigul=110.0, nagercoil_bypass=50.0}
## Junction links: [a, b, metres, km/h, direction at a and at b running a -> b].
## Metres and speeds are the leg as booked (turnouts, single legs, the chords).
const JUNCTION_LINKS := [["SRR","SRRA",2100.0,50.0,1,1], ["SRRB","SRRA",1100.0,60.0,-1,1], ["SRR","VDKS",3700.0,50.0,-1,1],
	["PNQ","AMLR",5400.0,60.0,-1,1], ["ERN","ERSD",2400.0,45.0,1,1], ["ERS","ERSD",1600.0,50.0,-1,1], ["MVLK","KYJ",6100.0,100.0,1,1],
	# Line A (Kerala.dindigul_line; docs/extension-plan.md): Nagercoil Jn's L fan to its
	# bypass cabin on line A, and the bypass from the coast cabin. Used only when built.
	["NCJ","NBPB",2400.0,40.0,-1,1], ["NBPA","NBPB",3100.0,50.0,1,1]]
## More links, of lines the day's own definitions do not use (tools/timetables/kerala_extension.gd). Empty: as before.
static var more_links: Array = []
## Portals: station beside it, and the running direction out through it.
const PORTALS := {"@N": ["CLT", -1], "@S": ["NCJ", 1], "@C": ["CBE", 1]}
## A portal waypoint: "@N"/"@S"/"@C" (PORTALS above), or "@CODE" for the portal beyond
## station CODE wherever the layout has one (w.scenery.network_portals: the coast's two
## ends and the far end of any further line that ends in a portal, docs/extension-plan.md):
## [station, running direction out through it], or [] when there is none.
static func portal_of(w, token: String) -> Array:
	if PORTALS.has(token): return PORTALS[token]
	var code := token.trim_prefix("@")
	var portals: Dictionary = w.scenery.get("network_portals", {})
	for road: String in portals:
		var p: Dictionary = portals[road]
		if str(p.get("station", "")) == code and str(p.get("kind", "")) == "exit": return [code, int(p.direction)]
	return []
const P_MAIL := ["OTP","PGT","PTJ","CBE","ERN","PNQ","GUV","AAM","VNB","NIL"]
const P_SUPERFAST := ["PGT","CBE","ERN","GUV","NIL"]
const ROUTE_VB := ["ERS","ERN","TCR","PGT","CBE"]
## A line's own platforms at a junction station (real numbers), taken first by its trains:
## the Nilambur branch is Shoranur's platform 1 road (platforms 1 and 2 face it), and a train
## on it there touches no Kozhikode line (docs/shoranur-junction.md).
const OWN_ROADS := {"SRR": {"nilambur": [1, 2]}}
## Stations where a route train stands longer: 2 min, mails and superfasts 5 at the first five.
const LONG_CALLS := ["ERS","QLN","TVC","PGT","SRR","CBE","TCR","CLT","KTYM","ERN","KYJ","TVCN","GUV","NIL"]

static func _station_graph(w) -> Dictionary:
	var adj := {}
	var by_line := {}
	for i in w.stations.size():
		var line: String = str(w.stations[i].get("line", ""))
		if not by_line.has(line):by_line[line] = []
		by_line[line].append(i)
		adj[i] = []
	for line in by_line:
		var list: Array = by_line[line]
		for k in list.size() - 1:
			var m: float = absf(float(w.stations[list[k + 1]].s) - float(w.stations[list[k]].s))
			adj[list[k]].append([list[k + 1], m, {}]); adj[list[k + 1]].append([list[k], m, {}])
	var codes: Array = w.stations.map(func(s):return s.code)
	for j: Array in JUNCTION_LINKS + more_links:
		var a: int = codes.find(j[0]); var b: int = codes.find(j[1])
		if a < 0 or b < 0:continue
		adj[a].append([b, j[2], {m=j[2], kmh=j[3], from_dir=j[4], to_dir=j[5]}])
		adj[b].append([a, j[2], {m=j[2], kmh=j[3], from_dir=-j[5], to_dir=-j[4]}])
	return adj

static func _shortest(adj: Dictionary, a: int, b: int) -> Array:
	var best := {a: 0.0}; var back := {}; var open := [a]; var done := {}
	while not open.is_empty():
		var k := 0
		for x in open.size():
			if best[open[x]] < best[open[k]]:k = x
		var at: int = open[k]; open.remove_at(k)
		if done.has(at):continue
		done[at] = true
		if at == b:break
		for e: Array in adj[at]:
			var c: float = best[at] + float(e[1])
			if c < best.get(e[0], INF):
				best[e[0]] = c; back[e[0]] = at; open.append(e[0])
	if not best.has(b):return []
	var path := [b]
	while path[0] != a:path.push_front(back[path[0]])
	return path

static func _link(adj: Dictionary, a: int, b: int) -> Dictionary:
	for e: Array in adj[a]:
		if e[0] == b:return e[2]
	return {}

## The planner's nodes for a route row: every station passed, with its running
## direction, calls, dwells, reversals, junction legs and portals.
static func _route_entry(w, row: Dictionary) -> Dictionary:
	var t := Train.new(row.id, 1)
	Stock.configure(t, row.booked, _rake(row, row.booked))
	var codes: Array = w.stations.map(func(s):return s.code)
	var adj := _station_graph(w)
	var wps := []
	for raw: String in row.route:
		var wp := {code=raw.trim_prefix("~").trim_suffix("!"), call=not raw.begins_with("~"), reverse=raw.ends_with("!"), portal=raw.begins_with("@")}
		if wp.portal:
			var portal := portal_of(w, raw)
			if portal.is_empty():return {ok=false, reason=row.id + ": no portal " + raw}
			wp.code = portal[0]; wp.call = false
		wp.index = codes.find(wp.code)
		if wp.index < 0:return {ok=false, reason=row.id + ": no station " + wp.code}
		wps.append(wp)
	var entry_portal: bool = str(row.route[0]).begins_with("@"); var exit_portal: bool = str(row.route[-1]).begins_with("@")
	# Stations in order, with the waypoint (if any) each is.
	var seq := [{i=wps[0].index, wp=wps[0]}]
	for k in range(1, wps.size()):
		var path := _shortest(adj, wps[k - 1].index, wps[k].index)
		if path.is_empty():return {ok=false, reason=row.id + ": no way from %s to %s" % [wps[k - 1].code, wps[k].code]}
		for x in range(1, path.size()):seq.append({i=path[x], wp=wps[k] if x == path.size() - 1 else {}})
	var wanted: Array = []
	if row.stops is Array:wanted = row.stops
	elif row.stops == "mail":wanted = MAIL + N_MAIL + K_MAIL + INTERCITY + P_MAIL
	elif row.stops == "superfast":wanted = SUPERFAST + N_SUPERFAST + K_SUPERFAST + P_SUPERFAST
	elif row.stops == "vb":wanted = ROUTE_VB
	var nodes := []
	for k in seq.size():
		var i: int = seq[k].i
		var st: Dictionary = w.stations[i]
		var wp: Dictionary = seq[k].wp
		var dir_in := 0; var dir_out := 0; var leg := {}
		if k > 0:
			var prev: int = seq[k - 1].i
			leg = _link(adj, prev, i)
			dir_in = (1 if float(st.s) > float(w.stations[prev].s) else -1) if leg.is_empty() else int(leg.to_dir)
		if k < seq.size() - 1:
			var next: int = seq[k + 1].i
			var out := _link(adj, i, next)
			dir_out = (1 if float(w.stations[next].s) > float(st.s) else -1) if out.is_empty() else int(out.from_dir)
		var reverse: bool = not wp.is_empty() and wp.reverse
		if k == 0:dir_in = dir_out
		if k == seq.size() - 1:dir_out = dir_in
		if reverse == (dir_in == dir_out):return {ok=false, reason=row.id + ": " + ("no reversal possible at " if reverse else "would reverse at ") + str(st.code)}
		var face: bool = st.passenger_open and st.platform_tracks.any(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, dir_in) and Berth.capacity(w, r) >= t.length)
		var forced: bool = (k == 0 and not entry_portal) or (k == seq.size() - 1 and not exit_portal) or (not wp.is_empty() and wp.call)
		var passing: bool = not wp.is_empty() and not wp.call and not wp.portal
		# "stations": every station but the railway's halts (a long local within the pack's
		# 64 stops; 9 Dec 2026, the full-length locals).
		var every: bool = row.stops is String and (row.stops == "all" or (row.stops == "stations" and not bool(st.get("halt", false)) and not bool(st.get("through_halt", false))))
		var call: bool = forced or (not passing and face and (every or st.code in wanted))
		if call and not face:
			if forced:return {ok=false, reason=row.id + ": no platform for the train at " + str(st.code)}
			call = false
		var dwell := 0.0
		if call:
			dwell = 120.0 if st.code in LONG_CALLS or row.category == "vb" else 60.0
			if row.category in ["mail", "superfast"] and st.code in ["ERS","QLN","TVC","PGT","SRR"]:dwell = 300.0
			if reverse:dwell = maxf(dwell, (preload("res://sim/reversal.gd").default_minutes(t) + 2.0) * 60.0)
		var node := {station=i, s=float(st.s), call=call, dwell=dwell, boundary="", dir=dir_in}
		if not leg.is_empty():
			node.leg_m = leg.m; node.leg_mps = float(leg.kmh) / 3.6
		if reverse:
			node.reverse = true; node.dir_out = dir_out
			if st.code == "SRR":node.platforms = [4, 5, 6, 7]
		# A line's own road at a junction station, taken first when the train can use it.
		for near in [seq[k - 1].i if k > 0 else -1, seq[k + 1].i if k < seq.size() - 1 else -1]:
			if near >= 0 and OWN_ROADS.get(str(st.code), {}).has(str(w.stations[near].get("line", ""))):node.prefer = OWN_ROADS[str(st.code)][str(w.stations[near].line)]
		nodes.append(node)
	# Portals: the run to or from them at 70 km/h, as the planner's coast portals.
	if entry_portal:
		var first: Dictionary = nodes[0]
		var road: String = "%s_PORTAL_%s" % [w.stations[first.station].code, "D" if int(first.dir) > 0 else "U"]
		var p := _portal_node(w, t, road, int(first.dir), "entry")
		first.leg_m = absf(float(first.s) - float(p.s)); first.leg_mps = 70.0 / 3.6; first.leg_share = 1.0
		nodes.push_front(p)
	if exit_portal:
		var last: Dictionary = nodes[-1]
		var road: String = "%s_PORTAL_%s" % [w.stations[last.station].code, "D" if int(last.dir) > 0 else "U"]
		var p := _portal_node(w, t, road, int(last.dir), "exit")
		p.leg_m = absf(float(last.s) - float(p.s)); p.leg_mps = 70.0 / 3.6; p.leg_share = 1.0
		nodes.append(p)
	if nodes[0].station >= 0:nodes[0].call = true
	if nodes[-1].station >= 0:nodes[-1].call = true
	nodes[0].dwell = 0.0; nodes[-1].dwell = 0.0
	var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
	var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
	return {ok=true, entry={row=row, train=t, gnodes=nodes, calls=[], path=[], accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0}}

static func _portal_node(w, t: Train, road: String, dir: int, boundary: String) -> Dictionary:
	var marker := Berth.marker(w, t, road, dir)
	var edge: Dictionary = w.graph.edges[road]
	return {station=-1, s=lerpf(edge.chainage_start, edge.chainage_end, marker / edge.length), call=true, dwell=0.0, boundary=boundary, dir=dir, road=road, marker=marker}

static func _route_request(e: Dictionary, departure: float) -> Dictionary:
	return {id=e.row.id, direction=int(e.gnodes[0].dir), priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6,
		accel=.55 if e.row.category == "vb" else .28, departure=departure, fixed=false, calls=[], accel_s=e.accel_s, decel_s=e.decel_s, general=true, gnodes=e.gnodes, length=e.train.length}

## Can a train on (road, dir, s) reach the onward node (a station's road in its
## direction, or a portal road)?
static func _reaches_onward(w, road: String, dir: int, s: float, onward: Dictionary) -> bool:
	if onward.has("road"):
		return is_finite(w._stop_distance(road, dir, s, {block=onward.road, direction=onward.dir, s=onward.s}, []))
	for o: String in w.stations[onward.station].platform_tracks:
		if not w.graph.allows(o, onward.dir):continue
		if is_finite(w._stop_distance(road, dir, s, {block=o, direction=onward.dir, s=w.graph.edges[o].length * .5}, [])):return true
	return false

static func _route_road(w, t: Train, n: Dictionary, origin: bool, held: bool, previous: Dictionary, onward: Dictionary) -> Dictionary:
	var st: Dictionary = w.stations[n.station]
	var dir := int(n.dir)
	var reverse: bool = n.get("reverse", false)
	var platforms: Array = n.get("platforms", [])
	var candidates: Array = st.platform_tracks.filter(func(r):
		var x: Dictionary = st.platform_details[r]
		if x.platform_width <= 0 or x.get("storage", false) or not w.graph.allows(r, dir) or Berth.capacity(w, r) < t.length:return false
		if reverse and not w.graph.allows(r, -dir):return false
		return platforms.is_empty() or x.get("platform_numbers", []).any(func(p):return int(p) in platforms))
	var lane := "D" if dir > 0 else "U"
	var score := func(r):
		var x: Dictionary = st.platform_details[r]
		var main: bool = r == _main_road(st, dir)
		var own: bool = x.get("platform_numbers", []).any(func(p):return int(p) in n.get("prefer", []))
		return (-500 if own else 0) + (0 if x.lane == lane else 100) + (0 if (origin or held) != main else 10) + (1000 if held and main else 0) + int(x.road) + _off_line(w, st, x, previous, onward) + _other_main_cost(st, r, dir, held, n.get("refuge_clear", false))
	candidates.sort_custom(func(a, b):return score.call(a) < score.call(b))
	# A start keeps to its own side's roads; where none of them leads to the next call
	# (Tirunelveli for Tenkasi: only the western roads, 24 Dec 2026), any road that does.
	if origin:
		var own_side: Array = candidates.filter(func(c):return preload("res://sim/depot_workings.gd").terminal_road_compatible(w, st, c, dir))
		candidates = own_side + candidates.filter(func(c):return c not in own_side)
	for c: String in candidates:
		var marker := Berth.marker(w, t, c, dir)
		if not previous.is_empty():
			var from_dir: int = -int(previous.direction) if previous.reverse else int(previous.direction)
			var from_s: float = float(previous.position_m) - int(previous.direction) * t.length if previous.reverse else float(previous.position_m)
			if is_inf(w._stop_distance(previous.block, from_dir, from_s, {block=c, direction=dir, s=marker}, [])):continue
		if not onward.is_empty():
			if not _reaches_onward(w, c, -dir if reverse else dir, marker - dir * t.length if reverse else marker, onward):continue
		return {road=c, marker=marker}
	return {}

static func route_service(w, e: Dictionary, p: Dictionary) -> Dictionary:
	var row: Dictionary = e.row; var t: Train = e.train
	var nodes: Array = p.nodes
	var stops := []
	var start: float = p.dep[0]
	var previous := {}
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if not n.call:continue
		var held: float = p.holds.get(i, 0.0)
		var dir := int(n.dir)
		var road := ""; var marker := 0.0
		var code: String = "" if n.station < 0 else str(w.stations[n.station].code)
		if n.station < 0:
			road = n.road; marker = n.marker
		else:
			var onward := {}
			if i + 1 < nodes.size():
				var x: Dictionary = nodes[i + 1]
				onward = {road=x.road, s=x.marker, dir=int(x.dir)} if x.station < 0 else {station=x.station, dir=int(x.dir)}
			var choice := _route_road(w, t, n, i == 0, held >= 60.0, previous, onward)
			if choice.is_empty() and n.get("technical", false):
				dropped.append(row.id + "@" + code)
				continue
			if choice.is_empty():return {ok=false, reason=row.id + ": no road for the train at " + code}
			road = choice.road; marker = choice.marker
			if i > 0:_note_stand(w, row.id, n, road, dir, held >= 60.0, p.arr[i], p.dep[i])
		var arrival: float = p.arr[i]; var departure: float = p.dep[i]
		var minutes := 0.0 if stops.is_empty() else snappedf((arrival - start) / 60.0, .1)
		if not stops.is_empty():minutes = maxf(minutes, stops[-1].minutes_from_origin + stops[-1].dwell_minutes + .1)
		var dwell := 0.0 if stops.is_empty() or i == nodes.size() - 1 or not n.boundary.is_empty() else snappedf((departure - arrival) / 60.0, .1)
		var name: String = Network.station_name(w, code)
		if n.station < 0:
			var beside: String = Network.station_name(w, road.get_slice("_PORTAL", 0))
			name = ("Enters railway beyond %s" if n.boundary == "entry" else "Continues beyond %s") % beside
		var stop := {name=name, block=road, direction=dir, position_m=marker, minutes_from_origin=minutes, dwell_minutes=dwell}
		if held >= 60.0 and i > 0:stop.booked_wait_minutes = snappedf(held / 60.0, .1)
		if n.get("technical", false):stop.technical = true
		if not n.boundary.is_empty():stop.boundary = n.boundary
		if n.get("reverse", false):
			stop.reverse = true
			if n.has("platforms"):stop.platforms = n.platforms
		stops.append(stop); previous = {block=road, position_m=marker, direction=dir, reverse=n.get("reverse", false)}
	var origin := Network.station_name(w, row.origin); var destination := Network.station_name(w, row.destination)
	var hh := int(fposmod(start, 86400.0) / 3600.0); var mm := int(fposmod(start, 3600.0) / 60.0)
	var data := {id=row.id, name=origin + "–" + destination + " " + str(row.label), stock=row.stock, rake=_rake(row, row.stock),
		priority=PRIORITIES[row.category], speed_limit_kmh=SPEED_CAP[row.category], scheduled_entry=true, departure="%02d:%02d" % [hh, mm], day=1, stops=stops,
		journey={origin=origin, destination=destination, category=row.category, representative=true}}
	if _booked_as(row):
		data.booked = row.booked; data.booked_rake = _rake(row, row.booked)
	return {ok=true, data=data}
