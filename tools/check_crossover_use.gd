extends SceneTree
## Replays the shipped day from a recorded state (headless, no rendering) and
## counts how the dispatcher uses the station crossovers: diagonal traversals and
## stops on a platform road of the opposite line's side.
## Usage: <godot> --headless --path . --script res://tools/check_crossover_use.gd -- [--from=T042600] [--hours=2]
const Snapshot:=preload("res://sim/world_snapshot.gd")
func _initialize() -> void:
	var from:="T042600";var hours:=2.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):from=arg.trim_prefix("--from=")
		elif arg.begins_with("--hours="):hours=float(arg.trim_prefix("--hours="))
	var file:=FileAccess.open_compressed("res://data/timetables/round_the_clock/times/%s.bin"%from,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var restored:=Snapshot.restore(file.get_var());file.close()
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld=restored.world
	var crossings:={};var other_side:={};var last_edge:={}
	var lanes:={}
	for st in w.stations:
		for r in st.platform_tracks:lanes[r]=str(st.platform_details[r].get("lane",""))
	var single_both:={}
	for st in w.stations:
		if preload("res://sim/priority_dispatch.gd")._single_both(w,st):
			for r in st.platform_tracks:single_both[r]=true
	var start:=w.clock_seconds();var began:=Time.get_ticks_msec()
	while w.clock_seconds()-start<hours*3600.0:
		w.step(.5)
		for id in w.trains:
			var t: Train=w.trains[id]
			if t.lifecycle!="active" or t.path.is_empty():continue
			var edge: String=t.path[0].edge
			if edge==last_edge.get(id,""):continue
			last_edge[id]=edge
			if "_XOVER_" in edge:crossings[edge]=crossings.get(edge,[])+[id]
			if lanes.has(edge) and not single_both.has(edge) and lanes[edge] in ["D","U"]:
				var own:="D" if t.path[0].dir==1 else "U"
				if lanes[edge]!=own:other_side[edge]=other_side.get(edge,[])+[id]
	var events: Array=w.events.filter(func(e):return e.get("kind","") in ["spad","collision","derail","overrun"]) if "events" in w else []
	print("CROSSOVER_USE from=",from," hours=",hours," wall=",(Time.get_ticks_msec()-began)/1000.0,"s")
	print("  diagonals used: ",crossings.size()," traversals: ",crossings.values().reduce(func(a,b):return a+b.size(),0))
	for e in crossings:print("   ",e," ",crossings[e])
	print("  opposite-side roads entered: ",other_side.size())
	for e in other_side:print("   ",e," ",other_side[e])
	print("  safety events: ",events.size())
	quit()
