extends RefCounted
## The sound recorder (game/sound_recorder.gd): Ctrl+R records the master bus with a log
## of the train and the listener beside it, Ctrl+M marks a moment. Here with a stand-in
## game, writing to a scratch folder (never the player's user folder).
const Recorder := preload("res://game/sound_recorder.gd")

class FakeHud:
	var said: Array = []
	func toast(text: String, _critical: bool = false) -> void: said.append(text)

class FakeCam:
	var mode := 1

class FakeGame:
	var world: RailWorld
	var train: Train
	var time_scale := 1
	var paused := false
	var cam := FakeCam.new()
	var hud := FakeHud.new()
	var audio_space := {inside = true, model = "wap7", car = 0, room = .1}
	var audio_options = null

func _game() -> FakeGame:
	var g := FakeGame.new()
	var w := RailWorld.new()
	w.graph.add_node("a", Vector3.ZERO); w.graph.add_node("b", Vector3(3000, 0, 0))
	w.graph.add_edge("L", "a", "b")
	w.stations.append({name = "Alpha", code = "ALP", building = Vector3(600, 0, 40)})
	var t := Train.new("M013", 200.0)
	w.place_train(t, "L", 500.0, 1); t.speed = 20.0; t.controller = .5; w.trains[t.id] = t
	g.world = w; g.train = t
	return g

func _recorder(g: FakeGame) -> Node:
	var r: Node = Recorder.new()
	r.game = g
	r.directory = OS.get_temp_dir().path_join("train-game-recorder-test-%d" % Time.get_ticks_usec())
	r._ready()
	return r

func _clean(r: Node) -> void:
	var dir: String = r.folder()
	for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	r.free()

func test_the_log_says_what_the_train_and_listener_were_doing():
	var g := _game(); var r := _recorder(g)
	r.start()
	r._began -= 1000000   # one second later
	r._process(0.0)
	var rows: Array = r._rows
	var last: Dictionary = rows[-1]
	r.stop(true)
	_clean(r)
	if rows.size() != 11: return "%d rows in a second" % rows.size()
	if not is_equal_approx(float(last.kmh), 72.0) or last.edge != "L" or last.view != "cab": return "Row: %s" % last
	if last.get("near", "") != "Alpha" or last.get("space_inside") != true: return "Row: %s" % last
	return true

func test_markers_only_while_recording():
	var g := _game(); var r := _recorder(g)
	r.mark()
	var refused: bool = r._marks.is_empty() and "Not recording" in str(g.hud.said[-1])
	r.start(); r.mark(); r.mark()
	var marks: Array = r._marks.duplicate()
	r.stop(true)
	_clean(r)
	if not refused: return "Marked without a recording"
	return true if (marks.size() == 2 and marks[1].n == 2 and marks[1].at.train == "M013") else "Marks: %s" % [marks]

func test_stopping_writes_the_log_beside_the_sound():
	var g := _game(); var r := _recorder(g)
	r.start(); r.mark()
	var name: String = r._name
	r.stop(true)
	var path: String = r.folder().path_join(name + ".json")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var bus_clear := true
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectRecord: bus_clear = false
	_clean(r)
	if not (data is Dictionary): return "No log at " + path
	if not name.begins_with("rec-") or not name.ends_with("-M013"): return "Name " + name
	if data.header.train.id != "M013" or data.markers.size() != 1 or data.samples.is_empty(): return "Log: %s" % [data.keys()]
	return true if bus_clear else "The record effect was left on the master bus"
