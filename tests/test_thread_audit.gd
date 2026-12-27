extends RefCounted
## Faults of the kind that crashed R120, found by the thread audit of 10 December 2026
## (docs/thread-audit.md): data shared between builder threads without protection.
const Nameboard := preload("res://game/station_nameboard.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
const SkyCells := preload("res://game/weather_sky_cells.gd")
const Overview := preload("res://game/weather_overview.gd")
const Watch := preload("res://game/hang_watchdog.gd")
const Queue := preload("res://game/train_build_queue.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Console := preload("res://game/debug_console.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

## Six station builders measuring with the one nameboard font at once.
func test_nameboard_text_is_measured_from_several_threads_at_once():
	var words:=["ERNAKULAM JUNCTION","എറണാകുളം ജംഗ്ഷൻ","एर्णाकुलम जंक्शन","KOTTAYAM","തിരുവനന്തപുരം സെൻട്രൽ","SHORANUR JN"]
	var want: Vector2=Nameboard.measure(words[0])
	var threads:=[]
	var wrong:=[0]
	for k in 6:
		var t:=Thread.new()
		t.start(func():
			for i in 400:
				var w: String=words[(i+k)%words.size()]
				var m: Vector2=Nameboard.measure(w)
				if m.x<=0.0 or m.y<=0.0 or (w==words[0] and not m.is_equal_approx(want)):wrong[0]+=1)
		threads.append(t)
	for t in threads:t.wait_to_finish()
	return true if wrong[0]==0 else "%d wrong measurements" % wrong[0]

## Nothing but the nameboard itself measures with its font outside the lock.
func test_only_the_nameboard_measures_with_its_font():
	for file in ["res://game/kerala_station_building.gd","res://game/geographic_railway_chunk.gd"]:
		var text:=FileAccess.get_file_as_string(file)
		if text.contains("Nameboard.font().get_") or text.contains("font.get_string_size(rows"):return file+" measures with the nameboard font outside its lock"
	return true

## Two first callers of the tunnel list both get the whole list.
func test_two_first_callers_both_get_the_tunnels():
	var full: int=Tunnels.all().size()
	for round in 40:
		Tunnels._load_lock.lock();Tunnels._loaded=false;Tunnels._cache=[];Tunnels._load_lock.unlock()
		var got:=[-1,-1]
		var a:=Thread.new();var b:=Thread.new()
		a.start(func():got[0]=Tunnels.all().size())
		b.start(func():got[1]=Tunnels.all().size())
		a.wait_to_finish();b.wait_to_finish()
		if got[0]!=full or got[1]!=full:return "round %d: %s of %d tunnels" % [round,str(got),full]
	return true

## Each copy of the map data has its own bridge spans (each writes a style onto them).
func test_map_data_copies_share_no_bridge_span():
	var text:=FileAccess.get_file_as_string("res://game/geographic_data.gd")
	return true if text.contains("extra_bridges=lines.bridges.duplicate(true)") else "geographic_data.gd shares the merged map's bridge spans"

## A yard's build task sets no key that was not there before it started.
func test_a_yard_has_every_key_before_its_build_task():
	var text:=FileAccess.get_file_as_string("res://game/yard_scenery.gd")
	return true if text.contains("yard.pools = []; yard.glows = null") else "yard_scenery.gd lets the build task insert pools/glows"

# --- The rest of the audit's list (10 December 2026, second round) -----------------------

## The text of one function of a script, from its `func` line to the next top-level line.
static func _body(file: String, name: String) -> String:
	var text := FileAccess.get_file_as_string(file)
	var at := text.find("func " + name + "(")
	if at < 0: return ""
	var lines := text.substr(at).split("\n")
	var out := [lines[0]]
	for i in range(1, lines.size()):
		var line: String = lines[i]
		if not line.is_empty() and not line.begins_with("\t") and not line.begins_with("#"): break
		out.append(line)
	return "\n".join(out)

## Road traffic: what tools poll reads none of the sim's lists (the step task replaces
## `sim.lanes`); the debug line takes its counts before the step starts.
func test_road_traffic_pending_reads_nothing_of_the_running_step():
	var file := "res://game/geographic_road_traffic.gd"
	var pending := _body(file, "pending")
	if pending.is_empty() or pending.contains("sim."): return "pending() reads the sim while its step may run"
	var text := FileAccess.get_file_as_string(file)
	var task := text.find("_step=WorkerThreadPool.add_task(sim.step")
	var print_at := text.find("print(\"TRAFFIC lanes")
	if task < 0 or print_at < 0: return "the step or the debug line was not found"
	var line := text.substr(print_at, text.find("\n", print_at) - print_at)
	if line.contains("sim."): return "the debug line reads the sim after the step started"
	return true

## The sky cells' object outlives its own queued task when its owner lets go of it, and is
## freed once finish() has waited for the task.
func test_sky_cells_outlive_their_queued_task():
	var held := 0
	for round in 8:
		var blockers := []
		for i in OS.get_processor_count() * 2:
			blockers.append(WorkerThreadPool.add_task(func(): OS.delay_msec(25)))
		var cells = SkyCells.new()
		cells.count = 1 # something shown: the next tick starts a task even with no weather
		cells.tick(0.0)
		var task: int = cells._task
		if task < 0:
			for b in blockers: WorkerThreadPool.wait_for_task_completion(b)
			return "tick started no task"
		var ref: WeakRef = weakref(cells)
		cells = null
		var queued := not preload("res://game/pool_job.gd").is_task_completed(task)
		if queued and ref.get_ref() == null:
			for b in blockers: WorkerThreadPool.wait_for_task_completion(b)
			return "round %d: freed while its task was still queued" % round
		if queued: held += 1
		ref.get_ref().finish()
		for b in blockers: WorkerThreadPool.wait_for_task_completion(b)
		if ref.get_ref() != null: return "round %d: still alive after finish()" % round
	return true if held > 0 else "the task never stayed queued: the test proved nothing"

## The journey's end finishes the sky cells and joins the signal sides.
func test_journey_end_joins_signal_sides_and_sky_cells():
	var body := _body("res://game/geographic_world.gd", "_shutdown")
	if not body.contains("wait_for_task_completion(_signal_sides_task)"): return "_shutdown does not join the signal sides task"
	if not body.contains("sky_cells.finish()"): return "_shutdown does not finish the sky cells"
	return true

class FakeTrain:
	var touched: Array
	var id := "T1"; var speed := 0.0; var automatic := true; var head_s := 0.0
	var path: Array:
		get:
			touched[0] = true
			return []
class FakeWorld:
	var touched: Array
	func clock_text() -> String:
		touched[0] = true
		return "07:00"
class FakeSkip:
	var on := true
	func running() -> bool: return on
class FakeSkipGame:
	var paused := false
	var time_scale := 1
	var world
	var train
	var time_skip := FakeSkip.new()
	var cam = null

## The debug console reads nothing of the railway while a time skip's worker steps it.
func test_debug_console_leaves_the_railway_alone_during_a_skip():
	var touched := [false]
	var g := FakeSkipGame.new()
	g.world = FakeWorld.new(); g.world.touched = touched
	g.train = FakeTrain.new(); g.train.touched = touched
	var c = Console.new()
	c.game = g
	var text := "\n".join(c.lines())
	if touched[0]: c.free(); return "the console read the railway during a skip"
	if not "time skip running" in text: c.free(); return "the console does not say a skip is running"
	g.time_skip.on = false
	text = "\n".join(c.lines())
	c.free()
	if not touched[0] or not "07:00" in text: return "without a skip the railway rows are gone"
	return true

## The weather overview's worker hands its railway over; it never assigns what is drawn.
func test_weather_overview_worker_assigns_nothing_drawn():
	var body := _body("res://game/weather_overview.gd", "_read_railway")
	if body.is_empty(): return "_read_railway not found"
	for name in ["_lines =", "_stations =", "_bounds ="]:
		if body.contains(name): return "the worker assigns " + name.trim_suffix(" =")
	var made := []
	var task := WorkerThreadPool.add_task(Overview._read_railway.bind(Overview._paths(), made))
	WorkerThreadPool.wait_for_task_completion(task)
	return true if made.size() == 3 and not (made[0] as Array).is_empty() else "the worker made no railway: %d parts" % made.size()

## Impostor foliage is tuned on the main thread at the library's preload, after the last
## impostors are made and before the night windows take the materials.
func test_impostor_foliage_is_tuned_before_the_builders():
	var body := _body("res://game/geographic_world.gd", "build")
	var tune := body.find("tune_foliage(assets.impostors)")
	var trackside := body.find("trackside_assets.gd\").prepare(assets)")
	var bind := body.find("day_night.bind_scenery(")
	if tune < 0: return "the world does not tune the impostors at its preload"
	if trackside < 0 or bind < 0 or not (trackside < tune and tune < bind): return "the tuning is not between the last impostors and the night windows"
	return true

## Two threads write the hang log at once: every line stays whole.
func test_hang_log_takes_two_writers():
	var dir := "user://thread_audit_hang"
	var w = Watch.new()
	w.path = dir.path_join("hang.jsonl")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if FileAccess.file_exists(w.path): DirAccess.remove_absolute(ProjectSettings.globalize_path(w.path))
	w._header = {game = "test"}
	var t := Thread.new()
	t.start(func():
		for i in 300: w._append({event = "stall", gap_ms = i, stage = "worker", wall_ms = i}))
	for i in 300: w._append({event = "slow", where = "main", ms = 100.0 + i, wall_ms = i})
	t.wait_to_finish()
	var rows := 0
	for line in FileAccess.get_file_as_string(w.path).split("\n", false):
		if not JSON.parse_string(line) is Dictionary: return "a broken line: " + line.substr(0, 80)
		rows += 1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(w.path))
	return true if rows >= 601 else "%d lines of 601" % rows

## Every wait for a drawn frame in the game returns to the main thread before it touches
## anything (with the renderer on its own thread the signal comes on that thread).
func test_frame_post_draw_waits_return_to_the_main_thread():
	var dir := DirAccess.open("res://game")
	for file in dir.get_files():
		if not file.ends_with(".gd"): continue
		var lines := FileAccess.get_file_as_string("res://game/" + file).split("\n")
		for i in lines.size():
			if not lines[i].strip_edges() == "await RenderingServer.frame_post_draw": continue
			var next: String = lines[i + 1] if i + 1 < lines.size() else ""
			if not (next.contains("render_thread.gd\").separate()") and next.contains("process_frame")): return "%s:%d resumes on the render thread" % [file, i + 1]
	return true

## A train build queue let go of at journey end waits for its materials task.
func test_train_build_queue_joins_its_materials_task():
	var done := [false]
	var q = Queue.new()
	q._preparing = preload("res://game/pool_job.gd").add_task(func(): OS.delay_msec(150); done[0] = true)
	q = null
	return true if done[0] else "the queue was freed with its materials task still running"

## A reload of the regions (the line switches changed) never lets another thread read half
## of it: a caller returns only with the whole data.
func test_scenery_regions_reload_is_never_read_half_done():
	Kerala.todays_railway(false) # the shipped lines: the regions have axes
	Regions._ensure()
	# What the load makes first, in the middle and last (the bounding box).
	var full := [Regions._axes.size(), Regions._bins.size(), Regions._bbox]
	if full[0] == 0: Kerala.todays_railway(true); return "no axes with the shipped lines"
	for round in 30:
		Regions._lock.lock(); Regions._built = -1; Regions._lock.unlock() # as if a switch changed
		var loader := Thread.new()
		loader.start(func(): Regions._ensure())
		var reader := Thread.new()
		reader.start(func():
			Regions._ensure()
			return [Regions._axes.size(), Regions._bins.size(), Regions._bbox])
		var seen: Array = reader.wait_to_finish()
		loader.wait_to_finish()
		if seen != full: Kerala.todays_railway(true); return "round %d: a caller read %s of %s (axes, bins, box)" % [round, str(seen), str(full)]
	Kerala.todays_railway(true)
	return true

## The library's mesh and finish tables are closed before the builders start: a kind left
## out of the preload is refused (an error in the log), never inserted under a reader.
func test_library_tables_are_closed_before_the_builders():
	var body := _body("res://game/geographic_world.gd", "build")
	var closed := body.find("assets.meshes.make_read_only();assets.finishes.make_read_only()")
	var builders := body.find("for i in performance.workers:")
	if closed < 0 or builders < 0 or closed > builders: return "the tables are not closed before the builders start"
	var d := {a = 1}
	d.make_read_only()
	return true if d.is_read_only() else "make_read_only did not take"

## Every QuadMesh and BoxMesh the builders share is made before they start: made by two of
## them at once it lost its material (white cards among the trees, 22 December 2026).
func test_shared_primitives_are_made_before_the_builders():
	var body := _body("res://game/geographic_world.gd", "build")
	var builders := body.find("for i in performance.workers:")
	for table in ["assets.impostors.values()", "assets.meshes.values()", "building_impostors.gd\").hulls.values()"]:
		var at := body.find(table)
		if at < 0 or at > builders: return "%s is not made before the builders start" % table
	var made: int = preload("res://game/scenery_library.gd").build_primitives([QuadMesh.new(), [{mesh = BoxMesh.new()}], ArrayMesh.new()])
	return true if made == 2 else "%d primitives made, 2 expected" % made
