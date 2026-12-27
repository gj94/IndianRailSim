extends "res://disruptions/chaos_kind.gd"
## Water over the track at a low place: rain that does not run off, or a burst canal bank. It rises, stands and falls; trains on
## every line there go through it slowly, and nothing is closed (docs/chaos-core.md). heavy_rain.gd is the long
## one, with a closure; this is over within Chaos.CAP.
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const HeavyRain := preload("res://disruptions/kinds/heavy_rain.gd")
const Lineside := preload("res://disruptions/lineside.gd")
const Line := preload("res://disruptions/blocked_line.gd")
const LocalWeather := preload("res://disruptions/local_weather.gd")
const KMH := 20.0
const DEEP_KMH := 10.0       # with water at the rail head, on a short piece of a double line only
const SHORT_PIECE := 500.0
const DRY := -.30            # metres over the rail head: under the sleepers, nothing to be seen
const PEAK := [-.12, .03]
const LOW := .5              # heavy_rain.lowest(): how far the water gathers there
const NO_GAP := 240.0        # the water comes, whether the limit could be put on by then or not

func id() -> String: return "chaos_flood"
func title() -> String: return "Water over the track"
func what() -> String: return "flood"
func odds(_w: RailWorld, how: Dictionary) -> float: return .6 + 2.4 * float(how.get("rain", 0.0))

func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	var e: Dictionary = w.graph.edges[leg.edge]
	if e.length < 250.0 or not SlowOrders.is_plain(w, leg.edge, 250.0, 40.0): return {}
	var low := HeavyRain.lowest(w, leg.edge)
	if low.edge != leg.edge or low.lies < LOW: return {}
	var s := clampf(_lowest_at(e), e.length * .25, e.length * .75)
	var metres := minf(rng.randf_range(80.0, 180.0), e.length * .45)
	# The water is one level surface: over every track there, and every one has to be fit for it.
	var tracks := Lineside.tracks_beside(w, leg.edge, s)
	var under := {}
	for at: float in [s - metres * .5, s, s + metres * .5]: under.merge(Lineside.tracks_beside(w, leg.edge, at))
	for edge: String in under:
		if not SlowOrders.is_plain(w, edge, 60.0, 40.0): return {}
	for edge: String in tracks:
		if not Lineside.on_structure(w, edge, tracks[edge], 80.0).is_empty(): return {}
	var side: int = Chaos.side_of(w, leg.edge, tracks)
	var peak := rng.randf_range(PEAK[0], PEAK[1])
	var like: Dictionary = how.get("like", {})
	var minutes := minf(float(how.get("most", 30.0)), rng.randf_range(15.0, 27.0)) if like.is_empty() else float(like.minutes)
	var wet := LocalWeather.rain(how.weather, HeavyRain._at(w, leg.edge), leg.clock) > .3 if not how.get("weather", {}).is_empty() else false
	var deep: bool = peak > -.02 and under.keys().all(func(x): return w.graph.edges[x].allowed_dir != 0 and w.graph.edges[x].length <= SHORT_PIECE)
	return {edge = leg.edge, s = s, dir = int(e.allowed_dir) if tracks.size() == 1 else 0, metres = metres, side = side if side != 0 else (1 if rng.randf() < .5 else -1), seed = rng.randi(),
		tracks = tracks, edges = under.keys(), peak = peak, kmh = DEEP_KMH if deep else KMH, burst = not wet, where = Places.words(w, leg.edge), minutes = minutes, lasts = minutes * .75}

static func _lowest_at(e: Dictionary) -> float:
	var at := 0
	for i in e.points.size(): if e.points[i].y < e.points[at].y: at = i
	return e.cum[at]

func hinders(w: RailWorld, place: Dictionary) -> String:
	for edge: String in place.edges:
		if w.occupancy().has(edge): return "a train is on it"
	return ""

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(15.0, 27.0)
func expected(run) -> float: return maxf(run.ends_at(), run.now())

func _why(run) -> String: return "water over the track" + (" from a burst canal bank" if run.place.get("burst", false) else "")

func begin(run) -> void:
	var p: Dictionary = run.place
	var long: float = run.ends_at() - run.now()
	run.stage = "rising"
	run.data.merge({since = run.now(), rise = long * .22, fall = long * .25, rises = -1.0, falls = -1.0, peak = p.peak, order = SlowOrders.order(p.edges, KMH, _why(run), p.where, run.ends_at())})
	run.data.falls = run.ends_at() - run.data.fall
	run.tell(["desk"], "Water is rising over the track %s%s. Trains go through it at %d km/h; a man is there and watches it." % [p.where, ": a canal bank has burst" if p.get("burst", false) else " after the rain", roundi(p.kmh)])
	run.tell(["passengers"], "Trains run slowly %s because of water on the track." % p.where, "", "info")
	tick(run)

func tick(run) -> void:
	var d: Dictionary = run.data
	var now: float = run.now()
	# The limit first, as soon as no train would be caught by it; then the water.
	var held := SlowOrders.hold(run, run.place.kmh if d.rises >= 0.0 and level(d, now) > -.1 else KMH)
	if d.rises < 0.0 and (held or now - run.state.began > NO_GAP): d.rises = now
	match run.stage:
		"rising":
			d.falls = maxf(d.falls, d.rises + d.rise + 60.0)
			if d.rises >= 0.0 and now >= d.rises + d.rise: _to(run, "water")
		"water":
			if now >= d.falls:
				var later := Chaos.longer(run, 480.0, run.state.began + Chaos.CAP * 60.0 - d.fall)
				if later > 0.0:
					d.falls = later
					run.tell(["desk"], "The water %s stands a little longer: until about %s." % [run.place.where, Chaos.time(later + d.fall)])
			d.falls = minf(d.falls, run.state.began + Chaos.CAP * 60.0 - d.fall)
			if now >= d.falls:
				_to(run, "falling")
				run.tell(["desk"], "The water %s is going down." % run.place.where, "", "info")
	run.state.ends = maxf(d.falls, now) + (d.fall if run.stage != "falling" else maxf(0.0, d.falls + d.fall - maxf(d.falls, now)))
	d.order.until = run.state.ends
	SlowOrders.tell_drivers(run)

func _to(run, stage: String) -> void:
	run.stage = stage
	run.data.since = run.now()

func open_early(run) -> void: run.finish()
func can_end(run) -> bool: return run.stage == "falling"
func end(run) -> void: run.tell(["driver", "desk", "passengers"], "The water %s is off the track. Trains run at line speed again." % run.place.where, "", "clear")

## Metres of its surface over the rail head at a moment, from the clock alone.
static func level(d: Dictionary, clock: float) -> float:
	if d.rises < 0.0: return DRY
	var up := smoothstep(0.0, 1.0, clampf((clock - d.rises) / maxf(1.0, d.rise), 0.0, 1.0))
	var down := smoothstep(0.0, 1.0, clampf((clock - d.falls) / maxf(1.0, d.fall), 0.0, 1.0))
	return lerpf(DRY, d.peak, up * (1.0 - down))

func ready(chaos, w: RailWorld, event: Dictionary) -> void: Line.boards(chaos, w, event, event.place.edges, event.place.kmh)

func sight(w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	row.water = DRY
	if run == null: return
	var d: Dictionary = run.data
	row.stage = run.stage
	row.since = d.since
	row.until = maxf(row.clock, d.rises + d.rise if run.stage == "rising" and d.rises >= 0.0 else (d.falls if run.stage != "falling" else run.ends_at()))
	row.water = level(d, row.clock)
	row.flags = Line.flags(w, event.place, row, "green")
	row.boards = Line.boards(run.control().chaos, w, event, event.place.edges, event.place.kmh)
