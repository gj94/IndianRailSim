extends SceneTree
## Profile the simulation from a saved busy network state, with the same
## dispatcher settings as the timetable trials. Prints wall time per phase.
##   --state=T090000  --dir=res://data/timetables/network_v2/times  --seconds=1200
const Times:=preload("res://persistence/railway_times.gd")

func _init() -> void:
	var state:="T090000";var dir:="res://data/timetables/network_v2/times";var seconds:=1200
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--state="):state=arg.trim_prefix("--state=")
		elif arg.begins_with("--dir="):dir=arg.trim_prefix("--dir=")
		elif arg.begins_with("--seconds="):seconds=int(arg.trim_prefix("--seconds="))
	var catalogue: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("catalogue.json")))
	var rows: Array=catalogue.states.filter(func(r):return r.id==state)
	if rows.is_empty():printerr("No state "+state);quit(1);return
	var loaded:=Times.load_state(rows[0],dir)
	if not loaded.ok:printerr(loaded.reason);quit(1);return
	var w: RailWorld=loaded.world
	if w.dispatcher().predictive.enabled or catalogue.get("dispatcher","")=="predictive":
		w.dispatcher().predictive.configure(true,false)
		w.dispatcher().predictive.offline_workers=4
	for t: Train in w.trains.values():t.automatic=true
	w.dispatcher().manual_service=""
	w.profile_enabled=not ("--no-phases" in OS.get_cmdline_user_args())
	var began:=Time.get_ticks_usec()
	var active_sum:=0
	for tick in seconds/2:
		w.step(2.0)
		active_sum+=w.active_trains().size()
	var wall:=(Time.get_ticks_usec()-began)/1000000.0
	var phases: Array=w.profile_usec.keys()
	phases.sort_custom(func(a,b):return w.profile_usec[a]>w.profile_usec[b])
	print("state %s  simulated %d s in %.1f s wall (%.1fx)  mean active %.1f" % [state,seconds,wall,seconds/wall,active_sum/float(seconds/2)])
	print("  look-ahead: %s" % str(w.lookahead_stats))
	for p in phases:print("  %-28s %8.2f s  %5.1f%%" % [p,w.profile_usec[p]/1e6,100.0*w.profile_usec[p]/1e6/wall])
	quit(0)
