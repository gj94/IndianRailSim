extends SceneTree
## Every signal's siting on the whole map, as the game places it (game/signal_post_place.gd,
## docs/signal-siting.md), checked against Indian Railways practice:
##   - every head stands beside its own line (on the left, or on the right with the arrow
##     marker) or hangs from a gantry or bracket to the left of it;
##   - no head is nearer another line than its own;
##   - no two heads (or posts, or gantry uprights) stand within 1.2 m of each other;
##   - every head, post and upright keeps its distance from every track centre (the gauge
##     itself, vertex by vertex, is tools/survey_lineside_clearance.gd --kinds=signal).
## Prints counts by kind of placement, every gantry, right-hand signal and bracket (with
## --list), and every violation. Exit code 0 when there are none.
##   <godot> --headless --path . --script res://tools/survey_signal_posts.gd [-- --list] [--at=TUVR,HAD]
## 7 Dec 2026: Turavur's S1 stood inside S3 (43 such pairs on the map), first rule.
const Place := preload("res://game/signal_post_place.gd")

func _initialize() -> void:
	var list := false
	var at := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a == "--list": list = true
		elif a.begins_with("--at="): at = a.substr(5).split(",", false)
	var began := Time.get_ticks_msec()
	var w: RailWorld = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var g = w.graph
	var idx = Place.index(g)
	var places: Dictionary = Place.placements(g, idx, w.signals)
	print("SITING %d signals placed in %d ms" % [places.size(), Time.get_ticks_msec() - began])
	var result := check(w, idx, places)
	var counts: Dictionary = result.counts
	var kinds: Array = counts.keys()
	kinds.sort()
	for kind: String in kinds: print("SITING kind %-8s %d" % [kind, counts[kind]])
	print("SITING gantries %d (heads on them %d), right-hand posts with the arrow %d, brackets %d" % [result.gantries.size(), int(counts.get("gantry", 0)), int(counts.get("right", 0)), int(counts.get("bracket", 0))])
	for sid: String in _sorted(places):
		var place: Dictionary = places[sid]
		var station := _station(w, w.signals[sid])
		if not at.is_empty() and not station in at: continue
		if list or not at.is_empty():
			if place.kind != "left" or not at.is_empty():
				var extra := ""
				if place.has("structure"): extra = " structure %s uprights %s" % [place.structure.kind, str(place.structure.uprights)]
				print("SITING %-24s %-8s %-5s head %+.2f m across %+.2f along, lift %.2f%s%s" % [sid, place.kind, station, place.head.x, place.head.y, place.lift, " ARROW" if place.arrow != 0.0 else "", extra])
	for v: String in result.violations: print("SITING VIOLATION ", v)
	print("SITING total %d violations (%d ms)" % [result.violations.size(), Time.get_ticks_msec() - began])
	quit(0 if result.violations.is_empty() else 1)

static func _sorted(d: Dictionary) -> Array:
	var keys := d.keys(); keys.sort(); return keys

## The checks, shared with tests/test_signal_post_place.gd: {counts, gantries, violations}.
static func check(w: RailWorld, idx: Dictionary, places: Dictionary) -> Dictionary:
	var g = w.graph
	var counts := {}
	var gantries := {}
	var violations := []
	var points := []
	for sid: String in _sorted(places):
		var sig: Dictionary = w.signals[sid]
		var place: Dictionary = places[sid]
		counts[place.kind] = int(counts.get(place.kind, 0)) + 1
		if place.kind == "cramped": violations.append("%s: no proper place (cramped, room %.2f m)" % [sid, float(place.get("room", 0.0))])
		var head := Place.head_at(g, sig, place)
		var across: float = place.head.x
		var own: float = absf(across)
		var other: float = Place.nearest_other(g, idx, sig, head)
		# Beside its own line: left, or right with the arrow.
		if across < 0.0 and place.arrow == 0.0: violations.append("%s: on the right of its line without the arrow" % sid)
		if across > 0.0 and place.arrow != 0.0: violations.append("%s: on the left of its line with an arrow" % sid)
		if own > Place.HUNG_SIDE + .05: violations.append("%s: %.2f m from its own line, not beside it" % [sid, own])
		# Never nearer another line than its own.
		if other < own - .05: violations.append("%s: %.2f m from another line, %.2f m from its own" % [sid, other, own])
		# Clear of the gauge.
		if place.post:
			var need: float = Place.CLEAR if place.lift == 0.0 else Place.TALL_SIDE
			if other < need - Place.TOLERANCE - .005: violations.append("%s: post %.2f m from another track (needs %.2f)" % [sid, other, need])
			if own < need - Place.TOLERANCE - .005: violations.append("%s: post %.2f m from its own track (needs %.2f)" % [sid, own, need])
		else:
			if minf(other, own) < Place.HUNG_CLEAR - Place.TOLERANCE - .005: violations.append("%s: hung head %.2f m from a track (needs %.2f)" % [sid, minf(other, own), Place.HUNG_CLEAR])
			if not place.has("lead") and not place.has("structure"): violations.append("%s: hung head with nothing to hang from" % sid)
		points.append({sid = sid, p = head, what = "head"})
		if place.has("structure"):
			var fr := Place.frame(g, sig)
			if place.structure.kind == "gantry": gantries[sid] = place.structure
			for x: float in place.structure.uprights:
				var u: Vector3 = fr.p + fr.l * (place.head.x + x) + fr.f * place.head.y
				# (Where it stands: behind the signal's own line, from BEAM_FRONT to BEAM_BACK, as the rules place it.)
				var gap := INF
				for a: float in Place.UPRIGHT_ALONG: gap = minf(gap, Place.nearest(idx, u + fr.f * a))
				if gap < Place.UPRIGHT_CLEAR - Place.TOLERANCE - .005: violations.append("%s: upright %.2f m from a track" % [sid, gap])
				points.append({sid = sid, p = u, what = "upright"})
	# Members of a gantry must have its lead's structure.
	for sid: String in places:
		var place: Dictionary = places[sid]
		if place.has("lead") and not places[place.lead].has("structure"): violations.append("%s: its gantry's lead %s has no structure" % [sid, place.lead])
	# No two things within 1.2 m in plan.
	var cells := {}
	for i in points.size():
		var p: Vector3 = points[i].p
		var c := Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))
		if not cells.has(c): cells[c] = []
		cells[c].append(i)
	for i in points.size():
		var a: Dictionary = points[i]
		var c := Vector2i(floori(a.p.x / 4.0), floori(a.p.z / 4.0))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for j: int in cells.get(c + Vector2i(dx, dz), []):
					if j <= i: continue
					var b: Dictionary = points[j]
					var d := Vector2(a.p.x - b.p.x, a.p.z - b.p.z).length()
					if d < Place.APART - .01: violations.append("%s %s and %s %s stand %.2f m apart" % [a.sid, a.what, b.sid, b.what, d])
	return {counts = counts, gantries = gantries, violations = violations}

static func _station(w: RailWorld, sig: Dictionary) -> String:
	var at: Vector3 = w.graph.position(sig.edge, sig.s)
	var best := ""; var gap := INF
	for st: Dictionary in w.stations:
		var d: float = Vector2(st.origin.x - at.x, st.origin.z - at.z).length()
		if d < gap: gap = d; best = str(st.code)
	return best if gap < 2500.0 else "-"
