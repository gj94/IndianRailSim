extends SceneTree
## Lists recorded time states in which K1 is moving and another train on a
## nearby track, behind it and faster, will overtake it within ~3 minutes.
##   <godot> --headless --path . --script res://tools/find_overtakes.gd -- [--timetable=round_the_clock]
const Snapshot:=preload("res://sim/world_snapshot.gd")
func _initialize() -> void:
	var tt:="round_the_clock"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--timetable="):tt=arg.trim_prefix("--timetable=")
	var folder:="res://data/timetables/%s/times/"%tt
	for name in DirAccess.get_files_at(folder):
		if not name.ends_with(".bin"):continue
		var file:=FileAccess.open_compressed(folder+name,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		var restored:=Snapshot.restore(file.get_var());file.close()
		if not restored.ok or not restored.world.trains.has("K1"):continue
		var w: RailWorld=restored.world
		var k: Train=w.trains.K1
		if k.lifecycle!="active" or k.path.is_empty():continue
		var kp: Vector3=w.graph.position(k.path[0].edge,k.head_s)
		var kt: Vector3=w.graph.tangent(k.path[0].edge,k.head_s,k.path[0].dir)
		for id in w.trains:
			var t: Train=w.trains[id]
			if id=="K1" or t.lifecycle!="active" or t.path.is_empty():continue
			var p: Vector3=w.graph.position(t.path[0].edge,t.head_s)
			var tt2: Vector3=w.graph.tangent(t.path[0].edge,t.head_s,t.path[0].dir)
			if tt2.dot(kt)<.9:continue
			var rel:=p-kp
			var behind:=-rel.dot(kt)
			var lateral:=(rel-kt*rel.dot(kt)).length()
			if behind<-50 or behind>2500 or lateral>20:continue
			var gain:=t.speed-k.speed
			if gain<2:continue
			print("OVERTAKE %s %s K1=%.0f km/h %s=%.0f km/h behind=%.0f m lateral=%.1f eta=%.0f s"%[name,id,k.speed*3.6,id,t.speed*3.6,behind,lateral,behind/gain])
	quit()
