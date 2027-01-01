extends SceneTree
## Which moves between Chengalpattu and Beach the real width of the suburban EMU would forbid at the same time that today's
## list allows (docs/chennai/emu.md "Width"). It only measures: rule, lists and railway stay as they are.
##   <godot> --headless --path . --script res://tools/chennai_emu_moves.gd [-- --out=<file>]
## For every place of tools/chennai_emu_width.gd that is new or longer: the pairs of routes over it that share no track, no
## points and no place of today's list; and whether an EMU standing in its platform would hold the place.
const Fouling := preload("res://sim/fouling.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Width := preload("res://tools/chennai_emu_width.gd")
const Line := preload("res://tests/test_chennai_line.gd")
const SOUTH := ["CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR", "PRGL", "TBM", "MBM", "MS", "MSB"]
var _out := PackedStringArray()
var w: RailWorld
var plain: Array # the list for all trains

func _initialize() -> void:
	Line.on(); w = Kerala.build(true); Line.off()
	plain = Width.Fouling.of(w.graph)
	var today := Fouling.index(w, plain)
	var emu := Stock.half_width("emu_chn")
	for item in [["EMU beside another train", (emu + Width.Fouling.HALF) * .5, false], ["EMU beside EMU, swinging out as an EMU does", emu, true]]:
		_say("\n" + item[0]); look(today, Width.measure(w.graph, item[1], item[2]))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): FileAccess.open(a.trim_prefix("--out="), FileAccess.WRITE).store_string("\n".join(_out) + "\n")
	quit()

func look(today: Dictionary, wide: Array) -> void:
	var index := Fouling.index(w, wide)
	var names_now := _names(plain); var names_then := _names(wide)
	var routes := []
	for sid: String in w.signals:
		if not here(w.signals[sid].edge): continue
		for o: Dictionary in w.route_options(sid):
			w._fouls = today; var now := Fouling.places(w, w.signals[sid], o.edges)
			w._fouls = index; var then := Fouling.places(w, w.signals[sid], o.edges)
			var uses := {}
			for e: Dictionary in o.edges:
				uses[e.edge] = true
				if str(e.switch) != "": uses["points " + str(e.switch)] = true
			routes.append({sid = sid, edges = o.edges, uses = uses, today = now.map(func(p): return names_now[_name(p)]), then = then.map(func(p): return names_then[_name(p)])})
	_say("routes looked at %d, places of the wide list %d" % [routes.size(), wide.size()])
	var free_now: Array = w.automatic_signals.filter(func(s): return here(w.signals[s].edge))
	w._fouls = index; var held := Fouling.to_be_cleared(w)
	_say("automatic signals here %d, of them no longer automatic with the wide list: %d %s" % [free_now.size(), free_now.filter(func(s): return s in held).size(), free_now.filter(func(s): return s in held)])
	var all_held: Array = w.automatic_signals.filter(func(s): return s in held)
	_say("automatic signals on the whole railway %d, of them no longer automatic: %d %s" % [w.automatic_signals.size(), all_held.size(), all_held])
	_say("roads that count as one, today %s, wide %s" % [today.get("as_one", {}), index.as_one])
	var total := 0
	for i in wide.size():
		var r: Dictionary = wide[i]
		if not here(r.a) or not here(r.b): continue
		var same: Array = plain.filter(func(q): return q.a == r.a and q.b == r.b and q.a0 < r.a1 and r.a0 < q.a1)
		var had: float = same.reduce(func(most, q): return maxf(most, q.a1 - q.a0), 0.0)
		if not same.is_empty() and r.a1 - r.a0 <= had + .5: continue
		var one: Array = routes.filter(func(q): return [i, 0] in q.then)
		var two: Array = routes.filter(func(q): return [i, 1] in q.then)
		var pairs := {}
		for p: Dictionary in one:
			for q: Dictionary in two:
				if p.sid == q.sid or p.uses.keys().any(func(k): return q.uses.has(k)): continue
				if p.today.any(func(k): return [k[0], 1 - k[1]] in q.today): continue
				pairs["%s  with  %s" % [_told(p), _told(q)]] = true
		var stand := []
		for side: Array in [["a", "a0", "a1"], ["b", "b0", "b1"]]:
			var was := []
			for q: Dictionary in same: was.append_array(_stands(q[side[0]], q[side[1]], q[side[2]]))
			var more: Array = _stands(r[side[0]], r[side[1]], r[side[2]]).filter(func(k): return k not in was)
			if not more.is_empty(): stand.append("; standing on %s now holds it: %s" % [r[side[0]], ", ".join(more)])
		total += pairs.size()
		_say("%s %s %.0f-%.0f / %s %.0f-%.0f, %.2f m apart: %d pairs of routes%s" % ["LONGER" if had > 0.0 else "NEW   ", r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart, pairs.size(),
"".join(stand)])
		for t: String in pairs: _say("      " + t)
	_say("pairs in all %d" % total)

static func here(edge: String) -> bool:
	return edge.get_slice("_", 0) in SOUTH or edge.get_slice("_", 0) in Line.SUBURBAN
## A place as sim/fouling.gd has it on one track: which row of the list it is, and which side of it.
static func _name(p: Array) -> Array: return [str(p[2]), snappedf(p[3], .01), snappedf(p[4], .01), snappedf(p[0], .01), snappedf(p[1], .01)]
static func _names(rows: Array) -> Dictionary:
	var out := {}
	for i in rows.size():
		var r: Dictionary = rows[i]
		out[_name([r.a0, r.a1, r.b, r.b0, r.b1])] = [i, 0]
		out[_name([r.b0, r.b1, r.a, r.a0, r.a1])] = [i, 1]
	return out
func _told(q: Dictionary) -> String:
	return "%s > %s" % [w.signals[q.sid].edge, " ".join(q.edges.map(func(e): return e.edge))]

## The trains that hold these metres while they stand at the platform of this road, or run onto them without asking for a
## route: from the tail as the game stops them to the next signal ahead (sim/fouling.gd `reaches`).
func _stands(edge: String, from: float, to: float) -> Array:
	var out := []
	if not w.stations.any(func(s): return edge in s.platform_tracks): return out
	for stock: String in ["emu_chn", "lhb"]:
		var t := Train.new("T", 1); Stock.configure(t, stock, "")
		for dir: int in [1, -1]:
			if not w.graph.allows(edge, dir): continue
			var head := Berth.marker(w, t, edge, dir); var ahead := head
			var starters: Array = w._signals_on.get(w._key(edge, dir), []).map(func(s): return float(w.signals[s].s)).filter(func(s): return (s - head) * dir >= 0.0)
			if not starters.is_empty(): ahead = starters.min() if dir > 0 else starters.max()
			var tail := head - dir * t.length
			if from < maxf(tail, ahead) and to > minf(tail, ahead): out.append("%s %s" % [stock, "+" if dir > 0 else "-"])
	return out

func _say(text: String) -> void:
	_out.append(text); print(text)
