extends RefCounted
## The scenery's builder threads read a table of models that is closed after the set-up (docs/thread-audit.md).

class Errors extends Logger:
	var found := []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array) -> void:
		if error_type!=ERROR_TYPE_WARNING:found.append("%s %s:%d %s" % [rationale if not rationale.is_empty() else code,file,line,function])
	func _log_message(_message: String, _error: bool) -> void:
		pass

## As in play: the whole set-up of the scenery, which closes the table of models, then stations, the tiles beside them with and without detail
## and the far land built on a thread of their own. An older tree asked for there is not in the
## table, and the builder's try to load it was an engine error and a missing tree (27 Dec 2026, Kayamkulam).
func test_builders_find_every_model_once_the_table_is_closed() -> Variant:
	var w: RailWorld=preload("res://sim/layouts/kerala_coast.gd").build()
	w.trains.clear()
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	stand_in.path=[{edge=w.stations[0].platform_tracks[0],dir=1}];stand_in.head_s=100.0
	w.trains[stand_in.id]=stand_in
	var tree: SceneTree=Engine.get_main_loop()
	var view=preload("res://game/geographic_world.gd").new()
	view.selected_train=stand_in.id
	var stage:=Node3D.new();tree.root.add_child(stage)
	view.build(w,stage)
	if not view.assets.meshes.is_read_only():return "the table is open: this test proves nothing"
	var jobs:=[]
	for i in w.stations.size():
		if w.stations[i].code in ["KYJ","TVC","ERS"]:
			jobs.append({id="station %s" % w.stations[i].code,kind="station",index=i})
			var at: Vector3=w.graph.position(w.stations[i].platform_tracks[0],0)
			var key:=Vector2i(floori(at.x/512),floori(at.z/512))
			for kind in ["tile","landscape"]:jobs.append({id="%s at %s" % [kind,w.stations[i].code],kind=kind,key=key})
	jobs.append({id="far",kind="far",key=Vector2i(floori(view.coordinate_origin.x/2048),floori(view.coordinate_origin.z/2048))})
	var errors:=Errors.new();var wrong:=[]
	view.workers.append({runner=preload("res://game/stream_worker.gd").new(),geo=null})
	var mine: int=view.workers.size()-1
	OS.add_logger(errors)
	var thread:=Thread.new()
	thread.start(func():
		for job in jobs:
			var before:=errors.found.size()
			var built=view._build_section(job,mine)
			if errors.found.size()>before:wrong.append("%s: %s" % [job.id,errors.found[before]])
			if built is Dictionary and built.get("node")!=null:built.node.free())
	while thread.is_alive():RenderingServer.force_sync();OS.delay_msec(2) # the builder asks the renderer now and then
	thread.wait_to_finish()
	OS.remove_logger(errors)
	view.workers.pop_back()
	stage.free()
	return true if wrong.is_empty() else "%d of %d: %s" % [wrong.size(),jobs.size(),wrong[0]]
