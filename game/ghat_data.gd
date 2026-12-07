extends RefCounted
## The Walayar ghat's rendering extras (data/routes/kerala_palakkad/ghat.json, with the
## Palakkad line's gradients and level crossings from its line file), read once on the
## first scenery builder thread that asks (a mutex guards the load; afterwards read-only)
## and kept by global chainage: an (axis, s) of ghat.json becomes 400 000 * slot + s
## (axis "main" is the Palakkad line, slot 2; "splitN" line B's legs, slot N), the same
## numbers as the scenery's rail segments (game/geographic_data.gd, sim/line_frames.gd).
## docs/ghat-works.md.
const GHAT := "res://data/routes/kerala_palakkad/ghat.json"
const LINE := "res://data/routes/kerala_coast/lines/palakkad.json"
const SLOT_BASE := 400000.0
const MAIN_SLOT := 2
## Where the ghat works stand (global chainage): the main axis from the first split to
## beyond Madukkarai, and every line-B leg. Anything else is not the ghat: no work at all.
const MAIN_FROM := 57000.0
const MAIN_TO := 83500.0
const BORDER_S := 69381.0 # the state border on the main axis (ghat.json state_border)

static var _lock := Mutex.new()
static var _data: Dictionary = {}

static func base(axis: String) -> float:
	if axis=="main":return SLOT_BASE*MAIN_SLOT
	if axis.begins_with("split"):return SLOT_BASE*int(axis.substr(5))
	return -1.0

## True when a global chainage lies where the ghat works may stand.
static func in_ghat(g: float) -> bool:
	var slot:=int(floor((g+20000.0)/SLOT_BASE)) if g>=380000.0 else 0
	if slot==MAIN_SLOT:
		var s:=g-SLOT_BASE*MAIN_SLOT
		return s>=MAIN_FROM and s<=MAIN_TO
	return slot>=7 and slot<=9

## 0 on the Kerala side, 1 in Tamil Nadu (line A east of the border, line B beyond
## the border on split 8, all of split 9). Chainage only: the rain-shadow dryness.
static func tamil_nadu(g: float) -> float:
	var slot:=int(floor((g+20000.0)/SLOT_BASE)) if g>=380000.0 else 0
	var s:=g-SLOT_BASE*slot
	if slot==MAIN_SLOT:return clampf((s-BORDER_S+300.0)/900.0,0,1)
	if slot==8:return clampf((s-2094.7)/900.0,0,1)
	if slot==9:return 1.0
	return 0.0

static func get_data() -> Dictionary:
	_lock.lock()
	if _data.is_empty():_data=_load()
	_lock.unlock()
	return _data

static func _load() -> Dictionary:
	var out:={ok=false,cuttings=[],banks=[],fences=[],towers=[],boards=[],lamps=[],underpasses=[],ramps=[],gradients=[],crossings=[],forests=[],alarm=-1.0}
	if not FileAccess.file_exists(GHAT):return out
	var ghat=JSON.parse_string(FileAccess.get_file_as_string(GHAT))
	if not ghat is Dictionary:return out
	out.ok=true
	for e: Dictionary in ghat.get("earthworks",[]):
		var b:=base(str(e.axis))
		if b<0:continue
		var entry:={g0=b+float(e.start),g1=b+float(e.end),depth=float(e.max_depth_m),material=str(e.material)}
		if not in_ghat((entry.g0+entry.g1)*.5):continue
		if e.kind=="cutting":out.cuttings.append(entry)
		else:out.banks.append(entry)
	for st: Dictionary in ghat.get("forest_stretches",[]):
		var b:=base(str(st.axis))
		if b<0:continue
		out.forests.append({g0=b+float(st.start),g1=b+float(st.end),kind=str(st.kind)})
	var el: Dictionary=ghat.get("elephants",{})
	for f: Dictionary in el.get("fences",[]):
		var b:=base(str(f.axis))
		if b<0:continue
		out.fences.append({g0=b+float(f.start),g1=b+float(f.end),kind=str(f.kind),height=float(f.get("height_m",1.5)),sides=str(f.get("sides","both")),width=float(f.get("width_m",2.5))})
	for t: Dictionary in el.get("camera_towers",[]):
		var b:=base(str(t.axis))
		if b<0:continue
		out.towers.append({g=b+float(t.s),side=str(t.get("side","north")),height=float(t.get("height_m",15))})
	for u: Dictionary in el.get("underpasses",[]):
		var b:=base(str(u.get("axis","split%d" % int(u.get("split_slot",8)))))
		if b<0:continue
		out.underpasses.append({g=b+float(u.s),span=float(u.get("span_m",18.3)),clear=float(u.get("clear_height_m",6.0))})
	for r: Dictionary in el.get("ramps",[]):
		var b:=base(str(r.axis))
		if b<0:continue
		out.ramps.append({g0=b+float(r.start),g1=b+float(r.end),count=int(r.get("count_each_side",3))})
	for l: Dictionary in el.get("solar_lamps",[]):
		var b:=base(str(l.axis))
		if b<0:continue
		# Spacing given, or "both sides, every 30-40 m" at the lit cuttings.
		var both:=not l.has("spacing_m")
		out.lamps.append({g0=b+float(l.start),g1=b+float(l.end),spacing=float(l.get("spacing_m",35.0)),both=both})
	for board: Dictionary in el.get("boards",[]):
		var b:=base(str(board.axis))
		if b<0:continue
		out.boards.append({g=b+float(board.s),kind=str(board.kind)})
	# The line file: gradients (for the gradient posts) and level crossings (the alarm one).
	if FileAccess.file_exists(LINE):
		var line=JSON.parse_string(FileAccess.get_file_as_string(LINE))
		if line is Dictionary:
			_gradients(out,"main",line.get("gradients",[]))
			for split: Dictionary in line.get("splits",[]):
				_gradients(out,"split%d" % int(split.slot),split.get("gradients",[]))
			var kjkd:=-1.0;var wra:=-1.0
			for station: Dictionary in line.get("stations",[]):
				if str(station.get("code",""))=="KJKD":kjkd=float(station.s)
				if str(station.get("code",""))=="WRA":wra=float(station.s)
			for lc: Dictionary in line.get("level_crossings",[]):
				var b:=base(str(lc.get("on","main")))
				if b<0:continue
				var g:=b+float(lc.s)
				if not in_ghat(g):continue
				out.crossings.append(g)
				# The honeybee-alarm crossing between Kanjikode and Walayar (TNM21; which one is not
				# stated): the first such crossing, on line A between the two stations, else line B's.
				var on_a: bool=str(lc.get("on","main"))=="main" and float(lc.s)>kjkd and float(lc.s)<wra
				var on_b: bool=str(lc.get("on",""))=="split7"
				if out.alarm<0 and (on_a or on_b):out.alarm=g
	return out

## Gradient posts where the grade changes (the line's 500 m profile) inside the ghat.
static func _gradients(out: Dictionary,axis: String,rows: Array) -> void:
	var b:=base(axis)
	for i in range(1,rows.size()):
		var g:=b+float(rows[i].start)
		if not in_ghat(g):continue
		var before:=float(rows[i-1].grade_permille);var after:=float(rows[i].grade_permille)
		if absf(after-before)<1.5:continue
		out.gradients.append({g=g,before=before,after=after})

## Entries of a list whose range [g0, g1] (or point g) meets [a, b].
static func within(list: Array,a: float,b: float,margin: float=0.0) -> Array:
	var found:=[]
	for e: Dictionary in list:
		var lo: float=float(e.g0) if e.has("g0") else float(e.g)
		var hi: float=float(e.g1) if e.has("g1") else float(e.g)
		if hi+margin>=a and lo-margin<=b:found.append(e)
	return found
