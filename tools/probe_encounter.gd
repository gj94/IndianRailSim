extends SceneTree
## Replays the shipped day from a five-minute state and reports every pass the
## skip's encounter detector would announce for one service, with where both
## trains really are. Usage:
##   godot --headless --path . --script res://tools/probe_encounter.gd -- --clock=17:25 --service=V008 [--minutes=6]
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Encounters := preload("res://sim/skip_encounters.gd")
const MapState := preload("res://sim/skip_map_state.gd")
func _initialize() -> void:call_deferred("run")
func where(w: RailWorld,t: Train) -> String:
	var p:=MapState.point(w,t.path[0].edge,t.head_s)
	var e: Dictionary=w.graph.edges[t.path[0].edge]
	var world_position:=w.graph.position(t.path[0].edge,t.head_s)
	return "%s on %s (chainage %s..%s) map x %.0f lateral %.0f | world position (%.0f, %.0f) | %.0f km/h depot='%s' lifecycle=%s"%[t.id,t.path[0].edge,str(e.get("chainage_start","none")),str(e.get("chainage_end","none")),p.x,p.y,world_position.x,world_position.z,t.speed*3.6,t.depot,t.lifecycle]
func run() -> void:
	var text:="17:25";var service:="V008";var minutes:=6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="):text=arg.trim_prefix("--clock=")
		if arg.begins_with("--service="):service=arg.trim_prefix("--service=")
		if arg.begins_with("--minutes="):minutes=int(arg.trim_prefix("--minutes="))
	var directory:="res://data/timetables/round_the_clock/times"
	var clock:=Clock.parse_time(text)
	var id:="T%06d"%roundi(clock)
	var restored: Dictionary=Times.load_state({id=id,file=id+".bin",clock=clock,sha256=FileAccess.get_sha256(directory.path_join(id+".bin"))},directory)
	if not restored.ok:print("PROBE load failed ",restored.get("reason",""));quit();return
	var w: RailWorld=restored.world
	w.dispatcher().predictive.asynchronous=false
	var own: Train=w.trains[service]
	print("PROBE start ",where(w,own))
	var detector:=Encounters.new()
	var steps:=minutes*60*5
	for i in steps:
		w.step(.2)
		if not w.trains.has(service) or w.trains[service].lifecycle!="active":break
		for event: Dictionary in detector.sample(w,service):
			var other: Train=w.trains[event.other]
			var a:=w.graph.position(own.path[0].edge,own.head_s);var b:=w.graph.position(other.path[0].edge,other.head_s)
			print("PROBE %s at %s: %s by %s (%s); really %.1f km apart"%[event.kind,"%02d:%02d:%02d"%[int(w.clock_seconds())/3600,int(w.clock_seconds())%3600/60,int(w.clock_seconds())%60],service,event.other,event.name,a.distance_to(b)/1000.0])
			print("PROBE    own   ",where(w,own))
			print("PROBE    other ",where(w,other))
	print("PROBE end ",where(w,own))
	quit()
