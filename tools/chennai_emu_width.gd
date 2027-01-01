extends SceneTree
## Which tracks a suburban EMU (3.658 m wide) locks against each other that the list for all trains
## (sim/track_fouling.gd, bodies of 3.29 m) leaves free. It only measures; what the game keeps of it is
## `measure_wide` there.
##   <godot> --headless --path . --script res://tools/chennai_emu_width.gd [-- --all --out=<file>]
## The railway is the one with the line into Chennai; `--all` prints the old part of it too.
## An EMU passing any other train needs the mean of the two half widths; two EMUs need the EMU's. On a curve a
## coach swings out by its length: the rule reckons with the LHB coach (23.54 m); the last list takes the EMU's own
## (20.726 m, bogies 14.630 m apart), which swings out a third less.
const Fouling := preload("res://sim/track_fouling.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
var _out := PackedStringArray()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	Kerala.chennai_line = false
	var before := {}
	for id: String in Kerala.build(true).graph.edges: before[id] = true
	Kerala.chennai_line = true
	var graph = Kerala.build(true).graph
	Kerala.chennai_line = false
	var today := measure(graph, Fouling.HALF)
	var emu := Stock.half_width("emu_chn")
	_say("tracks %d, of them new with the Chennai line %d; places locked today %d" % [graph.edges.size(), graph.edges.size() - before.size(), today.size()])
	for item in [["EMU beside another train", (emu + Fouling.HALF) * .5, false], ["EMU beside EMU", emu, false], ["EMU beside EMU, swinging out as an EMU does", emu, true]]:
		var half: float = item[1]
		var rows := measure(graph, half, item[2])
		var fresh := []; var longer := []; var old := 0
		for r: Dictionary in rows:
			if before.has(r.a) and before.has(r.b) and not "--all" in args: old += 1; continue
			var same := today.filter(func(q): return q.a == r.a and q.b == r.b and q.a0 < r.a1 and r.a0 < q.a1)
			if same.is_empty(): fresh.append(r)
			else:
				var had: float = same.reduce(func(most, q): return maxf(most, q.a1 - q.a0), 0.0)
				if r.a1 - r.a0 > had + .5: r.had = had; longer.append(r)
		_say("\n%s: needs %.2f m on straight track (today's rule %.2f)" % [item[0], 2.0 * (half + Fouling.MARGIN), 2.0 * (Fouling.HALF + Fouling.MARGIN)])
		_say("  rows %d; on the new line: locked anew %d, longer than today %d" % [rows.size(), fresh.size(), longer.size()])
		fresh.sort_custom(func(p, q): return p.apart < q.apart)
		for r: Dictionary in fresh: _say("  NEW    %-26s %7.1f-%-7.1f  %-26s %7.1f-%-7.1f  %.2f m apart%s" % [r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart, _points(graph, r)])
		for r: Dictionary in longer: _say("  LONGER %-26s %7.1f-%-7.1f  %-26s %7.1f-%-7.1f  %.2f m apart, %.0f m instead of %.0f%s" % [r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart, r.a1 - r.a0, r.had, _points(graph, r)])
		var shut := Fouling.roads_too_close(rows.filter(func(r): return not (before.has(r.a) and before.has(r.b))))
		_say("  station roads that would close each other over more than 100 m: %d" % shut.size())
		for r: Dictionary in shut: _say("    %s and %s over %.0f m, %.2f m apart" % [r.a, r.b, minf(r.a1 - r.a0, r.b1 - r.b0), r.apart])
	for a in args:
		if a.begins_with("--out="): FileAccess.open(a.trim_prefix("--out="), FileAccess.WRITE).store_string("\n".join(_out) + "\n")
	quit()

## The rule's own search with another body; `own_length`: swinging out on curves as an EMU does.
static func measure(graph, half: float, own_length: bool = false) -> Array:
	return Fouling.measure(graph, [half, Fouling.WIDE_BODY[1], Fouling.WIDE_BODY[2]] if own_length else [half, Fouling.LONG, Fouling.PIVOTS])

func _points(graph, r: Dictionary) -> String:
	var held: bool = Fouling.by_points(graph, r.a, (r.a0 + r.a1) * .5) and Fouling.by_points(graph, r.b, (r.b0 + r.b1) * .5)
	return ", at points" if held else ", clear of points" if not Fouling.by_points(graph, r.a, (r.a0 + r.a1) * .5) and not Fouling.by_points(graph, r.b, (r.b0 + r.b1) * .5) else ", one by points"

func _say(text: String) -> void:
	_out.append(text); print(text)
