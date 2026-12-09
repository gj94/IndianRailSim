extends RefCounted
## The published ground maps are read on workers (the eave water pick, the road traffic's
## step) while the main thread replaces them. Without a lock a reader can take a reference
## to a dictionary being dropped and is left with a null one: R120 crashed on it
## (game/weather_ground.gd `_pub_lock`, 9 December 2026). The same loop on a bare static
## dictionary crashes the engine within a second.
const Ground := preload("res://game/weather_ground.gd")

func test_a_worker_reads_the_ground_map_while_it_is_replaced():
	var was: Dictionary = Ground.published()
	var was_land: Dictionary = Ground.published_land()
	var stop := [false]
	var reader := Thread.new()
	reader.start(func():
		var n := 0
		while not stop[0]:
			if not Ground.published().is_empty(): n += 1
			Ground.at(Vector2(10, 20)); Ground.land_at(Vector2(10, 20))
		return n)
	var began := Time.get_ticks_msec()
	var writes := 0
	while Time.get_ticks_msec() - began < 2500:
		Ground._publish({origin = Vector2(writes, 0)})
		Ground._publish_land({})
		writes += 1
	stop[0] = true
	var reads: int = reader.wait_to_finish()
	Ground._publish(was); Ground._publish_land(was_land)
	return true if reads > 0 and writes > 1000 else "the reader or the writer hardly ran: %d reads, %d writes" % [reads, writes]

## Nothing off the main thread takes the maps but through the lock.
func test_no_script_reads_the_published_maps_directly():
	var dir := DirAccess.open("res://game")
	for file in dir.get_files():
		if not file.ends_with(".gd") or file == "weather_ground.gd": continue
		var text := FileAccess.get_file_as_string("res://game/" + file)
		if text.contains("._published") or text.contains("._land_published"): return file + " reads the published ground map without the lock"
	return true
