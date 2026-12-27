extends "res://disruptions/kinds/animals_on_line.gd"
## Cattle on the line on the player's way (animals_on_line.gd), over within Chaos.CAP. When the player's own train comes they
## are on the line, if they can still get off in time; at the end they walk off for good, and the caution is taken off
## with them (docs/chaos-core.md).
const Chaos := preload("res://disruptions/chaos.gd")
const HERD := 36.0           # metres of track they stand about on
const GONE_BY := 27.0 * 60.0

func id() -> String: return "chaos_cattle"
func title() -> String: return "Cattle on the line"
func what() -> String: return "cattle"
func weight(_w: RailWorld) -> float: return 0.0
func odds(w: RailWorld, _how: Dictionary) -> float: return .6 if Lineside.dark(w) else 1.0
func longest() -> float: return Chaos.CAP * 60.0
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(10.0, 25.0)
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary: return preload("res://disruptions/chaos_kind.gd").ahead(self, w, ctx, 2500.0)

func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	if not _open(w, leg.edge) or _forest(w).has(leg.edge): return {}
	var s: float = w.graph.edges[leg.edge].length * rng.randf_range(.2, .8)
	if not Lineside.on_structure(w, leg.edge, s, 200.0).is_empty(): return {}
	var made := place(w, leg.edge, s, "cattle", rng.randf_range(400.0, 700.0), rng.randi_range(3, 7))
	var side: int = Chaos.side_of(w, leg.edge, made.tracks)
	var like: Dictionary = how.get("like", {})
	made.merge({s = s, dir = int(w.graph.edges[leg.edge].allowed_dir) if made.tracks.size() == 1 else 0, side = side if side != 0 else (1 if rng.randf() < .5 else -1), seed = rng.randi(), herd = HERD,
		minutes = minf(float(how.get("most", 30.0)), minutes(rng)) if like.is_empty() else float(like.minutes)})
	made.lasts = made.minutes
	return made

func hinders(_w: RailWorld, _place: Dictionary) -> String: return ""

func begin(run) -> void:
	super(run)
	run.data.merge({since = run.now(), was = false, side = int(run.place.side)}, true)

func tick(run) -> void:
	var d: Dictionary = run.data
	if run.now() >= run.ends_at():
		var later := Chaos.longer(run, 480.0, run.state.began + GONE_BY)
		if later > 0.0: run.state.ends = later
	if run.lasted() >= GONE_BY: run.state.ends = minf(run.state.ends, run.now())
	super(run)
	if d.on != d.was: d.was = d.on; d.since = run.now()

## Once for the player's own train they are on the line when he comes, whatever the others met.
func _step_on(run, rows: Array, sight_: float) -> void:
	super(run, rows, sight_)
	var d: Dictionary = run.data
	if d.on or run.now() >= run.ends_at() or run.control().chaos == null: return
	var own: String = run.control().chaos.whose(run.number()).service
	for row in rows:
		if row[0].id != own or row[2].has("mine") or row[2].get("seen", false) or row[1] > sight_ + 700.0: continue
		if not rows.all(func(r): return r[1] > maxf(sight_, Lineside.to_stop(r[0]) + 300.0) or r[1] < -r[0].length - 50.0): return
		row[2].mine = true
		d.merge({on = true, came = true, off_at = -1.0, patience = -1.0}, true)

## Its time is up: they are off the line, the man who drove them says so, and that is that.
func _clear(run) -> void:
	if not run.data.on: run.stage = "clear"

## Before those who stand there, when they go; else when the caution is taken off.
func expected(run) -> float:
	var d: Dictionary = run.data
	return maxf(run.now(), (d.off_at if d.off_at >= 0.0 else (d.patience if d.patience >= 0.0 else run.ends_at())) if d.on else run.ends_at())

func open_early(run) -> void:
	run.state.ends = run.now()
	run.data.off_at = run.now()

func sight(_w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	row.count = int(event.place.count); row.leaves_at = -1.0; row.whistling = []
	if run == null: return
	var d: Dictionary = run.data
	row.stage = "on" if d.on else "off"
	row.since = d.since
	row.until = maxf(row.clock, d.off_at if d.on and d.off_at >= 0.0 else run.ends_at())
	row.leaves_at = d.off_at if d.on else -1.0
	var seen := scene(run)
	if not seen.is_empty(): row.whistling = seen[0].whistling
