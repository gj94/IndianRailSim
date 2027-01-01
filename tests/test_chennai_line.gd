extends RefCounted
## Stage 1 of the railway into Chennai (docs/chennai/map.md): on from line A's end at Tamaraipadi
## by the mapped track (tools/maps/chennai_line.py), Tiruchchirappalli Jn and Ponmalai laid whole,
## with the branches that leave there ending in portals. Behind Kerala.chennai_line, on by default since the day of 917 trains.
# (It asks for the switch as shipped: on.)
const NEEDS_THE_LINE := ["test_the_switch_is_on_with_the_shipped_railway_and_off_with_todays"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Pack := preload("res://sim/service_pack.gd")
const Trial := preload("res://sim/trial_services.gd")
const Boundary := preload("res://sim/boundary_services.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Kinks := preload("res://tools/track_kinks.gd")
const LineA := preload("res://tests/test_dindigul_line.gd")
const OFFICIAL_TPJ_VM := 177530.0
const Policy := preload("res://sim/priority_dispatch.gd")
const OFFICIAL_VM_TBM := 133620.0 # (162.76 - 29.14, official_km.json)
const LINES := "res://data/routes/kerala_coast/lines/"
const PIECES := ["villupuram", "ponmalai_third", "pudukkottai", "trichy_karur", "thanjavur", "vriddhachalam_salem",
	"vriddhachalam_cuddalore", "villupuram_cuddalore", "villupuram_katpadi", "villupuram_puducherry",
	"chennai", "chengalpattu_third", "singaperumal_third", "guduvancheri_third", "chengalpattu_arakkonam", "beach_suburban"]
const THIRDS := ["chengalpattu_third", "singaperumal_third", "guduvancheri_third"]
const EMU := 259.2 # (metres, the longest suburban train)
const YARDS := ["CGL", "TBM", "MS", "MSB"] # (stations with yards of their own on this line)
const LAST := "MSB" # (the last station, with the portal)
const OFFICIAL_TBM_MSB := 29140.0
const SUBURBAN := ["TBMS", "CMP", "PV", "TLM", "MN", "PZA", "STM", "GDY", "SP", "XMBM", "MKK", "NBK", "MSC", "XMS", "MPK", "MSF"]
static var _with: RailWorld
static var _without: RailWorld
var A := LineA.new() # (its helpers: _st, _road, _reach, _service)

static func on() -> void:
	Kerala.todays_railway(false); Kerala.chennai_line = true

static func off() -> void:
	Kerala.todays_railway()

func world() -> RailWorld:
	if _with == null:
		on(); _with = Kerala.build(true); off()
	return _with

func without() -> RailWorld:
	if _without == null:
		Kerala.todays_railway(false); Kerala.chennai_line = false; _without = Kerala.build(true); off()
	return _without

func test_the_switch_is_on_with_the_shipped_railway_and_off_with_todays():
	for today in [true, false]:
		Kerala.todays_railway(today)
		var is_on := Kerala.switch_on("chennai_line")
		off()
		if is_on == today: return "%s with todays_railway(%s)" % ["On" if is_on else "Off", today]
	var w := without()
	if w.scenery.lines.any(func(l): return str(l.id) in PIECES): return "Built with its switch off"
	for road in ["TMP_PORTAL_D", "TMP_PORTAL_U"]:
		if not w.graph.edges.has(road): return "No %s with the switch off" % road
	return true

## The line only adds to the railway: every node, track and signal of the railway without it
## stands where it did, but for the portal beyond Tamaraipadi, in whose place the line begins.
func test_the_line_changes_nothing_of_the_railway_but_the_portal_it_replaces():
	var w := world(); var o := without()
	for id: String in o.graph.nodes:
		if id.begins_with("TMP_BOUNDARY") or id.begins_with("TMP_NETWORK"):
			if w.graph.nodes.has(id): return "%s still there with the line" % id
			continue
		if not w.graph.nodes.has(id): return "Node %s is gone" % id
		if w.graph.metric_nodes[id] != o.graph.metric_nodes[id]: return "Node %s moved" % id
	for id: String in o.graph.edges:
		if id in ["TMP_END_D", "TMP_END_U", "TMP_PORTAL_D", "TMP_PORTAL_U"]: continue
		if not w.graph.edges.has(id): return "Track %s is gone" % id
		if w.graph.edges[id].points != o.graph.edges[id].points: return "Track %s laid differently" % id
		if w.graph.edges[id].speed_limit != o.graph.edges[id].speed_limit: return "Track %s has another speed" % id
	for id: String in o.signals:
		if not w.signals.has(id) and not id.begins_with("TMP"): return "Signal %s is gone" % id
	return true

## No two axes on one stretch of chainage: a line's slot, its splits' and an override's splits'.
func test_every_axis_has_a_slot_of_its_own():
	var seen := {}
	var files := []
	for f in DirAccess.get_files_at(LINES):
		if f.ends_with(".json"): files.append(LINES + f)
	for f in DirAccess.get_files_at("res://data/routes/kerala_coast/line_overrides"):
		if f.ends_with(".json"): files.append("res://data/routes/kerala_coast/line_overrides/" + f)
	for path: String in files:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var over := "line_overrides" in path
		var slots: Array = [] if over or not d.has("slot") else [int(d.slot)]
		# (an override that lays a split again keeps that split's own slot)
		var replaced: Array = [] if not over else _slots_of(LINES + str(d.line) + ".json")
		for split: Dictionary in d.get("splits", []):
			if not int(split.slot) in replaced: slots.append(int(split.slot))
		for k in slots:
			if seen.has(k): return "Slot %d: %s and %s" % [k, seen[k], path.get_file()]
			seen[k] = path.get_file()
	return true if seen.has(22) and seen.has(23) else "Slots found: %s" % [seen]

func _slots_of(path: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(path)).get("splits", []).map(func(s): return int(s.slot))

func test_the_line_runs_on_from_tamaraipadi_and_its_branches_end_in_portals():
	var w := world()
	var ids: Array = w.scenery.lines.map(func(l): return str(l.id))
	for id in PIECES:
		if not id in ids: return "No %s: %s" % [id, ids]
	var codes: Array = w.scenery.lines[ids.find("villupuram")].codes
	if codes != ["VDM", "AYR", "KFC", "VPJ", "CII", "MPA", "SMDM", "KLS", "PUG", "TPJ", "GOC", "TPTN", "SRGM", "UKV", "BXS", "VLDE", "LLI", "KTTR", "PMB", "KKPM", "KLGM", "SLTH",
			"ALU", "OTK", "VER", "SNDI", "MTUR", "ICHG", "ICG", "PNDM", "TLNR", "VRT", "VRI", "PVN", "ULU", "PRKL", "TVNL", "KDMD", "VM"]: return "Stations %s" % [codes]
	var portals := Boundary.portals(w)
	codes = w.scenery.lines[ids.find("chennai")].codes
	if codes != ["MYP", "VVN", "PEI", "NMO", "MTL", "TMV", "PCLM", "OLA", "KSGL", "TZD", "ACK", "MLMR", "PQM", "MMK", "KGZ", "PTM", "OV", "TRX", "CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR",
			"PRGL", "TBM", "MBM", "MS", "MSB"]: return "Stations of the second file %s" % [codes]
	codes = w.scenery.lines[ids.find("beach_suburban")].codes
	if codes != SUBURBAN: return "Stations of the suburban pair %s" % [codes]
	for code in ["KRMG", "TPE", "MCJ", "MKSP", "UMG", "SXR", "VKM", "VRA", "RDY", LAST]:
		for lane in ["D", "U"]:
			var road: String = "%s_PORTAL_%s" % [code, lane]
			if not portals.has(road) or portals[road].kind != ("exit" if lane == "D" else "entry"): return "Portal %s: %s" % [road, portals.get(road, {})]
	for code in ["TMP", "VM", "TBM", "MSF"]:
		if portals.has(code + "_PORTAL_D"): return "A portal at %s" % code
	# The two running lines are one track across each join: the same place and the same way.
	for code in ["TMP", "VM"]:
		for lane in ["D", "U"]:
			var node: Dictionary = w.graph.nodes["%s_C%s" % [code, lane]]
			if node.edges.size() != 2: return "%s_C%s has %d tracks" % [code, lane, node.edges.size()]
	return true

func test_no_track_of_the_line_turns_suddenly_or_too_sharply():
	var w := world()
	var over := Kinks.over_limit(Kinks.survey(w, 1.0))
	if not over.is_empty(): return "%d over the limit: %s" % [over.size(), over.slice(0, 4).map(func(k): return "%.2f %s" % [k.degrees, k.edge])]
	var tight: Array = Kinks.tight_curves(w, 170.0).filter(func(c): return c.group == "running")
	if not tight.is_empty(): return "Under 170 m: %s" % [tight.slice(0, 4).map(func(c): return "%s %.0f" % [c.edge, c.radius])]
	var corners := Kinks.survey(w, 3.0, true).filter(func(k): return k.group != "yard")
	return true if corners.is_empty() else "Single-precision corners %d" % corners.size()

func test_routes_over_the_join_the_line_and_every_branch_both_ways():
	var w := world()
	var cases := [["DG", "D", 1, "TPJ", 1], ["TPJ", "U", -1, "DG", -1], ["TPJ", "D", 1, "SRGM", 1], ["SRGM", "U", -1, "TPJ", -1],
		["SRGM", "D", 1, "VRI", 1], ["VRI", "U", -1, "SRGM", -1], ["VRI", "D", 1, "VM", 1], ["VM", "U", -1, "VRI", -1],
		["VM", "D", 1, "CGL", 1], ["CGL", "U", -1, "VM", -1], ["CGL", "D", 1, "TBM", 1], ["TBM", "U", -1, "CGL", -1],
		["TBM", "D", 1, "MS", 1], ["MS", "D", 1, "MSB", 1], ["MSB", "U", -1, "MS", -1], ["MS", "U", -1, "TBM", -1],
		["TBM", "D", 1, "XMS", 1], ["XMS", "D", 1, "MSB", 1], ["MSB", "U", -1, "XMS", -1], ["XMS", "U", -1, "TBM", -1]]
	for c in cases:
		if not _any(w, c[0], c[2], c[3], c[4]): return "No route %s to %s" % [c[0], c[3]]
	# The kilometres as laid: Dindigul to Tiruchchirappalli is 92.6 km (official 92.61 by the Up line).
	var up := _reach_best(w, "TPJ", -1, "DG", -1)
	if up < 91500.0 or up > 94500.0: return "Tiruchchirappalli to Dindigul %.0f m" % up
	var down := _reach_best(w, "DG", 1, "TPJ", 1)
	if down - up < 1200.0 or down - up > 2200.0: return "The Down line's way round at Ayyalur makes %.0f m (mapped 1,700)" % (down - up)
	# Tiruchchirappalli to Villupuram: officially 177.53 km (docs/chennai/lines.md A1).
	var on := _reach_best(w, "TPJ", 1, "VRI", 1) + _reach_best(w, "VRI", 1, "VM", 1)
	if absf(on - OFFICIAL_TPJ_VM) > 1000.0: return "Tiruchchirappalli to Villupuram %.0f m" % on
	on = _reach_best(w, "VM", 1, "CGL", 1) + _reach_best(w, "CGL", 1, "TBM", 1)
	if absf(on - OFFICIAL_VM_TBM) > 1000.0: return "Villupuram to Tambaram %.0f m" % on
	on = _reach_best(w, "TBM", 1, "MS", 1) + _reach_best(w, "MS", 1, "MSB", 1)
	# (Both stations stand on the middle of their platforms here, Tambaram 254 m north and Beach 242 m south of
	# the points the official kilometres are taken from: 496 m less between them. The roads' own middles add up to 450 m.)
	on += 496.0
	if absf(on - OFFICIAL_TBM_MSB) > 500.0: return "Tambaram to Beach %.0f m" % on
	on = _reach_best(w, "TBM", 1, "XMS", 1) + _reach_best(w, "XMS", 1, "MSB", 1) + 496.0
	if absf(on - OFFICIAL_TBM_MSB) > 500.0: return "Tambaram to Beach by the suburban pair %.0f m" % on
	return true

func _reach_best(w: RailWorld, from: String, dir: int, to: String, to_dir: int) -> float:
	var best := INF
	for a: String in A._st(w, from).platform_tracks:
		if not w.graph.allows(a, dir): continue
		for b: String in A._st(w, to).platform_tracks:
			if w.graph.allows(b, to_dir): best = minf(best, A._reach(w, a, dir, b, to_dir))
	return best

func _any(w: RailWorld, from: String, dir: int, to: String, to_dir: int) -> bool:
	return is_finite(_reach_best(w, from, dir, to, to_dir))

## The platform roads of `code` the longest train (an LHB express, 548.6 m) fits, and which of them it can come in on from
## and go out on to each neighbour: [neighbour, the direction of a train here leaving for it, of its own there].
func _ways(w: RailWorld, code: String, sides: Array, long: float = 548.6) -> Dictionary:
	var st := A._st(w, code)
	var full: Array = st.platform_tracks.filter(func(r): return float(st.platform_details[r].platform_width) > 0 and Berth.capacity(w, r) >= long)
	var into := {}; var out := {}
	for side in sides:
		into[side[0]] = []; out[side[0]] = []
		for r: String in full:
			for o: String in A._st(w, side[0]).platform_tracks:
				if w.graph.allows(r, side[1]) and w.graph.allows(o, side[2]) and A._reach(w, r, side[1], o, side[2]) < 20000.0 and not r in out[side[0]]: out[side[0]].append(r)
				if w.graph.allows(r, -side[1]) and w.graph.allows(o, -side[2]) and A._reach(w, o, -side[2], r, -side[1]) < 20000.0 and not r in into[side[0]]: into[side[0]].append(r)
	return {full=full, into=into, out=out}

## Every pair of neighbours both ways, each on `least` roads or more.
func _missing_ways(ways: Dictionary, pairs: Array, least: int) -> String:
	for pair in pairs:
		for way in [pair, [pair[1], pair[0]]]:
			var roads: Array = ways.into[way[0]].filter(func(r): return r in ways.out[way[1]])
			if roads.size() < least: return "%s to %s only by %s" % [way[0], way[1], roads]
	return ""

## At Tiruchchirappalli Jn a train turns round between any two of the chord, Thanjavur and Karur
## (they all come in at the north end), and between Dindigul and Pudukkottai at the south end; runs
## through from each southern line to each northern one. Each on two platform roads at least that
## hold a train of 24 coaches (docs/chennai/lines.md A3, A4).
func test_trains_turn_and_run_through_at_tiruchchirappalli_as_they_do():
	var ways := _ways(world(), "TPJ", [["PUG", -1, -1], ["KRMG", -1, 1], ["GOC", 1, 1], ["MCJ", 1, 1], ["TPE", 1, 1]])
	if ways.full.size() != 8: return "Eight platform roads in life, long enough here: %s" % [ways.full]
	var bad := _missing_ways(ways, [["GOC", "MCJ"], ["GOC", "TPE"], ["MCJ", "TPE"], ["PUG", "KRMG"], ["PUG", "GOC"], ["PUG", "MCJ"], ["PUG", "TPE"], ["KRMG", "GOC"], ["KRMG", "MCJ"], ["KRMG", "TPE"]], 2)
	return true if bad.is_empty() else bad

## Vriddhachalam: Chennai - Salem turns here (both lines leave at the north end), as do Chennai -
## Cuddalore and Salem - Cuddalore; from Tiruchchirappalli a train runs through to each. Villupuram: a train turns between
## Chennai and Katpadi (both north) and between any two of the chord, Cuddalore and Puducherry
## (all south), and runs through from each southern line to each northern one (lines.md A3, A4).
func test_trains_turn_and_run_through_at_vriddhachalam_and_villupuram_as_they_do():
	var w := world()
	var vri := _ways(w, "VRI", [["VRT", -1, -1], ["PVN", 1, 1], ["MKSP", 1, 1], ["UMG", 1, 1]])
	if vri.full.size() != 4: return "Vriddhachalam: four platform roads in life, here %s" % [vri.full]
	var bad := _missing_ways(vri, [["PVN", "MKSP"], ["PVN", "UMG"], ["MKSP", "UMG"], ["VRT", "PVN"], ["VRT", "MKSP"], ["VRT", "UMG"]], 1)
	if not bad.is_empty(): return "Vriddhachalam: " + bad
	var vm := _ways(w, "VM", [["KDMD", -1, -1], ["SXR", -1, 1], ["VRA", -1, 1], ["VKM", 1, 1]])
	if vm.full.size() != 7: return "Villupuram: seven platform roads in life, here %s" % [vm.full]
	bad = _missing_ways(vm, [["KDMD", "SXR"], ["KDMD", "VRA"], ["SXR", "VRA"], ["KDMD", "VKM"], ["SXR", "VKM"], ["VRA", "VKM"]], 2)
	return true if bad.is_empty() else "Villupuram: " + bad

## Chengalpattu: Tambaram - Arakkonam turns here (both leave at the north end), Villupuram runs through to each.
## Tambaram: whatever comes from the south can turn, by the pair or by the third line, which ends at the
## western roads and runs on into the suburban pair, as mapped.
func test_trains_turn_and_run_through_at_chengalpattu_and_tambaram_as_they_do():
	var w := world()
	var cgl := _ways(w, "CGL", [["TRX", -1, -1], ["PWU", 1, 1], ["RDY", 1, 1]], EMU)
	if cgl.full.size() != 7: return "Chengalpattu: seven platform roads here (of eight in life), found %s" % [cgl.full]
	var bad := _missing_ways(cgl, [["PWU", "RDY"], ["TRX", "PWU"], ["TRX", "RDY"]], 1)
	if not bad.is_empty(): return "Chengalpattu: " + bad
	var tbm := _ways(w, "TBM", [["PRGL", -1, -1], ["TBMS", 1, 1], ["MBM", 1, 1]], EMU)
	if tbm.full.size() < 8: return "Tambaram: platform roads %s" % [tbm.full]
	bad = _missing_ways(tbm, [["PRGL", "PRGL"], ["PRGL", "TBMS"], ["PRGL", "MBM"], ["TBMS", "TBMS"], ["MBM", "MBM"], ["TBMS", "MBM"]], 1)
	return true if bad.is_empty() else "Tambaram: " + bad

## Egmore: nine roads, all of which send trains south; six receive them from the south (the three bays are
## reached from the southbound line only, as mapped). Beach: EMUs turn on three suburban roads, and a train that came by the
## express pair can go back by either.
func test_trains_start_end_and_turn_at_egmore_and_beach_as_they_do():
	var w := world()
	var ms := _ways(w, "MS", [["MBM", -1, -1], ["MSB", 1, 1]], EMU)
	if A._st(w, "MS").platform_tracks.size() != 9: return "Egmore: nine platform roads in life, here %s" % [A._st(w, "MS").platform_tracks]
	# (Bays 4 and 5 too, since they lie 4.3 m apart along their platform.)
	if ms.full.size() != 9: return "Egmore: room for an EMU on %s" % [ms.full]
	var turning: Array = ms.into.MBM.filter(func(r): return r in ms.out.MBM)
	if turning.size() < 5: return "Egmore: trains from the south end and start again on %s only" % [turning]
	for road: String in ms.full:
		if not road in ms.out.MBM: return "%s has no way south" % road
	var bad := _missing_ways(ms, [["MBM", "MSB"]], 1)
	if not bad.is_empty(): return "Egmore: " + bad
	var msb := _ways(w, "MSB", [["MSF", -1, -1], ["MS", -1, -1]], EMU)
	if msb.full.size() != 6: return "Beach: six platform roads here, found %s" % [msb.full]
	turning = msb.into.MSF.filter(func(r): return r in msb.out.MSF)
	if turning.size() < 3: return "Beach: EMUs turn on %s only" % [turning]
	for to in ["MS", "MSF"]:
		if not msb.into.MS.any(func(r): return r in msb.out[to]): return "Beach: nothing from the express pair goes back to %s" % to
	return true

## The suburban pair: its own two tracks from Tambaram to Beach, joined to the express pair nowhere between.
func test_the_suburban_pair_meets_the_express_pair_only_at_tambaram_and_beach():
	var w := world()
	for code: String in SUBURBAN:
		for road: String in A._st(w, code).platform_tracks:
			if Berth.capacity(w, road) < EMU: return "%s holds %.0f m" % [road, Berth.capacity(w, road)]
			var dir := 1 if A._st(w, code).platform_details[road].lane == "D" else -1
			for other in ["MBM", "MS"]:
				for to: String in A._st(w, other).platform_tracks:
					var far: float = A._reach(w, road, dir, to, dir)
					var end := "MSB" if dir == 1 else "TBM"
					if is_finite(far) and not is_finite(_reach_from(w, road, dir, end)): return "%s to %s without %s" % [road, to, end]
	return true if is_inf(_reach_best(w, "MS", 1, "XMS", 1)) and is_inf(_reach_best(w, "XMS", 1, "MS", 1)) else "The pairs meet at Egmore"

func _reach_from(w: RailWorld, road: String, dir: int, to: String) -> float:
	var best := INF
	for b: String in A._st(w, to).platform_tracks:
		if w.graph.allows(b, dir): best = minf(best, A._reach(w, road, dir, b, dir))
	return best

static func id_ends(id: String) -> Array:
	var section: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LINES + id + ".json")).sections[0]
	return [str(section.a), str(section.b)]

## An express that runs through without a call must find room at every station with points on the pair's own two
## tracks, or it waits before it for good (Singaperumal Koil's loop leaves 439 m between points).
func test_the_longest_train_finds_room_on_both_running_lines_of_every_station():
	var w := world()
	for id in ["villupuram", "chennai"]:
		for code: String in w.scenery.lines.filter(func(l): return str(l.id) == id)[0].codes:
			var st := A._st(w, code)
			if st.get("through_halt", false): continue
			for lane in ["D", "U"]:
				var dir := 1 if lane == "D" else -1
				if not st.platform_tracks.any(func(r): return st.platform_details[r].lane == lane and w.graph.allows(r, dir) and (Berth.capacity(w, r, false) >= 548.6 or Berth.passes(w, st, r, dir, 548.6))): return "%s has no room on its %s side" % [code, lane]
	return true

## Lines side by side (the third line, the suburban pair) keep clear of the pair beside them: nearer than about
## 3.9 m two trains lock each other out, and one waits for the other for good (between Chengalpattu and
## Singaperumal Koil the first laying crossed the Down line). Not at the points where they join it.
func test_lines_side_by_side_keep_their_distance_on_the_open_line():
	var w := world(); var cells := {}; var ends := {}
	for code in ["CGL", "SKL", "GI", "TBM", "MSB"]: ends[code] = true
	var mine := THIRDS.map(func(t): return "%s_%s_M" % id_ends(t))
	for id: String in w.graph.edges:
		if not (id.begins_with("CGL_") or id.begins_with("SKL_") or id.begins_with("GI_") or id.begins_with("TBM_") or w.graph.edges[id].points.size() > 1): continue
		for p in w.graph.edges[id].points:
			var key := Vector2i(floori(p.x / 10.0), floori(p.z / 10.0))
			if not cells.has(key): cells[key] = []
			cells[key].append([id, p])
	var checked := 0
	for id: String in w.graph.edges:
		var third := mine.any(func(m): return id.begins_with(m))
		var town := SUBURBAN.any(func(c): return id.begins_with(c + "_")) or id.begins_with("TBM_TBMS")
		if not third and not town: continue
		var e = w.graph.edges[id]; var points: Array = Array(e.points)
		for i in range(0, points.size(), 8):
			var p = points[i]; var at := Vector2i(floori(p.x / 10.0), floori(p.z / 10.0))
			# (within 150 m of a large station's own tracks the points keep trains apart)
			var near := []; var by_points := false
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					for q in cells.get(at + Vector2i(dx, dy), []):
						var name: String = q[0]
						if name == id or w.graph.edges[name].a in [e.a, e.b] or w.graph.edges[name].b in [e.a, e.b]: continue
						if ends.keys().any(func(c): return name.begins_with(c + "_P") or name.begins_with(c + "_T") or name.begins_with(c + "_X")): by_points = true
						if Vector2(q[1].x - p.x, q[1].z - p.z).length() < 3.6: near.append(name)
			checked += 1
			if not near.is_empty() and not by_points: return "%s lies within 3.6 m of %s" % [id, near[0]]
	return true if checked > 1000 else "Only %d places looked at" % checked

## The third running line, stretch by stretch: one track, both ways, reached from both running lines at each end.
func test_the_third_line_serves_both_ways_between_the_stations_with_points():
	var w := world()
	for id in THIRDS:
		var ends: Array = id_ends(id)
		var section: String = "%s_%s_M" % ends
		var on: Array = w.graph.edges.keys().filter(func(e): return str(e).begins_with(section))
		if on.size() < 4: return "%s: tracks %s" % [id, on]
		if on.any(func(e): return not w.single_line_sections.has(e) or w.single_line_sections[e] != w.single_line_sections[on[0]]): return "%s is not one single line" % id
		for e in on:
			if not w.graph.allows(e, 1) or not w.graph.allows(e, -1): return "%s is worked one way only" % e
	return true

## A service over `calls`: [station code or portal road, the direction it arrives in, whether it
## turns round there, the road it is booked on]; each call on the road with a face, long enough, that makes the way shortest.
static func service(a: LineA, w: RailWorld, id: String, calls: Array, departure: String, stock: String = "lhb", first: String = "") -> Dictionary:
	const Stock := preload("res://sim/stock/ported_stock.gd")
	var t := Train.new(id, 1); var rake: String = Stock.profiles(stock)[0]; Stock.configure(t, stock, rake)
	var roads := func(i: int) -> Array:
		if w.graph.edges.has(calls[i][0]): return [calls[i][0]]
		if i == 0 and first != "": return [first]
		if calls[i].size() > 3: return [calls[i][3]] # (booked on that road)
		var st := a._st(w, calls[i][0])
		return st.platform_tracks.filter(func(r): return w.graph.allows(r, calls[i][1]) and (calls[i].size() < 3 or not calls[i][2] or w.graph.allows(r, -calls[i][1])) and float(st.platform_details[r].platform_width) > 0 and Berth.capacity(w, r) >= t.length)
	# The shortest chain of roads: [distance so far, the roads] per road of each call.
	var ways := {}
	for r: String in roads.call(0): ways[r] = [0.0, [r], [0.0]]
	for i in range(1, calls.size()):
		var next := {}
		for r: String in roads.call(i):
			for q: String in ways:
				var out: int = calls[i - 1][1] * (-1 if calls[i - 1].size() > 2 and calls[i - 1][2] else 1)
				var d: float = w._stop_distance(q, out, w.graph.edges[q].length * .5, {block=r, direction=calls[i][1], s=w.graph.edges[r].length * .5}, [])
				if is_finite(d) and (not next.has(r) or ways[q][0] + d < next[r][0]): next[r] = [ways[q][0] + d, ways[q][1] + [r], ways[q][2] + [d]]
		ways = next
	if ways.is_empty(): return {}
	var best: Array = ways.values()[0]
	for v: Array in ways.values():
		if v[0] < best[0]: best = v
	var stops := []; var minutes := 0.0
	for i in calls.size():
		var portal: bool = w.graph.edges.has(calls[i][0]); var inner: bool = i > 0 and i < calls.size() - 1
		minutes += best[2][i] / 1000.0
		var stop := {name=calls[i][0] if portal else str(a._st(w, calls[i][0]).name), block=best[1][i], direction=calls[i][1], dwell_minutes=0.0 if not inner else 1.0, minutes_from_origin=snappedf(minutes, .1)}
		if portal: stop.boundary = "entry" if i == 0 else "exit"
		if calls[i].size() > 2 and calls[i][2]: stop.merge({reverse=true, reverse_minutes=10.0, dwell_minutes=10.0}, true)
		minutes += float(stop.dwell_minutes)
		stops.append(stop)
	return {id=id, name=id + " Chennai line trial", stock=stock, rake=rake, scheduled_entry=true, departure=departure, day=1, stops=stops,
		journey={origin=str(stops[0].name), destination=str(stops[-1].name), category="mail"}}

## Trains over the join both ways, out and in through every new portal, and turning round at
## Tiruchchirappalli between the chord, Thanjavur and Karur, run by the dispatcher.
func test_trains_run_over_the_join_and_through_every_portal():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var last := LAST
	var plan := [
		["C1", [["MDU", 1], ["DG", 1], ["TPJ", 1], [last + "_PORTAL_D", 1]], "05:00"],
		["C2", [[last + "_PORTAL_U", -1], ["TPJ", -1], ["DG", -1], ["MDU", -1]], "05:00"],
		["C3", [["DG", 1], ["TPJ", 1], ["MCJ_PORTAL_D", 1]], "05:20"],
		["C4", [["MCJ_PORTAL_U", -1], ["TPJ", -1], ["DG", -1]], "05:25"],
		["C5", [["TPE_PORTAL_U", -1], ["TPJ", -1], ["KRMG_PORTAL_D", 1]], "05:10"],
		["C6", [["KRMG_PORTAL_U", -1], ["TPJ", 1], ["TPE_PORTAL_D", 1]], "05:40"],
		["C7", [[last + "_PORTAL_U", -1], ["TPJ", -1, true], ["TPE_PORTAL_D", 1]], "06:10"],
		["C8", [["MCJ_PORTAL_U", -1], ["TPJ", -1, true], [last + "_PORTAL_D", 1]], "06:20"],
		["C9", [["TPE_PORTAL_U", -1], ["TPJ", -1, true], ["MCJ_PORTAL_D", 1]], "06:35"]]
	return _run(w, plan, 9.0)

## The same round Vriddhachalam and Villupuram: Salem - Chennai turning at Vriddhachalam, Katpadi - Chennai
## and Puducherry - Cuddalore turning at Villupuram, the others through, each branch both ways.
func test_trains_run_through_and_turn_at_vriddhachalam_and_villupuram():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	return _run(world(), [
		["V1", [["SXR_PORTAL_U", -1], ["VM", 1], [LAST + "_PORTAL_D", 1]], "05:00"],
		["V2", [[LAST + "_PORTAL_U", -1], ["VM", -1], ["VRA_PORTAL_D", 1]], "05:00"],
		["V3", [["VKM_PORTAL_U", -1], ["VM", -1, true], [LAST + "_PORTAL_D", 1]], "05:05"],
		["V4", [["VRA_PORTAL_U", -1], ["VM", 1, true], ["SXR_PORTAL_D", 1]], "05:20"],
		["V5", [["MKSP_PORTAL_U", -1], ["VRI", -1, true], ["VM", 1], [LAST + "_PORTAL_D", 1]], "05:00"],
		["V6", [[LAST + "_PORTAL_U", -1], ["VM", -1], ["VRI", -1, true], ["MKSP_PORTAL_D", 1]], "05:25"],
		["V7", [["TPJ", 1], ["VRI", 1], ["UMG_PORTAL_D", 1]], "05:00"],
		["V8", [["UMG_PORTAL_U", -1], ["VRI", -1], ["TPJ", -1]], "05:10"],
		["V9", [[LAST + "_PORTAL_U", -1], ["VM", -1, true], ["VKM_PORTAL_D", 1]], "05:45"],
		["V10", [["MKSP_PORTAL_U", -1], ["VRI", -1, true], ["UMG_PORTAL_D", 1]], "06:10"]], 5.0)

## Chengalpattu - Tambaram: an express behind a stopping EMU goes round it over the third line, in either
## direction; Arakkonam - Tambaram turns at Chengalpattu both ways, an EMU turns at Tambaram.
func test_expresses_pass_emus_over_the_third_line_and_trains_turn_at_chengalpattu_and_tambaram():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var stops := ["CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR", "PRGL", "TBM"]
	var back := stops.duplicate(); back.reverse()
	var r = _audit(w, [
		["E1", stops.map(func(c): return [c, 1]), "06:00", "emu"],
		["X1", [["CGL", 1], [LAST + "_PORTAL_D", 1]], "06:05"],
		["E2", back.map(func(c): return [c, -1]), "07:33", "emu"],
		["X2", [[LAST + "_PORTAL_U", -1], ["CGL", -1]], "07:15"],
		["A1", [["RDY_PORTAL_U", -1], ["CGL", -1, true], ["TBM", 1], [LAST + "_PORTAL_D", 1]], "08:10"],
		["A2", [[LAST + "_PORTAL_U", -1], ["CGL", -1, true], ["RDY_PORTAL_D", 1]], "08:20"],
		["E3", [["CGL", 1], ["TBM", 1, true], ["CGL", -1]], "09:00", "emu"]], 6.0)
	if r is String: return r
	for id in ["X1", "X2"]:
		var over: Array = r.edges[id].keys().filter(func(e): return THIRDS.any(func(t): return str(e).begins_with("%s_%s_M" % id_ends(t))))
		if over.is_empty(): return "%s kept behind the EMU, the third line lay unused" % id
	return true

## The suburban pair's own tracks, and the third line's stretch into Tambaram.
static func on_the_suburban_pair(edges: Dictionary) -> Array:
	return edges.keys().filter(func(e): return SUBURBAN.any(func(c): return str(e).begins_with(c + "_")))
static func on_the_last_third(edges: Dictionary) -> Array:
	return edges.keys().filter(func(e): return str(e).begins_with("GI_TBM_M"))

## An express behind a stopping EMU goes round it on the third line and still comes to an express platform at Tambaram,
## to Egmore on the express pair, and back. The third line's last stretch leads to the suburban side only, as
## mapped: no train booked to Egmore takes it. EMUs booked on the express pair change at Tambaram and Beach.
func test_expresses_reach_egmore_from_the_third_line_and_keep_off_the_suburban_pair():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var south := ["CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR", "PRGL", "TBM"]
	var up := (south + SUBURBAN + ["MSB"]).map(func(c): return [c, 1])
	var down := (south + SUBURBAN + ["MSB"]).map(func(c): return [c, -1]); down.reverse()
	var plan := [
		["E1", up, "06:00", "emu"], ["X1", [["CGL", 1], ["TBM", 1], ["MS", 1]], "06:05"],
		["E2", up, "06:30", "emu"], ["X2", [["CGL", 1], ["MS", 1]], "06:36"],
		["E3", down, "06:10", "emu"], ["X3", [["MS", -1], ["TBM", -1], ["CGL", -1]], "06:50"], ["X4", [["MS", -1], ["CGL", -1]], "07:05"],
		["X5", [["CGL", 1], ["MS", 1], [LAST + "_PORTAL_D", 1]], "08:00"], ["X6", [[LAST + "_PORTAL_U", -1], ["MS", -1], ["CGL", -1]], "08:00"],
		# (fast EMUs: by the express pair all the way; from Beach to Egmore on it; from the suburban to the express pair at Tambaram)
		["F1", [["GI", 1], ["TBM", 1], ["MBM", 1], ["MS", 1], ["MSB", 1]], "07:20", "emu"],
		["F2", [["MSB", -1], ["MS", -1], ["MBM", -1], ["TBM", -1]], "08:30", "emu", "F1"], # (no shed is laid: a rake that forms no other train stands where it ended)
		["F3", [["MSB", -1], ["MSF", -1], ["XMS", -1], ["GDY", -1], ["TBM", -1, true], ["MBM", 1], ["MS", 1], ["MSB", 1]], "09:40", "emu", "E1"]]
	var r = _audit(w, plan, 7.0)
	if r is String: return r
	for id in ["X1", "X2", "X3", "X4", "X5", "X6", "F1", "F2"]:
		var strayed := on_the_suburban_pair(r.edges[id])
		if not strayed.is_empty(): return "%s ran on the suburban pair: %s" % [id, strayed.slice(0, 3)]
		if not on_the_last_third(r.edges[id]).is_empty(): return "%s took the third line into Tambaram's suburban side" % id
	for pair in [["X1", 1], ["X2", 1]]:
		if not r.edges[pair[0]].keys().any(func(e): return THIRDS.any(func(t): return str(e).begins_with("%s_%s_M" % id_ends(t)))): return "%s kept behind the EMU, the third line lay unused" % pair[0]
	if on_the_suburban_pair(r.edges.E1).is_empty(): return "E1 is not on the suburban pair"
	return true

## A train standing on a road of the large stations, at its platform or at the signal beyond, stands clear of the next track:
## otherwise the two roads take one train between them (Tambaram's roads 9 and 10 did, and Chengalpattu's 5 and 6). By both lists
## of close tracks: suburban EMUs, which are wider, come to every one of these roads or beside it.
func test_trains_stand_clear_of_the_next_road_at_the_large_stations():
	var Close := preload("res://sim/track_fouling.gd"); var w := world(); var t := Train.new("T", 1); var looked := 0
	var rows: Array = Close.measure(w.graph) + Close.measure_wide(w.graph)
	for code in ["CGL", "SKL", "GI", "TBM", "MS", "MSB"]:
		for road: String in A._st(w, code).platform_tracks:
			for stock in ["emu_chn", "lhb"]:
				preload("res://sim/stock/ported_stock.gd").configure(t, stock, "")
				if Berth.capacity(w, road) < t.length: continue
				for dir in [1, -1]:
					var head: float = Berth.marker(w, t, road, dir); var a := minf(head, head - dir * t.length); var b := maxf(head, head - dir * t.length)
					looked += 1
					# (To the signal it waits at, not only to its own front: the lock counts so far.)
					var ahead: Array = w.signals.values().filter(func(q): return q.edge == road and int(q.dir) == dir and (float(q.s) - head) * dir > 0.0)
					if not ahead.is_empty():
						var at: float = ahead.map(func(q): return float(q.s)).reduce(func(m, s): return s if (m - s) * dir > 0.0 else m)
						a = minf(a, at); b = maxf(b, at)
					for x: Dictionary in rows:
						for q in [[x.a, x.a0, x.a1, x.b], [x.b, x.b0, x.b1, x.a]]:
							if q[0] == road and q[1] < b and q[2] > a: return "%s on %s stands beside %s, %.1f m apart" % [stock, road, q[3], x.apart]
	return true if looked > 60 else "Only %d looked at" % looked

## The whole line, branches and yards: a train waiting at a signal, 260 m long or as long as an express, stands within no place where
## another track comes too close, or that track is shut for as long as it stands (docs/chennai/map.md, "Standing clear"). And no
## signal before the leg of a set of points stands within the points' own fouling distance: a train there would shut the trunk.
## Known, "wide": only beside a suburban EMU, which does not come to that road, or not to both.
const STANDS_CLOSE := {
	"TPJ_P1/TPJ_P7": "so on the map: road 1, without a platform, joins road 7 beside platform 1; the two count as one road",
	"AYR_KFC_D6/AYR_KFC_U7": "the Up and the Down line on their own alignments cross on the map; trains only run there",
	"AYR_KFC_D1/AYR_KFC_U3": "the same",
	"TPJ_DEPOT_RU_ACCESS/TPJ_GOC_M0": "the third line's block between two junctions, 347 m, beside the shed way; an express does not fit clear of it",
	"TPJ_DEPOT_RU_LEAD/TPJ_GOC_M0": "the same",
	"TPJ_GOC_M0/TPJ_GOC_U0": "wide",
	"MSB_P4/MSB_XOVER_M2": "an express's length only: a road for EMUs",
	"MSB_P7/MSB_TM5_0": "an express's length only: a road for EMUs",
	"OLA_P2/OLA_P3": "wide", "MLMR_P2/MLMR_P3": "wide",
	"MS_DEPOT_CY_ROAD_1/MS_DEPOT_CY_ROAD_4": "wide", "MS_DEPOT_CY_ROAD_2/MS_DEPOT_CY_ROAD_5": "wide",
	"MS_DEPOT_CY_ROAD_3/MS_DEPOT_CY_ROAD_4": "wide", "MS_DEPOT_CY_ROAD_6/MS_DEPOT_CY_ROAD_8": "wide",
	"TBM_DEPOT_CY_ROAD_1/TBM_DEPOT_CY_ROAD_2": "wide"}
func test_trains_stand_and_wait_clear_of_every_other_track():
	var Close := preload("res://sim/track_fouling.gd"); var w := world(); var old: Dictionary = without().graph.edges
	var by := {}; var found := {}; var wrong := PackedStringArray(); var looked := 0
	for r: Dictionary in Close.measure(w.graph) + Close.measure_wide(w.graph):
		by.get_or_add(r.a, []).append([r.a0, r.a1, r]); by.get_or_add(r.b, []).append([r.b0, r.b1, r])
	for id: String in w.signals:
		var s: Dictionary = w.signals[id]
		if old.has(s.edge): continue
		looked += 1
		var e: Dictionary = w.graph.edges[s.edge]
		for q: Array in by.get(s.edge, []):
			for long in [260.0, 549.0]:
				var tail: float = float(s.s) - int(s.dir) * long
				if minf(maxf(s.s, tail), q[1]) <= maxf(minf(s.s, tail), q[0]): continue
				var pair: String = q[2].a + "/" + q[2].b; var wide: bool = q[2].get("wide", false)
				found[pair] = true
				if not STANDS_CLOSE.has(pair) or (STANDS_CLOSE[pair] == "wide" and not wide): wrong.append("%s, %.0f m: %s, %.2f m apart%s" % [id, long, pair, q[2].apart, " (wide)" if wide else ""])
		var node: String = e.b if int(s.dir) > 0 else e.a
		if w.graph.switches.has(node) and w.graph.switches[node].trunk != s.edge:
			var before: float = e.length - s.s if int(s.dir) > 0 else float(s.s)
			if Berth.short_of(w.graph.switches[node], s.edge) > before + 6.0: wrong.append("%s waits %.0f m from the points %s" % [id, before, node])
	for pair: String in STANDS_CLOSE:
		if not found.has(pair): wrong.append("%s is mended: take it off the list" % pair)
	if looked < 400: return "Only %d signals looked at" % looked
	return true if wrong.is_empty() else "%d: %s" % [wrong.size(), "; ".join(wrong.slice(0, 8))]

## Villupuram's VM_TM4_2 ends 2.8 m before roads 1 and 5 begin, 3 m beside them. No row of the list names the pair; the rows of
## roads 2 and 3, one of which every train there is on or bound for, have to keep the two trains apart. Asked of every route over
## the one while a train stands on the other or has a route over it, both ways round. Without the list the routes are given.
func test_no_train_is_let_in_beside_another_at_villupurams_north_points():
	on(); var w := Kerala.build(true); off()
	var over := func(edges: Array) -> Array:
		var out := []
		for sid: String in w.signals:
			for o: Dictionary in w.route_options(sid):
				var on_it: Array = o.edges.map(func(e): return str(e.edge)) + [str(w.signals[sid].edge)]
				if edges.all(func(id): return id in on_it): out.append([sid, str(o.destination)])
		return out
	var given := func(routes: Array) -> Array: return routes.filter(func(r): return w.route_reason(r[0], r[1]) == "")
	var first: Array = over.call(["VM_TM4_2"]); var asked := 0
	for road in ["VM_P1", "VM_P5"]:
		var second: Array = over.call(["VM_TM12_0", road])
		if first.size() < 2 or second.size() < 2: return "%d routes over the one, %d over the other" % [first.size(), second.size()]
		for far in [20.0, 250.0]:
			var t := Train.new("T", far)
			# On the road with its end at the points, then on the other track with its end where that ends.
			for case in [[road, far + .3, 1, first], [road, .3, -1, first], ["VM_TM4_2", w.graph.edges.VM_TM4_2.length - .1, 1, second]]:
				w.place_train(t, case[0], case[1], case[2])
				var let: Array = given.call(case[3]); asked += case[3].size()
				if not let.is_empty(): return "%.0f m on %s, and a route %s is given" % [far, case[0], let[0]]
				if case[3] == first and case[2] < 0:
					var rows: Array = preload("res://sim/track_fouling.gd").both(w.graph)
					w.set_fouls([]); let = given.call(first); w.set_fouls(rows)
					if let.is_empty(): return "Refused without the list too: this shows nothing about it"
				w.trains.erase("T")
		# Waiting at its own signal it is in nobody's way.
		var t := Train.new("T", 250.0); var marks: Array = w.signals.values().filter(func(q): return q.edge == road and int(q.dir) < 0)
		w.place_train(t, road, float(marks[0].s) + 6.5, -1)
		if given.call(first).is_empty(): return "A train at the signal of %s shuts the way to roads 2 and 3" % road
		w.trains.erase("T")
		# And two routes, whichever is set first.
		for pair in [[first, second], [second, first]]:
			for a: Array in pair[0]:
				if not w.set_route(a[0], a[1]).ok: return "No route %s with nobody there" % [a]
				var let: Array = given.call(pair[1]); asked += pair[1].size()
				w.set_signal(a[0], false)
				if not let.is_empty(): return "Routes %s and %s are both given" % [a, let[0]]
	return true if asked > 30 else "Only %d asked" % asked

## Where the station data puts a platform there is room for people: 5.4 m and more to the next track on that side, for 60 m to each side
## of the road's middle. (Mambalam's road 1 lay on the suburban pair's track, and Guduvancheri's loop had its platform on the wrong side.)
## At Mambalam the express pair has two roads with an island between them, as on the map, and no third.
func test_every_platform_has_room_beside_it():
	var w := world(); var old: Dictionary = without().graph.edges; var cells := {}; var wrong := PackedStringArray(); var looked := 0
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]; var n := maxi(1, int(e.length / 2.0))
		if old.has(id): continue
		for i in n + 1:
			var p: Vector3 = w.graph.position(id, e.length * i / n)
			cells.get_or_add(Vector2i(floori(p.x / 10.0), floori(p.z / 10.0)), []).append([p, id])
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks:
			var d: Dictionary = st.platform_details.get(road, {})
			if old.has(road) or float(d.get("platform_width", 0.0)) <= 0.0: continue
			for side in d.get("platform_sides", [d.platform_side]):
				looked += 1
				var least := INF; var who := ""
				for k in range(-6, 7):
					var s: float = w.graph.edges[road].length * .5 + k * 10.0
					var p: Vector3 = w.graph.position(road, s); var t: Vector3 = w.graph.tangent(road, s, 1); var c := Vector2i(floori(p.x / 10.0), floori(p.z / 10.0))
					for i in 9:
						for q: Array in cells.get(c + Vector2i(i % 3 - 1, i / 3 - 1), []):
							var g: Vector3 = q[0] - p; var across: float = (g.z * t.x - g.x * t.z) * float(side)
							if q[1] != road and absf(g.x * t.x + g.z * t.z) < 2.0 and across > .5 and across < least and absf(g.y) < 3.0: least = across; who = q[1]
				# (Beach's road 4: its middle lies on points; its platform begins north of them.)
				if least < 5.4 and road != "MSB_P4": wrong.append("%s, side %d: %s is %.1f m away" % [road, int(side), who, least])
	if A._st(w, "MBM").platform_tracks.size() != 2: wrong.append("Mambalam has %d express roads" % A._st(w, "MBM").platform_tracks.size())
	if looked < 150: return "Only %d looked at" % looked
	return true if wrong.is_empty() else "%d: %s" % [wrong.size(), "; ".join(wrong.slice(0, 8))]

## The slow search names three more such ends for suburban EMUs, at Trichy and Dindigul. There two of them do not touch: a coach that
## stands wholly on the one track keeps a quarter of a metre and more to one anywhere on the other. As soon as a train is 3 m over the
## end, on the next track, it is in nobody's way or no route is given beside it. (No EMU runs there today; the list has to hold all the same.)
const WIDE_ENDS := [["TPJ_P5", 1, "TPJ_P4", "TPJ_TM7_1", "TPJ_TM6_5"], ["TPJ_P8", 1, "TPJ_P4", "TPJ_TM7_1", "TPJ_TM6_5"], ["DG_XOVER_M3", 1, "DG_XOVER_M7", "DG_TM1_4", "DG_XOVER_M7"]]
func test_two_wide_trains_have_room_where_a_track_ends():
	on(); var w := Kerala.build(true); off()
	var Room := preload("res://tools/track_spacing.gd"); var asked := 0
	var coach := func(edge: String, middle: float) -> PackedVector2Array:
		var p: Vector3 = w.graph.position(edge, middle - 7.315); var q: Vector3 = w.graph.position(edge, middle + 7.315)
		var a := Vector2(p.x, p.z); var b := Vector2(q.x, q.z); var along := (b - a).normalized() * 10.363; var across := along.normalized().orthogonal() * 1.829
		var c := (a + b) * .5
		return PackedVector2Array([c - along - across, c + along - across, c + along + across, c - along + across])
	for q: Array in WIDE_ENDS:
		var one: PackedVector2Array = coach.call(q[0], w.graph.edges[q[0]].length - 10.363)
		var m := 7.4; var least := INF
		while m < w.graph.edges[q[2]].length - 7.4:
			var two: PackedVector2Array = coach.call(q[2], m)
			if one[0].distance_to(two[0]) < 45.0: least = minf(least, Room._room(one, two))
			m += .5
		if least < .25: return "%s and %s: %.2f m between two coaches" % [q[0], q[2], least]
		for long in [20.7, 250.0]:
			var t := Train.new("T", 1.0); preload("res://sim/stock/ported_stock.gd").configure(t, "emu_chn", ""); t.length = long
			for id: String in w.graph.switches:
				if w.graph.switches[id].trunk == q[3] and q[0] in [w.graph.switches[id].normal, w.graph.switches[id].reverse]: w.graph.switches[id].reversed = w.graph.switches[id].reverse == q[0]
			w.place_train(t, q[3], 3.0, 1)
			for sid: String in w.signals:
				for o: Dictionary in w.route_options(sid):
					var on_it: Array = o.edges.map(func(e): return str(e.edge)) + [str(w.signals[sid].edge)]
					if not q[2] in on_it or not q[4] in on_it: continue
					asked += 1
					if w.route_reason(sid, str(o.destination)) == "": return "%.0f m, 3 m on %s: %s to %s is given" % [long, q[3], sid, o.destination]
			w.trains.erase("T")
	return true if asked > 20 else "Only %d asked" % asked

## At Tambaram an EMU for the suburban pair is not held for an express to Egmore that comes up behind it: the express goes by
## the other pair and never catches it. (Without the rule T1 stood 17 minutes and T2 12: sim/side_line.gd, other_pair.)
func test_an_emu_for_the_suburban_pair_does_not_wait_for_an_express_on_the_other():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var up := (["TBM"] + SUBURBAN + ["MSB"]).map(func(c): return [c, 1])
	var r = _audit(world(), [["X1", [["CGL", 1], ["TBM", 1], ["MS", 1]], "06:00", "lhb", "", 75], ["T1", up, "06:15", "emu", "", 40], ["T2", up, "06:20", "emu", "", 40]], 2.5)
	if r is String: return r
	for id in ["T1", "T2"]:
		var wait: Dictionary = r.longest.get(id, {seconds = 0.0})
		if not str(wait.get("at", "MSB")).begins_with("MSB") and wait.seconds > 60.0: return "%s waited %.0f s at %s" % [id, wait.seconds, wait.at]
	return true

## An EMU that came to Beach by the express pair stands on road 1 (the one road there that both pairs' southbound tracks can be
## reached from after a train off the express pair), changes ends and goes back by the express pair (B1) or by the suburban (B2).
func test_an_emu_from_the_express_pair_turns_at_beach_and_leaves_on_either_pair():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var up := [["TBM", 1], ["MBM", 1], ["MS", 1], ["MSB", 1, true, "MSB_P1"]]
	var down := SUBURBAN.duplicate(); down.reverse()
	var r = _audit(world(), [["B1", up + [["MS", -1], ["MBM", -1], ["TBM", -1]], "06:00", "emu"],
		["B2", up + (down + ["TBM"]).map(func(c): return [c, -1]), "06:40", "emu"]], 5.0)
	if r is String: return r
	for id in ["B1", "B2"]:
		if not r.edges[id].has("MSB_P1"): return "%s did not come to road 1" % id
	if not on_the_suburban_pair(r.edges.B1).is_empty(): return "B1 left the express pair: %s" % [on_the_suburban_pair(r.edges.B1).slice(0, 3)]
	for code: String in SUBURBAN:
		if not r.edges.B2.keys().any(func(e): return str(e).begins_with(code + "_P")): return "B2 did not come back through %s" % code
	return true

## The yards (docs/chennai/map.md, "Yards"): [group, roads, those that hold an express of 548.6 m, for which stock, the platform
## roads from which an ended rake reaches it, whether after changing ends there].
const YARD_ROADS := {MS = [["CY", 8, 4, "hauled+sets", [1, 2, 3, 6, 7, 9], true]], TBM = [["ES", 9, 0, "emu", [10, 11], true], ["CY", 4, 4, "hauled+sets", [2, 4, 6], false]],
	MSB = [["SD", 1, 0, "emu", [6, 7, 9], true], ["SW", 1, 0, "emu", [9], true]], CGL = [["SD", 1, 0, "units", [5, 6], false]]}
func test_the_yards_hold_their_rakes_and_are_reached_from_the_platforms():
	var w := world(); var without_line := without()
	for code: String in YARD_ROADS:
		if not without_line.depots.keys().filter(func(r): return str(without_line.depots[r].station) == code).is_empty(): return "%s has a yard without the line" % code
		for yard: Array in YARD_ROADS[code]:
			var roads: Array = w.depots.keys().filter(func(r): return str(r).begins_with("%s_DEPOT_%s_ROAD_" % [code, yard[0]]))
			if roads.size() != yard[1]: return "%s %s: %d roads" % [code, yard[0], roads.size()]
			if roads.filter(func(r): return Berth.capacity(w, r, false) >= 548.6).size() < yard[2]: return "%s %s: too few roads for an express" % [code, yard[0]]
			for road: String in roads:
				if Berth.capacity(w, road, false) < EMU: return "%s holds %.0f m" % [road, Berth.capacity(w, road, false)]
				if str(w.depots[road].stock) != yard[3] or not w.signals.has(road + "-X"): return "%s: %s" % [road, w.depots[road]]
			var into: int = int(w.depots[roads[0]].direction)
			for number: int in yard[4]:
				var from := "%s_P%d" % [code, number]; var neck := "%s_DEPOT_%s_NECK" % [code, yard[0]]
				var ways: Array = [[neck, 1]] if w.graph.edges.has(neck) else roads.map(func(r): return [r, into])
				for way: Array in ways:
					if is_inf(A._reach(w, from, way[1], way[0], way[1])): return "%s does not lead to %s" % [from, way[0]]
					if is_inf(A._reach(w, way[0], -way[1], from, -way[1])): return "%s does not lead to %s" % [way[0], from]
	return true

## Rakes that end go to the yard for their stock and rakes that start come out of it, changing ends at the platform where the
## yard lies ahead of them (sim/yard_turn.gd): each start leaves in time, and no rake is left standing in a station.
func test_rakes_go_to_the_yards_and_come_out_of_them():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var up := (["TBM"] + SUBURBAN + ["MSB"]).map(func(c): return [c, 1])
	var down := (["TBM"] + SUBURBAN + ["MSB"]).map(func(c): return [c, -1]); down.reverse()
	# Started: at Tambaram both ways, at Beach, at Chengalpattu, at Egmore (an express, and one from Tambaram's coaching yard).
	var r = _audit(world(), [["Y1", up, "05:40", "emu"], ["Y2", down, "05:45", "emu"], ["Y3", [["TBM", -1], ["GI", -1], ["CGL", -1]], "05:50", "emu"],
		["Y4", [["CGL", 1], ["GI", 1], ["TBM", 1]], "06:05", "emu"],
		["Y5", [["MS", -1], ["TBM", -1], ["CGL", -1]], "05:45"], ["Y6", [["TBM", -1], ["CGL", -1]], "06:20"],
		["Y7", [["CGL", 1], ["TBM", 1], ["MS", 1]], "05:20"], ["Y8", [["CGL", 1], ["TBM", 1]], "05:35"],
		# (Egmore has no yard for EMUs: by Beach's road 1 and Tambaram to the shed there.)
		["Y9", [["TBM", 1], ["MBM", 1], ["MS", 1]], "06:40", "emu"]], 5.0)
	if r is String: return r
	var out := {Y1 = "TBM_DEPOT_ES", Y2 = "MSB_DEPOT_SD", Y3 = "TBM_DEPOT_ES", Y4 = "CGL_DEPOT_SD", Y5 = "MS_DEPOT_CY", Y6 = "TBM_DEPOT_CY"}
	for id: String in out:
		if r.lates[id] > 60.0: return "%s left %.0f s late" % [id, r.lates[id]]
		if not str(r.first[id]).begins_with(out[id]): return "%s did not come out of %s but began at %s" % [id, out[id], r.first[id]]
	var into := {Y1 = "MSB_DEPOT_SD", Y2 = "TBM_DEPOT_ES", Y3 = "CGL_DEPOT_SD", Y7 = "MS_DEPOT_CY", Y8 = "TBM_DEPOT_CY", Y9 = "TBM_DEPOT_ES"}
	for id: String in into:
		if not str(r.last[id]).begins_with(into[id]): return "%s did not go to %s but stands at %s, by %s" % [id, into[id], r.last[id], r.edges[id].keys().filter(func(e): return "_P" in str(e) and not "_PR" in str(e))]
	return true

## The rakes go out again: EMUs form the next train at Beach, at Tambaram and at Egmore, an express at Egmore.
func test_rakes_go_out_again_from_beach_tambaram_and_egmore():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var up := (["TBM"] + SUBURBAN + ["MSB"]).map(func(c): return [c, 1])
	var down := (["TBM"] + SUBURBAN + ["MSB"]).map(func(c): return [c, -1]); down.reverse()
	return _run(world(), [["R1", up, "05:00", "emu"], ["R2", down, "06:15", "emu", "R1"], ["R3", up, "07:35", "emu", "R2"],
		["R4", up, "05:10", "emu"], ["R5", down, "06:25", "emu", "R4"],
		["R6", [["GI", 1], ["TBM", 1], ["MS", 1]], "05:05", "emu"], ["R7", [["MS", -1], ["TBM", -1], ["CGL", -1]], "06:30", "emu", "R6"],
		["R8", [["CGL", 1], ["TBM", 1], ["MS", 1]], "05:20"], ["R9", [["MS", -1], ["TBM", -1], ["CGL", -1]], "07:20", "lhb", "R8"]], 6.0)

## Beach's westernmost road (mapped as a siding along the big platform's edge): a train from the suburban pair runs
## in, and its rake goes out again from it, or into the siding behind it when the other is taken.
func test_an_emu_turns_at_beachs_western_road_and_stables_behind_it():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var up := (["TBM"] + SUBURBAN).map(func(c): return [c, 1]) + [["MSB", 1, false, "MSB_P9"]]
	var down := [["MSB", -1]]; var back := SUBURBAN.duplicate(); back.reverse(); down += (back + ["TBM"]).map(func(c): return [c, -1])
	var r = _audit(world(), [["W1", up, "05:00", "emu"], ["W2", down, "06:15", "emu", "W1"], ["W3", up, "05:35", "emu"], ["W4", up, "05:42", "emu"]], 3.0)
	if r is String: return r
	if r.lates.W2 > 60.0 or not r.edges.W1.has("MSB_P9"): return "W2 left %.0f s late" % r.lates.W2
	var stood := [r.last.W3, r.last.W4]; stood.sort()
	if stood != ["MSB_DEPOT_SD_ROAD_1", "MSB_DEPOT_SW_ROAD_1"]: return "W3 and W4 stand at %s" % [stood]
	# Road 7 does not lead into the western siding: with the other one taken a rake there is not sent to it, but runs to Tambaram's shed.
	var w := world(); var way = preload("res://sim/yard_turn.gd"); var t := Train.new("X", EMU); t.can_change_ends = true; t.stock_kind = "emu"
	t.path = [{edge = "MSB_P7", dir = 1}]; t.head_s = Berth.marker(w, t, "MSB_P7", 1)
	var kept: Dictionary = w.depot_reservations.duplicate(); w.depot_reservations["MSB_DEPOT_SD_ROAD_1"] = "Y"
	var plan: Dictionary = way.elsewhere(w, t, {}); w.depot_reservations = kept
	return true if str(plan.get("road", "")).begins_with("TBM_DEPOT_ES") else "From road 7 to %s" % [plan]

## Of the yard roads that hold a rake it is given the one the fewest other platforms (and kinds of stock) depend on, and of those
## the shortest, and it keeps that road while it changes ends. An EMU on Beach's road 9 leaves the siding that road 7 needs;
## a MEMU at Egmore leaves road 4, the only one of the short roads a Humsafar's rake fits.
func test_a_rake_leaves_the_yard_road_that_others_need():
	var w := world(); var way = preload("res://sim/yard_turn.gd"); var kept: Dictionary = w.depot_reservations.duplicate()
	for q in [["MSB_P9", 1, "emu", EMU, [], "MSB_DEPOT_SW_ROAD_1"], ["MSB_P9", 1, "emu", EMU, ["MSB_DEPOT_SW_ROAD_1"], "MSB_DEPOT_SD_ROAD_1"],
			["MSB_P7", 1, "emu", EMU, [], "MSB_DEPOT_SD_ROAD_1"], ["MS_P4", 1, "memu", EMU, [], "MS_DEPOT_CY_ROAD_8"]]:
		var t := Train.new("X", q[3]); t.can_change_ends = true; t.stock_kind = q[2]
		t.path = [{edge = q[0], dir = q[1]}]; t.head_s = Berth.marker(w, t, q[0], q[1])
		for road: String in q[4]: w.depot_reservations[road] = "Y"
		# (By the way it faces, or after changing ends, whichever leads into the yard here.)
		var ahead: Dictionary = preload("res://sim/depot_workings.gd").choose(w, t)
		var plan: Dictionary = way.offer(w, t, {})
		w.depot_reservations = kept.duplicate()
		if str(plan.get("road", "")) != q[5]: return "%s on %s with %s taken: offered %s (ahead %s), not %s" % [q[2], q[0], q[4], plan.get("road", "none"), ahead.get("road", "none"), q[5]]
		# Turned, it goes to the road kept for it, whichever is nearer.
		t.path = [{edge = q[0], dir = -int(q[1])}]; t.head_s -= int(q[1]) * t.length; t.depot.turned = true
		w.depot_reservations[q[5]] = "X"
		for road: String in q[4]: w.depot_reservations[road] = "Y"
		var then: Dictionary = way.kept(w, t, preload("res://sim/depot_workings.gd").choose(w, t))
		w.depot_reservations = kept.duplicate()
		if str(then.get("road", "")) != q[5]: return "%s turned on %s goes to %s, not to %s kept for it" % [q[2], q[0], then.get("road", "none"), q[5]]
	return true

## An express that ends at Chengalpattu goes to Egmore's yard by a platform there, where it changes ends. It leaves that
## platform as soon as it has: its empty working is timed at 36 km/h, and it used to stand until that time had come.
func test_an_empty_rake_does_not_wait_for_its_own_slow_times_at_a_platform():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r = _audit(world(), [["W1", [["MS", -1], ["TBM", -1], ["CGL", -1]], "05:45"]], 5.0)
	if r is String: return r
	if not str(r.last.W1).begins_with("MS_DEPOT_CY"): return "W1 stands at %s" % r.last.W1
	return true if r.away.W1 < 80.0 * 60.0 else "W1 took %.0f min from Chengalpattu to the yard at Egmore, 56 km" % (r.away.W1 / 60.0)

## Egmore in the evening: four expresses end on road 1 one after the other and go to the yard, while locals leave road 6 beside it.
func test_rakes_from_egmores_road_1_and_locals_from_road_6_do_not_wait_for_each_other():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var plan := []
	for i in 4:
		plan.append(["X%d" % (i + 1), [["TBM", 1], ["MS", 1, false, "MS_P1"]], "%02d:%02d" % [5 + (30 + 40 * i) / 60, (30 + 40 * i) % 60]])
		plan.append(["Z%d" % (i + 1), [["MS", -1, false, "MS_P6"], ["TBM", -1]], "%02d:%02d" % [6 + (8 + 40 * i) / 60, (8 + 40 * i) % 60], "emu"])
	var r = _audit(world(), plan, 6.0)
	if r is String: return r
	for i in range(1, 5):
		if not str(r.last["X%d" % i]).begins_with("MS_DEPOT_CY"): return "X%d stands at %s" % [i, r.last["X%d" % i]]
		if r.away["X%d" % i] > 40.0 * 60.0: return "X%d took %.0f min to the yard" % [i, r.away["X%d" % i] / 60.0]
		if r.lates["Z%d" % i] > 300.0: return "Z%d left %.0f s late" % [i, r.lates["Z%d" % i]]
	return true

## A suburban rake whose yards are all full stays on its platform road, is not sent over the map, and goes in when a road
## frees; one whose road is wanted gives it up before the next train comes. The yards take their own kind of stock.
func test_a_rake_stands_where_it_ended_while_its_yards_are_full():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	const Turn := preload("res://sim/yard_turn.gd")
	const Stock := preload("res://sim/stock/ported_stock.gd")
	var w := world()
	for kind: Array in [["emu", "", true, false], ["vb8", "", false, true], ["memu3", "", false, true], ["lhb", "express", false, true]]:
		var t := Train.new("K", 100.0); Stock.configure(t, kind[0], kind[1])
		if Turn.takes(w.depots["TBM_DEPOT_ES_ROAD_1"], t) != kind[2] or Turn.takes(w.depots["MS_DEPOT_CY_ROAD_1"], t) != kind[3]: return "%s: into the EMU shed %s, into Egmore's yard %s" % [kind[0], Turn.takes(w.depots["TBM_DEPOT_ES_ROAD_1"], t), Turn.takes(w.depots["MS_DEPOT_CY_ROAD_1"], t)]
	for name: Array in [["ported:emu", "emu"], ["ported:emu_chn", "emu"], ["ported:memu3", "sets"], ["ported:demu", "sets"]]:
		var t := Train.new("K", 100.0); Stock.configure(t, "emu", ""); t.stock_kind = name[0]
		if Turn.kind(t) != name[1]: return "%s counts as %s" % [name[0], Turn.kind(t)]
	for next in [false, true]:
		var services := [service(A, w, "S1", [["TBM", 1], ["MS", 1, false, "MS_P2"]], "05:05", "emu")]
		if next: services.append(service(A, w, "S2", [["TBM", 1], ["MS", 1, false, "MS_P2"]], "07:00", "emu"))
		on()
		var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
			name="Chennai line trial", world_start="04:55", day=1, services=services})
		off()
		if not built.ok: return built.reason
		var g: RailWorld = built.world; var one: Train = g.trains.S1; var kept := []; g.dispatcher().enabled = true
		for code in ["TBM", "MSB"]:
			for road: String in g.scenery.turn_starts[code]:
				if not g.depot_reservations.has(road) and Turn.takes(g.depots[road], one): g.depot_reservations[road] = "X"; kept.append(road)
		var ended := INF
		while g.time < 4.0 * 3600.0 and g.time - ended < 3600.0:
			g.step(.5)
			if one.service_complete and is_inf(ended): ended = g.time
			if next and one.service_complete and one.path[0].edge != "MS_P2" and one.path.size() == 1 and one.speed < .01 and str(one.depot.get("phase", "")) == "unloading": break
		if is_inf(ended): return "S1 never came"
		if not next:
			if one.path[0].edge != "MS_P2" or not one.depot.has("stands"): return "S1 does not stand where it ended but is at %s: %s" % [one.path[0].edge, one.status]
			g.depot_reservations.erase("TBM_DEPOT_ES_ROAD_1")
			while g.time < 7.0 * 3600.0 and str(one.depot.get("phase", "")) != "stabled": g.step(.5)
			if one.path[0].edge != "TBM_DEPOT_ES_ROAD_1": return "A road was freed, S1 is at %s: %s" % [one.path[0].edge, one.status]
		else:
			while g.time < 5.0 * 3600.0 and not g.trains.S2.service_complete: g.step(.5)
			if not g.trains.S2.service_complete: return "S2 did not come in; S1 at %s: %s" % [one.path[0].edge, one.status]
			var late: float = g.trains.S2.timetable.actual_arrivals[-1] - g.trains.S2.timetable.planned_arrival(1)
			if late > 300.0: return "S2 came %.0f s late behind S1, now at %s" % [late, one.path[0].edge]
			if not Policy.station(g, one.path[0].edge).get("code", "") in ["MS", "MSB", "TBM"]: return "S1 was sent to %s: %s" % [one.path[0].edge, one.status]
		if not g.events.filter(func(e): return e.kind in ["spad", "safety", "warning"]).is_empty(): return "Unsafe events"
	return true

## A train that waits at its starting signal leaves the points before it free for the others: where it does not, one that waits
## for the third line shuts in the one that comes off it (12667 and an empty MEMU, Singaperumal Koil road 4, 140 minutes).
func test_no_train_at_its_starting_signal_blocks_the_points_before_it():
	var w := world(); var older := without(); var looked := 0
	for id: String in w.signals:
		var sig: Dictionary = w.signals[id]; var edge: Dictionary = w.graph.edges[sig.edge]
		if older.graph.edges.has(sig.edge) or not "_P" in str(sig.edge): continue
		var node: String = edge.b if int(sig.dir) > 0 else edge.a
		if not w.graph.switches.has(node) or w.graph.switches[node].trunk == sig.edge: continue
		looked += 1
		var before: float = (edge.length - float(sig.s) if int(sig.dir) > 0 else float(sig.s)) + 6.0
		if Berth.short_of(w.graph.switches[node], sig.edge) > before: return "%s: a train stands %.0f m from %s, whose points are clear only after %.0f m" % [id, before, node, w.graph.switches[node].clearance]
	return true if looked > 60 else "Only %d looked at" % looked

## A MEMU that ends at Villupuram, 130 km and more from the nearest yard, stands where it ended (it ran empty to Egmore); when
## its road is needed and the others are taken, it goes to a loop near by.
func test_a_rake_far_from_any_yard_stands_or_goes_to_a_loop_near_by():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	for next in [false, true]:
		var services := [service(A, w, "S1", [["TMV", -1], ["VM", -1, false, "VM_P2"]], "05:00", "memu3")]
		if next: services.append(service(A, w, "S2", [["CGL", -1], ["VM", -1, false, "VM_P2"]], "05:00", "memu3"))
		on()
		var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
			name="Chennai line trial", world_start="04:55", day=1, services=services})
		off()
		if not built.ok: return built.reason
		var g: RailWorld = built.world; var one: Train = g.trains.S1; g.dispatcher().enabled = true; var ended := INF
		while g.time < 5.0 * 3600.0 and g.time - ended < (7200.0 if next else 3600.0):
			g.step(.5)
			if one.service_complete and is_inf(ended):
				ended = g.time
				# (S2 is booked onto the road S1 came in on, whichever the dispatcher gave it; rakes stand on all the others but one.)
				if next:
					for road: String in Policy.station(g, one.path[0].edge).platform_tracks:
						if road == "VM_P1" or road == one.path[0].edge or g.occupancy().has(road): continue
						var idle := Train.new("X" + road, 60.0); idle.timetable = null
						g.place_train(idle, road, Berth.marker(g, idle, road, 1), 1) # (Facing north: roads 7 to 9 lie close at the south end.)
					var last: Dictionary = g.trains.S2.timetable.stops[-1]; last.block = one.path[0].edge; last.s = Berth.marker(g, g.trains.S2, last.block, -1)
		if is_inf(ended): return "S1 never came: %s" % one.status
		var at: Dictionary = Policy.station(g, one.path[0].edge)
		if not next:
			if str(at.get("code", "")) != "VM" or one.odometer > 45000.0 or not one.depot.has("stands"): return "S1 does not stand where it ended but is at %s: %s" % [one.path[0].edge, one.status]
			continue
		if one.speed > .01 or at.is_empty() or str(at.code) == "VM" or at.platform_details[one.path[0].edge].service != "loop" or one.odometer > 90000.0: return "S1 is at %s, %.0f km run: %s" % [one.path[0].edge, one.odometer / 1000.0, one.status]
	return true

## A rake whose road is needed is sent only to a road where the dispatcher lets it end, and when the road it was sent to is taken
## meanwhile it goes on to another: it does not stand at a home signal on the running line. (The rake of 56112 was sent from
## Villupuram to road 6 of Mundiyampakkam, on the other line's side, road 5 being taken, and shut in three expresses.)
func test_a_rake_is_sent_aside_only_where_it_may_end():
	return _sent_aside(false)

func test_a_rake_sent_aside_goes_on_when_its_road_is_taken():
	return _sent_aside(true)

func _sent_aside(later: bool):
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world()
	var services := [service(A, w, "S1", [["VRI", 1], ["VM", 1, false, "VM_P5"]], "05:00", "memu3"), service(A, w, "S2", [["VRI", 1], ["VM", 1, false, "VM_P5"]], "06:30", "memu3")]
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Chennai line trial", world_start="04:55", day=1, services=services})
	off()
	if not built.ok: return built.reason
	var g: RailWorld = built.world; var one: Train = g.trains.S1; g.dispatcher().enabled = true
	var stand := func(road: String):
		var idle := Train.new("X" + road, 60.0); idle.timetable = null
		g.place_train(idle, road, Berth.marker(g, idle, road, 1, false), 1) # (Also on a road without a platform.)
	var ended := false; var sent := ""; var held := 0.0
	while g.time < 4.0 * 3600.0:
		g.step(.5)
		if one.service_complete and not ended:
			ended = true
			for road: String in Policy.station(g, one.path[0].edge).platform_tracks:
				if road != "VM_P1" and road != one.path[0].edge and not g.occupancy().has(road): stand.call(road)
			if not later: stand.call("MYP_P5")
			var last: Dictionary = g.trains.S2.timetable.stops[-1]; last.block = one.path[0].edge; last.s = Berth.marker(g, g.trains.S2, last.block, 1)
		if sent.is_empty() and one.depot.get("aside", false):
			sent = str(one.depot.road)
			if later:
				if sent != "MYP_P5": return "S1 is sent to %s" % sent
				stand.call(sent) # (Taken while it is on its way.)
		if sent.is_empty(): continue
		if Policy.station(g, one.path[0].edge).is_empty() and one.speed < .01: held += .5
		if one.path.size() == 1 and one.speed < .01 and str(one.depot.get("phase", "")) in ["unloading", "stabled"]: break
	if sent.is_empty(): return "S1 was not sent aside: %s, %s" % [one.path[0].edge, one.status]
	var at: Dictionary = Policy.station(g, one.path[0].edge)
	if at.is_empty() or str(at.code) == "VM" or not str(one.depot.get("phase", "")) in ["unloading", "stabled"]:
		return "%s, sent to %s: S1 is at %s after %.0f s on the running line: %s" % ["Taken later" if later else "Taken before", sent, one.path[0].edge, held, one.status]
	if held > (300.0 if later else 60.0): return "S1 stood %.0f s on the running line on its way to %s" % [held, one.path[0].edge]
	if not g.events.filter(func(e): return e.kind in ["spad", "safety", "warning"]).is_empty(): return "Unsafe events"
	return true

## The same with the trains: one off the third line before Singaperumal Koil and an express on road 4 that waits for that line.
func test_two_trains_do_not_wait_for_each_other_over_the_third_line():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	on(); var w := Kerala.build(true); off()
	var made := []
	for row: Array in [["N1", "memu3", "", "CGL_SKL_M12", 1, float(w.signals["CGL_SKL_M12-SH"].s) - 6.5, "TBM"], ["S1", "lhb", "express", "SKL_P4", -1, float(w.signals["SKL-N4"].s) + 6.5, "CGL"]]:
		var t := Train.new(row[0], 100.0); preload("res://sim/stock/ported_stock.gd").configure(t, row[1], row[2])
		w.place_train(t, row[3], row[5], row[4]); t.automatic = true; t.dispatch_priority = 50
		var last := {}
		for road: String in A._st(w, row[6]).platform_tracks:
			if last.is_empty() and Berth.capacity(w, road) >= t.length and w.graph.allows(road, row[4]) and is_finite(A._reach(w, row[3], row[4], road, row[4])):
				last = {block = road, name = row[6], direction = row[4], s = Berth.marker(w, t, road, row[4]), minutes_from_origin = 30.0, dwell_minutes = 0.0}
		if last.is_empty(): return "%s has no way to %s" % [row[0], row[6]]
		var tt := preload("res://sim/timetable.gd").new()
		tt.departure = w.clock_seconds(); tt.stops = [{block = row[3], name = "Start", direction = row[4], s = row[5], minutes_from_origin = 0.0, dwell_minutes = 0.0}, last]
		tt.actual_arrivals.assign([w.clock_seconds(), -1.0]); tt.actual_departures.assign([-1.0, -1.0])
		t.timetable = tt; made.append(t)
	w.dispatcher().enabled = true
	while w.time < 1800.0 and made.any(func(t): return not t.service_complete): w.step(.5)
	for t: Train in made:
		if not t.service_complete: return "%s is at %s: %s" % [t.id, t.path[0].edge, str(w.dispatcher().states.get(t.id, {}).get("reason", t.status))]
	return true

## A rake as long as a yard road has room is put away there, and the road is free for the next: its mark lay nearer to the
## buffer than any driver goes, and a Humsafar's rake stood in Egmore's road 4 for good (S021, morning trial on 0bf2db2d).
func test_a_rake_that_fills_its_yard_road_is_put_away():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := world(); var to := "MS_DEPOT_CY_ROAD_4"
	for road: String in w.depots:
		if not road.get_slice("_", 0) in YARD_ROADS: continue
		var t := Train.new("K", 100.0); t.length = Berth.capacity(w, road, false)
		var head: float = Berth.marker(w, t, road, int(w.depots[road].direction), false)
		var free: float = head if int(w.depots[road].direction) < 0 else w.graph.edges[road].length - head
		if free < 7.0 - .001: return "%s: the mark of the longest rake lies %.1f m from the buffer" % [road, free]
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Chennai line trial", world_start="04:55", day=1, services=[service(A, w, "S1", [["TBM", 1], ["MS", 1, false, "MS_P1"]], "05:05", "lhb")]})
	var again := Pack.build(built.data) if built.ok else {}
	off()
	if not built.ok: return built.reason
	var g: RailWorld = built.world; var one: Train = g.trains.S1; g.dispatcher().enabled = true
	one.length = Berth.capacity(g, to, false)
	for road: String in g.depots:
		if road != to and not g.depot_reservations.has(road): g.depot_reservations[road] = "X"
	while g.time < 2.5 * 3600.0 and str(one.depot.get("phase", "")) != "stabled": g.step(.5)
	# (And a short rake goes to the shortest road that holds it, also when it has changed ends: the only road some long rake fits stays free.)
	var h: RailWorld = again.world; var short: Train = h.trains.S1; h.dispatcher().enabled = true
	short.length = 180.0
	while h.time < 2.5 * 3600.0 and str(short.depot.get("phase", "")) != "stabled": h.step(.5)
	if short.path[0].edge != "MS_DEPOT_CY_ROAD_8": return "The short rake is on %s: %s" % [short.path[0].edge, short.status]
	return true if one.path[0].edge == to and str(one.depot.get("phase", "")) == "stabled" else "S1, %.1f m, is at %s, %.2f m from the end: %s" % [one.length, one.path[0].edge, minf(one.head_s, g.graph.edges[one.path[0].edge].length - one.head_s), one.status]

func _run(w: RailWorld, plan: Array, hours: float):
	var r = _audit(w, plan, hours)
	return r if r is String else true

## What the trial of `plan` ([id, calls, departure, stock]) found, or in words why it failed.
func _audit(w: RailWorld, plan: Array, hours: float):
	var services := []
	for p in plan:
		# (p[4]: the service whose rake this one takes over where that ended)
		var before: Array = [] if p.size() < 5 else services.filter(func(q): return q.id == p[4])
		var s: Dictionary = service(A, w, p[0], p[1], p[2], p[3] if p.size() > 3 else "lhb", "" if before.is_empty() else before[0].stops[-1].block)
		if not before.is_empty() and not s.is_empty(): before[0].merge({forms=p[0], turn_minutes=5.0})
		if s.is_empty(): return "No service %s %s" % [p[0], p[1]]
		if p.size() > 5: s.priority = p[5]
		services.append(s)
	on()
	var built := Pack.build({format="train-game-services", version=1, layout="kerala_coast", boundary_network=true, layout_signature=Pack.signature(w),
		name="Chennai line trial", world_start="04:55", day=1, services=services})
	off()
	if not built.ok: return built.reason
	var r := Trial.audit(built.world, hours * 3600.0, .5)
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 4))
	if r.finished.size() != r.trains: return "Finished %s of %d by %s; longest waits %s" % [r.finished, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	r.lates = {}; r.first = {}; r.last = {}; r.away = {}
	for t: Train in built.world.trains.values():
		var tt = t.timetable if t.completed_timetable == null else t.completed_timetable
		r.lates[t.id] = tt.actual_departures[0] - tt.departure; r.first[t.id] = r.edges[t.id].keys()[0]; r.last[t.id] = t.path[0].edge
		# (from its last call until it stands in the yard)
		if t.depot.has("stabled_at"): r.away[t.id] = float(t.depot.stabled_at) - float(tt.actual_arrivals[-1])
	return r
