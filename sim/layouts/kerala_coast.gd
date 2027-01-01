extends RefCounted
## Real OSM coastal alignment; operational loops/signals are a reconstruction.
## Pure data/simulation: no scene nodes, GPU resources or view state.
const ROOT := "res://data/routes/kerala_coast/"
const Stock := preload("res://sim/stock/ported_stock.gd")
const Busy := preload("res://sim/timetables/kerala_busy.gd")
const SERVICE_COUNT := 32
static var _source := {}
## Second line (Ernakulam–Kottayam–Kayamkulam). It has its own chainage axis,
## LINE_BASE onwards, and joins the coast line at the north throats of
## Ernakulam and Kayamkulam. Coast-only tools and tests turn it off.
const LINE_ROOT := "res://data/routes/kerala_coast/lines/"
const LINE_BASE := 400000.0
static var branch_lines := true
## The coast line continued north of Ernakulam to Kozhikode (lines/kozhikode.json,
## R73). It is not another axis: its positions are negative coast chainages and
## its stations come first, so the map's north end is Kozhikode. Needs
## branch_lines; `north_line = false` keeps Ernakulam as the north end.
static var north_line := true
## Further lines (docs/rest-of-map.md, "several lines"): each on its own axis in
## its slot, from lines/<file>.json, behind its own switch. A line is built only
## when branch_lines is on and every line it joins (`requires`) is built. With
## every one of them off the railway is the two-line railway, bit for bit.
const EXTRA_LINES := {palakkad_line="palakkad",nilambur_line="nilambur",guruvayur_line="guruvayur",
	shoranur_chord="shoranur_chord",ernakulam_chord="ernakulam_chord",dindigul_line="dindigul",pollachi_line="pollachi",
	chennai_line="villupuram"}
## On by default since the new day (M5, 5 Dec 2026, docs/new-day.md). Today's
## (R101) railway: set all of them false (tests use `todays_railway()`), or run with
## the environment variable TRAIN_GAME_TODAYS_RAILWAY=1.
static var palakkad_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var nilambur_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var guruvayur_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var shoranur_chord := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var ernakulam_chord := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
## Line A of the Palakkad-Nagercoil extension (docs/extension-plan.md): Nagercoil Jn -
## Tirunelveli - Madurai - Dindigul Jn - a portal beyond Tamaraipadi, with the Nagercoil
## bypass (its companion). On by default since 22 Dec 2026 (no service of the day runs on
## it yet); TRAIN_GAME_DINDIGUL_LINE=0, or this static set false before the railway is
## built, leaves it out. The day's layout signature needs it on.
static var dindigul_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY") and OS.get_environment("TRAIN_GAME_DINDIGUL_LINE") != "0"
## Line B of the extension (docs/extension-plan.md 9l): Palakkad Jn - Pollachi - Palani -
## Dindigul Jn, single, with the Pollachi - Podanur line (its companion). On by default like
## line A, and independent of it: with line A it joins Dindigul's north end (the ring
## closes), without it it ends at a portal short of Dindigul. TRAIN_GAME_POLLACHI_LINE=0,
## or this static set false, leaves it out.
static var pollachi_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY") and OS.get_environment("TRAIN_GAME_POLLACHI_LINE") != "0"
## Stage 1 of the railway into Chennai (docs/chennai/map.md): on from line A's end at
## Tamaraipadi, whose portal it replaces. On by default since the day with trains on it
## (31 Dec 2026, docs/chennai/record-917.md): TRAIN_GAME_CHENNAI_LINE=0, or this static set false before the
## railway is built, leaves it out; the variable holds after `todays_railway(false)` too. Needs line A.
static var chennai_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY") and OS.get_environment("TRAIN_GAME_CHENNAI_LINE") != "0"
## Kayamkulam Junction on its mapped track (docs/kayamkulam-junction.md): four
## through roads, a pair for each line, the Kottayam pair on its own alignment
## into the station, the mapped crossovers (station_overrides/KYJ.json: `plan`,
## `kottayam_south`). Built with the further lines only (it is laid by their
## geometry rules): with none of them on, or with this off, Kayamkulam is the
## R101 station with the Kottayam line on a single lead
## (TRAIN_GAME_OLD_KAYAMKULAM=1 turns only this off, for comparing the two).
static var kayamkulam_junction := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY") and not OS.has_environment("TRAIN_GAME_OLD_KAYAMKULAM")
## The passing loops the map has and the platform counts had not (docs/whole-map/loops.md):
## stations north of Ernakulam, on the Kottayam line and on line A laid again from their
## mapped tracks by tools/maps/station_loops.py (station_overrides/<code>.json with
## `applies_with: ["mapped_loops"]`): loops at their mapped side, length and lateral,
## platforms where the map or the spacing puts them. Built with the further lines only.
## TRAIN_GAME_MAPPED_LOOPS=0, or this static set false before the railway is built, leaves
## them out: the railway up to R130, which a day or a save made on it needs.
static var mapped_loops := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY") and OS.get_environment("TRAIN_GAME_MAPPED_LOOPS") != "0"
## The interlocking keeps two tracks that come too close for two trains apart in time (sim/fouling.gd,
## sim/track_fouling.gd): on the railway with the mapped loops, whose tracks were moved apart where
## trains would have stood in each other's way. TRAIN_GAME_CLOSE_TRACKS=0 turns it off, to measure with.
static var close_tracks := OS.get_environment("TRAIN_GAME_CLOSE_TRACKS") != "0"
## The shunting move through a headshunt (sim/shunt.gd, docs/yards.md): on by default
## since 6 Dec 2026 (next/yarduse: both full days held the day without it, docs/yards.md
## "In the day"; it was parked off while unproved). TRAIN_GAME_SHUNT_MOVES=0 or
## `Kerala.shunt_moves = false` turns it off: then no yard is listed in
## w.scenery.shunt_yards and every rake uses the stabling it used before the yards. The
## yards exist only with their lines (today's railway has none).
static var shunt_moves := shunt_moves_default()
static func shunt_moves_default() -> bool:
	return OS.get_environment("TRAIN_GAME_SHUNT_MOVES") != "0"
## Tests and tools: switch every further line off (true) or on (false) at once.
static func todays_railway(on: bool = true) -> void:
	palakkad_line = not on; nilambur_line = not on; guruvayur_line = not on
	shoranur_chord = not on; ernakulam_chord = not on
	kayamkulam_junction = not on
	mapped_loops = not on and OS.get_environment("TRAIN_GAME_MAPPED_LOOPS") != "0" # (the variable holds: the shipped day before the loops is tested with it)
	dindigul_line = not on
	pollachi_line = not on
	chennai_line = not on and OS.get_environment("TRAIN_GAME_CHENNAI_LINE") != "0" # (the same: the railway of the day before is compared with it)
## Tests only: further line files (res:// paths) built as if switched on.
static var test_lines: Array = []
static var _merged := {}
var data: Dictionary
var distance := PackedFloat64Array()
var line_start := 0 # first alignment index of the second line; 0 when absent
var axis_ranges := {} # slot -> [first, last] alignment index, with further lines only
var branch := {}
var extras: Array = [] # further lines (merged().extras), slot order
var line_ends := {} # line id -> {start: {D, U, M}, end: {...}}: the nodes its sections begin from at junctions
var depot_stations: Array = DEPOT_STATIONS
var depot_exits: Dictionary = DEPOT_EXITS
var along_depots := {} # further-line stations made depot stations by a line file's `depots` (not termini)
var northern := {} # the continuation north of Ernakulam, when built
var depot_rules := {} # station code -> {no_depot, setback, exits} from its override (merged().depot_rules)
var yards: Array = [] # mapped yards (merged().yards), built by _yard
var links: Array = [] # links of further lines (merged().links), built by _links
var link_switches := {} # node -> a link's {switch, normal, reverse}: which road is which at its turnout
var standing_clearances := {} # switch node -> how far from it a train on its trunk stands (berth_clearance.gd), where that is less
var yard_clearances := {} # switch node -> fouling distance, from shunting yards (_shunt_yard)
var lines_by_id := {} # further line id -> its merged().extras entry
var fan_junctions := {} # station code -> {throat+lane: junction spec} for junctions with `anchor: "fan"`
var line_zones: Array = [] # fixed speed zones of further lines: {from, to, lane ("" all), limit km/h}
var timed_zones: Array = [] # time-of-day speed zones of further lines: {from, to, lane, id, variants}
var pair_crossings: Array = [] # crossovers between two lines side by side (merged().pair_crossings), laid by _pair_crossings
var pair_nodes := {} # their turnouts' nodes -> true: a section cut there keeps its lateral and its signals' distance (_marked_lane)
var pair_switches := {} # node -> [trunk's side along the line (+1/-1), diagonal, clearance]
var plain_lanes := {} # plain-line piece -> lane, with timed zones only
var through_lines := {} # cabin code -> the `kind: "through"` junction of a line running on through its junction throat
var throats: Array = [] # junction throats built (_junction_throat), for _register_throats
var mapped_throats: Array = [] # station ends laid as mapped (_mapped_throat): their switches, registered last
var adjacent := {} # station code -> {L: tracks, R: tracks}
var by_code := {}
var junction_switches := {}
var operations: Dictionary
## Crossover switches registered explicitly (straight road is always "normal").
var crossover_switches := {}
var crossover_diagonals: Array = []
## Kozhikode, Shoranur and Thrissur are on the line continued north (R73):
## trains that start or end there need stabling of their own, 100 km from any other.
const DEPOT_STATIONS := ["ERS","ALLP","KYJ","QLN","TVCN","TVC","NCJ","CLT","SRR","TCR"]
## Depot groups whose roads have an exit signal reading towards the station, so
## that a service can start from the depot (Job C Stage 2, docs/depot-audit.md):
## the groups that serve starts, by the shortest move. Each road's signal stands
## EXIT_SIGNAL_OFFSET metres in from its fan points, facing out; it is named
## after its road with "-X" (TVC_DEPOT_RM_ROAD1-X).
const DEPOT_EXITS := {TVC=["LU","RM"],ERS=["LD","RK"],KYJ=["LU","RD"],SRR=["LU","RD"],QLN=["LU","RD"],
	NCJ=["RD"],CLT=["LU"],TCR=["LU"],ALLP=["RM"]}
const EXIT_SIGNAL_OFFSET := 205.0

static func source() -> Dictionary:
	if _source.is_empty(): _source = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"route.json"))
	return _source

## Coast data with the second line appended: alignment and chainage (offset by
## LINE_BASE), stations, sections, spans and station operations.
static func switch_on(name: String) -> bool:
	match name:
		"palakkad_line":return palakkad_line
		"nilambur_line":return nilambur_line
		"guruvayur_line":return guruvayur_line
		"shoranur_chord":return shoranur_chord
		"ernakulam_chord":return ernakulam_chord
		"dindigul_line":return dindigul_line
		"pollachi_line":return pollachi_line
		"chennai_line":return chennai_line
		"kayamkulam_junction":return kayamkulam_junction
		"mapped_loops":return mapped_loops
		"branch_lines":return branch_lines
		"north_line":return north_line
	return false

## The chainage slots (400 000 m each) of the further lines switched off: each such line's
## own, its split legs' and its companions'. Render data written with every line on (the
## level-crossing gates) leaves these out, so a line's switch keeps its look with it.
## `built`: the line ids of a world already built (they count as on, whatever the switches
## say now).
static func slots_switched_off(built: Array = []) -> Dictionary:
	var out := {}
	for name: String in EXTRA_LINES:
		if (branch_lines and switch_on(name)) or EXTRA_LINES[name] in built:continue
		var files: Array=[EXTRA_LINES[name]]
		var i := 0
		while i < files.size():
			var path: String=LINE_ROOT+str(files[i])+".json"
			i+=1
			if not FileAccess.file_exists(path):continue
			var line=line_file(path)
			if not line is Dictionary:continue
			if line.has("slot"):out[int(line.slot)]=true
			for split in line.get("splits",[]):
				if split.has("slot"):out[int(split.slot)]=true
			for companion in line.get("companions",[]):
				if not companion in files:files.append(companion)
	return out

## A line's file as it is built: with the parts that replace its own (line_overrides/<line>_*.json,
## each behind a switch): `replaces_split` {a, b}, `splits` (lanes on an axis of their own),
## `sections` (values set on the section a - b), `stations` (_mend_station), `cabins` (code -> fields), `depot_rules` and `lift` ([[s, m], ...]:
## the rails so much higher there; Podanur's flyover). Vadippatti - Kodaikkanal Road's two lines, which
## crossed each other on the level (tools/maps/running_lines.py).
static func line_file(path: String):
	var line=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not line is Dictionary or not DirAccess.dir_exists_absolute(ROOT+"line_overrides"):return line
	for file in DirAccess.get_files_at(ROOT+"line_overrides"):
		if not str(file).begins_with(str(line.get("id",""))+"_") or not str(file).ends_with(".json"):continue
		var o: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"line_overrides/"+str(file)))
		if str(o.line)!=str(line.get("id","")) or not o.get("applies_with",[]).any(func(n):return switch_on(str(n))):continue
		if o.has("replaces_split"):line.splits=line.get("splits",[]).filter(func(q):return q.a!=o.replaces_split.a or q.b!=o.replaces_split.b)
		line.splits=line.get("splits",[])+o.get("splits",[])
		for change: Dictionary in o.get("sections",[]):
			for section: Dictionary in line.sections:
				if section.a==change.a and section.b==change.b:section.merge(change,true)
		for op: Dictionary in line.get("operations",{}).get("stations",[]):
			if o.get("stations",{}).has(op.code):_mend_station(op,o.stations[op.code])
		for code: String in o.get("depot_rules",{}):
			if not line.has("depot_rules"):line.depot_rules={}
			line.depot_rules[code]=line.depot_rules.get(code,{}).duplicate(true)
			line.depot_rules[code].merge(o.depot_rules[code],true)
		for cabin: Dictionary in line.get("cabins",[]):cabin.merge(o.get("cabins",{}).get(cabin.code,{}),true)
		var lift: Array=o.get("lift",[])
		for i in range(1,lift.size()):
			line.lifted=true
			for k in range(line.chainage.bsearch(float(lift[i-1][0]),false),line.chainage.bsearch(float(lift[i][0]),false)):
				line.alignment[k][1]=float(line.alignment[k][1])+remap(float(line.chainage[k]),float(lift[i-1][0]),float(lift[i][0]),float(lift[i-1][1]),float(lift[i][1]))
	return line

## A station's own data changed by such a file (tools/maps/station_spacing.py): `roads` (road ->
## fields), and for a station laid whole from the map (`plan`) `signals` (road -> metres of its
## starters from the two ends) and `moves` (track -> [[s, metres to the right], ...]: the track is
## laid that much to one side between the first and the last, where two were drawn too close).
static func _mend_station(op: Dictionary, o: Dictionary) -> void:
	for road: Dictionary in op.roads:road.merge(o.get("roads",{}).get(str(int(road.road)),{}),true)
	for number: String in o.get("signals",{}):op.plan.roads[number].signals=o.signals[number]
	for track: Dictionary in op.get("plan",{}).get("tracks",[]):
		var by: Array=o.get("moves",{}).get(track.id,[])
		for knot: Array in track.knots:
			for i in range(1,by.size()):
				if float(knot[0])<=float(by[i-1][0]) or float(knot[0])>float(by[i][0]):continue
				knot[1]=float(knot[1])+remap(float(knot[0]),float(by[i-1][0]),float(by[i][0]),float(by[i-1][1]),float(by[i][1]));break

## Two roads of a station lie at least this far apart (metres between centres), and are laid at
## the usual distance of new work when they must be moved.
const ROADS_APART := 4.0
const ROADS_USUAL := 4.27

## A station's roads set apart where the platform counts, or the map's lines, put them nearer than
## two trains need. Outward from the road on the line's axis; the least is moved: a loop without
## a platform gives way inward if the room is there, else the outer road goes out, with its
## platform. A station laid as mapped (`plan`, `real_turnouts`) keeps its own distances.
static func _set_apart(op: Dictionary) -> void:
	if op.has("plan") or op.get("real_turnouts",false):return
	for hand: float in [-1.0,1.0]:
		var roads: Array=op.roads.filter(func(r):return not r.get("storage",false) and (float(r.offset)*hand>0.0 or r.offset==0.0))
		roads.sort_custom(func(a,b):return absf(a.offset)<absf(b.offset))
		for i in range(1,roads.size()):
			var inner: Dictionary=roads[i-1];var road: Dictionary=roads[i]
			if absf(road.offset-inner.offset)>=ROADS_APART-.001:continue
			if i>1 and inner.service!="main" and float(inner.get("platform_width",0.0))<=0.0:
				var to: float=maxf(absf(road.offset)-ROADS_USUAL,absf(roads[i-2].offset)+ROADS_USUAL)
				inner.offset=hand*minf(absf(inner.offset),to)
			if absf(road.offset-inner.offset)<ROADS_APART-.001:road.offset=inner.offset+hand*ROADS_USUAL

## The files of the further lines switched on (before `requires` is checked).
static func extra_line_paths() -> Array:
	var paths := []
	if not branch_lines:return paths
	for name: String in EXTRA_LINES:
		if switch_on(name):paths.append(LINE_ROOT+EXTRA_LINES[name]+".json")
	return paths+test_lines

static func merged() -> Dictionary:
	var paths:=extra_line_paths()
	var mapped_kyj: bool=kayamkulam_junction and not paths.is_empty()
	if not _merged.is_empty() and _merged.north==north_line and _merged.get("paths",[])==paths and bool(_merged.get("mapped_kyj",false))==mapped_kyj and bool(_merged.get("mapped_loops",false))==(mapped_loops and not paths.is_empty()):return _merged
	var route: Dictionary=source()
	var operations: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	var line: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kottayam.json"))
	# With Kayamkulam on its mapped track the line's south end follows the mapped
	# Kottayam pair into the station (docs/kayamkulam-junction.md). Before the north
	# end's re-lay, which moves every chainage beyond it.
	if mapped_kyj:line=_kottayam_south(line,ROOT+"station_overrides/KYJ.json")
	# With the Ernakulam chord its north end is laid along the mapped track (docs/ernakulam-chord.md).
	if LINE_ROOT+"ernakulam_chord.json" in paths:line=_kottayam_north(line,LINE_ROOT+"ernakulam_chord.json")
	# The northern continuation is already in coast order and coast chainage.
	var north: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kozhikode.json")) if north_line else {}
	# With the chord the main line north of Ernakulam Jn is laid on the mapped track too.
	if north_line and LINE_ROOT+"ernakulam_chord.json" in paths:north=_coast_north(north,LINE_ROOT+"ernakulam_chord.json")
	var data:=route.duplicate(false)
	var chain: Array=north.get("chainage",[])+route.chainage
	for s in line.chainage:chain.append(float(s)+LINE_BASE)
	data.chainage=chain
	data.alignment=north.get("alignment",[])+route.alignment+line.alignment
	data.coast_start=north.get("alignment",[]).size()
	data.line_start=data.coast_start+route.alignment.size()
	var stations: Array=north.get("stations",[])+route.stations
	for st: Dictionary in line.stations:
		var copy:=st.duplicate(true);copy.s=float(st.s)+LINE_BASE;stations.append(copy)
	data.stations=stations
	var sections: Array=north.get("sections",[])+operations.sections
	for section: Dictionary in line.sections:
		var copy:=section.duplicate(true);copy.start=float(section.start)+LINE_BASE;copy.end=float(section.end)+LINE_BASE;sections.append(copy)
	data.sections=sections
	var spans: Array=north.get("spans",[])+route.spans
	for span: Dictionary in line.spans:
		var copy:=span.duplicate(true);copy.start=float(span.start)+LINE_BASE;copy.end=float(span.end)+LINE_BASE;spans.append(copy)
	data.spans=spans
	var bridges: Array=north.get("bridges",[]).duplicate(true)
	for bridge: Dictionary in line.bridges:
		var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+LINE_BASE;copy.end=float(bridge.end)+LINE_BASE;bridges.append(copy)
	var signs: Dictionary=line.signs.duplicate();signs.merge(north.get("signs",{}))
	var north_operations: Array=north.operations.stations if north_line else []
	_merged={route=data,stations=north_operations+operations.stations+line.operations.stations,signs=signs,bridges=bridges,
		north=north_line,north_stations=north_operations.size(),north_info={} if north.is_empty() else {id=north.id,name=north.name,length=float(north.length_m),join=north.join,codes=north.stations.map(func(st):return st.code)},
		line={id=line.id,name=line.name,base=LINE_BASE,length=float(line.length_m),junctions=line.junctions,codes=line.stations.map(func(st):return st.code),
			terminal_depots=line.get("terminal_depots",[]),
			km_offset=float(line.stations[0].km_from_ers)*1000.0-float(line.stations[0].s)}}
	data.frames=[{base=LINE_BASE,length=float(line.length_m),north=float(line.junctions.north.coast_s),south=float(line.junctions.south.coast_s)}]
	_merged.paths=paths
	_merged.mapped_kyj=mapped_kyj
	_merged.mapped_loops=mapped_loops and not paths.is_empty()
	_merged.extras=[]
	if not paths.is_empty():_merge_extras(_merged,paths)
	return _merged

## The Kottayam line with its north end re-laid (docs/ernakulam-chord.md): the chord
## file's `kottayam_north` block replaces the alignment up to `cut_old` (old chainage)
## by its own (0 .. `cut_new`), the north junction, the first section and the spans
## there, and puts its stations (D cabin) first; everything beyond moves by
## cut_new - cut_old. Only with `ernakulam_chord` on.
static func _kottayam_north(line: Dictionary, path: String) -> Dictionary:
	var chord=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not chord is Dictionary or not chord.has("kottayam_north"):return line
	var o: Dictionary=chord.kottayam_north
	var cut: float=float(o.cut_old);var shift: float=float(o.cut_new)-cut
	var out:=line.duplicate(false)
	var eased:=_ease_alignment(path+"#kottayam_north",o.alignment,o.chainage)
	var alignment: Array=eased[0].duplicate(true);var chainage: Array=eased[1].duplicate()
	for i in line.chainage.size():
		if float(line.chainage[i])<=cut+.001:continue
		alignment.append(line.alignment[i]);chainage.append(float(line.chainage[i])+shift)
	out.alignment=alignment;out.chainage=chainage
	out.length_m=float(line.length_m)+shift
	var stations: Array=o.stations.duplicate(true)
	for st: Dictionary in line.stations:
		var copy:=st.duplicate(true);copy.s=float(st.s)+shift;stations.append(copy)
	out.stations=stations
	var operations: Dictionary=line.operations.duplicate(false)
	operations.stations=o.operations.duplicate(true)+line.operations.stations
	out.operations=operations
	var sections: Array=o.sections.duplicate(true)
	for section: Dictionary in line.sections.slice(1):
		var copy:=section.duplicate(true);copy.start=float(section.start)+shift;copy.end=float(section.end)+shift;sections.append(copy)
	out.sections=sections
	for key in ["spans","bridges"]:
		var list: Array=o.get(key,[]).duplicate(true)
		for item: Dictionary in line.get(key,[]):
			if float(item.start)<cut:continue
			var copy:=item.duplicate(true);copy.start=float(item.start)+shift;copy.end=float(item.end)+shift;list.append(copy)
		out[key]=list
	var junctions: Dictionary=line.junctions.duplicate(true)
	junctions.north=o.junction.duplicate(true)
	out.junctions=junctions
	return out

## The Kottayam line with its south end re-laid (docs/kayamkulam-junction.md): the
## `kottayam_south` block of Kayamkulam's override replaces the alignment beyond
## `cut_old` by its own (the mapped Kottayam Up track to where the station's plan
## takes the pair over), with the line's new length, its south junction (`kind:
## "plan"`: the two tracks end at nodes of the station's plan) and the last
## section's end. Nothing before the cut moves. Only with `kayamkulam_junction`.
static func _kottayam_south(line: Dictionary, path: String) -> Dictionary:
	var override=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not override is Dictionary or not override.has("kottayam_south"):return line
	var o: Dictionary=override.kottayam_south
	var cut: float=float(o.cut_old)
	var out:=line.duplicate(false)
	var alignment:=[];var chainage:=[]
	for i in line.chainage.size():
		if float(line.chainage[i])>cut+.001:break
		alignment.append(line.alignment[i]);chainage.append(line.chainage[i])
	alignment.append_array(o.alignment);chainage.append_array(o.chainage)
	out.alignment=alignment;out.chainage=chainage
	out.length_m=float(o.length_m)
	var junctions: Dictionary=line.junctions.duplicate(true)
	junctions.south=o.junction.duplicate(true)
	out.junctions=junctions
	var sections: Array=line.sections.duplicate(true)
	sections[-1].end=float(o.section_end)
	out.sections=sections
	return out

## The continuation north of Ernakulam with a stretch of its alignment re-laid
## (docs/ernakulam-chord.md): the chord file's `coast_north` block replaces the
## alignment points with chainage from_s..to_s by its own (the mapped Up main north
## of Ernakulam Jn, where the game had a straight and a curve round its west
## stabling fan). Its chainage keeps both ends, so every station, section and
## junction keeps its chainage. Only with `ernakulam_chord` on.
static func _coast_north(north: Dictionary, path: String) -> Dictionary:
	var chord=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not chord is Dictionary or not chord.has("coast_north"):return north
	var o: Dictionary=chord.coast_north
	var lo: float=float(o.from_s);var hi: float=float(o.to_s)
	var out:=north.duplicate(false)
	var alignment:=[];var chainage:=[]
	for i in north.chainage.size():
		if float(north.chainage[i])<lo-.001:alignment.append(north.alignment[i]);chainage.append(north.chainage[i])
	var eased:=_ease_alignment(path+"#coast_north",o.alignment,o.chainage)
	alignment.append_array(eased[0]);chainage.append_array(eased[1])
	for i in north.chainage.size():
		if float(north.chainage[i])>hi+.001:alignment.append(north.alignment[i]);chainage.append(north.chainage[i])
	out.alignment=alignment;out.chainage=chainage
	return out

## Appends the further lines to merged data (docs/rest-of-map.md): each line's
## alignment, stations, sections, spans and bridges on its own axis (base 400 km
## times its slot), and its split lanes' axes; inserts its cabins into the lines
## they stand on; compiles the frames of all the lines.
static func _merge_extras(all: Dictionary, paths: Array) -> void:
	const Frames := preload("res://sim/line_frames.gd")
	var data: Dictionary=all.route
	var loaded := []
	for path: String in paths:
		var l=line_file(path)
		if not l is Dictionary:
			push_error("Line file unreadable: "+path);continue
		# With it the lines built with it (the Ernakulam chord's second track, its own axis), and theirs.
		var first: int=loaded.size()
		loaded.append(l)
		while first<loaded.size():
			for companion in loaded[first].get("companions",[]):
				var c=line_file(LINE_ROOT+str(companion)+".json")
				if c is Dictionary:loaded.append(c)
				else:push_error("Companion line file unreadable: "+str(companion))
			first+=1
	loaded.sort_custom(func(a,b):return int(a.slot)<int(b.slot))
	var built:={"":0,"kottayam":1}
	var lines := []
	for l: Dictionary in loaded:
		var missing: Array=l.get("requires",[""]).filter(func(r):return not built.has(str(r)))
		if int(l.slot)<2 or built.values().has(int(l.slot)) or not missing.is_empty():
			push_warning("Line %s not built (slot %s, missing %s)" % [l.get("id","?"),str(l.slot),str(missing)]);continue
		built[str(l.id)]=int(l.slot);lines.append(l)
	var stations: Array=data.stations
	var operations: Array=all.stations
	var sections: Array=data.sections
	var bases:={"":0.0,"kottayam":LINE_BASE}
	var starts:=[[1,int(data.line_start)]]
	var axes:=[]
	var specs:=[{slot=1,base=LINE_BASE,length=float(all.line.length),links=[
		{end="start",slot=0,s=float(all.line.junctions.north.coast_s),out=-1.0 if all.line.junctions.north.end=="L" else 1.0},
		{end="end",slot=0,s=float(all.line.junctions.south.coast_s),out=-1.0 if all.line.junctions.south.end=="L" else 1.0}]}]
	for l: Dictionary in lines:
		var base: float=Frames.SLOT_BASE*int(l.slot)
		bases[str(l.id)]=base
		# Mapped track is laid as curves, not corners (docs/track-kinks.md).
		var eased:=_ease_alignment("line:"+str(l.id)+("+" if l.has("lifted") else ""),l.alignment,l.chainage)
		l.alignment=eased[0];l.chainage=eased[1]
		axes.append({slot=int(l.slot),base=base,chainage=l.chainage,alignment=l.alignment})
		for st: Dictionary in l.stations:
			var copy:=st.duplicate(true);copy.s=float(st.s)+base;copy.line=str(l.id);stations.append(copy)
		for op: Dictionary in l.get("operations",{}).get("stations",[]):
			# A station end laid as mapped in a line file (`throat`, as an override's): its
			# nodes' chainage is line-local there, like every chainage in the file.
			if op.has("throat"):
				op=op.duplicate(true)
				for name: String in op.throat.nodes:op.throat.nodes[name][0]=float(op.throat.nodes[name][0])+base
			# A whole station laid as mapped (`plan`, as Kayamkulam's override's): its knots'
			# and platforms' chainage, line-local in the file.
			if op.has("plan"):
				op=op.duplicate(true)
				for track: Dictionary in op.plan.tracks:
					for k: Array in track.knots:k[0]=float(k[0])+base
				for number: String in op.plan.roads:
					var r: Dictionary=op.plan.roads[number]
					r.platform=[float(r.platform[0])+base,float(r.platform[1])+base]
			# Platforms put on another road than up to R130 (tools/maps/pollachi_line.py single_roads):
			# as they were then without `mapped_loops`, for a day or a save made on that railway.
			if op.get("roads",[]).any(func(r):return r.has("until_r130")):
				op=op.duplicate(true)
				for road: Dictionary in op.roads:
					if not switch_on("mapped_loops"):road.merge(road.get("until_r130",{}),true)
					road.erase("until_r130")
			operations.append(op)
		for section: Dictionary in l.sections:
			# A section into a station of a line not built (`requires`) is left out (line B's last,
			# into Dindigul, without line A: the line ends in its portal instead).
			if section.has("requires") and not built.has(str(section.requires)):continue
			var copy:=section.duplicate(true);copy.start=float(section.start)+base;copy.end=float(section.end)+base;copy.line=str(l.id)
			# The Down line's mapped lateral along the section ([s, lateral]), where it is not
			# a constant spacing (the Shoranur chord's west track).
			if copy.has("down_profile"):copy.down_profile=_profile_curve(copy.down_profile.map(func(k):return [float(k[0])+base,float(k[1])]),true,true,true)
			sections.append(copy)
		for span: Dictionary in l.get("spans",[]):
			var copy:=span.duplicate(true);copy.start=float(span.start)+base;copy.end=float(span.end)+base;data.spans.append(copy)
		for bridge: Dictionary in l.get("bridges",[]):
			var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+base;copy.end=float(bridge.end)+base;all.bridges.append(copy)
		all.signs.merge(l.get("signs",{}))
		# Split lanes: their own axes, after the line's.
		for split: Dictionary in l.get("splits",[]):
			var leg: float=Frames.SLOT_BASE*int(split.slot)
			var eased_leg:=_ease_alignment("split:%s:%d" % [str(l.id),int(split.slot)],split.alignment,split.chainage)
			split.alignment=eased_leg[0];split.chainage=eased_leg[1]
			axes.append({slot=int(split.slot),base=leg,chainage=split.chainage,alignment=split.alignment})
			for span: Dictionary in split.get("spans",[]):
				var copy:=span.duplicate(true);copy.start=float(span.start)+leg;copy.end=float(span.end)+leg;data.spans.append(copy)
			for bridge: Dictionary in split.get("bridges",[]):
				var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+leg;copy.end=float(bridge.end)+leg;all.bridges.append(copy)
	# Every axis in slot order, so that chainage rises along the whole list.
	axes.sort_custom(func(a,b):return a.slot<b.slot)
	for axis: Dictionary in axes:
		starts.append([axis.slot,data.alignment.size()])
		for s in axis.chainage:data.chainage.append(float(s)+axis.base)
		data.alignment.append_array(axis.alignment)
	# Cabins: block stations without platforms in the lines they stand on.
	for l: Dictionary in lines:
		for cabin: Dictionary in l.get("cabins",[]):
			var host: String=str(cabin.get("line",""))
			if not bases.has(host):
				push_error("Cabin %s on unbuilt line %s" % [cabin.code,host]);continue
			_insert_cabin(stations,operations,sections,cabin,host,bases[host]+float(cabin.s))
	# Station overrides (station_overrides/<code>.json): a real yard that replaces
	# today's when one of the switches it names builds its line.
	all.depot_rules={}
	var built_switches:=[]
	for name: String in EXTRA_LINES:
		if built.has(str(EXTRA_LINES[name])) and switch_on(name):built_switches.append(name)
	if kayamkulam_junction:built_switches.append("kayamkulam_junction")
	if mapped_loops:built_switches.append("mapped_loops")
	if not built_switches.is_empty():
		for file in DirAccess.get_files_at(ROOT+"station_overrides"):
			if not str(file).ends_with(".json"):continue
			var o: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"station_overrides/"+str(file)))
			if not o.get("applies_with",[]).any(func(n):return str(n) in built_switches):continue
			# (A loop of the map on a line that is not built: no station to lay it in.)
			if o.applies_with==["mapped_loops"] and not stations.any(func(st):return st.code==o.code):continue
			_apply_override(stations,operations,o,built_switches,all.depot_rules)
			if o.has("axis_shift"):_shift_axis(data,stations,o)
	if mapped_loops:
		for i in operations.size():
			operations[i]=operations[i].duplicate(true);_set_apart(operations[i])
	# Stabling rules a line brings for stations it changes (`depot_rules`: code ->
	# {no_depot, setback, exits}; Ernakulam's east fan, which the real chord crosses).
	for l: Dictionary in lines:
		for code: String in l.get("depot_rules",{}):
			var given: Dictionary=l.depot_rules[code]
			var rule: Dictionary=all.depot_rules.get(code,{no_depot=[],setback={},exits=null})
			for group in given.get("no_depot",[]):
				if group not in rule.no_depot:rule.no_depot.append(str(group))
			for group in given.get("setback",{}):rule.setback[group]=float(given.setback[group])
			if given.has("exits"):rule.exits=given.exits.duplicate()
			all.depot_rules[code]=rule
	# Mapped yards a line brings (`yards`: Ernakulam Jn's, docs/ernakulam-chord.md).
	all.yards=[]
	for l: Dictionary in lines:all.yards.append_array(l.get("yards",[]))
	all.links=[]
	for l: Dictionary in lines:all.links.append_array(l.get("links",[]))
	# Yards worked by a shunting move that reverses in a headshunt (yards/<code>.json,
	# docs/yards.md): built with the station's override, when the switches they name
	# (`applies_with`: every one) build their lines.
	for file in DirAccess.get_files_at(ROOT+"yards"):
		if not str(file).ends_with(".json"):continue
		var y=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"yards/"+str(file)))
		if not y is Dictionary or not y.get("applies_with",[]).all(func(n):return str(n) in built_switches):continue
		for k in stations.size():
			if stations[k].code!=y.code:continue
			var op: Dictionary=operations[k].duplicate(true)
			op.merge(y.get("station_fields",{}).duplicate(true),true)
			var dropped: Array=y.get("drop_roads",[]).map(func(n):return int(n))
			if not dropped.is_empty():op.roads=op.roads.filter(func(r):return int(r.road) not in dropped)
			operations[k]=op
		var yard: Dictionary=y.duplicate(true)
		yard.shunt=true;yard.station=y.code
		all.yards.append(yard)
	var line_of:={}
	for st: Dictionary in stations:line_of[st.code]=str(st.get("line",""))
	# Lines another built line runs on from (`kind: "continues"`): no terminus at that end.
	var continued:={}
	for l: Dictionary in lines:
		for spec: Dictionary in l.get("junctions",[]):
			if str(spec.get("kind",""))=="continues":continued[line_of.get(str(spec.station),"")+("|end" if spec.throat=="R" else "|start")]=true
	for l: Dictionary in lines:
		var base: float=bases[str(l.id)]
		var junctions:=[]
		var links:=[]
		for spec: Dictionary in l.get("junctions",[]):
			# A junction on a line that is not built (`requires`: its id) is left out; the
			# line's terminus (a portal) stands at that end instead.
			if spec.has("requires") and not built.has(str(spec.requires)):continue
			var host: String=line_of.get(str(spec.station),"")
			var j:=spec.duplicate(true)
			j.other_s=bases[host]+float(spec.other_s);j.host=host;j.host_slot=built[host];j.host_base=bases[host]
			junctions.append(j)
			links.append({end=str(spec.end),slot=built[host],s=j.other_s,out=-1.0 if spec.throat=="L" else 1.0})
		var length: float=float(l.length_m)
		specs.append({slot=int(l.slot),base=base,length=length,links=links})
		var splits:=[]
		for split: Dictionary in l.get("splits",[]):
			var leg: float=Frames.SLOT_BASE*int(split.slot)
			var info:={lane=str(split.lane),a=str(split.a),b=str(split.b),slot=int(split.slot),base=leg,length=float(split.length_m),
				diverge=base+float(split.diverge_s),converge=base+float(split.converge_s),line=str(l.id),
				blocks=bool(split.get("blocks",false)),diverge_lateral=float(split.get("diverge_lateral",NAN)),converge_lateral=float(split.get("converge_lateral",NAN)),
				station_start=str(split.get("station_start","")),station_end=str(split.get("station_end",""))}
			splits.append(info)
			specs.append({slot=info.slot,base=leg,length=info.length,split={host=int(l.slot),diverge=info.diverge,converge=info.converge},links=[
				{end="start",slot=int(l.slot),s=info.diverge,out=1.0},{end="end",slot=int(l.slot),s=info.converge,out=-1.0}]})
		var first: Dictionary=l.stations[0] if not l.stations.is_empty() else {s=0.0}
		var used: Array=junctions.map(func(j):return str(j.end))
		var at: String="" if l.get("terminus",{}).is_empty() else ("end" if "end" not in used else ("start" if "start" not in used else ""))
		if continued.has(str(l.id)+"|"+at):at=""
		# Speed restrictions of the line and its split legs: fixed ones (mapped
		# maxspeed) and time-of-day ones (`variants`, the ghat's elephant limits),
		# on the merged chainage, per lane ("" every lane).
		var zones:=[]
		var timed:=[]
		var axes_of:=[[base,l.get("speed_zones",[])]]
		for split: Dictionary in l.get("splits",[]):axes_of.append([Frames.SLOT_BASE*int(split.slot),split.get("speed_zones",[])])
		for pair: Array in axes_of:
			for z: Dictionary in pair[1]:
				for lane in z.get("lanes",[""]):
					var zone:={from=float(pair[0])+float(z.start),to=float(pair[0])+float(z.end),lane=str(lane),kind=str(z.get("kind","limit"))}
					if z.has("variants"):
						zone.id=str(z.get("id",""));zone.variants=z.variants.duplicate(true)
						timed.append(zone)
					elif z.has("limit"):
						zone.limit=float(z.limit);zones.append(zone)
		# A line beside another (`parallel`) may end at neither end in a junction: what stands at
		# each (`ends`: start, end) is a terminus of its own.
		# (`termini`; a line without `ends` has its one `terminus_at`, _termini.)
		var beside:={}
		if l.has("parallel"):beside.parallel=l.parallel
		if not l.get("pair_crossovers",[]).is_empty():beside.crossings=l.pair_crossovers.map(func(x):return str(x.id)+"_XOVER")
		if l.has("ends"):
			beside.termini=[] if at.is_empty() else [{at=at,terminus=l.terminus}]
			for end: String in l.ends:
				if end in used or end not in ["start","end"]:push_error("Line %s: nothing can stand at its %s" % [l.id,end]);continue
				beside.termini=beside.termini.filter(func(t):return t.at!=end)
				beside.termini.append({at=end,terminus=l.ends[end]})
		all.extras.append({terminus_at=at,id=str(l.id),name=str(l.get("name",l.id)),base=base,length=length,slot=int(l.slot),junctions=junctions,
			codes=l.stations.map(func(st):return st.code),terminus=l.get("terminus",{}),splits=splits,
			terminal_depots=l.get("terminal_depots",[]),depots=l.get("depots",[]),
			capacity_loops=bool(l.get("capacity_loops",not l.has("parallel"))),line_speed=float(l.get("line_speed",l.get("line_speed_kmh",0.0))),
			speed_zones=zones,timed_zones=timed,
			km_offset=float(first.get("km",float(first.s)/1000.0))*1000.0-float(first.s)})
		all.extras[-1].merge(beside)
	all.pair_crossings=_merge_pairs(lines,built,bases,specs,data)
	data.axis_starts=starts
	specs.sort_custom(func(a,b):return a.slot<b.slot)
	var net:=Frames.network(specs)
	var frames:=[]
	for spec: Dictionary in specs:
		var frame:={base=spec.base,length=spec.length,slot=spec.slot,net=net}
		if spec.has("split"):frame.split=spec.split
		if spec.slot==1:
			frame.north=float(all.line.junctions.north.coast_s);frame.south=float(all.line.junctions.south.coast_s)
		frames.append(frame)
	data.frames=frames

## The crossovers between lines side by side (`pair_crossovers` in a line file, docs/chennai/engine.md):
## `from` and `to` ({line, lane, s}) on the merged chainage, and for the frames a link between
## the two axes, taken in the trains' direction only.
static func _merge_pairs(lines: Array, built: Dictionary, bases: Dictionary, specs: Array, data: Dictionary) -> Array:
	var out:=[]
	for l: Dictionary in lines:
		for spec: Dictionary in l.get("pair_crossovers",[]):
			var x:=spec.duplicate(true)
			var known:=true
			for side: String in ["from","to"]:
				x[side].line=str(x[side].get("line",l.id))
				# (As a junction: one on a line that is not built is left out.)
				if not built.has(x[side].line):known=false;continue
				x[side].s=bases[x[side].line]+float(x[side].s)
			if not known:continue
			var way:={}
			for side: String in ["from","to"]:way[side]={D=1,U=-1}.get(str(x[side].lane),0)
			if way.from==0 or way.to==0:push_error("Pair crossover %s: only between tracks worked one way (D or U); a single line joins a station (`junctions`)" % str(x.id));continue
			x.way=way
			out.append(x)
			# The two axes meet for the frames where the train leaves the one: abreast of there on the other,
			# the crossover's length short of where it comes onto it.
			var onto: float=float(x.to.s)-float(way.to)*_place(data,x.from.s).distance_to(_place(data,x.to.s))
			for frame: Dictionary in specs:
				# (The coast has no list of links of its own: there the other line has it, seen from its side.)
				if built[x.to.line]!=0 and frame.slot==built[x.to.line]:
					frame.links=frame.links+[{end="point",at=onto,own_out=-float(way.to),slot=built[x.from.line],s=x.from.s,out=float(way.from),shut="out"}]
				elif built[x.to.line]==0 and frame.slot==built[x.from.line]:
					frame.links=frame.links+[{end="point",at=x.from.s,own_out=float(way.from),slot=0,s=onto,out=-float(way.to),shut="in"}]
	return out

## The place of a chainage on its axis, in metres (straight between the alignment's points), from
## the crossover's neighbourhood: near enough to measure a distance of some hundred metres.
static func _place(data: Dictionary, s: float) -> Vector2:
	var i:=clampi(data.chainage.bsearch(s)-1,0,data.chainage.size()-2)
	var t: float=(s-float(data.chainage[i]))/(float(data.chainage[i+1])-float(data.chainage[i]))
	var a: Array=data.alignment[i];var b: Array=data.alignment[i+1]
	return Vector2(lerpf(a[0],b[0],t),lerpf(a[2],b[2],t))

## A cabin inserted into its host line between the stations either side of it,
## splitting that line's section there. It has the section's two running lines
## and no platforms (docs/rest-of-map.md).
static func _insert_cabin(stations: Array, operations: Array, sections: Array, cabin: Dictionary, host: String, s: float) -> void:
	var at:=-1
	for i in stations.size():
		if str(stations[i].get("line",""))!=host:continue
		if float(stations[i].s)>s:
			at=i;break
	if at<0:
		push_error("Cabin %s is not between two stations of its line" % cabin.code);return
	var after: Dictionary=stations[at]
	# The section of the host line that ends at `after`: from the station before it
	# on the same line, or (on a further line) from the junction it leaves at.
	var index:=-1
	for i in sections.size():
		if sections[i].b==after.code and str(sections[i].get("line",""))==host:index=i
	if index<0 or int(sections[index].tracks)!=2:
		push_error("Cabin %s needs a double section before %s" % [cabin.code,after.code]);return
	var section: Dictionary=sections[index]
	var before: Dictionary=stations[at-1] if at>0 and str(stations[at-1].get("line",""))==host else {}
	var half: float=float(cabin.get("yard_half",600.0))
	var st:={code=str(cabin.code),name=str(cabin.get("name",cabin.code)),s=s,cabin=true,halt=false,major=false}
	if not host.is_empty():st.line=host
	if before.get("north",false):st.north=true
	var down: float=float(section.get("down_offset",0.0));var up: float=float(section.get("up_offset",section.parallel_offset))
	var roads:=[{offset=down,road=1,lane="D",service="main",platform_side=-1,platform_width=0.0},
		{offset=up,road=2,lane="U",service="main",platform_side=1,platform_width=0.0}]
	stations.insert(at,st)
	var entry:={code=st.code,through=false,roads=roads,passenger_open=false,minimum_yard_half=half,cabin_yard_half=half,cabin=true,
		register_name=st.name,source="Junction cabin (docs/rest-of-map.md): block station, no platforms"}
	# Crossovers at one end only (`crossovers: ["R"]`), when the other is not needed.
	if cabin.has("crossovers"):entry.crossovers=cabin.crossovers.duplicate()
	operations.insert(at,entry)
	var first:=section.duplicate(true);first.b=st.code;first.end=s-half
	var second:=section.duplicate(true);second.a=st.code;second.start=s+half
	# Sections without a home signal at their end (`no_home`: ["A_B_D", ...]): a train standing at it
	# would reach back over the junction behind, so it waits at the starter before that.
	for part: Dictionary in [first,second]:
		part.no_home=cabin.get("no_home",[]).filter(func(n):return n in [part.a+"_"+part.b+"_D",part.a+"_"+part.b+"_U"])
	# A plain-line junction (docs/rest-of-map.md, "Plain-line junctions"): the
	# line from the station before is single up to the cabin (`single_before`, the
	# Shoranur legs), and the cabin's L end is the mapped junction (`throat`).
	if bool(cabin.get("single_before",false)):first.tracks=1
	if cabin.has("roads"):
		for road: Dictionary in roads:road.offset=float(cabin.roads.get(road.lane,road.offset))
	if cabin.has("throat"):
		var base: float=s-float(cabin.s)
		var throat: Dictionary=cabin.throat.duplicate(true)
		for lane: String in throat.lanes:
			for knot: Array in throat.lanes[lane]:knot[0]=float(knot[0])+base
		throat.crossover.near=float(throat.crossover.near)+base;throat.crossover.far=float(throat.crossover.far)+base
		throat.junction_s=float(throat.junction_s)+base
		entry.junction_throat=throat
	sections[index]=first;sections.insert(index+1,second)

## A station's real yard from station_overrides/<code>.json (docs/shoranur-junction.md):
## its roads (with `platform_numbers`/`platform_sides`), a different fan distance at
## its R end (`yard_half_R`), and its stabling per switch built (`depots`: a group
## `build: false` is left out, `depot_setback` moves its junction out; `exits` the
## groups with exit signals).
static func _apply_override(stations: Array, operations: Array, o: Dictionary, switches: Array, rules: Dictionary) -> void:
	var i:=-1
	for k in stations.size():
		if stations[k].code==o.code:i=k
	if i<0:
		push_error("Station override for unknown station "+str(o.code));return
	var op: Dictionary=operations[i].duplicate(true)
	op.roads=o.roads.duplicate(true)
	if o.has("yard_half_R"):op.yard_half_R=float(o.yard_half_R)
	if o.has("yard_half_L"):op.yard_half_L=float(o.yard_half_L)
	if o.has("register_platforms"):op.register_platforms=int(o.register_platforms)
	if o.has("building_side"):op.building_side=int(o.building_side)
	# Fields the station's operations entry takes as they are (`no_crossover`,
	# `crossovers`, `fans`: _further_station).
	for key in ["no_crossover","crossovers","fans","fan_lateral","ease","road_ends_L","road_ends_R"]:
		if o.has(key):op[key]=o[key].duplicate(true)
	if o.has("station_heart"):op.station_heart=float(o.station_heart)
	# A halt that has loops in reality is a station (`through: false`), and its turnouts
	# may be real ones (`real_turnouts`, _turnout).
	for key in ["through","real_turnouts"]:
		if o.has(key):op[key]=bool(o[key])
	op.override=true
	# Fields that hold only with some switches (`switch_fields`: switch -> {field:
	# value}; Shoranur's east end with the Palakkad line: the real single legs).
	for name: String in o.get("switch_fields",{}):
		if name in switches:op.merge(o.switch_fields[name].duplicate(true),true)
	operations[i]=op
	var rule:={no_depot=[],setback={},exits=null}
	var depots: Dictionary=o.get("depots",{})
	for group: String in depots:
		if group=="exits":continue
		for name: String in depots[group]:
			if not name in switches:continue
			var spec: Dictionary=depots[group][name]
			if not bool(spec.get("build",true)) and group not in rule.no_depot:rule.no_depot.append(group)
			if spec.has("depot_setback") and spec.depot_setback!=null:rule.setback[group]=float(spec.depot_setback)
	for name: String in depots.get("exits",{}):
		if name in switches:rule.exits=depots.exits[name].duplicate()
	rules[str(o.code)]=rule

## A station whose mapped tracks lie to one side of the surveyed axis (`axis_shift`
## in its override, docs/punkunnam-junction.md: at Thrissur the coast axis follows
## the west main line as far as the north throat and the east one from the platforms
## on, a jog of one track spacing that no track makes). `knots`: [[s, metres], ...],
## s from the station point, rising: the alignment points of the station's own axis
## between the first and last knot are moved sideways (positive as a road offset) by
## the amount at their chainage, eased from knot to knot (flat at each, so the axis
## leaves and rejoins itself without a corner). Chainages, heights and every
## station, section and junction position stay as they are: the station's roads,
## crossovers and the plain line there are laid from the moved axis.
static func _shift_axis(data: Dictionary, stations: Array, o: Dictionary) -> void:
	var at:=INF
	for st: Dictionary in stations:
		if st.code==o.code:at=float(st.s)
	var knots: Array=o.axis_shift.get("knots",[])
	if is_inf(at) or knots.size()<2:
		push_error("Axis shift of %s: no station or fewer than two knots" % str(o.code));return
	var lo: float=at+float(knots[0][0]);var hi: float=at+float(knots[-1][0])
	var chain: Array=data.chainage
	var moved:={}
	for i in range(1,chain.size()-1):
		var s: float=float(chain[i])
		if s<=lo or s>=hi:continue
		var amount:=0.0
		for k in range(1,knots.size()):
			if s<=at+float(knots[k][0]):
				amount=lerpf(float(knots[k-1][1]),float(knots[k][1]),smoothstep(at+float(knots[k-1][0]),at+float(knots[k][0]),s));break
		if absf(amount)<1e-9:continue
		var before: Array=data.alignment[i-1];var after: Array=data.alignment[i+1];var p: Array=data.alignment[i]
		var dx: float=float(after[0])-float(before[0]);var dz: float=float(after[2])-float(before[2])
		var length:=sqrt(dx*dx+dz*dz)
		moved[i]=[float(p[0])-dz/length*amount,p[1],float(p[2])+dx/length*amount]
	# The points of the source files are shared: the moved ones are new arrays.
	for i: int in moved:data.alignment[i]=moved[i]

## Mapped track laid as curves, not corners (docs/track-kinks.md). A further line's
## alignment is the mapped track sampled every 5 m; where the map tools did not
## smooth it (the first few hundred metres from a junction, so that the line starts
## on the mapped turnout) the mapped polyline's corners are still in it: all of a
## curve's turning at a vertex every 20 to 45 m, straight between. A corner is a
## vertex that turns sharper than EASE_DETECT metres' radius while the track
## through it over EASE_WIDE metres either side curves much less. Around corners
## (three sigma, tapering over three more) the plan is smoothed (Gaussian,
## EASE_SIGMA, half as wide again each further round) until none is left: the
## turning is spread along the curve the corners stood for, as widely as it takes. Both ends stay where they are and keep the direction they
## leave in (beyond an end the track is taken to run straight on). A curve that
## really is sharp all the way round is not a corner and is kept, down to
## EASE_FLOOR (the sharpest curve Indian broad gauge allows on a running line):
## anything sharper than that at one vertex is a corner whatever is round it.
## Heights and chainages are untouched. `ease_report`: key -> {corners, moved (m), left}.
const EASE_DETECT := 250.0
const EASE_FLOOR := 175.0
const EASE_WIDE := 20.0
const EASE_SIGMA := 15.0
const EASE_ROUNDS := 6
static var _eased := {}
static var ease_report := {}

## Chainages of the corners of a plan polyline (see _ease_plan).
static func _ease_corners(xs: PackedFloat64Array, zs: PackedFloat64Array, ch: PackedFloat64Array, detect: float, floor: float) -> PackedFloat64Array:
	var corners := PackedFloat64Array()
	var n := xs.size()
	for i in range(1,n-1):
		var ux: float=xs[i]-xs[i-1];var uz: float=zs[i]-zs[i-1];var vx: float=xs[i+1]-xs[i];var vz: float=zs[i+1]-zs[i]
		var turn:=absf(atan2(ux*vz-uz*vx,ux*vx+uz*vz))
		if turn<1e-9:continue
		var radius:=(sqrt(ux*ux+uz*uz)+sqrt(vx*vx+vz*vz))*.5/turn
		if radius>=detect:continue
		# The curve through this vertex and the track EASE_WIDE either side of it.
		var lo:=i-1
		while lo>0 and ch[i]-ch[lo]<EASE_WIDE:lo-=1
		var hi:=i+1
		while hi<n-1 and ch[hi]-ch[i]<EASE_WIDE:hi+=1
		var px: float=xs[i]-xs[lo];var pz: float=zs[i]-zs[lo];var qx: float=xs[hi]-xs[lo];var qz: float=zs[hi]-zs[lo]
		var rx: float=xs[hi]-xs[i];var rz: float=zs[hi]-zs[i]
		var area:=absf(px*qz-pz*qx)*.5
		var wide:=INF if area<1e-9 else sqrt(px*px+pz*pz)*sqrt(qx*qx+qz*qz)*sqrt(rx*rx+rz*rz)/(4.0*area)
		if radius<floor or radius<.7*wide:corners.append(ch[i])
	return corners

## Eases the corners out of a plan polyline in place (xs, zs; ch its chainage).
## Returns [corners found, corners left].
static func _ease_plan(xs: PackedFloat64Array, zs: PackedFloat64Array, ch: PackedFloat64Array, detect: float, floor: float) -> Array:
	var n := xs.size()
	var found := 0
	if n<4:return [0,0]
	# The directions the track leaves its ends in: beyond them it runs straight on.
	var first:=Vector2(xs[1]-xs[0],zs[1]-zs[0]).normalized();var last:=Vector2(xs[n-1]-xs[n-2],zs[n-1]-zs[n-2]).normalized()
	var x0: float=xs[0];var z0: float=zs[0];var x1: float=xs[n-1];var z1: float=zs[n-1]
	# The length of track each vertex stands for: vertices are not evenly spaced.
	var width := PackedFloat64Array();width.resize(n)
	for i in n:width[i]=(ch[mini(n-1,i+1)]-ch[maxi(0,i-1)])*(.5 if i>0 and i<n-1 else 1.0)
	for round in EASE_ROUNDS:
		var corners := _ease_corners(xs,zs,ch,detect,floor)
		if corners.is_empty():break
		if round==0:found=corners.size()
		var nx := xs.duplicate();var nz := zs.duplicate()
		var sigma:=EASE_SIGMA*(1.0+.5*round)
		var c := 0
		for i in n:
			# Distance to the nearest corner (corners rise with chainage).
			while c<corners.size()-1 and absf(corners[c+1]-ch[i])<=absf(corners[c]-ch[i]):c+=1
			var weight:=1.0-smoothstep(3.0*sigma,6.0*sigma,absf(corners[c]-ch[i]))
			if weight<=0.0:continue
			var sx:=0.0;var sz:=0.0;var total:=0.0
			var j:=i
			while true:
				var k:=j if j>=0 else -j
				if k>n-1:break
				var d: float=ch[i]-(ch[k] if j>=0 else 2.0*ch[0]-ch[k])
				if d>3.0*sigma:break
				var g:=exp(-d*d/(2.0*sigma*sigma))*width[k]
				var back: float=ch[k]-ch[0]
				sx+=g*(xs[k] if j>=0 else x0-first.x*back);sz+=g*(zs[k] if j>=0 else z0-first.y*back);total+=g
				j-=1
			j=i+1
			while true:
				var k:=j if j<=n-1 else 2*(n-1)-j
				if k<0:break
				var d: float=(ch[k] if j<=n-1 else 2.0*ch[n-1]-ch[k])-ch[i]
				if d>3.0*sigma:break
				var g:=exp(-d*d/(2.0*sigma*sigma))*width[k]
				var on: float=ch[n-1]-ch[k]
				sx+=g*(xs[k] if j<=n-1 else x1+last.x*on);sz+=g*(zs[k] if j<=n-1 else z1+last.y*on);total+=g
				j+=1
			nx[i]=xs[i]+weight*(sx/total-xs[i]);nz[i]=zs[i]+weight*(sz/total-zs[i])
		# Both ends stay exactly where they are: what the smoothing moved them by is
		# taken back out over the reach of the smoothing.
		var ex: float=x0-nx[0];var ez: float=z0-nz[0];var fx: float=x1-nx[n-1];var fz: float=z1-nz[n-1]
		for i in n:
			var near:=1.0-smoothstep(0.0,3.0*sigma,ch[i]-ch[0]);var far:=1.0-smoothstep(0.0,3.0*sigma,ch[n-1]-ch[i])
			if near>0.0 or far>0.0:
				nx[i]+=ex*near+fx*far;nz[i]+=ez*near+fz*far
		# And they keep the direction they leave in: the first and last segments are
		# swung back to it, the swing dying away over twice the reach of the smoothing.
		var reach:=minf(12.0*sigma,(ch[n-1]-ch[0])*.5)
		for end in 2:
			var now:=Vector2(nx[1]-nx[0],nz[1]-nz[0]).normalized() if end==0 else Vector2(nx[n-1]-nx[n-2],nz[n-1]-nz[n-2]).normalized()
			var sine:=now.cross(first if end==0 else last)
			if absf(sine)<1e-9:continue
			for i in range(1,n-1):
				var d: float=ch[i]-ch[0] if end==0 else ch[n-1]-ch[i]
				if d>=reach:continue
				var across:=sine*d*(1.0-d/reach)*(1.0-d/reach)*(1.0 if end==0 else -1.0)
				nx[i]+=-now.y*across;nz[i]+=now.x*across
		for i in n:
			xs[i]=nx[i];zs[i]=nz[i]
	return [found,_ease_corners(xs,zs,ch,detect,floor).size() if found>0 else 0]

## [alignment, chainage] of a line with its corners eased (the arrays given, where
## there are none). A stretch with vertices further apart than EASE_SPACING is
## first given vertices between them on the same straight lines, so that the
## smoothing and the cubic the track is laid on (point()) see an even polyline.
const EASE_SPACING := 7.5
static func _ease_alignment(key: String, alignment: Array, chainage: Array) -> Array:
	var n := alignment.size()
	# The same line id may be given with other points (tests' line files).
	key="%s:%d:%s%s%s" % [key,n,str(alignment[0]),str(alignment[n/2]),str(alignment[n-1])]
	if _eased.has(key):return _eased[key]
	var xs := PackedFloat64Array();var zs := PackedFloat64Array();var ys := PackedFloat64Array();var ch := PackedFloat64Array()
	var from := PackedInt32Array() # the given vertex each one is, -1 for one put between
	for i in n:
		if i>0:
			var gap: float=float(chainage[i])-float(chainage[i-1])
			var parts:=ceili(gap/EASE_SPACING)
			for k in range(1,parts):
				var t:=k/float(parts)
				xs.append(lerpf(float(alignment[i-1][0]),float(alignment[i][0]),t));ys.append(lerpf(float(alignment[i-1][1]),float(alignment[i][1]),t))
				zs.append(lerpf(float(alignment[i-1][2]),float(alignment[i][2]),t));ch.append(lerpf(float(chainage[i-1]),float(chainage[i]),t));from.append(-1)
		xs.append(float(alignment[i][0]));ys.append(float(alignment[i][1]));zs.append(float(alignment[i][2]));ch.append(float(chainage[i]));from.append(i)
	var before_x:=xs.duplicate();var before_z:=zs.duplicate()
	var result:=_ease_plan(xs,zs,ch,EASE_DETECT,EASE_FLOOR)
	var out:=[alignment,chainage]
	var moved:=0.0
	if result[0]>0:
		var points:=[];var chain:=[]
		for i in xs.size():
			moved=maxf(moved,Vector2(xs[i]-before_x[i],zs[i]-before_z[i]).length())
			points.append([xs[i],ys[i],zs[i]]);chain.append(ch[i])
		out=[points,chain]
	ease_report[key]={corners=result[0],moved=moved,left=result[1],added=xs.size()-n if result[0]>0 else 0}
	_eased[key]=out
	return out

## A station of the original coast line, Ernakulam to Nagercoil: not on the
## Kottayam line and not on the continuation north of Ernakulam. The earlier
## scenarios (K1-K7, the busy and network days) run on these.
static func coastal(station: Dictionary) -> bool:
	return not station.has("line") and not station.get("north",false) and not station.get("cabin",false)

static func build(boundary_network: bool=false) -> RailWorld:
	# The build's own copy where there is one (sim/prepared_railway.gd): the same railway,
	# read in a fraction of a second.
	var prepared: RailWorld=load("res://sim/prepared_railway.gd").take(boundary_network)
	return prepared if prepared!=null else lay_out(boundary_network)

## The railway laid out from the map, whatever copy there is.
static func lay_out(boundary_network: bool=false) -> RailWorld:
	var builder = load("res://sim/layouts/kerala_coast.gd").new()
	return builder._build(boundary_network)

## The merged map that came with a prepared railway, for whoever asks merged() next.
static func adopt_merged(data: Dictionary) -> void:
	_merged=data

func point(s: float, offset: float = 0.0) -> Array:
	var lo:=0
	var hi:=distance.size()-1
	if not axis_ranges.is_empty():
		var k:=0 if s<LINE_BASE-20000.0 else int(floor((s+20000.0)/LINE_BASE))
		if axis_ranges.has(k):
			lo=axis_ranges[k][0];hi=axis_ranges[k][1]
	elif line_start>0:
		if s>=LINE_BASE-20000.0:lo=line_start
		else:hi=line_start-1
	var index := clampi(distance.bsearch(clampf(s,distance[lo],distance[hi]))-1,lo,hi-1)
	var h: float=distance[index+1]-distance[index]
	var t: float=(s-distance[index])/h
	var a: Array=data.alignment[index]
	var b: Array=data.alignment[index+1]
	var left:=maxi(lo,index-1)
	var right:=mini(hi,index+2)
	var before: Array=data.alignment[left]
	var after: Array=data.alignment[right]
	var ax: float=(b[0]-before[0])/(distance[index+1]-distance[left])
	var az: float=(b[2]-before[2])/(distance[index+1]-distance[left])
	var bx: float=(after[0]-a[0])/(distance[right]-distance[index])
	var bz: float=(after[2]-a[2])/(distance[right]-distance[index])
	var x: float
	var z: float
	var dx: float
	var dz: float
	if t<0 or t>1:
		# Buffer ends may extend outside the imported polyline: no cubic extrapolation.
		dx=(b[0]-a[0])/h;dz=(b[2]-a[2])/h
		x=a[0]+t*h*dx;z=a[2]+t*h*dz
	else:
		var t2:=t*t;var t3:=t2*t
		# Local differences avoid cancellation in 200 km geographic coordinates.
		x=a[0]+(-2*t3+3*t2)*(b[0]-a[0])+(t3-2*t2+t)*h*ax+(t3-t2)*h*bx
		z=a[2]+(-2*t3+3*t2)*(b[2]-a[2])+(t3-2*t2+t)*h*az+(t3-t2)*h*bz
		dx=(-6*t2+6*t)*(b[0]-a[0])/h+(3*t2-4*t+1)*ax+(3*t2-2*t)*bx
		dz=(-6*t2+6*t)*(b[2]-a[2])/h+(3*t2-4*t+1)*az+(3*t2-2*t)*bz
	var length:=sqrt(dx*dx+dz*dz)
	return [x-dz/length*offset,lerpf(a[1],b[1],t),z+dx/length*offset]

static func _axis(s: float) -> int:
	return 0 if s<LINE_BASE-20000.0 else int(floor((s+20000.0)/LINE_BASE))

func _node(w: RailWorld, id: String, s: float, offset: float) -> void:
	w.graph.add_metric_node(id,point(s,offset))
	w.graph.nodes[id].chainage = s
	w.graph.nodes[id].lateral = offset

## Chainages and laterals of two nodes on one axis: a junction point lies on both
## lines (an `alias` on the other), so where the nodes' own axes differ the alias
## that brings them onto one axis is used (a's, else b's, else both: a line that
## runs through two junction throats on two other lines, the Shoranur chord).
## [sa, sb, lateral a, lateral b].
func _pair_s(w: RailWorld, a: String, b: String) -> Array:
	var na: Dictionary=w.graph.nodes[a];var nb: Dictionary=w.graph.nodes[b]
	var sa: float=na.chainage;var sb: float=nb.chainage
	var oa: float=na.lateral;var ob: float=nb.lateral
	if (sa>=LINE_BASE-20000.0)!=(sb>=LINE_BASE-20000.0) or (sa>=LINE_BASE-20000.0 and _axis(sa)!=_axis(sb)):
		if na.has("alias") and (not nb.has("alias") or _axis(float(na.alias.s))==_axis(sb)):sa=na.alias.s;oa=na.alias.lateral
		elif nb.has("alias") and (not na.has("alias") or _axis(float(nb.alias.s))==_axis(sa)):sb=nb.alias.s;ob=nb.alias.lateral
		else:
			sa=na.alias.s;oa=na.alias.lateral;sb=nb.alias.s;ob=nb.alias.lateral
	return [sa,sb,oa,ob]

## How a block of track that ends on another axis than the one it is laid on runs
## into that end (docs/track-kinks.md, "Joins between axes"). A junction point
## stands on two lines (its own axis and an `alias` on the other); track laid on
## the other axis used to arrive at the alias' lateral running parallel to that
## axis, whatever direction the node's own line leaves in, and a few millimetres
## to several metres from the node itself: a corner at the node. The law gives,
## for each such end, the lateral slope that makes the track arrive along the
## node's own line (`ca`/`cb`, added to the block's lateral as a cubic over the
## last `la`/`lb` metres, EASE_JOIN at most) and what is left between the alias
## and the node itself (`ra`/`rb`, [x, y, z], eased in over the same length).
## `plain`: both ends on the block's own axis, nothing to do; and every block of
## the railway without further lines, which stays as it was built.
const EASE_JOIN := 160.0
## smoothstep(a, b, s) measured from a: Godot's smoothstep takes two ends closer than a
## relative 1e-5 for one point and steps (at line A's chainage, 4 400 km, any piece of
## track under 44 m; at the Palakkad line's under 8 m), so a short block's lateral and its
## law's slopes jumped instead of easing.
static func _step(a: float, b: float, s: float) -> float:
	return smoothstep(0.0, b-a, s-a)
const SLOPE_MOST := .6
func _block_law(w: RailWorld, a: String, b: String, parent: Array) -> Dictionary:
	var pair:=_pair_s(w,a,b)
	var na: Dictionary=w.graph.nodes[a];var nb: Dictionary=w.graph.nodes[b]
	var aliased:={a=pair[0]!=na.chainage,b=pair[1]!=nb.chainage}
	var law:={plain=true,sa=pair[0],sb=pair[1],a=false,b=false}
	# Without further lines the railway is the two-line railway bit for bit (its two
	# Kottayam leads meet their line within a quarter of a degree and 2 mm).
	if extras.is_empty():return law
	if not aliased.a and not aliased.b and not na.has("slope") and not nb.has("slope"):return law
	var length:=minf(EASE_JOIN,absf(pair[1]-pair[0]))
	var base:=func(s: float) -> float:return lerpf(pair[2],pair[3],_step(pair[0],pair[1],s)) if parent.size()<5 else _profile_at(parent[4],s)
	for end in ["a","b"]:
		law["c"+end]=0.0;law["l"+end]=length;law["r"+end]=[0.0,0.0,0.0]
		var n: Dictionary=na if end=="a" else nb
		if not aliased[end] and not n.has("slope"):continue
		var s: float=pair[0] if end=="a" else pair[1]
		var lateral: float=base.call(s)
		# The block's own slope at this end, and the slope the track through the node
		# has: on this axis the node's `slope` (a node on a track whose lateral is
		# changing: a cut in a lead, a throat's knot), from another axis the direction
		# of the node's own line seen from this one.
		var inward:=.001 if end=="a" else -.001
		var own_slope: float=(base.call(s+inward)-lateral)/inward
		var slope: float=_slope_on(n.chainage,n.lateral,s,lateral,float(n.get("slope",0.0)),maxf(SLOPE_MOST,absf(own_slope)+.2)) if aliased[end] else float(n.slope)
		if not aliased[end] and absf(slope-own_slope)<1e-5:continue
		law[end]=true;law.plain=false
		law["c"+end]=slope-own_slope
		if not aliased[end]:continue
		var here:=point(s,lateral)
		var at: Array=w.graph.metric_nodes[a if end=="a" else b]
		law["r"+end]=[float(at[0])-float(here[0]),float(at[1])-float(here[1]),float(at[2])-float(here[2])]
	return law

## The lateral slope (metres of lateral per metre of chainage) on the axis of
## `host_s` at `host_lateral` of the track that runs along the axis of `own_s` at
## `own_lateral` through the same place.
func _slope_on(own_s: float, own_lateral: float, host_s: float, host_lateral: float, own_slope: float=0.0, most: float=SLOPE_MOST) -> float:
	var p0:=point(own_s-.5,own_lateral);var p1:=point(own_s+.5,own_lateral)
	var q0:=point(host_s-.5,host_lateral);var q1:=point(host_s+.5,host_lateral)
	var track:=Vector2(p1[0]-p0[0],p1[2]-p0[2])
	# The node's track is not parallel to its own axis where its lateral is changing (`slope`).
	track+=Vector2(-track.y,track.x).normalized()*own_slope
	var along:=Vector2(q1[0]-q0[0],q1[2]-q0[2])
	if track.dot(along)<0.0:track=-track
	# Lateral is measured to the side point() lays it: (-dz, dx).
	var across:=Vector2(-along.y,along.x).normalized()
	# No line leaves another at more than SLOPE_MOST (31 degrees); a made-up one that
	# does (tests' fixture lines, at right angles) keeps its corner. (`most`: a track mapped
	# round to a steeper course before its end, Tiruchchirappalli's Karur line, runs on in it.)
	var forward:=maxf(track.dot(along.normalized()),1e-9)
	return clampf(track.dot(across)/forward*along.length(),-most,most)

## A block's lateral at s with its law's end slopes added to `offset`.
func _law_lateral(law: Dictionary, s: float, offset: float) -> float:
	if law.a:
		var u: float=(s-law.sa)/law.la
		if u<1.0:offset+=law.ca*law.la*(u*u*u-2.0*u*u+u)
	if law.b:
		var u: float=1.0-(law.sb-s)/law.lb
		if u>0.0:offset+=law.cb*law.lb*(u*u*u-u*u)
	return offset

## The place of a block's track at s, `offset` being its lateral there without the law.
func _law_point(law: Dictionary, s: float, offset: float) -> Array:
	var p:=point(s,_law_lateral(law,s,offset))
	if law.a:
		var u: float=(s-law.sa)/law.la
		if u<1.0:
			var weight:=1.0-smoothstep(0.0,1.0,u)
			for k in 3:p[k]+=law.ra[k]*weight
	if law.b:
		var u: float=1.0-(law.sb-s)/law.lb
		if u>0.0:
			var weight:=smoothstep(0.0,1.0,u)
			for k in 3:p[k]+=law.rb[k]*weight
	return p

## A node inside a block with a law, on the block's track.
func _node_on(w: RailWorld, id: String, s: float, offset: float, law: Dictionary) -> void:
	w.graph.add_metric_node(id,_law_point(law,s,offset))
	w.graph.nodes[id].chainage = s
	w.graph.nodes[id].lateral = _law_lateral(law,s,offset)

## With further lines no sample stands within END_GAP of a node (the railway
## without them keeps its samples, down to a millimetre from a node).
const END_GAP := .5
## Single precision holds half as fine a point beyond 262,144 m from the origin (Chennai): twice the gap there.
const FINE_TO := 262144.0
static func _is_fine(p: Array) -> bool:
	return maxf(absf(p[0]),absf(p[2]))<FINE_TO

func _edge(w: RailWorld, id: String, a: String, b: String, speed: float = 80, direction: int = 0, middle_offset: float = INF, parent: Array = [], law: Dictionary = {}) -> void:
	var pair:=_pair_s(w,a,b)
	var sa: float = pair[0]
	var sb: float = pair[1]
	var oa: float = pair[2]
	var ob: float = pair[3]
	# Curves impose their permanent limit on any track laid through them.
	speed = minf(speed, _zone_limit(sa, sb, "", true))
	# (A road laid out to a middle lateral and back, a platform or depot road, stands on one axis.)
	if law.is_empty():law=_block_law(w,a,b,parent) if is_inf(middle_offset) else {plain=true}
	var gap:=.001 if extras.is_empty() else END_GAP*(1.0 if _is_fine(w.graph.metric_nodes[a]) and _is_fine(w.graph.metric_nodes[b]) else 2.0)
	var middle := []
	for sample in range(ceili(sa/2.5),floori(sb/2.5)+1):
		var s: float=sample*2.5
		# No sample right beside a node: a segment of millimetres has no direction that
		# single-precision points can hold (docs/track-kinks.md, "Short segments").
		if s<=sa+gap or s>=sb-gap: continue
		# A piece of a split plain-line block follows its parent block's transition.
		var off := lerpf(oa,ob,_step(sa,sb,s)) if parent.is_empty() else (lerpf(parent[2],parent[3],_step(parent[0],parent[1],s)) if parent.size()<5 else _profile_at(parent[4],s))
		if not is_inf(middle_offset):
			off = lerpf(oa,middle_offset,smoothstep(sa,sa+195,s)) if s<(sa+sb)*.5 else lerpf(middle_offset,ob,smoothstep(sb-195,sb,s))
		middle.append(point(s,off) if law.plain else _law_point(law,s,off))
	w.graph.add_metric_edge(id,a,b,middle,speed/3.6,direction)
	w.graph.edges[id].chainage_start = sa
	w.graph.edges[id].chainage_end = sb
	w.graph.edges[id].lateral = middle_offset if not is_inf(middle_offset) else (oa+ob)*.5
	if not law.plain:w.graph.edges[id].law=law

func _build(boundary_network: bool=false) -> RailWorld:
	data = source()
	operations=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	var signs: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"station-signs.json"))
	data=data.duplicate(false)
	data.sections=operations.sections
	var station_operations: Array=operations.stations
	var coast_stations: int=data.stations.size()
	if branch_lines:
		var all: Dictionary=merged()
		data=all.route.duplicate(false)
		station_operations=all.stations
		operations.stations=station_operations
		signs=signs.duplicate();signs.merge(all.signs)
		line_start=data.line_start
		branch=all.line
		coast_stations+=all.north_stations
		northern=all.north_info
		extras=all.extras
		if not extras.is_empty():
			# Cabins on the coast line count among its stations.
			coast_stations=data.stations.filter(func(st):return not st.has("line")).size()
			var starts: Array=data.axis_starts
			axis_ranges[0]=[0,line_start-1]
			for k in starts.size():
				axis_ranges[int(starts[k][0])]=[int(starts[k][1]),(int(starts[k+1][1]) if k+1<starts.size() else data.chainage.size())-1]
			for line: Dictionary in extras:
				for terminus: Dictionary in _termini(line):
					var end: Dictionary=terminus.terminus
					if not bool(end.get("depot",false)):continue
					var code: String=line.codes[-1] if terminus.at=="end" else line.codes[0]
					var side: String="R" if terminus.at=="end" else "L"
					depot_stations=depot_stations+[code]
					depot_exits=depot_exits.duplicate();depot_exits[code]=end.get("exits",[side+"D",side+"U"])
			# Depot stations along a further line (`depots`: [{station, exits?}]; Madurai and
			# Tirunelveli on line A, docs/extension-plan.md): stabling fans as at any depot
			# station, exit signals on the groups given (default every group it gets).
			for line: Dictionary in extras:
				for d: Dictionary in line.get("depots",[]):
					var code: String=str(d.station)
					if code in depot_stations or code not in line.codes:continue
					depot_stations=depot_stations+[code];along_depots[code]=true
					depot_exits=depot_exits.duplicate();depot_exits[code]=d.get("exits",["LD","LU","RD","RU"]).duplicate()
			depot_rules=all.get("depot_rules",{})
			yards=all.get("yards",[])
			links=all.get("links",[])
			pair_crossings=all.get("pair_crossings",[])
			for code: String in depot_rules:
				if depot_rules[code].exits!=null:
					depot_exits=depot_exits.duplicate();depot_exits[code]=depot_rules[code].exits
			for line: Dictionary in extras:
				lines_by_id[line.id]=line
				line_zones.append_array(line.speed_zones)
				timed_zones.append_array(line.timed_zones)
				for spec: Dictionary in line.junctions:
					if str(spec.get("kind",""))=="through":through_lines[str(spec.station)]=spec
					if str(spec.get("anchor",""))=="fan":
						if not fan_junctions.has(spec.station):fan_junctions[spec.station]={}
						fan_junctions[spec.station][str(spec.throat)+str(spec.lane)]=spec
	# The Kottayam line's two junctions in a line file's form. Its north end re-laid
	# with the Ernakulam chord leaves Ernakulam's fan as a single line (`anchor`, `single`).
	var kottayam_junctions:=[]
	if not branch.is_empty():
		for key in ["north","south"]:
			var spec: Dictionary=branch.junctions[key]
			var normal:={end="start" if key=="north" else "end",station=spec.station,throat=spec.end,lane=spec.lane,stem=spec.stem,
				other_s=spec.coast_s,other_lateral=spec.coast_lateral,tag="K",single=bool(spec.get("single",false)),down_lateral=-LOOP_SPACING,up_lateral=0.0}
			if spec.has("depot_setback"):normal.depot_setback=spec.depot_setback
			for extra in ["anchor","lead_kmh","kind","nodes"]:
				if spec.has(extra):normal[extra]=spec[extra]
			if str(spec.get("anchor",""))=="fan":
				if not fan_junctions.has(spec.station):fan_junctions[spec.station]={}
				fan_junctions[spec.station][str(spec.end)+str(spec.lane)]=normal
			kottayam_junctions.append(normal)
	distance = PackedFloat64Array(data.chainage)
	var on_branch:={}
	for st: Dictionary in data.stations:
		adjacent[st.code]={L=0,R=0};on_branch[st.code]=str(st.get("line",""))
	for section: Dictionary in data.sections:
		# A junction station's own entry is its coast section; the other line's
		# section starts at the junction points, outside the station.
		if str(section.get("line",""))==on_branch[section.a]:adjacent[section.a].R=int(section.tracks)
		if str(section.get("line",""))==on_branch[section.b]:adjacent[section.b].L=int(section.tracks)
	var w := RailWorld.new()
	w.scenery = {geographic=true,layout_id="kerala_coast",route=data,route_root=ROOT,
		corridor=false,x_min=-2000.0,x_max=130000.0}
	if not branch.is_empty():
		# Chainage frames for comparing positions on different lines (sim/line_frames.gd).
		var north: Dictionary=branch.junctions.north;var south: Dictionary=branch.junctions.south
		w.scenery.frames=data.frames
		w.scenery.lines=[branch]+extras
		if not northern.is_empty():w.scenery.north=northern
		w.scenery.extra_bridges=merged().bridges
	if boundary_network:
		w.scenery.boundary_network=true
		w.scenery.network_portals={}
	for i in data.stations.size():
		var st: Dictionary = data.stations[i].duplicate(true)
		st.merge(signs.get(st.code,{}),true)
		var p := point(st.s)
		st.origin = Vector3(p[0],p[1],p[2])
		st.platforms = []
		st.platform_tracks = []
		st.track_z = []
		st.building = st.origin
		# Real station names/locations; road numbering here belongs to the game.
		st.operating_roads=station_operations[i].roads.duplicate(true)
		st.passenger_open=station_operations[i].get("passenger_open",true)
		st.name=station_operations[i].get("register_name",st.name)
		st.official_km=station_operations[i].get("register_km",null)
		st.through_halt=station_operations[i].through
		# A halt whose file lays its loops is a station: staff, sheds and forecourt too.
		if station_operations[i].get("real_turnouts",false) and not st.through_halt and st.get("halt",false):st.halt=false
		if not extras.is_empty():_further_station(st,station_operations[i])
		if capacity_loops and mapped_roads_requests==0 and _on_single_line(i) and st.through_halt and _line_capacity_loops(st):_capacity_loop(st)
		st.roads=st.operating_roads.size()
		# Extra ladder turnouts need extra throat length, not progressively shorter
		# passenger roads. Retain a full 1 km road beyond the innermost turnouts.
		var ladder_length:=0.0
		for lane in ["D","U"]:
			var roads: Array=st.operating_roads.filter(func(r):return r.lane==lane and not r.get("storage",false))
			var length:=0.0
			for j in maxi(0,roads.size()-2):length+=_ladder_span(roads[j].offset,roads[j+1].offset)
			ladder_length=maxf(ladder_length,length)
		st.yard_half=maxf(520.0+ladder_length,station_operations[i].get("minimum_yard_half",0.0))
		# A cabin's two roads end where its file says (docs/rest-of-map.md: yard_half + 245 m of room).
		if station_operations[i].has("cabin_yard_half"):st.yard_half=float(station_operations[i].cabin_yard_half)
		# A station whose fans an override sets (yard_half_fixed, Ernakulam Jn with the chord).
		if station_operations[i].has("yard_half_fixed"):st.yard_half=float(station_operations[i].yard_half_fixed)
		# A fan junction reached from both sides (`cross_from_other`, _fan_joints): that end's
		# fan stands one crossover further in, so the joint stays where it was, and the other
		# end's fan as much further out, so the roads keep their length.
		for key: String in fan_junctions.get(st.code,{}):
			if bool(fan_junctions[st.code][key].get("cross_from_other",false)):
				if not st.has("half"):st.half={}
				var roads_: Array=station_operations[i].roads
				var shift:=CROSS_FROM_GAP+_ladder_span(float(roads_[0].offset),float(roads_[1].offset))
				var end_: String=key.substr(0,1)
				st.half[end_]=st.yard_half-shift
				st.half["R" if end_=="L" else "L"]=st.yard_half+shift
		st.platform_details={}
		st.adjacent_tracks=adjacent[st.code]
		w.stations.append(st)
		by_code[st.code]=st
		_station(w,st,i)
	if not northern.is_empty():by_code[northern.join.station].north_join=true
	if not branch.is_empty():
		for normal: Dictionary in kottayam_junctions:_junction(w,normal,branch)
		for depot: Dictionary in branch.get("terminal_depots",[]):
			var station: Dictionary=by_code[depot.station]
			station.line_depot=depot.end
			station.no_depot=station.get("no_depot",[])+[str(depot.replaces)]
		for line: Dictionary in extras:
			for spec: Dictionary in line.junctions:_junction(w,spec,line)
			for depot: Dictionary in line.get("terminal_depots",[]):
				var station: Dictionary=by_code[depot.station]
				station.line_depot=depot.end
				station.no_depot=station.get("no_depot",[])+[str(depot.replaces)]
	for x: Dictionary in pair_crossings:_pair_crossing(w,x)
	for i in data.sections.size():
		_section(w,data.sections[i],i)
	_single_line_groups(w)
	# End approaches terminate outside the station platform ends.
	for i in [0,coast_stations-1]:
		var st: Dictionary = w.stations[i]
		for lane in ["D","U"]:
			var station_node: String = _outer(st,"L" if i==0 else "R",lane)
			station_node=_depot_exit(w,st,station_node,-1 if i==0 else 1,lane,80 if boundary_network else 30)
			if boundary_network:
				_boundary(w,st,station_node,i==0,lane)
				continue
			var buffer: String = st.code+"_BUFFER_"+lane
			_node(w,buffer,w.graph.nodes[station_node].chainage+(-300 if i==0 else 300),st.operating_roads[0 if lane=="D" else 1].offset)
			_edge(w,st.code+"_END_"+lane,buffer if i==0 else station_node,station_node if i==0 else buffer,30)
	for line: Dictionary in extras:
		for terminus: Dictionary in _termini(line):_terminus(w,line,boundary_network,terminus)
	for yard: Dictionary in yards:_yard(w,yard)
	if not links.is_empty():_links(w)
	_register_crossovers(w)
	if not plan_switches.is_empty():_register_plans(w)
	_register_junctions(w)
	_register_pairs(w)
	if not throats.is_empty():_register_throats(w)
	# A mapped throat names every switch of its own (trunk, normal, reverse).
	for spec: Dictionary in mapped_throats:
		for node: String in spec.switches:crossover_switches[node]=spec.switches[node].map(func(e):return str(e))
	# Register all 3-edge station forks after connecting the adjacent sections.
	for id in w.graph.nodes:
		var roads: Array = w.graph.nodes[id].edges
		if roads.size()!=3: continue
		if crossover_switches.has(id): continue
		var forward := []
		var backward := []
		for eid in roads:
			if w.graph.edges[eid].a==id: forward.append(eid)
			else: backward.append(eid)
		var trunk: String = forward[0] if forward.size()==1 else backward[0]
		var branches: Array = backward if forward.size()==1 else forward
		branches.sort_custom(func(a,b): return absf(w.graph.edges[a].lateral)<absf(w.graph.edges[b].lateral))
		# (A main beside a middle loop may lie further from the axis than it.)
		if real_mains.get(id,"")==branches[1]:branches.reverse()
		w.graph.add_switch(id,trunk,branches[0],branches[1],switch_clearance.get(id,195))
	for id in crossover_switches:
		var legs: Array=crossover_switches[id]
		w.graph.add_switch(id,legs[0],legs[1],legs[2],float(switch_clearance.get(id,195.0)))
	for node: String in yard_clearances:
		if w.graph.switches.has(node):w.graph.switches[node].clearance=float(yard_clearances[node])
		else:push_error("Yard turnout %s is not a switch" % node)
	for node: String in standing_clearances:
		if w.graph.switches.has(node):w.graph.switches[node].standing=float(standing_clearances[node])
	for road: String in w.depots:
		var entry: Dictionary=w.depots[road]
		if entry.get("shunt",false):continue
		var group: String=road.get_slice("_ROAD",0).trim_prefix(str(entry.station)+"_DEPOT_")
		if group in depot_exits.get(entry.station,[]):w.add_signal(road+"-X",road,-int(entry.direction),EXIT_SIGNAL_OFFSET)
	# Stabling fans that a rake ending on one platform road reaches by changing ends
	# there (`turn_depots`: road -> groups, sim/yard_turn.gd; Shoranur's platform 1 road:
	# a rake from Nilambur faces east on it, where it leads only to the Palakkad leg, and
	# stables in the west fan). Rakes on the station's other roads are not concerned.
	for st: Dictionary in w.stations:
		var turns: Dictionary=st.get("turn_depots",{})
		for number: String in turns:
			var roads:=[]
			for group in turns[number]:roads.append_array(w.depots.keys().filter(func(r):return str(r).begins_with("%s_DEPOT_%s_ROAD" % [st.code,str(group)])))
			if roads.is_empty():continue
			if not w.scenery.has("turn_yards"):w.scenery.turn_yards={}
			if not w.scenery.has("turn_from"):w.scenery.turn_from={}
			w.scenery.turn_yards[st.code]=w.scenery.turn_yards.get(st.code,[])+roads
			w.scenery.turn_from[st.code]=w.scenery.turn_from.get(st.code,[])+["%s_P%s" % [st.code,number]]
	data.depot_alignment=[]
	for eid: String in w.graph.edges:
		if "_DEPOT_" not in eid:continue
		var e: Dictionary=w.graph.edges[eid]
		var points:=[]
		for k in range(0,ceili(e.length),25):
			var p:=w.graph.position(eid,float(k));points.append([p.x,p.y,p.z])
		var end:=w.graph.position(eid,e.length);points.append([end.x,end.y,end.z])
		data.depot_alignment.append({points=points,s=e.chainage_start})
	# A shared depot access is running line: give it and the adjoining plain
	# line one limit, so a curve split between them never reads as a depot limit.
	for id: String in w.graph.edges.keys():
		if "_DEPOT_" not in id or not id.ends_with("_ACCESS"):continue
		var junction:=id.trim_suffix("_ACCESS")+"_J"
		if not w.graph.nodes.has(junction):continue
		for other: String in w.graph.nodes[junction].edges:
			if "_DEPOT_" in other:continue
			var limit: float=minf(w.graph.edges[id].speed_limit,w.graph.edges[other].speed_limit)
			w.graph.edges[id].speed_limit=limit;w.graph.edges[other].speed_limit=limit
	# Restrictions as data for planners and views: [{from, to, limit, lane?, work?}].
	w.scenery.curve_zones=curve_zones()
	w.scenery.works=WORKS
	if not timed_zones.is_empty():_timed_limits(w)
	# (`both`: with the second list for wide trains, the suburban EMUs, which come with that line)
	if close_tracks and mapped_loops:w.set_fouls(preload("res://sim/track_fouling.gd").both(w.graph) if chennai_line else preload("res://sim/track_fouling.gd").of(w.graph))
	w._update_automatic_blocks()
	return w

## Time-of-day speed zones (the Walayar ghat's elephant limits, docs/walayar-ghat.md):
## every edge of the zone's axis that overlaps it (station roads too, when the zone
## covers both lanes; else the zone's lane of plain line) goes in
## `w.timed_limits`, which RailWorld applies at the simulated clock time
## (RailWorld.apply_timed_limits). The edges are built at the least restrictive
## variant (`static_limit`, what the layout signature reads); `base_limit` is the
## limit without the zone.
func _timed_limits(w: RailWorld) -> void:
	var groups:={}
	for z: Dictionary in timed_zones:
		var key: String="%s@%d" % [z.id,_axis(z.from)]
		if not groups.has(key):groups[key]={id=z.id,from=z.from,to=z.to,lanes=[],variants=z.variants}
		groups[key].lanes.append(z.lane)
		groups[key].from=minf(groups[key].from,z.from);groups[key].to=maxf(groups[key].to,z.to)
	for key: String in groups:
		var g: Dictionary=groups[key]
		var every: bool="" in g.lanes or ("D" in g.lanes and "U" in g.lanes)
		var variants:=[]
		var loosest:=0.0
		for v: Dictionary in g.variants:
			var limit: float=float(v.get("passenger_kmh",v.get("limit",INF)))
			variants.append({variant=str(v.get("variant","")),from=_minutes(str(v.from_time)),to=_minutes(str(v.to_time)),
				limit=limit/3.6,goods=float(v.get("goods_kmh",limit))/3.6})
			loosest=maxf(loosest,limit)
		var edges:=[]
		var axis:=_axis(g.from)
		for id: String in w.graph.edges:
			var e: Dictionary=w.graph.edges[id]
			if not e.has("chainage_start") or _axis(e.chainage_start)!=axis or _axis(e.chainage_end)!=axis:continue
			if "_DEPOT_" in id:continue
			var lo: float=minf(e.chainage_start,e.chainage_end);var hi: float=maxf(e.chainage_start,e.chainage_end)
			if hi<=g.from+1.0 or lo>=g.to-1.0:continue
			if not every and str(plain_lanes.get(id,"")) not in g.lanes:continue
			if not e.has("base_limit"):e.base_limit=e.speed_limit
			e.speed_limit=minf(e.speed_limit,loosest/3.6)
			e.static_limit=e.speed_limit
			edges.append(id)
		w.timed_limits.append({id=g.id,variants=variants,edges=edges})

static func _minutes(text: String) -> float:
	var parts:=text.split(":")
	return float(parts[0])*60.0+(float(parts[1]) if parts.size()>1 else 0.0)

func _boundary(w: RailWorld, st: Dictionary, station_node: String, north: bool, lane: String) -> void:
	var outward:= -1 if north else 1
	var direction:=1 if lane=="D" else -1
	var offset: float=w.graph.nodes[station_node].lateral
	var chainage: float=w.graph.nodes[station_node].chainage
	var gate: String=st.code+"_BOUNDARY_"+lane
	var outer: String=st.code+"_NETWORK_"+lane
	_node(w,gate,chainage+outward*2000,offset)
	_node(w,outer,chainage+outward*3200,offset)
	var approach: String=st.code+"_END_"+lane
	var road: String=st.code+"_PORTAL_"+lane
	_edge(w,approach,gate if north else station_node,station_node if north else gate,80,direction)
	_edge(w,road,outer if north else gate,gate if north else outer,80,direction)
	var entering: bool=direction!=outward
	w.scenery.network_portals[road]={kind="entry" if entering else "exit",boundary="north" if north else "south",direction=direction,station=st.code}
	# Entry starts at rest on a separate full-rake reception. Both signals still
	# require the ordinary dispatcher/interlocking route before any movement.
	if entering:
		w.add_signal(road+"-E",road,direction,60)
		w.add_signal(approach+"-H",approach,direction,60)

func _ladder_span(a: float,b: float) -> float:
	var offset:=absf(b-a)
	return maxf(100.0,maxf(offset*13.0,sqrt(6.0*offset*250.0)))

func _station(w: RailWorld, st: Dictionary, index: int) -> void:
	var c: String = st.code
	var s: float = st.s
	if st.has("plan"):
		_plan_station(w,st,index);return
	if st.through_halt:
		# (`half_m`: half the length of a halt's road, for halts nearer to each other than a kilometre.)
		var half: float=float(st.get("halt_half",500.0))
		for p in range(1,st.roads+1):
			var lane: String="M" if st.roads==1 else st.operating_roads[p-1].lane
			var offset: float=st.operating_roads[p-1].offset
			_node(w,c+"_L"+lane,s-half,offset)
			_node(w,c+"_R"+lane,s+half,offset)
			var id: String="%s_P%d" % [c,st.operating_roads[p-1].road]
			_edge(w,id,c+"_L"+lane,c+"_R"+lane,_station_speed(index),0 if st.roads==1 else (1 if lane=="D" else -1))
			st.platform_tracks.append(id)
			st.track_z.append(offset)
			st.platform_details[id]=st.operating_roads[p-1]
			# (On a short one the platform runs to HALT_END of its ends, not to 200 m of them: berth_clearance.gd.)
			if st.has("halt_half"):w.graph.edges[id].platform_ends=[HALT_END,HALT_END]
			# `starters`: an automatic signal at the platform's end, where trains follow one another closely.
			if st.get("halt_starters",false):
				for direction in ([1,-1] if st.roads==1 else [1 if lane=="D" else -1]):
					var sid: String=c+("-S" if direction==1 else "-N")+str(int(st.operating_roads[p-1].road))+"A"
					w.add_signal(sid,id,direction,STARTER_MARGIN)
					w.automatic_signals.append(sid)
		return
	for end in ["L","R"]:
		var signum := -1 if end=="L" else 1
		var single: bool = adjacent[c][end]==1
		# An end laid as mapped (`throat`): its own nodes, tracks and crossovers; the
		# roads begin at the nodes it names (below).
		if str(st.get("throat",{}).get("end",""))==end:
			_mapped_throat(w,st,end);continue
		for lane in ["D","U"]:
			var at: Array=_lane_at(st,lane)
			_node(w,c+"_"+end+lane,float(at[0])+signum*_fan(st,end,lane),_fan_lateral(st,end,lane)-float(at[1]))
		if str(st.get("junction_throat",{}).get("end",""))==end:
			_junction_throat(w,st,end);continue
		if not single and end in st.get("crossover_ends",["L","R"]):_crossovers(w,st,end)
		elif not single and fan_junctions.has(c):_fan_joints(w,st,end,{})
		if single:
			_node(w,c+"_"+end+"M",s+signum*(_half(st,end)+float(st.get("lead",{}).get(end,200.0))),0)
			for lane in ["D","U"]:
				# `single_lanes`: the single line feeds only these lanes (D cabin: the
				# Kottayam leg joins the Up line, as the mapped one does).
				if st.has("single_lanes") and lane not in st.single_lanes:continue
				var a: String = c+"_"+end+"M" if end=="L" else c+"_"+end+lane
				var b: String = c+"_"+end+lane if end=="L" else c+"_"+end+"M"
				# The lead continuing straight from the single line (same lateral as
				# the line) is plain track at line speed; only the diverging one is a
				# turnout speed. A VB running through on the main must not slow.
				var straight: bool=absf(float(st.operating_roads[0 if lane=="D" else 1].offset))<.5
				var lead_speed: float=_line_speed(str(st.get("line","")),1) if straight else 60.0
				# `lead_profiles` (a two-sided single end, Shoranur's east end): the lead follows
				# a lateral profile ([[m from the station, lateral], ...] from the fan to the
				# single line's node), at its own speed (`lead_kmh`).
				var lead_id: String=c+"_"+end+"LEAD_"+lane
				var lead_profile: Array=st.get("lead_profiles",{}).get(end+lane,[])
				if lead_profile.is_empty():
					_edge(w,lead_id,a,b,lead_speed)
					continue
				var curve:=_profile_curve(lead_profile.map(func(k):return [s+float(k[0]),float(k[1])]))
				_edge(w,lead_id,a,b,float(st.get("lead_kmh",{}).get(end+lane,lead_speed)),0,INF,_pair_s(w,a,b)+[curve])
				w.graph.edges[lead_id].profile=curve
	for lane in ["D","U"]:
		var roads: Array=st.operating_roads.filter(func(r):return r.lane==lane and not r.get("storage",false))
		var left: String=c+"_L"+lane
		var right: String=c+"_R"+lane
		var ladder_distance:=0.0
		var lane_at: Array=_lane_at(st,lane)
		var ls: float=lane_at[0];var ref: float=lane_at[1]
		var mapped_end: String=str(st.get("throat",{}).get("end",""))
		var real: bool=bool(st.get("real_turnouts",false))
		var main:=_lane_main(st,lane,ls,ref) if real else {}
		# What leaves this lane's fan node besides its own roads: the other lane's loop that
		# both mains lead into (`road_ends_L`/`_R` with `other_link`).
		var shared:={L=[],R=[]}
		if real:
			for r: Dictionary in st.operating_roads:
				for e: String in ["L","R"]:
					if r.lane!=lane and st.get("road_ends",{}).get(e,{}).get(str(int(r.road)),{}).get("other_lane","")==lane and not st.road_ends[e][str(int(r.road))].has("other_at"):shared[e].append(float(r.offset)-float(st.operating_roads[0 if lane=="D" else 1].offset))
		for j in roads.size():
			var road: Dictionary=roads[j]
			var id: String="%s_P%d" % [c,road.road]
			var far: String=right
			# A tandem turnout at the lane's last ladder node (`tandem`, docs/yards.md):
			# the last road ends on a second turnout a few metres in, from which a yard's
			# lead runs between the last two roads (Ernakulam Jn's pit lines).
			var tandem: Dictionary=st.get("tandem",{})
			if not tandem.is_empty() and str(tandem.lane)==lane and j==roads.size()-1 and j>0:
				far=str(tandem.node)
				_node(w,far,float(w.graph.nodes[right].chainage)-float(tandem.stub),float(tandem.lateral)-ref)
				_edge(w,str(tandem.edge),far,right,25)
				# A turnout's stub to the survey of sudden turns (tools/track_kinks.gd).
				w.graph.edges[str(tandem.edge)].kink_class="turnout"
			# A road that ends on a turnout of its own (`road_ends_L`/`_R`: road -> {node,
			# s (m from the station), link?}; Shoranur's platform 1 road, docs/shoranur-junction.md):
			# the road ends at `node`, at its own lateral, and runs on from there as the
			# track a junction or link lays (`anchor: "road"` with `node`); `link` is the
			# turnout road from the lane's ladder node to it. Without a link the road
			# does not join the ladder at that end. `clearance`: the turnout's fouling distance
			# (its roads part beyond the node, not along the road); `signal`: the starter's
			# distance from that end (210 m at a ladder node, inside its 195 m fouling limit);
			# `platform`: how far in from that end the platform begins (200 m at a ladder node).
			var near: String=left
			var starter:={L=210.0,R=210.0}
			# Real turnouts (_turnout): the road's own way to its lateral, and how far from this
			# ladder node the two tracks that leave it are clear of each other.
			# (The way across is measured from the lane's main, which may itself run to one
			# side here: `fan_lateral`.)
			if real:
				for e: String in ["L","R"]:
					var node: String=left if e=="L" else right
					var across: float=float(w.graph.nodes[node].lateral)-float(_main_at(main,float(w.graph.nodes[node].chainage))[0])
					var leaving:=[]
					var first: int=mini(j,maxi(0,roads.size()-2))
					for r: Dictionary in roads.slice(first,first+2):leaving.append(float(r.offset)-ref-main.offset)
					if j==0:leaving.append_array(shared[e])
					var clear:=0.0
					for d: float in leaving:clear=maxf(clear,float(_turnout(d-across).clear))
					if leaving.size()>1:yard_clearances[node]=maxf(clear,float(yard_clearances.get(node,0.0)))
					starter[e]=clear+STARTER_MARGIN
			var platform_ends:={}
			for e in ["L","R"]:
				var own: Dictionary=st.get("road_ends",{}).get(e,{}).get(str(int(road.road)),{})
				if own.is_empty():continue
				var node: String=str(own.node)
				_node(w,node,ls+float(own.s),float(road.offset)-ref)
				if real:
					# A loop that both mains lead into (`other_link`; the middle loops of the
					# Shoranur - Kozhikode line): one turnout road from each, together at `node`.
					for key: String in ["link","other_link"]:
						if not own.has(key):continue
						var from: String=(left if e=="L" else right) if key=="link" else _other_point(st,e,own)
						# From its point over the turnout, then level to the loop, whatever the main does.
						var along:={offset=float(w.graph.nodes[from].lateral),ends=[]}
						if key=="other_link" and own.has("other_at"):yard_clearances[from]=float(_turnout(float(road.offset)-ref-along.offset).clear)
						if e=="L":_real_edge(w,str(own[key]),from,node,35,along)
						else:_real_edge(w,str(own[key]),node,from,35,along)
				elif own.has("link"):
					if e=="L":_edge(w,str(own.link),left,node,25)
					else:_edge(w,str(own.link),node,right,25)
				if own.has("clearance"):yard_clearances[node]=float(own.clearance)
				# Two leads from one end of a loop: its points are held until the one is clear of the
				# other. A train standing on the loop keeps only the short distance from them: nothing
				# runs over them without running over the loop.
				if real and own.has("link") and own.has("other_link"):
					standing_clearances[node]=float(own.get("clearance",12.0))
					yard_clearances[node]=maxf(standing_clearances[node],_apart_from(w,node,str(own.link),str(own.other_link)))
				starter[e]=float(own.get("signal",210.0))
				platform_ends[e]=float(own.get("platform",200.0))
				if e=="L":near=node
				else:far=node
			# (`signals`: a road's own, where another way crosses it farther in; the line into Chennai)
			starter.merge(road.get("signals",{}),true)
			# (A mapped throat at one end begins the road at its own node, _throat_road.)
			if mapped_end.is_empty() and real:_real_road(w,id,near,far,_station_speed(index) if road.road<=2 else 35,float(road.offset)-ref,_beyond_own_ends(main,near!=left,far!=right,ls),road,ls,float(st.get("station_heart",0.0)))
			elif mapped_end.is_empty():_edge(w,id,near,far,_station_speed(index) if road.road<=2 else 35,0,float(road.offset)-ref)
			else:_throat_road(w,st,id,road,near if mapped_end=="R" else far,ls-_half(st,"L")+ladder_distance if mapped_end=="L" else ls+_half(st,"R")-ladder_distance,_station_speed(index) if road.road<=2 else 35,float(road.offset)-ref)
			if not platform_ends.is_empty() and not real:
				w.graph.edges[id].platform_ends=[float(platform_ends.get("L",200.0)),float(platform_ends.get("R",200.0))]
				# (sim/depot_workings.gd terminal_road_compatible: it leads on either way.)
				st.own_roads=st.get("own_roads",[])+[id]
			if real and j==0:real_mains[left]=id;real_mains[right]=id
			st.platform_tracks.append(id)
			st.track_z.append(road.offset)
			st.platform_details[id]=road
			# Keep a train waiting at its starter inside the 195 m fouling limit.
			w.add_signal(c+"-S"+str(int(road.road)),id,1,starter.R)
			w.add_signal(c+"-N"+str(int(road.road)),id,-1,starter.L)
			if j<roads.size()-2:
				var next_left: String=c+"_L"+lane+str(j)
				var next_right: String=c+"_R"+lane+str(j)
				var spans: Array=st.get("ladder_spans",{}).get(lane,[])
				ladder_distance+=float(spans[j]) if j<spans.size() else _ladder_span(road.offset,roads[j+1].offset)
				if mapped_end!="L":
					_node(w,next_left,ls-_fan(st,"L",lane)+ladder_distance,_beside(main,ls-_fan(st,"L",lane)+ladder_distance,float(roads[j+1].offset)-ref))
					if real:_real_edge(w,c+"_LADDER_L"+lane+str(j),left,next_left,35,main)
					else:_edge(w,c+"_LADDER_L"+lane+str(j),left,next_left,25)
				if mapped_end!="R":
					_node(w,next_right,ls+_fan(st,"R",lane)-ladder_distance,_beside(main,ls+_fan(st,"R",lane)-ladder_distance,float(roads[j+1].offset)-ref))
					if real:_real_edge(w,c+"_LADDER_R"+lane+str(j),next_right,right,35,main)
					else:_edge(w,c+"_LADDER_R"+lane+str(j),next_right,right,25)
				left=next_left;right=next_right
	for road in st.operating_roads:
		if not road.get("storage",false):continue
		var id: String="%s_P%d" % [c,road.road]
		# `storage_span`: where the mapped road lies ([from, to] from the station point).
		var span: Array=road.get("storage_span",[-350.0,350.0])
		_node(w,id+"_STORAGE_A",s+float(span[0]),road.offset)
		_node(w,id+"_STORAGE_B",s+float(span[1]),road.offset)
		_edge(w,id,id+"_STORAGE_A",id+"_STORAGE_B",15)
		st.platform_tracks.append(id);st.track_z.append(road.offset);st.platform_details[id]=road
	st.platform_tracks.sort_custom(func(a,b):return int(a.split("_P")[1])<int(b.split("_P")[1]))

## A station on its mapped track (`plan` in its override's `switch_fields`,
## docs/kayamkulam-junction.md; tools/maps/kayamkulam_junction.py writes one). No
## fans, ladders or standard crossovers: the plan is the station's whole track.
## - `tracks`: [{id, knots: [[s, lateral, node?], ...], speeds?: {node: km/h},
##   turnout?: [node], line_end?: {node: [line id, "D"|"U"]}}], s on the station's
##   line (line-local chainage), rising. A track is one curve through its knots
##   (_profile_curve, as a junction throat's lane): flat at an end where the line
##   runs on, free where another line's track continues it (`line_end`: the node
##   stands on that line's axis at its end, at the lateral of that lane there, and
##   is the end of that line's section; a junction `kind: "plan"` names the two).
##   Named knots are nodes (`<code>_<node>`); a node named by two tracks is where
##   one ends on the other. Pieces between nodes are edges `<code>_T<id>_<n>` at
##   line speed, or `speeds[node]` for the piece that begins at `node`; `turnout`
##   pieces are turnout roads to the survey of sudden turns.
## - `roads`: {road number: {track, a, b, platform: [s, s], signals: [m, m]}}: the
##   piece from node a to node b is platform road `<code>_P<n>` (details from the
##   station's `roads`), its starters `signals` metres in from a and from b, its
##   platform where it is mapped (`platform_span` on the edge, metres along it;
##   sim/berth_clearance.gd reads it instead of the middle of the road).
## - `crossovers`: [{id, a, b, kmh?}]: diagonals `<code>_XOVER_<id>` between nodes.
## - `clearance`: {node: m}: how far from each switch a train is clear of the
##   diverging track (default 195, the reconstructed stations' fouling distance).
## - `outer`: {LD, LU, RD, RU}: the nodes the station's own sections run on from.
var real_mains := {} # fan node of a station with real turnouts -> its running main
var plan_switches := {} # node -> the edge that diverges there (a crossover, or the last piece of a track that ends on another)
var switch_clearance := {} # node -> its clearance, where a plan gives one
func _plan_station(w: RailWorld, st: Dictionary, index: int) -> void:
	var c: String=st.code
	var plan: Dictionary=st.plan.duplicate(false)
	# A track that ends on a line not built (`line_end`) ends there in a buffer stop instead
	# (Dindigul's north end without line B: its own road runs on into the station).
	var kept_tracks:=[]
	for track: Dictionary in plan.tracks:
		var line_end: Dictionary=track.get("line_end",{})
		var off:=line_end.keys().filter(func(n):return not lines_by_id.has(str(line_end[n][0])) and str(line_end[n][0])!=str(branch.get("id","")))
		if off.is_empty():kept_tracks.append(track);continue
		var copy:=track.duplicate(false)
		var kept:={}
		for n in line_end:
			if n not in off:kept[n]=line_end[n]
		if kept.is_empty():copy.erase("line_end")
		else:copy.line_end=kept
		kept_tracks.append(copy)
	plan.tracks=kept_tracks
	var line_speed: float=_station_speed(index)
	var curves:={}
	var foreign:={}
	var named:={} # node name -> how many tracks name it
	for track: Dictionary in plan.tracks:
		for k: Array in track.knots:
			if k.size()>2:named[str(k[2])]=int(named.get(str(k[2]),0))+1
	# Every node first: a node two tracks name keeps the slope of the track that runs
	# on through it, so that the one ending there arrives along it.
	for track: Dictionary in plan.tracks:
		var knots: Array=track.knots
		var line_end: Dictionary=track.get("line_end",{})
		var shape:=[]
		for k: Array in knots:shape.append([float(k[0]),float(k[1])])
		var first: String=str(knots[0][2]) if knots[0].size()>2 else ""
		var last: String=str(knots[-1][2]) if knots[-1].size()>2 else ""
		# (`eased`, tools/maps/extension_junctions.py: the knots already arrive along the
		# track a piece ends on, so the curve runs free there instead of flat.)
		var eased: bool=track.get("eased",false)
		var curve:=_profile_curve(shape,line_end.has(first) or (eased and int(named.get(first,0))>1),line_end.has(last) or (eased and int(named.get(last,0))>1))
		curves[track.id]=curve
		for k in knots.size():
			if knots[k].size()<3:continue
			var name: String=str(knots[k][2])
			var node: String=c+"_"+name
			var inner: bool=k>0 and k<knots.size()-1
			if line_end.has(name):
				# The end of another line's track: on that line's axis, where its section ends.
				var other: String=str(line_end[name][0]);var lane: String=str(line_end[name][1])
				var extent: Dictionary=branch if other==str(branch.get("id","")) else lines_by_id[other]
				var at: float=float(extent.base)
				var lateral:=0.0
				for section: Dictionary in data.sections:
					if str(section.get("line",""))!=other or (section.a!=c and section.b!=c):continue
					if section.b==c:at+=float(extent.length)
					lateral=float(section.get("down_offset",0.0)) if lane=="D" else float(section.get("up_offset",section.parallel_offset))
				_node(w,node,at,lateral)
				w.graph.nodes[node].alias={s=float(knots[k][0]),lateral=float(knots[k][1])}
				foreign[node]=true
				continue
			if not w.graph.nodes.has(node):_node(w,node,float(knots[k][0]),float(knots[k][1]))
			elif absf(w.graph.nodes[node].chainage-float(knots[k][0]))>.01 or absf(w.graph.nodes[node].lateral-float(knots[k][1]))>.01:
				push_error("Plan %s: node %s stands in two places" % [c,name])
			if (inner or not w.graph.nodes[node].has("slope")) and absf(float(curve[k][2]))>1e-6:w.graph.nodes[node].slope=float(curve[k][2])
			elif inner:w.graph.nodes[node].erase("slope")
	var road_of:={}
	for number: String in plan.roads:
		var r: Dictionary=plan.roads[number]
		road_of["%s|%s|%s" % [r.track,r.a,r.b]]=number
	var detail_of:={}
	for road: Dictionary in st.operating_roads:detail_of[str(int(road.road))]=road
	for track: Dictionary in plan.tracks:
		var knots: Array=track.knots
		var curve: Array=curves[track.id]
		var previous:="";var piece:=0
		for k in knots.size():
			if knots[k].size()<3:continue
			var name: String=str(knots[k][2])
			if not previous.is_empty():
				var from: String=c+"_"+previous;var to: String=c+"_"+name
				var key:="%s|%s|%s" % [track.id,previous,name]
				var id: String="%s_P%d" % [c,int(road_of[key])] if road_of.has(key) else "%s_T%s_%d" % [c,track.id,piece]
				var speed: float=float(track.get("speeds",{}).get(previous,line_speed))
				_edge(w,id,from,to,speed,0,INF,_pair_s(w,from,to)+[curve])
				if previous in track.get("turnout",[]):w.graph.edges[id].kink_class="turnout"
				# A track that ends on another: its last piece is that node's diverging road.
				if k==knots.size()-1 and int(named[name])>1:plan_switches[to]=id
				if piece==0 and int(named[previous])>1:plan_switches[from]=id
				if road_of.has(key):
					var r: Dictionary=plan.roads[road_of[key]]
					var e: Dictionary=w.graph.edges[id]
					var per_metre: float=e.length/(e.chainage_end-e.chainage_start)
					e.platform_span=[(float(r.platform[0])-e.chainage_start)*per_metre,(float(r.platform[1])-e.chainage_start)*per_metre]
					w.add_signal(c+"-S"+str(int(road_of[key])),id,1,float(r.signals[1]))
					w.add_signal(c+"-N"+str(int(road_of[key])),id,-1,float(r.signals[0]))
					var detail: Dictionary=detail_of[road_of[key]]
					st.platform_tracks.append(id);st.track_z.append(detail.offset);st.platform_details[id]=detail
				piece+=1
			previous=name
	for x: Dictionary in plan.get("crossovers",[]):
		var id: String=c+"_XOVER_"+str(x.id)
		_edge_between(w,id,c+"_"+str(x.a),c+"_"+str(x.b),float(x.get("kmh",plan.get("crossover_kmh",30.0))))
		plan_switches[c+"_"+str(x.a)]=id;plan_switches[c+"_"+str(x.b)]=id
	for name: String in plan.get("clearance",{}):switch_clearance[c+"_"+name]=float(plan.clearance[name])
	# (points a train stands before: nothing runs over them without running over its road)
	for name: String in plan.get("standing",{}):standing_clearances[c+"_"+name]=float(plan.standing[name])
	st.outer={}
	for key: String in plan.outer:st.outer[key]=c+"_"+str(plan.outer[key])
	st.platform_tracks.sort_custom(func(a,b):return int(a.split("_P")[1])<int(b.split("_P")[1]))
	var order:={}
	for id: String in st.platform_tracks:order[id]=st.platform_details[id].offset
	st.track_z=st.platform_tracks.map(func(id):return order[id])

## After every edge exists: a plan's switches. The diverging road is the reverse
## leg; of the track through the node, the piece on the side the diverging road
## runs off to is the normal leg, the other the trunk.
func _register_plans(w: RailWorld) -> void:
	for node: String in plan_switches:
		var edges: Array=w.graph.nodes[node].edges
		if edges.size()!=3:
			push_error("Plan switch %s has %d tracks" % [node,edges.size()]);continue
		var reverse: String=plan_switches[node]
		var e: Dictionary=w.graph.edges[reverse]
		var far: String=e.b if e.a==node else e.a
		var toward: float=signf(_along(w,far,node)-w.graph.nodes[node].chainage)
		var normal:="";var trunk:=""
		for eid: String in edges:
			if eid==reverse:continue
			var other: Dictionary=w.graph.edges[eid]
			var neighbour: String=other.b if other.a==node else other.a
			if signf(_along(w,neighbour,node)-w.graph.nodes[node].chainage)==toward:normal=eid
			else:trunk=eid
		if normal.is_empty() or trunk.is_empty():
			push_error("Plan switch %s: its track does not run through it" % node);continue
		crossover_switches[node]=[trunk,normal,reverse]
## A station end laid as mapped (`throat` in the station's override, docs/
## ernakulam-junction.md; made by tools/maps/ernakulam_chord.py): in place of the
## fan, the ladder and the two reconstructed crossovers. `nodes`: name -> [s,
## lateral, slope] (slope: metres of lateral per metre of chainage of the track
## through the node; what joins there leaves along it, _block_law); `edges`: {id,
## a, b, kmh, class?} (`class`: the edge's class for tools/track_kinks.gd); `roads`:
## road number -> the node its road begins at; `outer`: lane -> the node the line
## beyond arrives at; `fan_leads`: leads of lines that join inside the throat
## (their junction's joint is a node of the throat, `anchor: "fan"`); `switches`:
## node -> [trunk, normal, reverse], registered when every edge exists.
func _mapped_throat(w: RailWorld, st: Dictionary, end: String) -> void:
	var spec: Dictionary=st.throat
	for name: String in spec.nodes:
		var n: Array=spec.nodes[name]
		_node(w,name,float(n[0]),float(n[1]))
		if n.size()>2 and absf(float(n[2]))>1e-6:w.graph.nodes[name].slope=float(n[2])
	for e: Dictionary in spec.edges:
		_edge_between(w,str(e.id),str(e.a),str(e.b),float(e.kmh))
		if e.has("class"):w.graph.edges[str(e.id)].kink_class=str(e["class"])
		# Laid at an angle to the axis (a ladder, the yard line): for views that draw
		# tracks spread sideways from the axis (the dispatcher's map).
		if w.graph.nodes[str(e.a)].has("slope") or w.graph.nodes[str(e.b)].has("slope"):w.graph.edges[str(e.id)].oblique=true
	if not st.has("outer"):st.outer={}
	for lane: String in spec.outer:st.outer[end+lane]=str(spec.outer[lane])
	for lead in spec.get("fan_leads",[]):st.fan_leads=st.get("fan_leads",[])+[str(lead)]
	mapped_throats.append(spec)

## A platform road of a station with a mapped throat. It begins at the node the
## throat names for it and leaves along the track through that node; it reaches its
## own lateral over 195 m, as every road does, or sooner where the track through the
## node is already running across towards it faster than that (the road would swing
## past its lateral and back: over 2.7 times its distance to go, divided by the
## slope, which leaves it a curve of one sense). `nominal`: where the builder's own
## fan or ladder would have begun it. Platforms, benches and berths are centred on a
## road's middle (berth_clearance.platform_span and the views), so a road that
## begins later than that ends as much earlier at a plain joint (`<id>_J`), and a
## stub (`<code>_ROAD<n>_<end>`) runs on to the far node: its middle, and so its
## platform, stay where the station is.
func _throat_road(w: RailWorld, st: Dictionary, id: String, road: Dictionary, far: String, nominal: float, speed: float, offset: float) -> void:
	var spec: Dictionary=st.throat
	var at_l: bool=str(spec.end)=="L"
	var near: String=str(spec.roads[str(int(road.road))])
	var n: Dictionary=w.graph.nodes[near];var f: Dictionary=w.graph.nodes[far]
	var lo: Dictionary=n if at_l else f;var hi: Dictionary=f if at_l else n
	var to_go: float=offset-float(n.lateral)
	var across: float=float(n.get("slope",0.0))*(1.0 if at_l else -1.0)
	var reach:=195.0
	if across*to_go>0.0 and absf(across)*reach>2.7*absf(to_go):reach=maxf(40.0,2.7*absf(to_go)/absf(across))
	var profile:=[[float(lo.chainage),float(lo.lateral),float(lo.get("slope",0.0))],[float(lo.chainage)+(reach if at_l else 195.0),offset,0.0],
		[float(hi.chainage)-(195.0 if at_l else reach),offset,0.0],[float(hi.chainage),float(hi.lateral),float(hi.get("slope",0.0))]]
	var parent:=[float(lo.chainage),float(hi.chainage),float(lo.lateral),float(hi.lateral),profile]
	var inset: float=(float(n.chainage)-nominal)*(1.0 if at_l else -1.0)
	var a: String=near if at_l else far;var b: String=far if at_l else near
	if inset>1.0:
		var joint: String=id+"_J"
		var s: float=float(f.chainage)-inset if at_l else float(f.chainage)+inset
		_node(w,joint,s,_profile_at(profile,s))
		var slope: float=(_profile_at(profile,s+.01)-_profile_at(profile,s-.01))/.02
		if absf(slope)>1e-6:w.graph.nodes[joint].slope=slope
		var stub: String="%s_ROAD%d_%s" % [st.code,int(road.road),"R" if at_l else "L"]
		_edge(w,stub,joint if at_l else far,far if at_l else joint,speed,0,INF,parent)
		if at_l:b=joint
		else:a=joint
	_edge(w,id,a,b,speed,0,INF,parent)
	w.graph.edges[id].lateral=offset

## The way of a lane's main through a station with real turnouts: at its `offset`, but
## towards an end where the mapped main runs to one side (`fan_lateral`) it comes over from
## there within `ease` metres of the fan (Aluva's Up main lies 18.4 m out beside its island
## and 5 m from the Down main at its south points).
func _lane_main(st: Dictionary, lane: String, ls: float, ref: float) -> Dictionary:
	var offset: float=float(st.operating_roads[0 if lane=="D" else 1].offset)-ref
	var main:={offset=offset,ends=[]}
	for end: String in ["L","R"]:
		var across: float=_fan_lateral(st,end,lane)-ref-offset
		if absf(across)<.01:continue
		var signum:=-1.0 if end=="L" else 1.0
		var ease: float=float(st.get("ease",{}).get(lane,{}).get(end,_turnout(across).ramp))
		main.ends.append([ls+signum*_fan(st,end,lane),-signum/ease,across,ease])
	return main

## The same for a road with an end of its own there: it lies straight, whatever the main does.
static func _beyond_own_ends(main: Dictionary, left: bool, right: bool, ls: float) -> Dictionary:
	return {offset=main.offset,ends=main.ends.filter(func(e):return not (left if float(e[0])<ls else right))}

func _fan_lateral(st: Dictionary, end: String, lane: String) -> float:
	return float(st.get("fan_lateral",{}).get(lane,{}).get(end,st.operating_roads[0 if lane=="D" else 1].offset))

## [lateral, slope] of a lane's main at a chainage.
static func _main_at(main: Dictionary, s: float) -> Array:
	var lateral: float=main.offset;var slope:=0.0
	for end: Array in main.ends:
		var t: float=clampf((s-end[0])*end[1],0.0,1.0)
		lateral+=end[2]*(1.0-t*t*(3.0-2.0*t))
		slope-=end[2]*6.0*t*(1.0-t)*end[1]
	return [lateral,slope]

## Where a road of the lane laid at `offset` lies at a chainage: as far from the main as ever.
static func _beside(main: Dictionary, s: float, offset: float) -> float:
	return offset if main.is_empty() else offset-main.offset+float(_main_at(main,s)[0])

## A track of a station with real turnouts, from node a to node b beside its lane's main:
## `shift` metres from it (without one, at the last node's distance the whole way from the
## first turnout), reached at each end over that turnout's own ramp. Returns the two ramps.
func _real_edge(w: RailWorld, id: String, a: String, b: String, speed: float, main: Dictionary, shift: float=INF) -> Vector2:
	var na: Dictionary=w.graph.nodes[a];var nb: Dictionary=w.graph.nodes[b]
	var sa: float=na.chainage;var sb: float=nb.chainage
	var da: float=float(na.lateral)-float(_main_at(main,sa)[0]);var db: float=float(nb.lateral)-float(_main_at(main,sb)[0])
	var ramps:=Vector2.ZERO
	if is_inf(shift):
		# A link or a ladder: one turnout, at its end on the main.
		var ramp: float=minf(float(_turnout(db-da).ramp),sb-sa)
		if absf(da)<=absf(db):ramps.x=ramp;shift=db
		else:ramps.y=ramp;shift=da
	else:
		var most: float=(sb-sa)*.5-1.0
		ramps=Vector2(minf(float(_turnout(shift-da).ramp),most),minf(float(_turnout(shift-db).ramp),most))
	var marks:=[sa,sb]
	if ramps.x>0.0:marks.append(sa+ramps.x)
	if ramps.y>0.0:marks.append(sb-ramps.y)
	for end: Array in main.ends:
		var from: float=end[0];var to: float=end[0]+signf(end[1])*end[3]
		for k in 17:marks.append(lerpf(from,to,k/16.0))
	marks.sort()
	var profile:=[]
	for s: float in marks:
		if s<sa or s>sb or (not profile.is_empty() and s-float(profile[-1][0])<.5 and s<sb):continue
		if s==sb and not profile.is_empty() and s-float(profile[-1][0])<.5 and profile.size()>1:profile.pop_back()
		var at:=_main_at(main,s);var d:=shift;var slope: float=at[1]
		if ramps.x>0.0 and s<sa+ramps.x:
			var t: float=(s-sa)/ramps.x
			d=lerpf(da,shift,t*t*(3.0-2.0*t));slope+=(shift-da)*6.0*t*(1.0-t)/ramps.x
		elif ramps.y>0.0 and s>sb-ramps.y:
			var t: float=(sb-s)/ramps.y
			d=lerpf(db,shift,t*t*(3.0-2.0*t));slope-=(shift-db)*6.0*t*(1.0-t)/ramps.y
		profile.append([s,float(at[0])+d,slope])
	_edge(w,id,a,b,speed,0,INF,[sa,sb,float(na.lateral),float(nb.lateral),profile])
	return ramps

## A platform road or loop between its ladder nodes over real turnouts (_turnout): it
## reaches its own lateral over the turnout's own ramp at each end, and carries the
## station's middle (`station_heart` in the file, metres from the station point) and its
## platform where the station file puts it (`platform_at`: [from, to] in metres from the
## station point), else between the ramps.
func _real_road(w: RailWorld, id: String, a: String, b: String, speed: float, offset: float, main: Dictionary, road: Dictionary, at: float, heart: float) -> void:
	var sa: float=w.graph.nodes[a].chainage;var sb: float=w.graph.nodes[b].chainage
	var ramps:=_real_edge(w,id,a,b,speed,main,offset-main.offset)
	var edge: Dictionary=w.graph.edges[id]
	edge.lateral=offset
	var scale: float=edge.length/(sb-sa)
	# Where the station's life is on this road (sim/berth_clearance.gd `heart`): its building
	# and the waiting people stand about the station point, not about the middle of a loop
	# that runs 250 m one way from it and 680 m the other.
	edge.station_heart=clampf((at+heart-sa)*scale,0.0,edge.length)
	if float(road.get("platform_width",0.0))<=0.0:return
	var span: Array=road.get("platform_at",[sa+ramps.x-at,sb-ramps.y-at])
	edge.platform_span=[maxf(0.0,(at+float(span[0])-sa)*scale),minf(edge.length,(at+float(span[1])-sa)*scale)]

## Where a lane's roads stand: [station point on their axis, offset reference];
## the station's own point and 0 except for a `lane_axis` (Walayar's Down roads).
func _lane_at(st: Dictionary, lane: String) -> Array:
	if not st.has("lane_axis") or not st.lane_axis.has(lane):return [st.s,0.0]
	return [st.lane_axis[lane].s,st.lane_axis[lane].ref]

## Outermost node of a station's running line at one end (crossovers sit
## between the platform fan and the line beyond).
func _outer(st: Dictionary, end: String, lane: String) -> String:
	return st.get("outer",{}).get(end+lane,st.code+"_"+end+lane)

## Two crossovers between the Down and Up running lines outside the platform
## fan at a double-line station end, so every platform road is reachable from
## both lines (as on Indian Railways) without any diamond crossing:
## - outer: the arriving line crosses over towards the station;
## - inner: a train leaving from the other side's road regains its own line.
## Arrivals at the L end run on D, at the R end on U.
func _crossovers(w: RailWorld, st: Dictionary, end: String) -> void:
	var c: String=st.code
	var signum:=-1.0 if end=="L" else 1.0
	var fan: float=st.s+signum*_half(st,end)
	var arrive:="D" if end=="L" else "U"
	var other:="U" if end=="L" else "D"
	var offsets:={D=_fan_lateral(st,end,"D"),U=_fan_lateral(st,end,"U")}
	var span:=_ladder_span(offsets.D,offsets.U)
	var at:={}
	# Distances outward from the fan: arrive lane at 25 and 45+2L, other at 25+L and 45+L.
	at[arrive]=[25.0,45.0+2.0*span];at[other]=[25.0+span,45.0+span]
	if not st.has("outer"):st.outer={}
	var joints:={}
	# A fan junction reached from both sides: the crossover to it and its stem come first.
	for lane in ["D","U"]:
		var spec: Dictionary=fan_junctions.get(c,{}).get(end+lane,{})
		if bool(spec.get("cross_from_other",false)):
			var shift:=CROSS_FROM_GAP+span+float(spec.stem)
			for l in ["D","U"]:at[l]=[float(at[l][0])+shift,float(at[l][1])+shift]
	if fan_junctions.has(c):joints=_fan_joints(w,st,end,{D=at.D[0],U=at.U[0]})
	# A loop of the other side that leaves this lane outside its own fan (`other_at`).
	for own: Dictionary in st.get("road_ends",{}).get(end,{}).values():
		if not own.has("other_at"):continue
		var lane: String=own.other_lane
		_node(w,_other_point(st,end,own),st.s+signum*float(own.other_at),offsets[lane])
		_edge_between(w,_other_point(st,end,own)+"_M",c+"_"+end+lane,_other_point(st,end,own),DOUBLE_LINE_SPEED)
		joints[lane]=_other_point(st,end,own)
		real_mains[joints[lane]]=joints[lane]+"_M"
	for lane in ["D","U"]:
		var previous: String=joints.get(lane,c+"_"+end+lane)
		for k in 2:
			var node: String="%s_X%s%s%d" % [c,end,lane,k]
			_node(w,node,fan+signum*at[lane][k],offsets[lane])
			_edge_between(w,"%s_X%s%s%d" % [c,end,lane,k],previous,node,DOUBLE_LINE_SPEED)
			previous=node
		st.outer[end+lane]=previous
	# Inner crossover: other lane (k=0 at 25+L) to arrive lane (k=0 at 25).
	# Outer crossover: arrive lane (k=1 at 45+2L) to other lane (k=1 at 45+L).
	var diagonals:=[["%s_X%s%s0" % [c,end,other],"%s_X%s%s0" % [c,end,arrive],"%s_XOVER_%s0" % [c,end]],
		["%s_X%s%s1" % [c,end,arrive],"%s_X%s%s1" % [c,end,other],"%s_XOVER_%s1" % [c,end]]]
	for k in diagonals.size():
		# `no_crossover` (["R1"]: end, then 0 the inner or 1 the outer): a crossover the
		# mapped station has not. Its two nodes stay as joints of the running lines.
		if end+str(k) in st.get("no_crossover",[]):continue
		var pair: Array=diagonals[k]
		_edge_between(w,pair[2],pair[0],pair[1],30)
		crossover_diagonals.append(pair)

## The point at which a loop leaves the other side's main: that side's fan, or outside it.
func _other_point(st: Dictionary, end: String, own: Dictionary) -> String:
	return st.code+"_"+end+str(own.other_lane)+("M" if own.has("other_at") else "")

const CROSS_FROM_GAP := 5.0
## Junction joints just outside a station's fan, before its crossovers (`anchor:
## "fan"`, Shoranur's Palakkad junction): the joint stands `stem` metres beyond the
## lane's fan node; the lane's crossover chain (if any) continues from it.
## `room`: per lane, the distance from the fan to the first crossover node.
## Returns lane -> joint.
func _fan_joints(w: RailWorld, st: Dictionary, end: String, room: Dictionary) -> Dictionary:
	var c: String=st.code
	var joints:={}
	var signum:=-1.0 if end=="L" else 1.0
	for lane in ["D","U"]:
		var spec: Dictionary=fan_junctions[c].get(end+lane,{})
		if spec.is_empty():continue
		var stem: float=float(spec.stem)
		if room.has(lane) and stem>float(room[lane])-10.0:push_error("Fan junction %s at %s: stem %.0f m reaches the crossovers" % [spec.tag,c,stem])
		var fan_node: String=c+"_"+end+lane
		var joint: String=c+"_"+str(spec.tag)+"J"
		# `cross_from_other`: the other side's roads reach the junction too (Nagercoil Jn's
		# Up side, line A on): a crossover from the other lane CROSS_FROM_GAP out of its fan
		# onto this lane, then the stem to the joint; the other lane's crossovers go on
		# from the crossover's node.
		if bool(spec.get("cross_from_other",false)):
			var other:="U" if lane=="D" else "D"
			var other_fan: String=c+"_"+end+other
			var span:=_ladder_span(float(st.operating_roads[0].offset),float(st.operating_roads[1].offset))
			var on_other: String=c+"_"+str(spec.tag)+"X"+other
			var on_lane: String=c+"_"+str(spec.tag)+"X"+lane
			_node(w,on_other,w.graph.nodes[other_fan].chainage+signum*CROSS_FROM_GAP,w.graph.nodes[other_fan].lateral)
			_edge_between(w,c+"_"+str(spec.tag)+"XLEAD_"+other,other_fan,on_other,DOUBLE_LINE_SPEED)
			_node(w,on_lane,w.graph.nodes[fan_node].chainage+signum*(CROSS_FROM_GAP+span),w.graph.nodes[fan_node].lateral)
			_edge_between(w,c+"_"+str(spec.tag)+"XLEAD_"+lane,fan_node,on_lane,DOUBLE_LINE_SPEED)
			_edge_between(w,c+"_"+str(spec.tag)+"XOVER",on_other,on_lane,30)
			crossover_diagonals.append([on_other,on_lane,c+"_"+str(spec.tag)+"XOVER"])
			joints[other]=on_other
			fan_node=on_lane
		_node(w,joint,w.graph.nodes[fan_node].chainage+signum*stem,w.graph.nodes[fan_node].lateral)
		_edge_between(w,c+"_"+str(spec.tag)+"STEM",fan_node,joint,DOUBLE_LINE_SPEED)
		joints[lane]=joint
		st.fan_leads=st.get("fan_leads",[])+[c+"_"+str(spec.tag)+"LEAD"]
		if not st.has("outer"):st.outer={}
		st.outer[end+lane]=joint
	return joints

## A plain-line junction at a cabin's end (`junction_throat`, docs/rest-of-map.md,
## "Plain-line junctions": Shoranur's B and A cabins). The host's single line (the
## leg) ends at `<code>_<end>M`, the junction point on the leg lane; each lane runs
## through its mapped knots ([s, lateral], from the junction outwards to the
## cabin's roads) to the fan; the mapped crossover joins the leg lane's knot at
## `near` to the other lane's knot at `far`. A line that runs on through the
## junction (`kind: "through"`, the chord) continues the leg lane from M and the
## other lane from `<code>_<end>O`, its first knot; without it the other lane
## starts at the crossover. Nothing else: no station crossovers at this end.
func _junction_throat(w: RailWorld, st: Dictionary, end: String) -> void:
	var c: String=st.code
	var spec: Dictionary=st.junction_throat
	var leg: String=str(spec.leg_lane)
	var through: bool=through_lines.has(c)
	var speed: float=_line_speed(str(st.get("line","")),2)
	var made:={}
	for lane in ["D","U"]:
		var knots: Array=spec.lanes[lane]
		var first:=0
		if lane!=leg and not through:
			while first<knots.size()-1 and absf(float(knots[first][0])-float(spec.crossover.far))>.01:first+=1
		# The lane is one curve through its knots to the fan (docs/track-kinks.md), flat
		# where the cabin's road or the single leg runs on; where only another line
		# continues it (the other lane's first knot) it ends as its knots lead it.
		var fan: Dictionary=w.graph.nodes[c+"_"+end+lane]
		var shape:=[]
		for k in range(first,knots.size()):shape.append([float(knots[k][0]),float(knots[k][1])])
		shape.append([float(fan.chainage),float(fan.lateral)])
		var rising: bool=shape[0][0]<shape[-1][0]
		if not rising:shape.reverse()
		var free: bool=lane!=leg
		var curve:=_profile_curve(shape,free and rising,free and not rising)
		var previous:=""
		for k in range(first,knots.size()+1):
			var node: String=c+"_"+end+lane
			if k<knots.size():
				node=(c+"_"+end+("M" if lane==leg else "O")) if k==0 else "%s_K%s%s%d" % [c,end,lane,k]
				_node(w,node,float(knots[k][0]),float(knots[k][1]))
				var knot: Array=curve[k-first] if rising else curve[curve.size()-1-(k-first)]
				if absf(float(knot[2]))>1e-6:w.graph.nodes[node].slope=float(knot[2])
				if absf(float(knots[k][0])-float(spec.crossover.near if lane==leg else spec.crossover.far))<.01:made[lane]=node
			if not previous.is_empty():
				var from: String=previous if rising else node;var to: String=node if rising else previous
				var pair:=_pair_s(w,from,to)
				_edge(w,"%s_T%s%s%d" % [c,end,lane,k-1],from,to,speed,0,INF,pair+[curve])
			previous=node
	var other: String="U" if leg=="D" else "D"
	var diagonal: String="%s_XOVER_%s0" % [c,end]
	_edge_between(w,diagonal,made[leg],made[other],30)
	throats.append({station=c,end=end,junction=c+"_"+end+"M",leg_piece="%s_T%s%s0" % [c,end,leg],crossover=[made[leg],made[other],diagonal]})

## After the sections: a throat's junction point (trunk the leg lane towards the
## cabin, normal the line running through, reverse the leg) and its crossover's
## ends that are forks (as _register_crossovers).
func _register_throats(w: RailWorld) -> void:
	for t: Dictionary in throats:
		var m: Dictionary=w.graph.nodes[t.junction]
		if m.edges.size()==3:
			var legs: Array=m.edges.filter(func(e):return e!=t.leg_piece)
			var reverse: String=legs[0] if w.single_line_sections.has(legs[0]) else legs[1]
			crossover_switches[t.junction]=[t.leg_piece,legs[1] if reverse==legs[0] else legs[0],reverse]
		var pair: Array=t.crossover
		for k in 2:
			var node: String=pair[k]
			if w.graph.nodes[node].edges.size()!=3:continue
			var toward_far: float=signf(w.graph.nodes[pair[1-k]].chainage-w.graph.nodes[node].chainage)
			var normal:="";var trunk:=""
			for eid: String in w.graph.nodes[node].edges:
				if eid==pair[2]:continue
				var e: Dictionary=w.graph.edges[eid]
				var neighbour: String=e.b if e.a==node else e.a
				if signf(w.graph.nodes[neighbour].chainage-w.graph.nodes[node].chainage)==toward_far:normal=eid
				else:trunk=eid
			crossover_switches[node]=[trunk,normal,pair[2]]

## A line that runs on through a cabin's junction throat (`kind: "through"`, the
## Shoranur chord at B and A cabins): its Down line continues the throat's leg lane
## from the junction point, its Up line the other lane from its first knot. Both
## nodes stand on the host line and are aliased onto this line's end.
func _through_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var c: String=str(spec.station);var e: String=str(spec.throat)
	var start: bool=str(spec.end)=="start"
	var at: float=float(line.base)+(0.0 if start else float(line.length))
	var m: String=c+"_"+e+"M";var o: String=c+"_"+e+"O"
	w.graph.nodes[m].alias={s=at,lateral=float(spec.leg_lateral)}
	w.graph.nodes[o].alias={s=at,lateral=float(spec.get("other_lateral_here",0.0))}
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={D=m,U=o}

## A line that runs on end-on from another's last station (`kind: "continues"`, Tamaraipadi's
## north end with the Chennai line): the station's two running lines go on, D as D and U as U,
## from its outermost points to `other_s` on the host's axis, where this line's axis starts on
## the same track. The host's terminus there (its portal) is not built (_merge_extras).
func _continue_line(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	if str(spec.throat)!="R" or str(spec.end)!="start":
		push_error("Line %s: only a start at a station's R end is built" % line.id);return
	var st: Dictionary=by_code[spec.station]
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends.start={}
	for lane in ["D","U"]:
		var outer: String=_outer(st,"R",lane)
		if float(w.graph.nodes[outer].chainage)>float(spec.other_s)-10.0:push_error("%s: its R end reaches past %.1f, where %s starts" % [st.code,spec.other_s,line.id])
		var node: String="%s_%s%s" % [st.code,spec.tag,lane]
		var lateral: float=w.graph.nodes[outer].lateral
		_node(w,node,float(line.base),lateral-float(spec.other_lateral))
		w.graph.nodes[node].alias={s=float(spec.other_s),lateral=lateral}
		_edge(w,"%s_%sRUN_%s" % [st.code,spec.tag,lane],outer,node,DOUBLE_LINE_SPEED,1 if lane=="D" else -1)
		ends.start[lane]=node

## After every edge exists: trunk is the straight leg on the side away from the
## diagonal, normal the straight leg towards it, reverse the diagonal.
func _register_crossovers(w: RailWorld) -> void:
	for pair in crossover_diagonals:
		for k in 2:
			var node: String=pair[k]
			var far: String=pair[1-k]
			var diagonal: String=pair[2]
			var toward_far: float=signf(w.graph.nodes[far].chainage-w.graph.nodes[node].chainage)
			var straight:=[]
			for eid in w.graph.nodes[node].edges:
				if eid!=diagonal:straight.append(eid)
			var normal: String="";var trunk: String=""
			for eid in straight:
				var e: Dictionary=w.graph.edges[eid]
				var neighbour: String=e.b if e.a==node else e.a
				if signf(_along(w,neighbour,node)-w.graph.nodes[node].chainage)==toward_far:normal=eid
				else:trunk=eid
			crossover_switches[node]=[trunk,normal,diagonal]

## A node's chainage on the axis of another node: where a split lane leaves or
## rejoins its line (an alias), the point on that line.
func _along(w: RailWorld, id: String, on: String) -> float:
	var n: Dictionary=w.graph.nodes[id]
	if n.has("alias") and _axis(n.chainage)!=_axis(w.graph.nodes[on].chainage):return float(n.alias.s)
	return n.chainage

## Single-lead junction with another line, just outside a station's crossovers:
## a short stem of the station's line (worked in both directions inside station
## limits), a lead to the junction point, and a turnout there onto the joining
## line's Down and Up tracks (or, for a `single` junction, the point is where the
## single line begins). Every platform reaches the line through the existing
## crossovers. Positions come from the line data; the line's alignment starts or
## ends exactly at the junction point. Node names carry the junction's tag (the
## Kottayam line's is K); a second junction on the same throat lane starts from the
## first one's joint, further out. `spec` is a line file's junction (the Kottayam
## line's two are put in that form by _build).
func _junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	if str(spec.get("kind",""))=="through":
		_through_junction(w,spec,line);return
	if str(spec.get("kind",""))=="continues":
		_continue_line(w,spec,line);return
	if bool(spec.get("plain",false)):
		_plain_junction(w,spec,line);return
	if str(spec.get("anchor",""))=="road":
		_road_junction(w,spec,line);return
	if str(spec.get("kind",""))=="plan":
		# The line's two tracks end at nodes of the station's plan (_plan_station made
		# them on this line's axis): no stem, lead or turnout of its own.
		var planned: Dictionary=line_ends.get(line.id,{})
		line_ends[line.id]=planned
		# (D and U for a double line; M for a single line ending at a plan's node.)
		var ends_at:={}
		for lane: String in spec.nodes:ends_at[lane]=str(spec.station)+"_"+str(spec.nodes[lane])
		planned["start" if str(spec.end)=="start" else "end"]=ends_at
		return
	var st: Dictionary=by_code[spec.station]
	var c: String=st.code
	var tag: String=str(spec.tag)
	var throat: String=str(spec.throat)
	var start: bool=str(spec.end)=="start"
	var key: String=throat+str(spec.lane)
	var anchor: String=_outer(st,throat,spec.lane)
	var outward:=-1.0 if throat=="L" else 1.0
	var joint: String=c+"_"+tag+"J"
	var fan: bool=str(spec.get("anchor",""))=="fan"
	# `anchor: "lead"`: the turnout stands in the lane's lead of a single end, `stem`
	# beyond the fan (Shoranur's Palakkad leg leaves the Down side's lead, so the Up
	# side reaches the other leg beside it); the piece from the fan is the stem.
	var on_lead: bool=str(spec.get("anchor",""))=="lead"
	if on_lead:
		var fan_node: String=c+"_"+throat+str(spec.lane)
		_cut_edge(w,c+"_"+throat+"LEAD_"+str(spec.lane),joint,float(w.graph.nodes[fan_node].chainage)+outward*float(spec.stem),c+"_"+tag+"STEM",throat=="L")
	elif not fan:
		# The turnout stands `stem` beyond the anchor, or as far back towards it as
		# the lead needs to reach the line at a turnout's radius (_toe_back).
		var stem: float=float(spec.stem)
		var from: Dictionary=w.graph.nodes[anchor]
		var line_s: float=float(line.base)+(0.0 if start else float(line.length))
		var to_point: float=float(spec.other_s)-(float(from.chainage)+outward*stem)
		stem-=_toe_back(absf(to_point),float(spec.other_lateral)-float(from.lateral),
			_slope_on(line_s,0.0,float(spec.other_s),float(spec.other_lateral))*signf(to_point),stem-TOE_STEM)
		_node(w,joint,from.chainage+outward*stem,from.lateral)
		_edge_between(w,c+"_"+tag+"STEM",anchor,joint,DOUBLE_LINE_SPEED)
		if not st.has("outer"):st.outer={}
		st.outer[key]=joint
	# The stabling fan on this side of the throat moves out beyond the point
	# where the second line has curved clear of it (R71). Dropping it instead
	# sent terminating trains across the throat and delayed departures. A junction
	# at the fan leaves the stabling beyond the crossovers as it was (the
	# station's override decides).
	if fan:pass
	# No stabling fan hangs off the single line beyond a junction in its lead.
	elif on_lead:st.no_depot=st.get("no_depot",[])+[throat+"M"]
	elif spec.has("depot_setback"):
		if not st.has("depot_setback"):st.depot_setback={}
		st.depot_setback[key]=float(spec.depot_setback)
	else:st.no_depot=st.get("no_depot",[])+[key]
	var at: float=float(line.base)+(0.0 if start else float(line.length))
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,at,0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	_edge_between_alias(w,c+"_"+tag+"LEAD",point_node,joint,float(spec.get("lead_kmh",60.0)))
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	junction_switches[joint]=[c+"_"+tag+"STEM",c+"_"+tag+"LEAD"]
	if bool(spec.get("single",false)):
		ends["start" if start else "end"]={M=point_node}
		return
	var inward: float=100.0 if start else -100.0
	_node(w,c+"_"+tag+"D",at+inward,float(spec.get("down_lateral",-LOOP_SPACING)))
	_node(w,c+"_"+tag+"U",at+inward,float(spec.get("up_lateral",0.0)))
	for lane in ["D","U"]:
		var far: String=c+"_"+tag+lane
		_edge(w,c+"_"+tag+"TURN_"+lane,point_node if start else far,far if start else point_node,60 if lane=="D" else 80,1 if lane=="D" else -1)
	ends["start" if start else "end"]={D=c+"_"+tag+"D",U=c+"_"+tag+"U"}
	crossover_switches[point_node]=[c+"_"+tag+"LEAD",c+"_"+tag+"TURN_U",c+"_"+tag+"TURN_D"]

## How far back a turnout is moved along its line so that its lead reaches the
## joining line as a turnout curve (docs/track-kinks.md, "Leads"). The lead runs
## `lead` metres from the turnout, where it leaves along its line, to the joining
## line's first point `lateral` to the side, where it must run on at `slope`
## (lateral per metre, in the direction of the lead). Mapped junction nodes are
## where the tracks part, not where the switch begins: a lead too short for its
## lateral and angle would have to swing out and back. The turnout goes back, by
## no more than `room`, until the lead's sharpest radius reaches TOE_RADIUS (a 1 in
## 8.5 turnout curves at 221 m), or as far as helps. 0 where the lead is already
## that easy, as every lead of the two-line railway is.
const TOE_RADIUS := 190.0
const TOE_STEM := 20.0
func _toe_back(lead: float, lateral: float, slope: float, room: float) -> float:
	if lateral*slope<=0.0 or room<=0.0:return 0.0
	var best:=0.0;var best_radius:=0.0
	var shift:=0.0
	while shift<=room:
		var length:=lead+shift
		var bend:=6.0*absf(lateral)/(length*length)
		var start:=absf(bend-2.0*absf(slope)/length)
		var end:=absf(-bend+4.0*absf(slope)/length)/pow(1.0+slope*slope,1.5)
		var radius:=1.0/maxf(maxf(start,end),1e-9)
		if radius>best_radius:
			best_radius=radius;best=shift
		if radius>=TOE_RADIUS:return shift
		shift+=.5
	return best

## Edge between a junction point (second line) and a coast node, in coast chainage.
func _edge_between_alias(w: RailWorld, id: String, point_node: String, coast_node: String, speed: float) -> void:
	if w.graph.nodes[point_node].alias.s<=w.graph.nodes[coast_node].chainage:_edge(w,id,point_node,coast_node,speed)
	else:_edge(w,id,coast_node,point_node,speed)

## Junctions on plain line (`plain: true`, C:\w\shared\builder-notes.md): host
## section key "a|b|line" -> {D: [[s, node]], U: [...], both: {D: [[from, to]], U: [...]}}.
var plain_marks := {}
## Turnout node of a plain junction -> {lead, out}: the lead is the reverse road,
## the host track on the side the line leaves towards (`out` along the host) the
## normal road, the other the trunk.
var plain_switches := {}

static func _section_key(section: Dictionary) -> String:
	return "%s|%s|%s" % [section.a,section.b,str(section.get("line",""))]

## A junction on plain line between two stations of the host line: the turnout
## (`turnout_s` on `lane`) and, if given, the real crossover between the host's
## lanes stand at their mapped places; the host section's lanes are cut there and
## built by _marked_lane. The joining line is single from the lead's far end
## (`other_s`, `other_lateral`, where its alignment starts or ends). `station`
## names the nodes and is the joining line's section end.
func _plain_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var st: Dictionary=by_code[spec.station]
	var c: String=st.code
	var tag: String=str(spec.tag)
	var host: String=str(spec.get("host",st.get("line","")))
	# A single line leaving at a halt is received there (dispatch_planner._exit_station).
	if st.through_halt:st.plain_junction=true
	var base: float=float(spec.get("host_base",0.0))
	var turnout: float=base+float(spec.turnout_s)
	var section:={}
	for candidate: Dictionary in data.sections:
		if str(candidate.get("line",""))!=host or int(candidate.tracks)!=2:continue
		if float(by_code[candidate.a].s)<turnout and float(by_code[candidate.b].s)>turnout:section=candidate
	if section.is_empty():
		push_error("Plain junction %s at %.1f is not on a double section of its line" % [tag,turnout]);return
	if not bool(spec.get("single",false)):push_error("Plain junction %s: only single leads are built" % tag)
	var key:=_section_key(section)
	if not plain_marks.has(key):plain_marks[key]={D=[],U=[],both={D=[],U=[]}}
	var marks: Dictionary=plain_marks[key]
	var lateral:={D=float(section.get("down_offset",0.0)),U=float(section.get("up_offset",section.parallel_offset))}
	var joint: String=c+"_"+tag+"J"
	_node(w,joint,turnout,lateral[str(spec.lane)])
	marks[str(spec.lane)].append([turnout,joint])
	if spec.has("crossover"):
		var x: Dictionary=spec.crossover
		var a: String=c+"_"+tag+"X0";var b: String=c+"_"+tag+"X1"
		_node(w,a,base+float(x.s),lateral[str(x.lane)])
		_node(w,b,base+float(x.to_s),lateral[str(x.to_lane)])
		marks[str(x.lane)].append([base+float(x.s),a]);marks[str(x.to_lane)].append([base+float(x.to_s),b])
		var diagonal: String=c+"_"+tag+"XOVER"
		_edge_between(w,diagonal,a,b,30)
		crossover_diagonals.append([a,b,diagonal])
	for piece: Dictionary in spec.get("both_ways",[]):
		marks.both[str(piece.lane)].append([base+float(piece.from),base+float(piece.to)])
	var start: bool=str(spec.end)=="start"
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,float(line.base)+(0.0 if start else float(line.length)),0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	_edge_between_alias(w,c+"_"+tag+"LEAD",point_node,joint,float(spec.get("lead_kmh",60.0)))
	plain_switches[joint]={lead=c+"_"+tag+"LEAD",out=-1.0 if str(spec.throat)=="L" else 1.0}
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={M=point_node,plain=true}

## A line's track that runs straight into a station's fan node (`anchor: "road"`:
## D cabin takes the Ernakulam chord's two tracks so): a lead from the line's end
## (`other_s`, `other_lateral` on the station's line, `stem` short of the fan) to
## the fan node of `throat` + `lane`, which becomes a turnout.
func _road_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var c: String=by_code[spec.station].code
	var tag: String=str(spec.tag)
	var start: bool=str(spec.end)=="start"
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,float(line.base)+(0.0 if start else float(line.length)),0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	var lead: String=c+"_"+tag+"LEAD"
	# `node`: the lead ends on that node instead (a platform road's own end, `road_ends`):
	# the road is the trunk, the lead the normal road and the ladder's link the reverse.
	var fan_node: String=str(spec.get("node",c+"_"+str(spec.throat)+str(spec.lane)))
	if spec.has("node"):road_switches[fan_node]={lead=lead,station=c}
	if spec.has("profile"):
		# The lead follows the mapped track's lateral ([s, lateral], host-local s; D cabin's).
		var host_base: float=float(spec.get("host_base",0.0))
		var profile: Array=spec.profile.map(func(k):return [float(k[0])+host_base,float(k[1])])
		var pair:=_pair_s(w,point_node,fan_node)
		# A curve through the mapped laterals: flat where it runs into the cabin's road.
		profile=_profile_curve(profile,pair[0]<=pair[1],pair[0]>pair[1],true)
		if pair[0]<=pair[1]:_edge(w,lead,point_node,fan_node,float(spec.get("lead_kmh",60.0)),0,INF,pair+[profile])
		else:_edge(w,lead,fan_node,point_node,float(spec.get("lead_kmh",60.0)),0,INF,[pair[1],pair[0],pair[3],pair[2],profile])
		w.graph.edges[lead].profile=profile
	else:_edge_between_alias(w,lead,point_node,fan_node,float(spec.get("lead_kmh",60.0)))
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={M=point_node}

## Turnout at a platform road's own end (_road_junction with `node`) -> {lead, station}.
var road_switches := {}

## The lanes of a host section cut at plain junctions' nodes, in chainage order.
func _lane_marks(section: Dictionary, lane: String) -> Array:
	if plain_marks.is_empty():return []
	var marks: Array=plain_marks.get(_section_key(section),{}).get(lane,[]).duplicate()
	marks.sort_custom(func(p,q):return float(p[0])<float(q[0]))
	return marks

## A lane of a double section cut at plain-junction nodes. Each run between two
## cuts is blocked as a lane is (about 1 km blocks); the block leading into a
## junction node carries a controlled signal (-H); runs between two junction
## nodes have none, and `both_ways` runs are worked both ways; a short run out of
## a junction into the section's end station carries no signal (the junction's
## route runs on). The rest as _section.
func _marked_lane(w: RailWorld, section: Dictionary, lane: String, start: String, end: String, marks: Array, speed: float) -> void:
	var a: Dictionary=by_code[section.a];var b: Dictionary=by_code[section.b]
	var both: Array=plain_marks[_section_key(section)].both[lane]
	var direction:=1 if lane=="D" else -1
	var offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
	# (A section cut for a crossover to the line beside it keeps its mapped lateral.)
	var profile: Array=section.get("down_profile",[]) if lane=="D" and marks.any(func(m):return pair_nodes.has(m[1])) else []
	var nodes:=[start]
	var is_mark:={}
	for m: Array in marks:
		nodes.append(m[1]);is_mark[m[1]]=true
	nodes.append(end)
	var block:=0
	for k in nodes.size()-1:
		var from: String=nodes[k];var to: String=nodes[k+1]
		var sa: float=w.graph.nodes[from].chainage;var sb: float=w.graph.nodes[to].chainage
		var mid:=(sa+sb)*.5
		var two_way:=both.any(func(r):return mid>minf(r[0],r[1]) and mid<maxf(r[0],r[1]))
		var entry: String=from if direction==1 else to
		var exit: String=to if direction==1 else from
		# A crossover to the line beside: a train waiting between it and the next points or the
		# station must be clear of it, or there is no signal between them (PAIR_ROOM).
		var pair: bool=pair_nodes.has(entry) or pair_nodes.has(exit)
		var tight: bool=pair and sb-sa<PAIR_ROOM and not (exit in [start,end] and (b if direction==1 else a).through_halt) and not (entry in [start,end] and (a if direction==1 else b).through_halt)
		if two_way or tight or (not pair and is_mark.has(entry) and is_mark.has(exit)):
			_plain(w,"%s_%s_%s%d" % [a.code,b.code,lane,block],from,to,speed,0 if two_way else direction,lane,profile)
			block+=1
			continue
		var blocks:=maxi(1,ceili((sb-sa)/_block_length(section)))
		var previous:=from
		for p in blocks:
			var node: String=to if p==blocks-1 else "%s_%s_%d_%s" % [a.code,b.code,block,lane]
			if node!=to:_node(w,node,lerpf(sa,sb,(p+1)/float(blocks)),offset if profile.is_empty() else _profile_at(profile,lerpf(sa,sb,(p+1)/float(blocks))))
			var id:="%s_%s_%s%d" % [a.code,b.code,lane,block]
			block+=1
			_plain(w,id,previous,node,speed,direction,lane,profile)
			previous=node
			var at_exit: bool=(p==blocks-1) if direction==1 else (p==0)
			if at_exit and is_mark.has(exit):
				w.add_signal(id+"-H",id,direction,60)
			elif at_exit and is_mark.has(entry) and sb-sa<150.0:
				continue
			elif not at_exit or (b if direction==1 else a).through_halt:
				w.add_signal(id+"-A",id,direction,60)
				w.automatic_signals.append(id+"-A")
			else:w.add_signal(id+"-H",id,direction,60)

## A section's longest block (`block_m`; a kilometre where the file says nothing).
static func _block_length(section: Dictionary) -> float:
	return maxf(100.0,float(section.get("block_m",1000.0)))

## No train is to wait with its tail over a crossover: the longest one here is some 580 m, and
## a signal stands 60 m before the points it guards. A shorter run between a crossover and a
## station's throat, or between two crossovers, carries no signal: the route runs on over it.
const PAIR_ROOM := 700.0

## A crossover between two lines side by side (`pair_crossovers`): a turnout on each line's lane,
## where its section is cut (_marked_lane), and the diagonal between them. Each node
## stands on its own axis and is aliased onto the other's.
func _pair_crossing(w: RailWorld, x: Dictionary) -> void:
	var name: String=str(x.id)
	var ids:={from=name+"_XA",to=name+"_XB"}
	for side: String in ["from","to"]:
		var at: Dictionary=x[side]
		var section:={}
		for candidate: Dictionary in data.sections:
			if str(candidate.get("line",""))!=at.line or int(candidate.tracks)!=2:continue
			if float(by_code[candidate.a].s)<at.s and float(by_code[candidate.b].s)>at.s:section=candidate
		if section.is_empty():
			push_error("Pair crossover %s: no %s track of line \"%s\" at %.1f" % [name,at.lane,at.line,at.s]);return
		var lateral: float=0.0
		if at.lane=="D":lateral=_profile_at(section.down_profile,at.s) if section.has("down_profile") else float(section.get("down_offset",0.0))
		elif at.lane=="U":lateral=float(section.get("up_offset",section.parallel_offset))
		_node(w,ids[side],at.s,lateral)
		pair_nodes[ids[side]]=true
		var key:=_section_key(section)
		if not plain_marks.has(key):plain_marks[key]={D=[],U=[],both={D=[],U=[]}}
		plain_marks[key][at.lane].append([at.s,ids[side]])
		for piece: Dictionary in x.get("both_ways",[]):
			if str(piece.get("line",x.to.line))==at.line and str(piece.lane)==at.lane:
				var base: float=_line_base(at.line)
				plain_marks[key].both[at.lane].append([base+float(piece.from),base+float(piece.to)])
	for side: String in ["from","to"]:
		var other: String="to" if side=="from" else "from"
		var seen:=_beside_axis(w.graph.metric_nodes[ids[side]],float(x[other].s))
		w.graph.nodes[ids[side]].alias={s=seen[0],lateral=seen[1]}
	var a: String=ids.from;var b: String=ids.to
	var reach:=_pair_s(w,a,b)
	if reach[0]>reach[1]:
		a=ids.to;b=ids.from;reach=_pair_s(w,a,b)
	if reach[1]-reach[0]<30.0:push_error("Pair crossover %s: its two ends are %.1f m apart along the line" % [name,reach[1]-reach[0]])
	_edge(w,name+"_XOVER",a,b,float(x.get("kmh",30.0)))
	w.graph.edges[name+"_XOVER"].kink_class="turnout"
	# Trains run off the first towards its line's onward side, and onto the second from behind.
	pair_switches[ids.from]=[-int(x.way.from),name+"_XOVER",float(x.get("clearance",195.0))]
	pair_switches[ids.to]=[int(x.way.to),name+"_XOVER",float(x.get("clearance",195.0))]

func _line_base(line: String) -> float:
	if line=="":return 0.0
	return float(lines_by_id[line].base) if lines_by_id.has(line) else float(branch.base)

## Where a place lies on another axis: [chainage, lateral] there, looked for from `s` on.
func _beside_axis(place: Array, s: float) -> Array:
	var lateral:=0.0
	for step in 12:
		var here:=point(s);var on:=point(s+1.0)
		var along:=Vector2(on[0]-here[0],on[2]-here[2])
		var length:=along.length()
		along/=length
		var to:=Vector2(float(place[0])-float(here[0]),float(place[2])-float(here[2]))
		lateral=to.dot(Vector2(-along.y,along.x))
		var ahead: float=to.dot(along)/length
		s+=ahead
		if absf(ahead)<1e-6:break
	return [s,lateral]

## After the sections: which track of each turnout is which.
func _register_pairs(w: RailWorld) -> void:
	for node: String in pair_switches:
		var given: Array=pair_switches[node]
		var trunk:="";var normal:=""
		for eid: String in w.graph.nodes[node].edges:
			if eid==given[1]:continue
			var e: Dictionary=w.graph.edges[eid]
			var other: String=e.b if e.a==node else e.a
			if signf(_along(w,other,node)-w.graph.nodes[node].chainage)==float(given[0]):trunk=eid
			else:normal=eid
		if trunk.is_empty() or normal.is_empty():push_error("Pair crossover at %s does not stand on a track" % node);continue
		crossover_switches[node]=[trunk,normal,given[1]]
		switch_clearance[node]=given[2]

## After the sections exist: the stem is the trunk, the coast line the normal
## road and the lead to the second line the reverse road.
func _register_junctions(w: RailWorld) -> void:
	for node: String in junction_switches:
		var legs: Array=junction_switches[node]
		var onward: String=""
		for eid: String in w.graph.nodes[node].edges:
			if eid not in legs:onward=eid
		crossover_switches[node]=[legs[0],onward,legs[1]]
	for node: String in plain_switches:
		var p: Dictionary=plain_switches[node]
		var trunk:="";var normal:=""
		for eid: String in w.graph.nodes[node].edges:
			if eid==p.lead:continue
			var e: Dictionary=w.graph.edges[eid]
			var other: String=e.b if e.a==node else e.a
			if signf(_along(w,other,node)-w.graph.nodes[node].chainage)==float(p.out):normal=eid
			else:trunk=eid
		crossover_switches[node]=[trunk,normal,p.lead]
	for node: String in road_switches:
		var r: Dictionary=road_switches[node]
		var trunk:="";var reverse:=""
		for eid: String in w.graph.nodes[node].edges:
			if eid==r.lead:continue
			if eid in by_code[r.station].platform_tracks:trunk=eid
			else:reverse=eid
		if not trunk.is_empty() and not reverse.is_empty():crossover_switches[node]=[trunk,r.lead,reverse]
	for node: String in link_switches:
		var given: Dictionary=link_switches[node]
		for eid: String in w.graph.nodes[node].edges:
			if eid!=str(given.normal) and eid!=str(given.reverse):crossover_switches[node]=[eid,str(given.normal),str(given.reverse)]

## Sectional speeds (R62): the double line is cleared for 130 km/h, the
## single line for 110. Timetabled services carry their own caps (Vande
## Bharat 130, everything else 110), as booked maximum permissible speeds.
const DOUBLE_LINE_SPEED := 130.0
const SINGLE_LINE_SPEED := 110.0

## Single-line capacity (R62): as on Indian single lines, every station is a
## crossing station. A halt gains one loop with its own platform; stations that
## already have two or more roads keep their mapped layout. The loop goes on the side
## whose outermost road has no platform outside it (5.3 m track spacing, new
## platform outside); if both sides have one, it forms an island with the
## outermost road (12.5 m). Mapped roads are unchanged; added roads carry
## `added: "capacity loop"`.
## Dispatcher scenario tests written for the mapped (R61) station roads turn
## them off for their own suite by counting themselves in `mapped_roads_requests`.
static var capacity_loops := true
static var mapped_roads_requests := 0
const LOOP_SPACING := 5.3
const ISLAND_SPACING := 12.5

func _on_single_line(index: int) -> bool:
	var tracks: Dictionary=adjacent[data.stations[index].code]
	return tracks.L==1 or tracks.R==1

## A further line may keep its halts as halts (`capacity_loops: false`, the
## Nilambur branch's single-track halts).
func _line_capacity_loops(st: Dictionary) -> bool:
	if not st.has("line") or not lines_by_id.has(st.line):return true
	return bool(lines_by_id[st.line].get("capacity_loops",true))

## What a railway with further lines adds to a station: a fan distance of its
## own at one end (`yard_half_R`/`yard_half_L`), crossovers at named ends only
## (`crossovers`), and its stabling rules from an override.
func _further_station(st: Dictionary, op: Dictionary) -> void:
	for end in ["L","R"]:
		if op.has("yard_half_"+end):
			if not st.has("half"):st.half={}
			st.half[end]=float(op["yard_half_"+end])
	if op.has("crossovers"):st.crossover_ends=op.crossovers.map(func(e):return str(e))
	if op.has("no_crossover"):st.no_crossover=op.no_crossover.map(func(e):return str(e))
	if op.has("building_side"):st.building_side=int(op.building_side)
	if op.has("half_m"):st.halt_half=float(op.half_m)
	if op.has("starters"):st.halt_starters=bool(op.starters)
	if op.has("fans"):st.fans=op.fans
	if op.has("fan_lateral"):st.fan_lateral=op.fan_lateral
	if op.has("ease"):st.ease=op.ease
	if op.has("real_turnouts"):st.real_turnouts=bool(op.real_turnouts)
	if op.has("station_heart"):st.station_heart=float(op.station_heart)
	if op.has("junction_throat"):st.junction_throat=op.junction_throat
	# A station on its mapped track (`plan`, _plan_station; Kayamkulam).
	if op.has("plan"):st.plan=op.plan
	# A lane whose roads stand on another axis (`lane_axis`: Walayar's Down roads on
	# line B's split axis): its station point there, and the lane's offsets are
	# taken from `ref` (the lane's main road).
	if op.has("lane_axis"):
		st.lane_axis={}
		for lane: String in op.lane_axis:
			var spec: Dictionary=op.lane_axis[lane]
			st.lane_axis[lane]={s=400000.0*int(spec.slot)+float(spec.s),ref=float(spec.ref)}
	# The lead from a single end's fan to the single line (default 200 m).
	for end in ["L","R"]:
		if op.has("single_lead_"+end):
			if not st.has("lead"):st.lead={}
			st.lead[end]=float(op["single_lead_"+end])
	if op.has("single_lanes"):st.single_lanes=op.single_lanes.map(func(e):return str(e))
	for end in ["L","R"]:
		if op.has("road_ends_"+end):
			if not st.has("road_ends"):st.road_ends={}
			st.road_ends[end]=op["road_ends_"+end]
	for field in ["lead_profiles","lead_kmh","turn_depots"]:
		if op.has(field):st[field]=op[field]
	# A station with a shunting yard (yards/<code>.json, docs/yards.md): its ladder's
	# spans per lane, a tandem turnout at the last road's end, the line depot's side.
	for field in ["ladder_spans","tandem","line_depot_side","throat"]:
		if op.has(field):st[field]=op[field]
	if depot_rules.has(st.code):
		var rule: Dictionary=depot_rules[st.code]
		if not rule.no_depot.is_empty():st.no_depot=st.get("no_depot",[])+rule.no_depot
		if not rule.setback.is_empty():
			if not st.has("depot_setback"):st.depot_setback={}
			st.depot_setback.merge(rule.setback,true)

## The fan distance from the station point at one end.
func _half(st: Dictionary, end: String) -> float:
	return float(st.get("half",{}).get(end,st.yard_half))

## The fan distance of one lane's roads at one end: a lane whose loop begins inside the
## station's outer turnouts has its own (`fans`: lane -> {L, R}, metres from the station
## point; Ollur's Up loop is 240 m shorter than its Down one).
func _fan(st: Dictionary, end: String, lane: String) -> float:
	return float(st.get("fans",{}).get(lane,{}).get(end,_half(st,end)))

## A real turnout into a loop `across` metres to the side (`real_turnouts`): 1 in 12,
## 441 m radius, the Indian standard for a passenger loop. `ramp`: the length over which
## the loop reaches its own lateral (no tighter than that curve, no steeper than the
## crossing's angle); `clear`: how far from the points a train on it is clear of the main
## (FOUL_SPACING between the two centre lines). The reconstructed stations' roads take
## 195 m for both whatever their spacing, 100 m more than a real loop loses at each end.
const TURNOUT_RADIUS := 441.0
const TURNOUT_NUMBER := 12.0
const FOUL_SPACING := 4.265
const STARTER_MARGIN := 10.0
## How far in from the ends of a halt's road with its own length (`half_m`) the platform begins.
const HALT_END := 15.0
static func _turnout(across: float) -> Dictionary:
	var d:=absf(across)
	if d<.01:return {ramp=0.0,clear=0.0}
	var ramp:=maxf(sqrt(6.0*d*TURNOUT_RADIUS),1.5*d*TURNOUT_NUMBER)
	var t:=1.0
	if d>FOUL_SPACING:
		var lo:=0.0
		for step in 24:
			var middle:=(lo+t)*.5
			if smoothstep(0.0,1.0,middle)*d<FOUL_SPACING:lo=middle
			else:t=middle
	return {ramp=ramp,clear=ramp*t}

func _capacity_loop(st: Dictionary) -> void:
	var roads: Array=st.operating_roads
	var best: Dictionary={}
	for side in [1.0,-1.0]:
		var outer: Dictionary=roads[0]
		for r in roads:
			if float(r.offset)*side>float(outer.offset)*side:outer=r
		# A face on this side, its only one or one of two (Dhanuvachapuram's single
		# road has one each side): the loop then stands clear of it, as an island.
		var outward: bool=float(r_width(outer))>0 and int(side) in outer.get("platform_sides",[outer.platform_side]).map(func(v):return int(v))
		var option:={side=side,outer=outer,island=outward}
		if best.is_empty() or (best.island and not outward):best=option
	var side: float=best.side
	var outer: Dictionary=best.outer
	var number:=0
	for r in roads:number=maxi(number,int(r.road))
	var lane: String="U" if roads.size()==1 else str(outer.lane)
	roads.append({offset=float(outer.offset)+side*(ISLAND_SPACING if best.island else LOOP_SPACING),road=number+1,lane=lane,
		service="loop",platform_side=int(-side if best.island else side),platform_width=3.43,added="capacity loop"})
	st.through_halt=false

static func r_width(road: Dictionary) -> float:
	return float(road.get("platform_width",0))

## Plain-line speed through station index: the slower adjacent section.
func _station_speed(index: int) -> float:
	if lines_by_id.is_empty():return SINGLE_LINE_SPEED if _on_single_line(index) else DOUBLE_LINE_SPEED
	return _line_speed(str(data.stations[index].get("line","")),1 if _on_single_line(index) else 2)

## Line speed of a line (km/h): the sectional speed, or a further line's own
## `line_speed`/`line_speed_kmh` where that is lower (Palakkad 110, Nilambur 85).
func _line_speed(line: String, tracks: int) -> float:
	var speed: float=SINGLE_LINE_SPEED if tracks==1 else DOUBLE_LINE_SPEED
	if lines_by_id.has(line) and float(lines_by_id[line].get("line_speed",0.0))>0.0:speed=minf(speed,float(lines_by_id[line].line_speed))
	return speed

## A section's line speed: its own `line_speed` if it has one, else its line's.
func _section_speed(section: Dictionary) -> float:
	var speed: float=_line_speed(str(section.get("line","")),int(section.tracks))
	if section.has("line_speed"):speed=minf(speed,float(section.line_speed))
	return speed

## Permanent restrictions on curves (Indian Railways broad gauge: V = 0.27 *
## sqrt((cant 165 + deficiency 75 mm) * R) = 4.18 sqrt(R) km/h, posted in 5 km/h
## steps) and temporary restrictions at engineering work sites (R62). A work
## site restricts one line of a double line ("D"/"U"), or the single line ("M").
const CANT_SPEED := 4.18
const CURVE_STEP := 10.0
const CURVE_CHORD := 50.0
const WORKS := [
	{from=29500.0,to=30300.0,lane="M",limit=30.0,work="track renewal"},
	{from=84000.0,to=84700.0,lane="D",limit=45.0,work="deep screening"},
	{from=103500.0,to=104300.0,lane="U",limit=30.0,work="sleeper renewal"},
	{from=120000.0,to=120700.0,lane="D",limit=50.0,work="bridge strengthening"},
	{from=120000.0,to=120700.0,lane="U",limit=50.0,work="bridge strengthening"},
	{from=162500.0,to=163200.0,lane="D",limit=30.0,work="rail renewal"},
	{from=194500.0,to=195200.0,lane="U",limit=45.0,work="deep screening"},
	{from=210500.0,to=211200.0,lane="M",limit=50.0,work="formation repair"},
	{from=268800.0,to=269500.0,lane="D",limit=30.0,work="track renewal"}]
static var _curves := {}

## Curve zones along the route: [{from, to, limit (km/h)}], computed once.
func curve_zones() -> Array:
	var north: bool = distance[0] < 0.0
	var key := ("lines" if line_start>0 else "coast") + ("+north" if north else "")
	if not extras.is_empty():key += "+" + str(merged().paths) + ("+kyj" if merged().get("mapped_kyj", false) else "")
	if _curves.has(key):return _curves[key]
	var runs := []
	var extents := [[0.0, distance[line_start-1] if line_start>0 else distance[-1]]]
	if not axis_ranges.is_empty():
		# Every further axis on its own, in slot order (Kottayam's as before).
		var slots: Array=axis_ranges.keys();slots.sort()
		for k: int in slots:
			if k==0:continue
			extents.append([LINE_BASE if k==1 else distance[axis_ranges[k][0]], distance[axis_ranges[k][1]]])
	elif line_start>0:extents.append([LINE_BASE, distance[-1]])
	# The continuation north of Ernakulam: coast chainage below zero. Scanned
	# on its own so the original coast's restrictions stay exactly as they were.
	if north:extents.push_front([distance[0], 0.0])
	for extent in extents:
		var run := {}
		var s: float = extent[0] + CURVE_CHORD
		while s < extent[1] - CURVE_CHORD:
			var p0: Array = point(s - CURVE_CHORD); var p1: Array = point(s); var p2: Array = point(s + CURVE_CHORD)
			var a := Vector2(p0[0], p0[2]); var b := Vector2(p1[0], p1[2]); var c := Vector2(p2[0], p2[2])
			var area := absf((b - a).cross(c - a)) * .5
			var radius := INF if area < 1e-6 else a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
			var limit := maxf(30.0, floorf(CANT_SPEED * sqrt(radius) / 5.0) * 5.0)
			if limit < DOUBLE_LINE_SPEED:
				if run.is_empty():run = {from=s, to=s, limit=limit}
				run.to = s; run.limit = minf(run.limit, limit)
			elif not run.is_empty():
				runs.append(run); run = {}
			s += CURVE_STEP
		if not run.is_empty() and extent[0] > 0:runs.append(run)
	# Extend each over its transitions and merge curves in quick succession.
	var merged := []
	for r in runs:
		var z := {from=r.from - 40.0, to=r.to + 40.0, limit=r.limit}
		if not merged.is_empty() and z.from - merged[-1].to < 200.0:
			merged[-1].to = z.to; merged[-1].limit = minf(merged[-1].limit, z.limit)
		else:merged.append(z)
	_curves[key] = merged
	return merged

## Lowest restriction over chainage sa..sb on a lane (curves only if asked).
func _zone_limit(sa: float, sb: float, lane: String, curves_only: bool = false) -> float:
	var limit := INF
	var lo := minf(sa, sb); var hi := maxf(sa, sb)
	for z in curve_zones():
		if z.from < hi and z.to > lo:limit = minf(limit, z.limit)
	if not curves_only:
		for z in WORKS:
			if z.lane == lane and z.from < hi and z.to > lo:limit = minf(limit, z.limit)
		for z in line_zones:
			if (z.lane == "" or z.lane == lane) and z.from < hi and z.to > lo:limit = minf(limit, z.limit)
	return limit

## Plain-line block from node `from` to node `to`, split into pieces where a
## curve or work site needs a lower limit. The piece carrying the block signal
## (exit end in `direction`; both ends for the single line) keeps the block id.
## Returns the piece ids in chainage order.
func _plain(w: RailWorld, base: String, from: String, to: String, line: float, direction: int, lane: String, profile: Array = []) -> Array:
	var pair := _pair_s(w, from, to)
	var sa: float = pair[0]; var sb: float = pair[1]
	var parent := [sa, sb, pair[2], pair[3]]
	if not profile.is_empty():parent.append(profile)
	var law := _block_law(w, from, to, parent)
	var cuts := [sa, sb]
	var zones: Array = curve_zones() + WORKS.filter(func(z):return z.lane == lane)
	if not line_zones.is_empty() or not timed_zones.is_empty():
		zones = zones + (line_zones + timed_zones).filter(func(z):return z.lane == "" or z.lane == lane)
	for z in zones:
		for x in [z.from, z.to]:
			if x > sa + 1.0 and x < sb - 1.0:cuts.append(x)
	cuts.sort()
	var pieces := []
	for k in cuts.size() - 1:
		if cuts[k + 1] - cuts[k] < .5:continue
		pieces.append([cuts[k], cuts[k + 1], minf(line, _zone_limit(cuts[k], cuts[k + 1], lane))])
	# Join equal neighbours, then fold short pieces into a neighbour (keeping
	# the lower limit), so a block has few pieces and none under 120 m.
	var k := 0
	while k < pieces.size() - 1:
		if pieces[k][2] == pieces[k + 1][2]:
			pieces[k][1] = pieces[k + 1][1]; pieces.remove_at(k + 1)
		else:k += 1
	var changed := true
	while changed and pieces.size() > 1:
		changed = false
		for i in pieces.size():
			if pieces[i][1] - pieces[i][0] >= 120.0:continue
			var j := i - 1 if i == pieces.size() - 1 or (i > 0 and pieces[i - 1][2] <= pieces[i + 1][2]) else i + 1
			var lo := mini(i, j)
			pieces[lo] = [pieces[lo][0], pieces[lo + 1][1], minf(pieces[lo][2], pieces[lo + 1][2])]
			pieces.remove_at(lo + 1)
			changed = true
			break
	var ids := []
	var previous := from
	for i in pieces.size():
		var last := i == pieces.size() - 1
		var node: String = to if last else "%s_N%d" % [base, i]
		if not last:
			var lateral: float = lerpf(parent[2], parent[3], smoothstep(sa, sb, pieces[i][1])) if profile.is_empty() else _profile_at(profile, pieces[i][1])
			if law.plain:_node(w, node, pieces[i][1], lateral)
			else:_node_on(w, node, pieces[i][1], lateral, law)
		var keeps: bool = (i == 0) if direction == -1 else last
		var id: String = base if keeps else "%s_C%d" % [base, i]
		_edge(w, id, previous, node, pieces[i][2], direction, INF, parent, law)
		var works := ""
		for z in WORKS:
			if z.lane == lane and z.from < pieces[i][1] and z.to > pieces[i][0] and is_equal_approx(z.limit, pieces[i][2]):works = z.work
		w.graph.edges[id].restriction = ("works:" + works) if not works.is_empty() else ("curve" if pieces[i][2] < line else "")
		if not timed_zones.is_empty():plain_lanes[id] = lane
		ids.append(id)
		previous = node
	return ids

## A lateral profile's value at s ([[s, lateral, slope], ...] from _profile_curve,
## s rising; flat beyond its ends): the curve through the knots, not straight
## lines with a corner at every knot (docs/track-kinks.md). Knots without a slope
## ([s, lateral]) are joined by straight lines, as profiles were before.
static func _profile_at(profile: Array, s: float) -> float:
	if s<=float(profile[0][0]):return float(profile[0][1])
	for k in range(1,profile.size()):
		if s>float(profile[k][0]):continue
		var s0: float=profile[k-1][0];var y0: float=profile[k-1][1];var y1: float=profile[k][1]
		var h:=float(profile[k][0])-s0
		var t:=(s-s0)/h
		if profile[k].size()<3:return lerpf(y0,y1,t)
		var t2:=t*t;var t3:=t2*t
		return (2.0*t3-3.0*t2+1.0)*y0+(t3-2.0*t2+t)*h*float(profile[k-1][2])+(-2.0*t3+3.0*t2)*y1+(t3-t2)*h*float(profile[k][2])
	return float(profile[-1][1])

## A lateral profile made a curve: [[s, lateral], ...] -> [[s, lateral, slope], ...],
## the slopes those of the cubic spline through the knots (no corner and no step
## in curvature at a knot). An end is flat (slope 0: the track beyond runs at that
## lateral) unless `free_start`/`free_end` (the track beyond is another line's:
## the profile ends as the knots lead it). `ease`: mapped laterals read every few
## metres off two separately drawn tracks wander by decimetres from knot to knot;
## each inner knot is first moved half-way to the straight line between its
## neighbours (the ends stay).
static func _profile_curve(profile: Array, free_start: bool=false, free_end: bool=false, ease: bool=false) -> Array:
	var n:=profile.size()
	var ss:=PackedFloat64Array();var ys:=PackedFloat64Array()
	for k in n:
		ss.append(float(profile[k][0]));ys.append(float(profile[k][1]))
	if ease and n>2:
		var eased:=ys.duplicate()
		for k in range(1,n-1):
			eased[k]=ys[k]+.5*(lerpf(ys[k-1],ys[k+1],(ss[k]-ss[k-1])/(ss[k+1]-ss[k-1]))-ys[k])
		ys=eased
	var out:=[]
	if n<2:
		for k in n:out.append([ss[k],ys[k],0.0])
		return out
	# Tridiagonal system for the knot slopes (a[k] m[k-1] + b[k] m[k] + c[k] m[k+1] = d[k]).
	var a:=PackedFloat64Array();var b:=PackedFloat64Array();var c:=PackedFloat64Array();var d:=PackedFloat64Array()
	a.resize(n);b.resize(n);c.resize(n);d.resize(n)
	for k in range(1,n-1):
		var h0:=ss[k]-ss[k-1];var h1:=ss[k+1]-ss[k]
		a[k]=1.0/h0;b[k]=2.0/h0+2.0/h1;c[k]=1.0/h1
		d[k]=3.0*((ys[k]-ys[k-1])/(h0*h0)+(ys[k+1]-ys[k])/(h1*h1))
	# Ends: slope 0, or no curvature (2 m0 + m1 = 3 (y1 - y0) / h).
	a[0]=0.0;b[0]=1.0;c[0]=0.0;d[0]=0.0
	if free_start:
		b[0]=2.0;c[0]=1.0;d[0]=3.0*(ys[1]-ys[0])/(ss[1]-ss[0])
	a[n-1]=0.0;b[n-1]=1.0;c[n-1]=0.0;d[n-1]=0.0
	if free_end:
		a[n-1]=1.0;b[n-1]=2.0;d[n-1]=3.0*(ys[n-1]-ys[n-2])/(ss[n-1]-ss[n-2])
	for k in range(1,n):
		var f:=a[k]/b[k-1]
		b[k]-=f*c[k-1];d[k]-=f*d[k-1]
	var m:=PackedFloat64Array();m.resize(n)
	m[n-1]=d[n-1]/b[n-1]
	for k in range(n-2,-1,-1):m[k]=(d[k]-c[k]*m[k+1])/b[k]
	for k in n:out.append([ss[k],ys[k],m[k]])
	return out

func _edge_between(w: RailWorld, id: String, a: String, b: String, speed: float) -> void:
	if w.graph.nodes[a].chainage<=w.graph.nodes[b].chainage:_edge(w,id,a,b,speed)
	else:_edge(w,id,b,a,speed)

func _section(w: RailWorld, section: Dictionary, _index: int) -> void:
	var a: Dictionary = by_code[section.a]
	var b: Dictionary = by_code[section.b]
	var lined: bool = section.has("line")
	if section.tracks==1:
		# A junction on the single line at a station's end (lane "M", Shoranur's
		# Palakkad leg) moves the section's start beyond it.
		var start: String=_outer(a,"R","M")
		var end: String=_outer(b,"L","M")
		# A further line that leaves a station on another line as a single line
		# begins at its junction point (_junction).
		var joined_a: bool=lined and str(a.get("line",""))!=str(section.line)
		var joined_b: bool=lined and str(b.get("line",""))!=str(section.line)
		if joined_a:start=line_ends[section.line].start.M
		if joined_b:end=line_ends[section.line].end.M
		if a.get("line_depot","")=="R" and not joined_a:start=_line_depot(w,a,start)
		var speed: float=_section_speed(section)
		if not joined_a:start=_depot_exit(w,a,start,1,"M",speed)
		if not joined_b:end=_depot_exit(w,b,end,-1,"M",speed)
		var ends_s:=_pair_s(w,start,end)
		var sa: float=ends_s[0]
		var sb: float=ends_s[1]
		var blocks:=maxi(1,ceili((sb-sa)/_block_length(section)))
		var previous:=start
		# One track of a double line laid on its own axis (`one_way`, the Ernakulam
		# chord's): worked one way only, not a single line to the dispatcher.
		var one_way: int=int(section.get("one_way",0))
		var prefix: String=str(section.get("edge_prefix","%s_%s" % [a.code,b.code]))
		# The block into a junction on plain line is a home even beside a halt.
		var plain_a: bool=joined_a and bool(line_ends[section.line].start.get("plain",false))
		var plain_b: bool=joined_b and bool(line_ends[section.line].end.get("plain",false))
		for block in blocks:
			var node: String=end if block==blocks-1 else "%s_M%d" % [prefix,block]
			if node!=end:_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),0)
			var id: String="%s_M%d" % [prefix,block]
			var pieces:=_plain(w,id,previous,node,speed,one_way,"M")
			for direction in [1,-1]:
				if one_way!=0 and direction!=one_way:continue
				var destination: Dictionary=b if direction==1 else a
				var automatic: bool=(block<blocks-1 if direction==1 else block>0) or (destination.through_halt and not (plain_b if direction==1 else plain_a))
				var sid:=id+("-S" if direction==1 else "-N")+("A" if automatic else "H")
				w.add_signal(sid,pieces[-1] if direction==1 else pieces[0],direction,60)
				if automatic:w.automatic_signals.append(sid)
			previous=node
		return
	var speed: float=_section_speed(section)
	# Beside a station laid from its mapped tracks both lines' ends are needed at once
	# (_together): the depot leads of the two may leave a hundred metres apart.
	var ready:={}
	if not lined and not (section.get("north",false) and not b.get("north",false)) and (_mains_aside(a) or _mains_aside(b)):
		for lane in ["D","U"]:
			var lane_offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
			ready[lane]=[_depot_exit(w,a,_outer(a,"R",lane),1,lane,speed,lane_offset),_depot_exit(w,b,_outer(b,"L",lane),-1,lane,speed,lane_offset)]
	for lane in ["D","U"]:
		var start: String = _outer(a,"R",lane)
		var end: String = _outer(b,"L",lane)
		# Where the northern continuation meets Ernakulam its two tracks run
		# straight into the throat. The junction's own lane names are mirrored
		# there (its Down stem is the west track), so each lane takes the stem
		# in front of it: no track crosses another.
		var joins: bool=section.get("north",false) and not b.get("north",false)
		var stem: String=("U" if lane=="D" else "D") if joins else lane
		if joins:end=_outer(b,"L",stem)
		if lined:
			# The second line runs between junction points, not station throats.
			if str(a.get("line",""))!=str(section.line):start=line_ends[section.line].start[lane]
			if str(b.get("line",""))!=str(section.line):end=line_ends[section.line].end[lane]
			# A depot station along a further line (`depots`): its fans, as on the coast.
			if not along_depots.is_empty():
				var along_offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
				if along_depots.has(a.code) and str(a.get("line",""))==str(section.line):start=_depot_exit(w,a,start,1,lane,speed,along_offset)
				if along_depots.has(b.code) and str(b.get("line",""))==str(section.line):end=_depot_exit(w,b,end,-1,lane,speed,along_offset)
		elif ready.has(lane):
			start=ready[lane][0];end=ready[lane][1]
		else:
			var lane_offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
			start=_depot_exit(w,a,start,1,lane,speed,lane_offset)
			# The join keeps the throat exactly as it stood behind the old portal.
			end=_depot_exit(w,b,end,-1,stem,80.0 if joins else speed,INF if joins else lane_offset)
		var split:=_split_of(section,lane)
		if not split.is_empty():
			_split_lane(w,section,lane,start,end,split)
			continue
		var marks:=_lane_marks(section,lane)
		if not marks.is_empty():
			_marked_lane(w,section,lane,start,end,marks,speed)
			continue
		var ends_s:=_pair_s(w,start,end)
		var sa: float = ends_s[0]
		var sb: float = ends_s[1]
		var blocks := maxi(1,ceili((sb-sa)/_block_length(section)))
		var together:=_together(w,section,a,b,lane,ends_s,ready)
		var previous := start
		for block in blocks:
			var node := end if block==blocks-1 else "%s_%s_%d_%s" % [a.code,b.code,block,lane]
			if node!=end and not together.is_empty():_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),_profile_at(together,lerpf(sa,sb,(block+1)/float(blocks))))
			elif node!=end: _node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),(section.get("down_offset",0) if not section.has("down_profile") else _profile_at(section.down_profile,lerpf(sa,sb,(block+1)/float(blocks)))) if lane=="D" else section.get("up_offset",section.parallel_offset))
			var id := "%s_%s_%s%d" % [a.code,b.code,lane,block]
			var direction := 1 if lane=="D" else -1
			_plain(w,id,previous,node,speed,direction,lane,together if not together.is_empty() else (section.get("down_profile",[]) if lane=="D" else []))
			# Final block has its exit at the next station starter; all other
			# blocks get an automatic signal, with no fictitious signal at halts.
			var destination: Dictionary=b if direction==1 else a
			if (direction==1 and block<blocks-1) or (direction==-1 and block>0) or destination.through_halt:
				w.add_signal(id+"-A",id,direction,60)
				w.automatic_signals.append(id+"-A")
			elif "%s_%s_%s" % [a.code,b.code,lane] not in section.get("no_home",[]):
				# The last plain-line block ends at a controlled station home.
				# Its onward route can select a platform through entry points;
				# the preceding automatic signal never operates those points.
				w.add_signal(id+"-H",id,direction,60)
			previous = node

## How far from the node where they meet two tracks are PASSING apart for good.
const PASSING := 4.2
static func _apart_from(w: RailWorld, node: String, one: String, other: String) -> float:
	var a: Dictionary=w.graph.edges[one];var b: Dictionary=w.graph.edges[other]
	var from:=minf(a.length,b.length)
	while from>0.0:
		var p: Vector3=w.graph.position(one,from if a.a==node else a.length-from)
		var q: Vector3=w.graph.position(other,from if b.a==node else b.length-from)
		if Vector2(p.x-q.x,p.z-q.z).length()<PASSING:break
		from-=2.0
	return minf(from+2.0,minf(a.length,b.length))

## Beside a station laid from its mapped tracks (`real_turnouts`), whose mains may stand well
## off the line's own place: both lines go over to it along the same metres, so the distance
## between them runs straight from the one to the other. (By its own first block each, of
## different lengths, the two came within 2.5 m of each other at Kallayi.) The lane's lateral
## profile from ends_s (_pair_s), or [] where the blocks ease as ever.
const TOGETHER := 1000.0
func _together(w: RailWorld, section: Dictionary, a: Dictionary, b: Dictionary, lane: String, ends_s: Array, ready: Dictionary) -> Array:
	if not (_mains_aside(a) or _mains_aside(b)) or section.has("down_profile"):return []
	var sa: float=ends_s[0];var sb: float=ends_s[1];var la: float=ends_s[2];var lb: float=ends_s[3]
	var from:=sa;var to:=sb
	for other: String in ["D","U"]:
		if ready.has(other):
			from=maxf(from,w.graph.nodes[ready[other][0]].chainage);to=minf(to,w.graph.nodes[ready[other][1]].chainage)
			continue
		if str(a.get("line",""))==str(section.get("line","")):from=maxf(from,w.graph.nodes[_outer(a,"R",other)].chainage)
		if str(b.get("line",""))==str(section.get("line","")):to=minf(to,w.graph.nodes[_outer(b,"L",other)].chainage)
	if to-from<120.0:return []
	if to-from<TOGETHER:return [[sa,la,0.0],[from,la,0.0],[to,lb,0.0],[sb,lb,0.0]]
	var plain: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
	var ease:=minf(TOGETHER,(to-from)*.5)
	return [[sa,la,0.0],[from,la,0.0],[from+ease,plain,0.0],[to-ease,plain,0.0],[to,lb,0.0],[sb,lb,0.0]]

## Whether both mains of a station may lie beside the line's axis: one laid from its mapped tracks,
## or (with them) a further line's station whose Up main does (Podanur Jn).
func _mains_aside(st: Dictionary) -> bool:
	if st.get("real_turnouts",false):return true
	return mapped_loops and str(st.get("line",""))!="" and not st.has("plan") and not st.through_halt and st.get("operating_roads",[]).any(func(r):return r.lane=="U" and r.service=="main" and absf(r.offset)>.5)

## The split of a further line's section for one lane (docs/rest-of-map.md), or {}.
func _split_of(section: Dictionary, lane: String) -> Dictionary:
	if extras.is_empty() or not section.has("line"):return {}
	for line: Dictionary in extras:
		if line.id!=section.line:continue
		for split: Dictionary in line.splits:
			if split.a==section.a and split.b==section.b and split.lane==lane:return split
	return {}

## One lane of a double section on its own alignment and axis between where it
## leaves the line (diverge) and rejoins it (converge): to the dispatcher still
## one track of an ordinary double line, its blocks run one way. The pieces from
## the station throats to those points follow the line's own alignment.
func _split_lane(w: RailWorld, section: Dictionary, lane: String, start: String, end: String, split: Dictionary) -> void:
	var a: Dictionary=by_code[section.a];var b: Dictionary=by_code[section.b]
	var lateral: float=float(section.get("down_offset",0)) if lane=="D" else float(section.get("up_offset",section.parallel_offset))
	# A split that runs through a station's roads on its own axis (Walayar): it
	# begins at that station's far fan (`station_start`, aliased onto this axis'
	# start) or ends at its near fan (`station_end`, the roads on this axis).
	var at_a: bool=str(split.get("station_start",""))==a.code
	var at_b: bool=str(split.get("station_end",""))==b.code
	var leave: String="%s_%s_%sSPLIT0" % [a.code,b.code,lane]
	var rejoin: String="%s_%s_%sSPLIT1" % [a.code,b.code,lane]
	# Where the split's own alignment leaves and rejoins the line it is at its mapped
	# lateral there (`diverge_lateral`/`converge_lateral`), not the section's spacing.
	var leave_lateral: float=split.get("diverge_lateral",NAN);var rejoin_lateral: float=split.get("converge_lateral",NAN)
	if at_a:
		leave=start
		w.graph.nodes[start].alias={s=float(split.base),lateral=0.0}
	else:
		_node(w,leave,float(split.base),0.0)
		w.graph.nodes[leave].alias={s=float(split.diverge),lateral=lateral if is_nan(leave_lateral) else leave_lateral}
	if at_b:rejoin=end
	else:
		_node(w,rejoin,float(split.base)+float(split.length),0.0)
		w.graph.nodes[rejoin].alias={s=float(split.converge),lateral=lateral if is_nan(rejoin_lateral) else rejoin_lateral}
	var direction := 1 if lane=="D" else -1
	# `blocks`: the way from the station to its own axis, and on from it, in blocks of a kilometre
	# as any line's, before it at the lane's mapped place (the section's `down_profile`).
	var profile: Array=section.get("down_profile",[]) if lane=="D" and split.get("blocks",false) else []
	var approach:=func(from: String, to: String, tag: String) -> Array:
		var reach:=_pair_s(w,from,to)
		var parts:=maxi(1,ceili((reach[1]-reach[0])/1000.0)) if split.get("blocks",false) else 1
		var out:=[];var last:=from
		for part in parts:
			var node: String=to if part==parts-1 else "%s_%s_%s%s%d" % [a.code,b.code,lane,tag,part]
			if node!=to:
				var at: float=lerpf(reach[0],reach[1],(part+1)/float(parts))
				_node(w,node,at,lateral if profile.is_empty() or tag=="B" else _profile_at(profile,at))
			out.append([last,node]);last=node
		return out
	var chain: Array=[] if at_a else approach.call(start,leave,"A")
	var before:=chain.size()
	var sa: float=float(split.base);var sb: float=sa+float(split.length)
	if at_b:sb=w.graph.nodes[end].chainage
	var blocks:=maxi(1,ceili((sb-sa)/1000))
	var previous:=leave
	for block in blocks:
		var node: String=rejoin if block==blocks-1 else "%s_%s_%sS%d" % [a.code,b.code,lane,block]
		if node!=rejoin:_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),0.0)
		chain.append([previous,node]);previous=node
	if not at_b:chain.append_array(approach.call(rejoin,end,"B"))
	for k in chain.size():
		var id := "%s_%s_%s%d" % [a.code,b.code,lane,k]
		if split.get("blocks",false):_plain(w,id,chain[k][0],chain[k][1],_section_speed(section),direction,lane,profile if k<before else [])
		elif (k==0 and not at_a) or (k==chain.size()-1 and not at_b):
			_edge(w,id,chain[k][0],chain[k][1],_section_speed(section),direction)
			w.graph.edges[id].restriction=""
		else:_plain(w,id,chain[k][0],chain[k][1],_section_speed(section),direction,lane)
		var destination: Dictionary=b if direction==1 else a
		if (direction==1 and k<chain.size()-1) or (direction==-1 and k>0) or destination.through_halt:
			w.add_signal(id+"-A",id,direction,60)
			w.automatic_signals.append(id+"-A")
		else:w.add_signal(id+"-H",id,direction,60)

## What stands at a further line's ends without a junction: [{at: "start"|"end", terminus}].
static func _termini(line: Dictionary) -> Array:
	return line.get("termini",[] if line.terminus_at.is_empty() else [{at=line.terminus_at,terminus=line.terminus}])

## The far end of a further line that does not end at a junction: as at the
## coast line's ends, buffers beyond the station throat (with a depot when the
## line file asks for one), or with a boundary network a portal.
func _terminus(w: RailWorld, line: Dictionary, boundary_network: bool, here: Dictionary) -> void:
	var at_start: bool=here.at=="start"
	var terminus: Dictionary=here.terminus
	var st: Dictionary=by_code[line.codes[0] if at_start else line.codes[-1]]
	var portal: bool=str(terminus.get("kind","buffer"))=="portal" and boundary_network
	# Rakes that end here stand on its roads (depot_workings.gd; Guruvayur).
	if bool(terminus.get("stable_in_place",false)):st.stable_in_place=true
	for lane in ["D","U"]:
		var station_node: String=_outer(st,"L" if at_start else "R",lane)
		station_node=_depot_exit(w,st,station_node,-1 if at_start else 1,lane,80 if portal else 30)
		if portal:
			_boundary(w,st,station_node,at_start,lane)
			continue
		var buffer: String=st.code+"_BUFFER_"+lane
		# `buffer_m`: the mapped buffer stops (Guruvayur's, 54 m beyond its fan).
		var beyond: float=float(terminus.get("buffer_m",300.0))
		_node(w,buffer,w.graph.nodes[station_node].chainage+(-beyond if at_start else beyond),st.operating_roads[0 if lane=="D" else 1].offset)
		_edge(w,st.code+"_END_"+lane,buffer if at_start else station_node,station_node if at_start else buffer,30)

func _single_line_groups(w: RailWorld) -> void:
	var group:=""
	var used:={}
	for i in data.sections.size():
		if data.sections[i].tracks!=1 or int(data.sections[i].get("one_way",0))!=0:
			group=""
			continue
		var st: Dictionary=by_code[data.sections[i].a]
		var following: Dictionary=by_code[data.sections[i].b]
		# A section of another line than the one before starts its own group (the
		# Guruvayur branch, named at the halt Punkunnam, follows the Nilambur branch).
		var other_line: bool=i>0 and str(data.sections[i].get("line",""))!=str(data.sections[i-1].get("line",""))
		if group.is_empty() or not st.through_halt or other_line:
			group=st.code+"_single"
			# Several single lines leave one station (Shoranur's two legs and the
			# Nilambur branch): each its own group.
			if not extras.is_empty() and used.has(group):group=st.code+"_"+following.code+"_single"
			used[group]=true
		var prefix: String=st.code+"_"+following.code+"_M"
		for eid in w.graph.edges:
			if eid.begins_with(prefix):w.single_line_sections[eid]=group
		# A depot access off a single line stays in the line's group: a move into or
		# out of the depot then waits for the line like any train, at the lowest
		# priority. Taking it out (tried 2 Dec 2026) let rakes coming out of
		# Thiruvananthapuram Central's south depot hold up departures to Nemom.
		for lead in [st.code+"_DEPOT_RM_ACCESS",following.code+"_DEPOT_LM_ACCESS"]:
			if w.graph.edges.has(lead):w.single_line_sections[lead]=group
		# Not a halt on another line where this line's junction is (Punkunnam's road).
		if st.through_halt and str(st.get("line",""))==str(data.sections[i].get("line","")):w.single_line_sections[st.platform_tracks[0]]=group

## A mapped yard (a line file's `yards`, docs/rest-of-map.md "Mapped yards";
## Ernakulam Jn's, docs/ernakulam-chord.md): stabling roads on their mapped tracks,
## hung off a running edge that is cut for its turnout (`cut`: {edge, s, piece};
## the piece at the edge's b end keeps its id, the other is `piece`). `nodes`:
## name -> [x, y, z, s, lateral] (s on the axis of slot `slot`, default 1); `edges`:
## {id, a, b, points (a to b, ends included), kmh, road?}, every one from the far
## end (a) to the near (b), so that each road is entered running -1 (towards a)
## and its gates are switches whose trunk faces the station. Roads are depots of
## `station`, group `group` (ids `<station>_DEPOT_<group>_ROAD_<n>`); `turn`: rakes
## may change ends at their platform to reach them (sim/yard_turn.gd); `buffer_stops`: the last metres before the
## buffers are no room (berth_clearance.gd).
func _yard(w: RailWorld, y: Dictionary) -> void:
	if bool(y.get("shunt",false)):
		_shunt_yard(w,y);return
	var c: String=str(y.station)
	var key: String=c+"_DEPOT_"+str(y.group)
	var base: float=LINE_BASE*float(y.get("slot",1))
	var names:={}
	if y.has("cut"):
		names.J=key+"_J"
		_cut_edge(w,str(y.cut.edge),names.J,float(y.cut.s),str(y.cut.piece))
	# Hung off a node that is there already (`join`: the mapped yard line's own end
	# in Ernakulam Jn's throat) instead of a turnout cut into a running edge.
	elif y.has("join"):names.J=str(y.join)
	# (Edges may name a node of the station itself, "@..."; `direction`: the way a rake runs into the roads.)
	var direction: int=int(y.get("direction",-1))
	for e: Dictionary in y.edges:
		for n: String in [str(e.a),str(e.b)]:
			if not n.begins_with("@"):continue
			names[n]=n.substr(1)
			if not w.graph.metric_nodes.has(names[n]):w.graph.metric_nodes[names[n]]=[w.graph.nodes[names[n]].pos.x,w.graph.nodes[names[n]].pos.y,w.graph.nodes[names[n]].pos.z]
	for n: String in y.nodes:
		var p: Array=y.nodes[n]
		names[n]=key+"_"+n
		w.graph.add_metric_node(names[n],[float(p[0]),float(p[1]),float(p[2])])
		w.graph.nodes[names[n]].chainage=base+float(p[3])
		w.graph.nodes[names[n]].lateral=float(p[4])
	var roads:=[]
	for e: Dictionary in y.edges:
		var id: String=key+"_"+str(e.id)
		var pts: Array=_hung(w,_ease_points(e.points),names[e.a],names[e.b])
		w.graph.add_metric_edge(id,names[e.a],names[e.b],pts.slice(1,pts.size()-1),float(e.kmh)/3.6,0)
		var na: Dictionary=w.graph.nodes[names[e.a]];var nb: Dictionary=w.graph.nodes[names[e.b]]
		w.graph.edges[id].chainage_start=na.chainage;w.graph.edges[id].chainage_end=nb.chainage
		w.graph.edges[id].lateral=(float(na.lateral)+float(nb.lateral))*.5 if absf(float(na.chainage)-float(nb.chainage))<LINE_BASE*.5 else float(na.lateral)
		if not bool(e.get("road",false)):continue
		roads.append(id)
		w.depots[id]={name="%s · road %d" % [str(y.name),roads.size()],direction=direction,station=c,mapped=true}
		if y.has("stock"):w.depots[id].stock=str(y.stock)
		w.graph.edges[id].depot=true
		if bool(y.get("buffer_stops",false)):w.graph.edges[id].buffer_stop=true
		if e.has("exit_offset"):w.add_signal(id+"-X",id,-direction,float(e.exit_offset))
	_yard_points(y,names)
	if bool(y.get("turn",false)):
		if not w.scenery.has("turn_yards"):w.scenery.turn_yards={}
		w.scenery.turn_yards[c]=w.scenery.turn_yards.get(c,[])+roads
		# With exit signals its rakes also come out again, and turn at the platform (sim/yard_turn.gd try_start).
		if roads.all(func(id):return w.signals.has(id+"-X")):
			if not w.scenery.has("turn_starts"):w.scenery.turn_starts={}
			w.scenery.turn_starts[c]=w.scenery.turn_starts.get(c,[])+roads

## A yard's points: `turnout`, the node of the station's plan where it leaves (its own edge there is
## the diverging road, _register_plans), and the fouling distance of its own (`clearance`).
func _yard_points(y: Dictionary, names: Dictionary) -> void:
	var key: String=str(y.station)+"_DEPOT_"+str(y.group)+"_"
	for n: String in y.get("clearance",{}):yard_clearances[names[n]]=float(y.clearance[n])
	if not y.has("turnout"):return
	for e: Dictionary in y.edges:
		if str(y.turnout) in [str(e.a),str(e.b)]:plan_switches[str(y.turnout).substr(1)]=key+str(e.id)

## A yard worked by a shunting move that reverses in a headshunt (yards/<code>.json,
## made by tools/maps/yards.py; docs/yards.md). `cuts`: turnouts put into running
## edges ({edge, s, node, piece}, as _cut_edge); `nodes` and `edges` as a mapped
## yard's (an edge runs from its far end a to its near end b; a name with "@" is a
## node of the station). `road` edges are stabling roads (depots of the station,
## entered running -1, with an exit signal `exit_offset` m in from their turnout);
## the `neck` edge is the headshunt (entered running +1, its exit signal
## `neck_exit_offset` m in). `clearance`: the fouling distance of the yard's
## turnouts (the builder's 195 m elsewhere). The yard is listed in
## w.scenery.shunt_yards for sim/shunt.gd.
func _shunt_yard(w: RailWorld, y: Dictionary) -> void:
	var c: String=str(y.station)
	var key: String=c+"_DEPOT_"+str(y.group)
	var base: float=LINE_BASE*float(y.get("slot",0))
	var named:=func(n: String) -> String:return n.substr(1) if n.begins_with("@") else key+"_"+n
	for cut: Dictionary in y.get("cuts",[]):
		_cut_edge(w,str(cut.edge),named.call(str(cut.node)),base+float(cut.s),str(cut.piece))
	for n: String in y.nodes:
		var p: Array=y.nodes[n]
		w.graph.add_metric_node(key+"_"+n,[float(p[0]),float(p[1]),float(p[2])])
		w.graph.nodes[key+"_"+n].chainage=base+float(p[3])
		w.graph.nodes[key+"_"+n].lateral=float(p[4])
	var roads:=[]
	var offsets:={} # a road's own `exit_offset`
	var neck:=""
	for e: Dictionary in y.edges:
		var id: String=key+"_"+str(e.id)
		var a: String=named.call(str(e.a));var b: String=named.call(str(e.b))
		# The ends are the nodes themselves (a cut's node lies on its edge).
		if not w.graph.metric_nodes.has(a):w.graph.metric_nodes[a]=[w.graph.nodes[a].pos.x,w.graph.nodes[a].pos.y,w.graph.nodes[a].pos.z]
		if not w.graph.metric_nodes.has(b):w.graph.metric_nodes[b]=[w.graph.nodes[b].pos.x,w.graph.nodes[b].pos.y,w.graph.nodes[b].pos.z]
		# As a mapped yard's edges: corners eased, ends hung on their nodes (docs/track-kinks.md).
		var pts: Array=_hung(w,_ease_points(e.points),a,b)
		w.graph.add_metric_edge(id,a,b,pts.slice(1,pts.size()-1),float(e.kmh)/3.6,0)
		var na: Dictionary=w.graph.nodes[a];var nb: Dictionary=w.graph.nodes[b]
		w.graph.edges[id].chainage_start=na.chainage;w.graph.edges[id].chainage_end=nb.chainage
		w.graph.edges[id].lateral=(float(na.lateral)+float(nb.lateral))*.5
		if bool(e.get("neck",false)):
			neck=id
			w.graph.edges[id].neck=true
			w.add_signal(id+"-X",id,-1,float(y.neck_exit_offset))
		if bool(e.get("road",false)):roads.append(id)
		if e.has("exit_offset"):offsets[id]=e.exit_offset
	for i in roads.size():
		var id: String=roads[i]
		w.depots[id]={name="%s · road %d" % [str(y.name),i+1],direction=-1,station=c,mapped=true,shunt=true,neck=neck,neck_direction=1,stock=str(y.get("stock","any"))}
		w.graph.edges[id].depot=true
		if bool(y.get("buffer_stops",false)):w.graph.edges[id].buffer_stop=true
		w.add_signal(id+"-X",id,1,float(offsets.get(id,y.exit_offset)))
	var names:={}
	for n: String in y.get("clearance",{}):names[n]=named.call(n)
	_yard_points(y,names)
	# Worked only with `shunt_moves`: without the listing nothing in sim/shunt.gd runs,
	# and the roads (depots marked `shunt`) are passed over by every stabling search.
	if not shunt_moves:return
	if not w.scenery.has("shunt_yards"):w.scenery.shunt_yards={}
	w.scenery.shunt_yards[c]={neck=neck,neck_direction=1,roads=roads,stock=str(y.get("stock","any")),name=str(y.name)}
	if y.has("turnout"):w.scenery.shunt_yards[c].any_lane=true

## A mapped edge's points ([x, y, z]) with the mapped polyline's corners eased out
## (_ease_plan; no floor: a yard's curves may be as sharp as they are mapped).
static func _ease_points(pts: Array) -> Array:
	var n:=pts.size()
	var xs:=PackedFloat64Array();var zs:=PackedFloat64Array();var ch:=PackedFloat64Array()
	xs.resize(n);zs.resize(n);ch.resize(n)
	for i in n:
		xs[i]=float(pts[i][0]);zs[i]=float(pts[i][2])
		ch[i]=0.0 if i==0 else ch[i-1]+Vector2(xs[i]-xs[i-1],zs[i]-zs[i-1]).length()
	if _ease_plan(xs,zs,ch,EASE_DETECT,0.0)[0]==0:return pts
	var out:=[]
	for i in n:out.append([xs[i],pts[i][1],zs[i]])
	return out

## A mapped edge's points (a to b, ends included) hung on its nodes: where a node
## is not at the points' own end (the turnout cut into a running edge, which
## stands on that edge's track wherever it is laid), the last YARD_HANG metres
## ease across to it, so the road runs into the node without a corner.
const YARD_HANG := 120.0
func _hung(w: RailWorld, pts: Array, a: String, b: String) -> Array:
	var ends:=[w.graph.metric_nodes[a],w.graph.metric_nodes[b]]
	var off:=[[0.0,0.0,0.0],[0.0,0.0,0.0]]
	var n:=pts.size()
	var cum:=PackedFloat64Array([0.0])
	for i in range(1,n):cum.append(cum[-1]+Vector2(float(pts[i][0])-float(pts[i-1][0]),float(pts[i][2])-float(pts[i-1][2])).length())
	var reach:=minf(YARD_HANG,cum[-1]*.5)
	# At a turnout cut into a running edge (a node with the track's `slope`) the road
	# also leaves along that track: its end is swung round to it, [across x, across z, sine].
	var swing:=[[0.0,0.0,0.0],[0.0,0.0,0.0]]
	var far:=0.0
	for e in 2:
		var p: Array=pts[0 if e==0 else -1]
		for k in 3:off[e][k]=float(ends[e][k])-float(p[k])
		far=maxf(far,Vector3(off[e][0],off[e][1],off[e][2]).length())
		var node: Dictionary=w.graph.nodes[a if e==0 else b]
		if not node.has("slope") or n<3:continue
		var inner: Array=pts[1 if e==0 else n-2]
		var road:=Vector2(float(p[0])-float(inner[0]),float(p[2])-float(inner[2])).normalized()
		var p0:=point(node.chainage-.5,node.lateral);var p1:=point(node.chainage+.5,node.lateral)
		var track:=Vector2(p1[0]-p0[0],p1[2]-p0[2])
		track=(track+Vector2(-track.y,track.x).normalized()*float(node.slope)).normalized()
		if track.dot(road)<0.0:track=-track
		swing[e]=[-road.y,road.x,road.cross(track)]
		far=maxf(far,absf(road.cross(track)))
	if far<.001:return pts
	var out:=[]
	for i in n:
		var p:=[float(pts[i][0]),float(pts[i][1]),float(pts[i][2])]
		for e in 2:
			var d: float=cum[i] if e==0 else cum[-1]-cum[i]
			if d>=reach:continue
			var weight:=1.0-smoothstep(0.0,reach,d)
			for k in 3:p[k]+=off[e][k]*weight
			# Across the road by -sine * d near the node, dying away over the reach.
			var across: float=-float(swing[e][2])*d*(1.0-d/reach)*(1.0-d/reach)
			p[0]+=float(swing[e][0])*across;p[2]+=float(swing[e][1])*across
		out.append(p)
	return out

## Cuts edge `id` at chainage s (on the edge's own transition, as _edge lays it)
## with a new node: the piece at the edge's b end keeps the id, the other is
## `piece`. Same limit and direction.
func _cut_edge(w: RailWorld, id: String, node: String, s: float, piece: String, piece_at_b: bool=false) -> void:
	var e: Dictionary=w.graph.edges[id]
	var a: String=e.a;var b: String=e.b
	var pair:=_pair_s(w,a,b)
	var profile: Array=e.get("profile",[])
	var parent: Array=pair if profile.is_empty() else pair+[profile]
	# The whole edge's law (how it runs into an end on another axis) holds for both pieces.
	var law: Dictionary=e.get("law",_block_law(w,a,b,parent))
	var lateral: float=lerpf(pair[2],pair[3],_step(pair[0],pair[1],s)) if profile.is_empty() else _profile_at(profile,s)
	if law.plain:_node(w,node,s,lateral)
	else:_node_on(w,node,s,lateral,law)
	# What joins here (a crossover, a link, a yard's lead) leaves along this track,
	# not along the axis: the node keeps the track's lateral slope.
	var at:=func(x: float) -> float:
		var plain: float=lerpf(pair[2],pair[3],smoothstep(pair[0],pair[1],x)) if profile.is_empty() else _profile_at(profile,x)
		return plain if law.plain else _law_lateral(law,x,plain)
	var slope: float=(at.call(s+.01)-at.call(s-.01))/.02
	if absf(slope)>1e-6:w.graph.nodes[node].slope=slope
	var speed: float=float(e.speed_limit)*3.6;var dir: int=int(e.allowed_dir)
	# The edge's signals stay with the piece that keeps the id, each as far from that
	# piece's exit end as it stood from the edge's (a home 60 m short of the line's
	# first node then stands 60 m short of a turnout cut in beyond it).
	var guards:={}
	for sid: String in w.signals:
		var sig: Dictionary=w.signals[sid]
		if str(sig.edge)==id:guards[sid]=absf(w.graph.exit_s(id,int(sig.dir))-float(sig.s))
	w.graph.nodes[a].edges.erase(id);w.graph.nodes[b].edges.erase(id);w.graph.edges.erase(id)
	# (`piece_at_b`: the piece at the a end keeps the id instead.)
	_edge(w,id if piece_at_b else piece,a,node,speed,dir,INF,parent,law)
	_edge(w,piece if piece_at_b else id,node,b,speed,dir,INF,parent,law)
	if not profile.is_empty():
		w.graph.edges[piece].profile=profile;w.graph.edges[id].profile=profile
	for sid: String in guards:
		var sig: Dictionary=w.signals[sid]
		sig.s=w.graph.exit_s(id,int(sig.dir))-int(sig.dir)*minf(float(guards[sid]),float(w.graph.edges[id].length)-5.0)

## Links a line file adds once every track exists (`links`, docs/rest-of-map.md;
## D cabin's west end): `cut` an edge at s (on the axis of `slot`) with a new node,
## an `edge` between two nodes (with a `profile`, a running connection), a
## `crossover` (a diagonal whose ends become crossover switches), a node (`place`),
## or which road is which at a turnout they make (`switch`, `normal`, `reverse`).
func _links(w: RailWorld) -> void:
	for k: Dictionary in links:
		if k.has("cut"):_cut_edge(w,str(k.cut),str(k.node),LINE_BASE*float(k.get("slot",0))+float(k.s),str(k.piece))
		elif k.has("place"):
			# A node of its own (`place`: id, s, lateral on the axis of `slot`); `alias`
			# {slot, s, lateral}: where it stands on another axis, for track laid there.
			_node(w,str(k.place),LINE_BASE*float(k.get("slot",0))+float(k.s),float(k.lateral))
			if k.has("alias"):w.graph.nodes[str(k.place)].alias={s=LINE_BASE*float(k.alias.get("slot",0))+float(k.alias.s),lateral=float(k.alias.lateral)}
		elif k.has("switch"):link_switches[str(k["switch"])]=k
		elif k.has("crossover"):
			_edge_between(w,str(k.crossover),str(k.a),str(k.b),float(k.get("kmh",30.0)))
			crossover_diagonals.append([str(k.a),str(k.b),str(k.crossover)])
		elif k.has("edge"):
			# Laid from the node of lower chainage (as _edge_between; an end on another axis
			# stands on the edge's by its alias);
			# `profile`: the lateral it follows ([[s, lateral], ...] on the axis of `slot`,
			# a curve through the knots; `free`: the ends, of `a` and `b`, where another
			# line's track continues it instead of running on at that lateral).
			var a: String=str(k.a);var b: String=str(k.b)
			if w.graph.nodes[a].chainage>w.graph.nodes[b].chainage:
				a=str(k.b);b=str(k.a)
			var pair:=_pair_s(w,a,b)
			if k.has("profile"):
				var base: float=LINE_BASE*float(k.get("slot",0))
				var free: Array=k.get("free",[])
				# (The profile's ends are the nodes' own laterals.)
				var knots: Array=k.profile.map(func(p):return [base+float(p[0]),float(p[1])])
				knots[0][1]=pair[2];knots[-1][1]=pair[3]
				var curve:=_profile_curve(knots,a in free,b in free)
				_edge(w,str(k.edge),a,b,float(k.get("kmh",30.0)),0,INF,pair+[curve])
				w.graph.edges[str(k.edge)].profile=curve
			else:_edge(w,str(k.edge),a,b,float(k.get("kmh",30.0)))
			# A link is a turnout road to the survey of sudden turns (tools/track_kinks.gd),
			# unless it says what it is (`class`: "running" for a running connection).
			w.graph.edges[str(k.edge)].kink_class=str(k.get("class","turnout"))

func _depot_exit(w: RailWorld, st: Dictionary, start: String, dir: int, lane: String, through_speed: float, lane_offset: float=INF) -> String:
	if st.code not in depot_stations:return start
	# The second line leaves through this side of the throat, or this side has
	# a line depot clear of the single line instead.
	if ("R" if dir==1 else "L")+lane in st.get("no_depot",[]):return start
	# Explicitly reconstructed depot approaches, separate from CSV passenger
	# roads. Each reception has four finite, full-rake stabling roads.
	var key: String=st.code+"_DEPOT_"+("R" if dir==1 else "L")+lane
	var s: float=w.graph.nodes[start].chainage
	var offset: float=w.graph.nodes[start].lateral
	var side:=1.0
	if lane in ["D","U"]:
		var other: float=st.operating_roads[1 if lane=="D" else 0].offset
		# A planned station's lines stand where they are mapped: the fan goes on the
		# side away from the other line's outer node at this end.
		if st.has("plan"):other=w.graph.nodes[_outer(st,"R" if dir==1 else "L","U" if lane=="D" else "D")].lateral
		side=signf(offset-other)
	var junction: String=key+"_J"
	var back: float=float(st.get("depot_setback",{}).get(("R" if dir==1 else "L")+lane,220.0))
	# A set-back junction sits out on the plain line, at that line's own
	# lateral position: the access then eases in to the station's, clear of
	# the other running line all the way.
	var beside: float=lane_offset if back>220.0 and is_finite(lane_offset) else offset
	_node(w,junction,s+dir*back,beside)
	# This is the shared RUNNING line. Only the diverging lead/yard is slow.
	# Speed look-ahead follows the selected points, so it anticipates 25 km/h
	# only when taking the depot branch; the full rake clears it on return.
	_depot_edge(w,key+"_ACCESS",start,junction,dir,through_speed)
	_depot_fan(w,st,key,junction,s+dir*(back-220.0),beside,side,dir,lane)
	return junction

## Four stabling roads fanning from a depot junction 220 m beyond chainage s.
func _depot_fan(w: RailWorld, st: Dictionary, key: String, junction: String, s: float, offset: float, side: float, dir: int, lane: String) -> void:
	var gate: String=key+"_G0"
	_node(w,gate,s+dir*600,offset+side*80)
	_depot_edge(w,key+"_LEAD",junction,gate,dir,25)
	for road in range(1,5):
		var end: String=key+"_B"+str(road)
		var lateral: float=offset+side*(80+(5-road)*9)
		_node(w,end,s+dir*(1800+road*30),lateral)
		var id: String=key+"_ROAD"+str(road)
		_depot_edge(w,id,gate,end,dir,15,lateral)
		w.depots[id]={name=st.name+" depot · "+("south" if dir==1 else "north")+" "+lane+str(road),direction=dir,station=st.code,reconstructed=true}
		w.graph.edges[id].depot=true
		if road>=3:continue
		var next: String=key+"_G"+str(road)
		_node(w,next,s+dir*(600+road*30),offset+side*80)
		_depot_edge(w,key+"_FAN"+str(road),gate,next,dir,15)
		gate=next

## Stabling for trains of the second line that terminate here. They arrive
## facing the coast single line; the ordinary depot on that side hangs off the
## single line itself, so every empty-stock move would lock it against arriving
## coast trains (the 30 Nov 2026 delayed-day gridlock). This fan leaves from a
## short stem in the station throat instead, on the other side of the line,
## and replaces the single-line depot.
func _line_depot(w: RailWorld, st: Dictionary, anchor: String) -> String:
	var key: String=st.code+"_DEPOT_RK"
	var junction: String=key+"_J"
	var s: float=w.graph.nodes[anchor].chainage
	var offset: float=w.graph.nodes[anchor].lateral
	_node(w,junction,s+60,offset)
	_edge(w,st.code+"_RSTEM",anchor,junction,SINGLE_LINE_SPEED)
	_depot_fan(w,st,key,junction,s+60-220,offset,float(st.get("line_depot_side",-1.0)),1,"K")
	return junction

func _depot_edge(w: RailWorld, id: String, a: String, b: String, dir: int, speed: float, offset: float=INF) -> void:
	_edge(w,id,a if dir==1 else b,b if dir==1 else a,speed,0,offset)

static func build_traffic(busy: bool = false) -> RailWorld:
	var w := build()
	var calls: Array=w.stations.filter(func(s):return s.passenger_open and coastal(s)).map(func(s):return s.code)
	var definitions := [
		["K1","Coastal Stopping Passenger · Ernakulam to Nagercoil","icf",1,calls,1,1],
		["K2","Northbound Morning LHB","lhb",-1,["TUVR","ERS"],3,4],
		["K3","Coastal Vande Bharat · 8 cars","vb8",1,["KUMM","TUVR","ALLP","KYJ","QLN","TVC","NCJ"],3,5],
		["K4","Northbound Backwater ICF","icf",-1,["AMPA","ALLP","MAKM","SRTL","TUVR","KUMM","ERS"],2,5],
		["K5","Cape Vande Bharat · 16 cars","vb16",1,["SRTL","ALLP","KYJ","QLN","TVC","NCJ"],3,4],
		["K6","Priority Kollam LHB Express","lhb",1,["KYJ","KPY","QLN"],4,5],
		["K7","Northbound Cape LHB","lhb",-1,["ERL","KZT","PASA","NYY","TVC"],2,4]]
	var stations := {}
	for station in w.stations: stations[station.code] = station
	var departures:={"K1":"08:00","K2":"08:00","K3":"08:18","K4":"08:45","K5":"09:08","K6":"10:58","K7":"13:30"}
	var priorities:={"K1":20,"K2":70,"K3":95,"K4":40,"K5":100,"K6":80,"K7":65}
	var profiles := {}
	# Fictional regional workings spread encounters across the full stopping run.
	# Unique origin and terminating loop roads keep through mains available.
	var regional: Array=JSON.parse_string(FileAccess.get_file_as_string("res://sim/timetables/kerala_regional.json"))
	for row in regional:
		definitions.append(row.slice(0,7))
		departures[row[0]]=row[7]
		priorities[row[0]]=int(row[8])
	if busy:
		definitions.clear()
		for row in Busy.definitions(w):
			definitions.append(row.slice(0,7));departures[row[0]]=row[7];priorities[row[0]]=int(row[8])
			profiles[row[0]]=row[9]
	for d in definitions:
		var t := Train.new(d[0],1)
		var profile: String=profiles.get(d[0],"")
		Stock.configure(t,d[2],Busy.PROFILES[profile].formation if busy else ("passenger" if d[0]=="K1" else ""))
		t.service_name=d[1]
		t.dispatch_priority=priorities[t.id]
		var stops := []
		var minutes := 0.0
		for i in d[4].size():
			var station: Dictionary = stations[d[4][i]]
			var road: int = d[5] if i==0 else (d[6] if i==d[4].size()-1 else (1 if d[3]==1 else 2))
			if t.id=="K1":road=1
			if not busy and t.id=="K2" and station.code=="KUMM":road=1
			if not busy and t.id=="K4" and station.code=="MAKM":road=1
			if not busy and t.id=="K7" and station.code=="NYY":road=1
			if i>0 and i<d[4].size()-1 and not w.graph.edges.has("%s_P%d" % [station.code,road]):road=1
			var block := "%s_P%d" % [station.code,road]
			var candidates: Array=station.platform_tracks.filter(func(r):return station.platform_details[r].platform_width>0 and not station.platform_details[r].get("storage",false))
			var lane: String="D" if d[3]>0 else "U"
			candidates.sort_custom(func(a,b):
				var aa: Dictionary=station.platform_details[a];var bb: Dictionary=station.platform_details[b]
				var ac: int=(1000 if not busy and i==0 and w.trains.values().any(func(existing):return existing.timetable.stops[0].block==a) else 0)+(0 if aa.lane==lane else 100)+(0 if not busy and a==block else 20)+(0 if aa.road>2 and t.id!="K1" and (i==0 or i==d[4].size()-1) else 10)+int(aa.road)
				var bc: int=(1000 if not busy and i==0 and w.trains.values().any(func(existing):return existing.timetable.stops[0].block==b) else 0)+(0 if bb.lane==lane else 100)+(0 if not busy and b==block else 20)+(0 if bb.road>2 and t.id!="K1" and (i==0 or i==d[4].size()-1) else 10)+int(bb.road)
				return ac<bc)
			for candidate in candidates:
				if not w.graph.allows(candidate,d[3]):continue
				if i==0 and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,station,candidate,d[3]):continue
				var goal:={block=candidate,direction=d[3],s=preload("res://sim/berth_clearance.gd").marker(w,t,candidate,d[3])}
				if not stops.is_empty() and is_inf(w._stop_distance(stops[-1].block,d[3],stops[-1].position_m,goal,[])):continue
				block=candidate;break
			# Book an actual passenger face, rather than relying on the dispatcher
			# to repair a placeholder through-road stop after the service starts.
			if station.platform_details[block].platform_width<=0:
				for candidate in station.platform_tracks:
					if station.platform_details[candidate].platform_width<=0:continue
					var goal:={block=candidate,direction=d[3],s=preload("res://sim/berth_clearance.gd").marker(w,t,candidate,d[3])}
					if not stops.is_empty() and is_inf(w._stop_distance(stops[-1].block,d[3],stops[-1].position_m,goal,[])):continue
					block=candidate;break
				assert(station.platform_details[block].platform_width>0,"No reachable passenger face at "+station.code+" for "+t.id+" after "+str(stops))
			if i>0:
				if busy:minutes+=stops[-1].dwell_minutes+Busy.running_minutes(w,profile,stations[d[4][i-1]],station)
				else:minutes+=absf(station.s-stations[d[4][i-1]].s)/1000.0/(45.0 if t.id=="K1" else 75.0)*60.0+1.8
			stops.append({name=station.name,block=block,direction=d[3],minutes_from_origin=snappedf(minutes,.1),
				dwell_minutes=(0.0 if i==0 else Busy.dwell(profile,station.code)) if busy else (1.0 if t.id=="K1" else .5),position_m=preload("res://sim/berth_clearance.gd").marker(w,t,block,d[3])})
		t.path = [{edge=stops[0].block,dir=d[3]}]
		w.trains[t.id] = t
		var result := w.set_timetable(t.id,{name=d[1],departure=departures[t.id],day=1,stops=stops})
		assert(result.ok,str(result))
		w.place_train(t,stops[0].block,stops[0].position_m,d[3])
		t.automatic = true
		t.controller = -1.0
		if t.id!="K1" and (busy or w.trains.values().any(func(existing):return existing.id!=t.id and existing.timetable.stops[0].block==stops[0].block)):
			t.lifecycle = "scheduled"
			t.status = "Scheduled · prepares two minutes before departure"
	if busy: preload("res://sim/service_lifecycle.gd").update(w)
	return w
