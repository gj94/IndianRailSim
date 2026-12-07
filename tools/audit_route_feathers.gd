extends SceneTree
## Audit of junction route indicators on the Kerala map (display only).
## Lists facing points no signal reads over, points whose reverse road runs
## straighter than the normal one (the feather would then be lit on the
## straight road), and the feathers per signal.
## Run: godot --headless --path . --script res://tools/audit_route_feathers.gd [-- --list]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Feathers := preload("res://sim/route_feathers.gd")

func _init() -> void:
	var w: RailWorld = Kerala.build()
	var g: TrackGraph = w.graph
	var covered := {}
	var feathered := 0
	var positions := {}
	var signals_with := 0
	for sid in w.signals:
		var any := false
		for option in w.route_options(sid):
			for entry in option.edges:
				if entry.switch != "" and entry.edge != g.switches[entry.switch].trunk:covered[entry.switch] = true
			var f := Feathers.for_route(w, sid, option.destination)
			if f.is_empty():continue
			feathered += 1;any = true
			var key := "%s %d" % [f.side, f.position]
			positions[key] = positions.get(key, 0) + 1
			if "--list" in OS.get_cmdline_user_args():print("FEATHER %s -> %s: %s %d at %s (%.0f m)" % [sid, option.destination, f.side, f.position, f.switch, f.distance])
		if any:signals_with += 1
	var uncovered := []
	var straighter := []
	for sw_id in g.switches:
		if not covered.has(sw_id):uncovered.append(sw_id)
		var sw: Dictionary = g.switches[sw_id]
		if _turn(g, sw_id, sw.reverse) + 0.02 < _turn(g, sw_id, sw.normal):straighter.append(sw_id)
	print("SWITCHES %d; facing points read over by no signal: %d" % [g.switches.size(), uncovered.size()])
	for sw_id in uncovered:print("  UNCOVERED %s (trunk %s)" % [sw_id, g.switches[sw_id].trunk])
	print("Reverse road straighter than normal: %d" % straighter.size())
	for sw_id in straighter:print("  STRAIGHTER %s reverse %.1f deg, normal %.1f deg (normal %s, reverse %s)" % [sw_id, rad_to_deg(_turn(g, sw_id, g.switches[sw_id].reverse)), rad_to_deg(_turn(g, sw_id, g.switches[sw_id].normal)), g.switches[sw_id].normal, g.switches[sw_id].reverse])
	print("Signals with a feather: %d; diverging routes: %d; by side and position: %s" % [signals_with, feathered, positions])
	quit()

## Angle (radians) between the trunk's heading into the point and a branch's
## heading 40 m beyond it.
func _turn(g: TrackGraph, sw_id: String, branch: String) -> float:
	var trunk: Dictionary = g.edges[g.switches[sw_id].trunk]
	var tdir := 1 if trunk.b == sw_id else -1
	var into := g.tangent(trunk.id, g.exit_s(trunk.id, tdir) - tdir * 0.1, tdir)
	var e: Dictionary = g.edges[branch]
	var dir := 1 if e.a == sw_id else -1
	var start := g.entry_s(branch, dir)
	var out := g.position(branch, start + dir * minf(40.0, float(e.length))) - g.position(branch, start)
	into.y = 0.0;out.y = 0.0
	return into.normalized().angle_to(out.normalized())
