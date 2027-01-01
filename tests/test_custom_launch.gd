extends RefCounted
## The front page's way to a custom service and back (game/launch.gd, docs/custom-service.md).
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_the_loading_thread_starts_it"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://game/custom/services.gd")
const Days := preload("res://persistence/operating_days.gd")

func _launch():
	Kerala.todays_railway(false)
	Services.file = "user://test_custom_launch.json"
	if FileAccess.file_exists(Services.file): DirAccess.remove_absolute(Services.file)
	var front = load("res://game/launch.tscn").instantiate()
	Engine.get_main_loop().root.add_child(front)
	return front

func _plan() -> Dictionary:
	return {id = "MY001", name = "", rake = "memu3", type = "local", priority = 0, road = "", stops = [{code = "QLN", arr = 600, stand = 0}, {code = "TVC", arr = -1, stand = 0}]}

func test_to_the_page_the_weather_and_back() -> Variant:
	var front = _launch(); var fault: Variant = true
	front.show_browser(); front.open_custom()
	if not front.custom_open() or front.content.visible: fault = "the page does not open"
	else:
		front.custom_page.show_kept(_plan())
		for i in 12000: # (up to a minute: the check loads the day first, slow while other tests run)
			front.custom_page._process(0.0)
			if front.custom_page._worker == null and not front.custom_page.checking(): break
			OS.delay_msec(5)
		front.custom_page.start(false)
		if not front.weather_open() or front.custom_open(): fault = "no weather step"
		else:
			front._back()
			if not front.custom_open() or front.weather_open(): fault = "B on the weather does not come back to the page"
			front._load_return_home = false; front.custom_loading = true; front.custom_page.hide()
			front._load_finished_without_entry("Not clear.", true)
			if not front.custom_open() or front.custom_page._status.text != "Not clear.": fault = "a failed start does not come back to the page"
			front._back()
			if front.custom_open() or not front.content.visible: fault = "B does not leave the page"
	front.free()
	return fault

func test_the_loading_thread_starts_it() -> Variant:
	var front = _launch()
	var read: Dictionary = front._read_request("custom", {id = "MY001", plan = _plan(), chaos = "calm", passenger_start = true})
	front.free()
	if not read.ok: return read.reason
	return true if read.service == "MY001" and read.passenger_start and read.chaos == "calm" and read.world.trains.has("MY001") else "wrong start: %s" % [read.keys()]

func test_restart() -> Variant:
	var tree: SceneTree = Engine.get_main_loop()
	for known in [true, false]:
		Kerala.todays_railway(false)
		Services.file = "user://test_custom_launch.json"
		if FileAccess.file_exists(Services.file): DirAccess.remove_absolute(Services.file)
		if known: Services.started(_plan())
		tree.set_meta("launch_service", "MY001")
		var front = load("res://game/launch.tscn").instantiate(); tree.root.add_child(front)
		var loading: bool = front.worker != null and front.custom_loading
		if front.worker != null: front.cancelled = true
		front.free()
		if loading != known: return "a service that is %s: loading %s" % ["kept" if known else "deleted", loading]
	return true
