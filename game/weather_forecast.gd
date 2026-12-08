extends RefCounted
## The weather a journey will meet (docs/weather.md "The weather for your journey"): at each
## booked call of a service and on the runs between them, for a weather choice, seed and
## tuning. Worked out on a worker (`Runner` below); the main thread only hands the inputs
## over and shows the finished result.
##
## Uses the field's `forecast()` / `forecast_run()` / `find_seed()` when it has them
## (game/weather_field.gd), and samples the field itself otherwise: the same answers, slower.
const Overview := preload("res://game/weather_overview.gd")
const Weather := preload("res://game/weather.gd")
const Clock := preload("res://sim/world_clock.gd")
## Rain-rate bounds of light, medium, heavy and a storm's downpour.
const BOUNDS := [.05, .36, .62, .87]
## Seconds between samples on the runs between calls (when the field has no forecast_run).
const RUN_STEP := 60.0
## What "Find" looks for, in the order X cycles through.
const WANTS := ["storm", "rain", "dry", "mixed"]
const WANT_WORDS := {storm = "a storm", rain = "rain", dry = "a dry day", mixed = "showers and sun"}

# ---- the stops ----

## A running train's booked calls ({name, arrival, departure, boundary}), from its timetable
## (sim/timetable.gd: minutes from the planned origin departure, with a dwell at each).
static func calls_of(train) -> Array:
	var out := []
	if train == null or train.timetable == null: return out
	var tt = train.timetable
	for stop: Dictionary in tt.stops:
		var arrival := float(tt.departure) + float(stop.get("minutes_from_origin", 0.0)) * 60.0
		var call := {name = str(stop.get("name", "")), arrival = arrival, departure = arrival + float(stop.get("dwell_minutes", 0.0)) * 60.0}
		if stop.has("boundary"): call.boundary = stop.boundary
		out.append(call)
	return out

## A service's calls as stops on the map: [{name, place, clock, arrival, departure}], in
## order. Calls whose station is not on the map (a name not found) are left out; a boundary
## entry or exit ("Enters railway north of CLT") is placed at the station it names.
## Needs the overview's railway (WeatherOverview.railway_ready()).
static var _by_name := {}
static var _by_code := {}
static var _named := {}
static var _stations_seen := -1
static func stops(calls: Array, from_clock: float = -INF, lateness: float = 0.0) -> Array:
	# The stations by name and by code, made once (the railway never changes in a run).
	if _by_name.is_empty() or _stations_seen != Overview._stations.size():
		_by_name.clear(); _by_code.clear(); _named.clear()
		for st: Array in Overview._stations:
			_by_name[str(st[1]).to_lower()] = st[2]
			_by_code[str(st[0])] = st[2]
			_named[str(st[0])] = str(st[1])
		_stations_seen = Overview._stations.size()
	var by_name := _by_name
	var by_code := _by_code
	var named := _named
	var out := []
	for call: Dictionary in calls:
		var name := str(call.get("name", ""))
		var place: Variant = by_name.get(name.to_lower())
		if place == null and call.has("code"): place = by_code.get(str(call.code))
		var shown := name
		if place == null:
			# "Enters railway north of CLT": the last word is a station code; shown as
			# "Kozhikode (enters the map)".
			var word := name.get_slice(" ", name.get_slice_count(" ") - 1)
			place = by_code.get(word)
			if place != null: shown = "%s (%s the map)" % [named.get(word, word), "leaves" if str(call.get("boundary", "")) == "exit" or name.to_lower().begins_with("leaves") else "enters"]
		if place == null: continue
		var arrival := float(call.get("arrival", 0.0)) + lateness
		var departure := float(call.get("departure", arrival)) + lateness
		if departure < from_clock: continue
		out.append({name = shown, place = place, clock = arrival, arrival = arrival, departure = departure, boundary = str(call.get("boundary", ""))})
	return out

# ---- the forecast ----

## The level a rain rate reads as, and the words for it.
static func level_for(rain: float, cover: float = 0.0) -> String:
	if rain >= BOUNDS[3]: return "stormy"
	if rain >= BOUNDS[2]: return "heavy"
	if rain >= BOUNDS[1]: return "medium"
	if rain >= BOUNDS[0]: return "light"
	return "overcast" if cover >= .7 else "dry"

const LEVEL_WORDS := {dry = "dry", hazy = "hazy", clear = "dry", overcast = "overcast", light = "light rain", medium = "rain", heavy = "heavy rain", stormy = "downpour"}

## A field for a choice (null for a fixed level), with the tuning when the field takes one.
static func field_for(choice: String, seed_value: int, tuning: Dictionary) -> Object:
	if Overview.field_script() == null or Overview.is_level(choice): return null
	return Overview.make_field(choice, seed_value, tuning)

## The slider keys the field offers: [{id, name, hint, low, high}], or [] (no tuning).
static func tuning_keys() -> Array:
	var script: Script = Overview.field_script()
	if script == null: return []
	for method: Dictionary in script.get_script_method_list():
		if method.name == "tuning_keys": return script.tuning_keys()
	return []

## One stop's weather from a sample of the field.
static func _from_sample(s: Dictionary) -> Dictionary:
	var rain := float(s.get("rain", 0.0))
	return {rain = rain, level = level_for(rain, float(s.get("cover", 0.0))), cover = float(s.get("cover", 0.0)), cloud = float(s.get("cloud", 0.0)),
		gloom = float(s.get("gloom", 0.0)), lightning = float(s.get("storm", 0.0)) >= .35, wet = false}

## The whole forecast (worker): {calls: [per stop], spells: [{from, to, from_clock, to_clock,
## level, storm}], worst, share, storm_minutes, sentence, detail}.
static func compute(choice: String, seed_value: int, tuning: Dictionary, stops_list: Array) -> Dictionary:
	var places := PackedVector2Array()
	var clocks := PackedFloat64Array()
	for stop: Dictionary in stops_list:
		places.append(stop.place)
		clocks.append(stop.clock)
	var field := field_for(choice, seed_value, tuning)
	var calls: Array = []
	if field == null:
		var rain := Overview.level_rain(choice, clocks[0] if clocks.size() > 0 else 0.0)
		var level: String = choice if choice in Weather.PRESETS else level_for(rain)
		for i in stops_list.size(): calls.append({rain = rain, level = level, cover = float(Weather.PRESETS.get(choice, {}).get("cover", 0.0)), cloud = rain, gloom = 0.0, lightning = choice == "stormy", wet = float(Weather.PRESETS.get(choice, {}).get("wet", 0.0)) > .5})
		var result := {calls = calls, spells = [], share = 1.0 if rain >= BOUNDS[0] else 0.0, storm_minutes = 0.0, worst = rain, fixed = true}
		_words(result, choice, stops_list)
		return result
	if field.has_method("forecast"):
		for entry: Dictionary in field.forecast(places, clocks):
			var rain := float(entry.get("rain", 0.0))
			calls.append({rain = rain, level = str(entry.get("level", level_for(rain))), cover = float(entry.get("cover", 0.0)), cloud = float(entry.get("cloud", 0.0)),
				gloom = float(entry.get("gloom", 0.0)), lightning = bool(entry.get("lightning", false)), wet = bool(entry.get("wet", false)) if entry.get("wet") is bool else float(entry.get("wet", 0.0)) > .5})
	else:
		for i in places.size():
			var one := _from_sample(field.sample(places[i], clocks[i]))
			one.wet = field.has_method("recent_rain") and float(field.recent_rain(places[i], clocks[i], 3600.0)) > .1
			calls.append(one)
	var result := _runs(field, stops_list)
	result.calls = calls
	result.fixed = false
	_words(result, choice, stops_list)
	return result

## The runs between calls, sampled every RUN_STEP seconds of booked time along the straight
## line between the stops: spells of one weather, the share of the journey in rain, the storm
## minutes and the worst.
static func _runs(field: Object, stops_list: Array) -> Dictionary:
	var spells: Array = []
	var wet_time := 0.0
	var total := 0.0
	var storm_minutes := 0.0
	var worst := 0.0
	var current: Dictionary = {}
	for i in range(stops_list.size() - 1):
		var a: Dictionary = stops_list[i]
		var b: Dictionary = stops_list[i + 1]
		var t0 := float(a.departure)
		var t1 := maxf(float(b.arrival), t0 + 1.0)
		var t := t0
		while t < t1:
			var f := (t - t0) / (t1 - t0)
			var s: Dictionary = field.sample((a.place as Vector2).lerp(b.place, f), t)
			var rain := float(s.get("rain", 0.0))
			var storm := float(s.get("gloom", 0.0)) > .5 or (float(s.get("storm", 0.0)) >= .35 and rain >= .3)
			var level := "storm" if storm else level_for(rain)
			worst = maxf(worst, rain)
			total += RUN_STEP
			if rain >= BOUNDS[0]: wet_time += RUN_STEP
			if storm: storm_minutes += RUN_STEP / 60.0
			if current.is_empty() or current.level != level:
				if not current.is_empty(): spells.append(current)
				current = {level = level, from = i, to = i + 1, from_clock = t, to_clock = t, storm = storm}
			current.to = i + 1
			current.to_clock = minf(t + RUN_STEP, t1)
			t += RUN_STEP
	if not current.is_empty(): spells.append(current)
	return {spells = spells, share = wet_time / maxf(1.0, total), storm_minutes = storm_minutes, worst = worst}

## The sentence on top and the line under it, in plain words.
static func _words(result: Dictionary, choice: String, stops_list: Array) -> void:
	var name_of := func(i: int) -> String: return str(stops_list[clampi(i, 0, stops_list.size() - 1)].name).get_slice(" (", 0) if not stops_list.is_empty() else ""
	if result.get("fixed", false):
		var label := str(Weather.LABELS[Weather.NAMES.find(choice)]) if choice in Weather.NAMES else choice
		result.sentence = "%s all the way: one weather everywhere, the same at every call." % label
		result.detail = "No seed and no sliders: a fixed level is the same at every place and time."
		return
	var storms: Array = result.spells.filter(func(s): return s.storm)
	var calls_storm := []
	for i in result.calls.size():
		if result.calls[i].gloom > .5 or (result.calls[i].lightning and result.calls[i].rain >= .3): calls_storm.append(i)
	if not storms.is_empty():
		var s: Dictionary = storms[0]
		# Where the train is then: near the call nearest in booked time at each end.
		var a := _nearest_call(stops_list, float(s.from_clock))
		var b := _nearest_call(stops_list, float(s.to_clock))
		var where: String = ("near %s" % name_of.call(a)) if name_of.call(a) == name_of.call(b) else ("%s to %s" % [name_of.call(a), name_of.call(b)])
		result.sentence = "Thunderstorm on your way: %s, %s-%s" % [where, Clock.format_time(s.from_clock).left(5), Clock.format_time(s.to_clock).left(5)]
		if storms.size() > 1: result.sentence += " (and %d more)" % (storms.size() - 1)
	elif not calls_storm.is_empty():
		result.sentence = "Thunderstorm at %s, %s" % [name_of.call(calls_storm[0]), Clock.format_time(stops_list[calls_storm[0]].clock).left(5)]
	elif result.share > 0.0:
		result.sentence = "No storm crosses this journey with this weather map: press Y for another, or X to find one" if _stormy(choice) else "Rain on the way, no storm: at worst %s" % LEVEL_WORDS.get(level_for(result.worst), "rain")
	else:
		result.sentence = "No storm crosses this journey with this weather map: press Y for another, or X to find one" if _stormy(choice) else "Dry all the way with this weather map"
	result.detail = "No rain on this journey" if result.share <= 0.0 else "Rain for %s of the journey" % share_words(result.share)
	if result.storm_minutes >= 1.0: result.detail += " · about %d minutes in a storm" % roundi(result.storm_minutes)
	# When most of the journey misses the weather's active hours, say when they are.
	var hours := active_hours(choice)
	if not hours.is_empty() and not stops_list.is_empty():
		var start := float(stops_list[0].clock)
		var end := float(stops_list[-1].clock)
		var inside := _overlap(start, end, hours)
		if inside < (end - start) * .5:
			var when := "%s-%s" % [_hour_text(float(hours.from)), _hour_text(float(hours.to))]
			var starts_early: bool = fposmod(start / 3600.0, 24.0) < float(hours.from)
			var journey := ("this journey ends at %s" % Clock.format_time(end).left(5)) if starts_early else ("this journey starts at %s" % Clock.format_time(start).left(5))
			var builds := ("build from %s and " % _hour_text(float(hours.builds))) if hours.has("builds") else ""
			result.detail += " · %s %sare at their most %s; %s" % [str(hours.what), builds, when, journey]

static func _nearest_call(stops_list: Array, clock: float) -> int:
	var best := 0
	var least := INF
	for i in stops_list.size():
		var gap := minf(absf(float(stops_list[i].arrival) - clock), absf(float(stops_list[i].departure) - clock))
		if gap < least:
			least = gap
			best = i
	return best

## The hours a preset's weather is most active, from its own data (game/weather_field.gd
## presets(): ctive [from, to] when it has one, else round its hour by day or by night),
## or {} for a preset active all day.
static func active_hours(choice: String) -> Dictionary:
	var script: Script = Overview.field_script()
	if script == null or Overview.is_level(choice): return {}
	var preset: Dictionary = {}
	for p: Dictionary in script.presets():
		if str(p.get("id", "")) == choice: preset = p
	if preset.is_empty(): return {}
	var what := "storms" if float(preset.get("storms", 0.0)) >= .25 or _stormy(choice) else "showers"
	# `window`: [from, full, fading, gone, floor] hours of its own day (forming from `from`, at full
	# strength `full`..`fading`).
	if preset.get("window") is Array and preset.window.size() >= 3:
		return {from = float(preset.window[1]), to = float(preset.window[2]), builds = float(preset.window[0]), what = what}
	if preset.get("active") is Array and preset.active.size() == 2:
		return {from = float(preset.active[0]), to = float(preset.active[1]), what = what}
	var night := float(preset.get("night", 0.0))
	var diurnal := float(preset.get("diurnal", 0.0))
	if night < .5 and diurnal < .5: return {}
	var peak := float(preset.get("hour", 22.0 if night >= .5 else 16.0))
	return {from = peak - 3.0, to = peak + 4.0, what = what}

static func _hour_text(h: float) -> String:
	var m := roundi(fposmod(h, 24.0) * 60.0)
	return "%02d:%02d" % [m / 60, m % 60]

## Seconds of [start, end] inside the active hours (each day).
static func _overlap(start: float, end: float, hours: Dictionary) -> float:
	var inside := 0.0
	var t := start
	while t < end:
		var h := fposmod(t / 3600.0, 24.0)
		var from := float(hours.from)
		var to := float(hours.to)
		var hit := (h >= from and h < to) or (h + 24.0 >= from and h + 24.0 < to)
		if hit: inside += minf(600.0, end - t)
		t += 600.0
	return inside

static func _stormy(choice: String) -> bool:
	return choice in ["severe", "ghat_storms", "stormy_night"]

static func share_words(share: float) -> String:
	if share <= 0.0: return "none"
	if share < .08: return "a few minutes"
	if share < .2: return "a little"
	if share < .3: return "about a quarter"
	if share < .42: return "about a third"
	if share < .6: return "about half"
	if share < .9: return "most"
	return "all"

## Whether a forecast has what "Find" looks for.
static func meets(result: Dictionary, want: String) -> bool:
	match want:
		"storm": return result.storm_minutes >= 1.0 or result.sentence.begins_with("Thunderstorm")
		"rain": return result.share >= .25
		"dry": return result.share <= .02
		"mixed": return result.share >= .1 and result.share <= .6
	return false

## Find a seed whose forecast meets `want` (worker): the field's find_seed when it has one.
static func find(choice: String, tuning: Dictionary, stops_list: Array, want: String, from_seed: int, tries: int = 24) -> Dictionary:
	var script: Script = Overview.field_script()
	if script != null:
		for method: Dictionary in script.get_script_method_list():
			if method.name == "find_seed":
				var places := PackedVector2Array()
				var clocks := PackedFloat64Array()
				for stop: Dictionary in stops_list:
					places.append(stop.place); clocks.append(stop.clock)
				var got: Dictionary = script.find_seed(choice, tuning, places, clocks, want, tries, from_seed)
				return {seed = int(got.get("seed", from_seed)), found = bool(got.get("found", false)), tries = tries}
	for k in tries:
		var candidate := from_seed + 1 + k * 7919
		if meets(compute(choice, candidate, tuning, stops_list), want): return {seed = candidate, found = true, tries = k + 1}
	return {seed = from_seed, found = false, tries = tries}

# ---- the worker ----

## One worker thread of its own, waiting on a semaphore: the forecast is asked for again as
## the choice, seed or sliders change; only the newest request is worked out, and the last
## result stays shown meanwhile.
class Runner extends RefCounted:
	var _thread: Thread
	var _wake := Semaphore.new()
	var _lock := Mutex.new()
	var _request: Dictionary = {}      # the newest request, taken by the worker
	var _result: Dictionary = {}       # the newest result, taken by the main thread
	var _stopping := false
	var _cancel := false
	## Weather maps tried so far by the search under way (0 none).
	var progress := 0
	const SEARCH_TRIES := 24
	var maker: Script

	## Ask for a forecast (and with `want`, a search). Replaces any request not yet started.
	func ask(request: Dictionary) -> void:
		_lock.lock()
		_request = request
		_lock.unlock()
		if _thread == null:
			_thread = Thread.new()
			_thread.start(_loop)
		_wake.post()

	## Stop the search under way (B): no result comes of it.
	func cancel() -> void:
		_lock.lock()
		_cancel = true
		_lock.unlock()

	func searched() -> int:
		_lock.lock()
		var done := progress
		_lock.unlock()
		return done

	func _newer() -> bool:
		_lock.lock()
		var waiting := not _request.is_empty()
		_lock.unlock()
		return waiting

	## The newest finished result, once ({} when none is new).
	func take() -> Dictionary:
		_lock.lock()
		var done := _result
		_result = {}
		_lock.unlock()
		return done

	func _loop() -> void:
		while true:
			_wake.wait()
			if _stopping: return
			_lock.lock()
			var request := _request
			_request = {}
			_lock.unlock()
			if request.is_empty(): continue
			var began := Time.get_ticks_usec()
			var stops_list: Array = request.stops
			var seed_value: int = request.seed
			var found := {}
			if str(request.get("want", "")) != "":
				# The search, one weather map at a time: its progress shown, stopped by a newer
				# request or by cancel().
				found = {seed = seed_value, found = false, tries = 0, want = request.want, cancelled = false}
				for k in SEARCH_TRIES:
					if _stopping or _newer() or _cancel:
						found.cancelled = true
						break
					var candidate: int = seed_value + 1 + k * 7919
					found.tries = k + 1
					_lock.lock()
					progress = k + 1
					_lock.unlock()
					if maker.meets(maker.compute(request.choice, candidate, request.tuning, stops_list), request.want):
						found.seed = candidate
						found.found = true
						break
				_lock.lock()
				progress = 0
				_cancel = false
				_lock.unlock()
				if found.cancelled and not found.found:
					continue
				seed_value = found.seed
			var result: Dictionary = maker.compute(request.choice, seed_value, request.tuning, stops_list)
			result.seed = seed_value
			result.choice = request.choice
			result.tuning = request.tuning
			result.serial = request.serial
			result.find = found
			if request.get("route", false):
				# The route along the railway's lines between each pair of stops, for the map.
				var pieces: Array = []
				var lengths := PackedFloat32Array()
				var route := PackedVector2Array()
				for k in range(1, stops_list.size()):
					var piece: PackedVector2Array = Overview.route_through(PackedVector2Array([stops_list[k - 1].place, stops_list[k].place]))
					var length := 0.0
					for i in range(1, piece.size()): length += piece[i - 1].distance_to(piece[i])
					pieces.append(piece)
					lengths.append(length)
					route.append_array(piece)
				result.pieces = pieces
				result.piece_lengths = lengths
				result.route = route
			result.ms = (Time.get_ticks_usec() - began) * .001
			_lock.lock()
			_result = result
			_lock.unlock()

	## Waits for any work under way and stops the thread (before the owner goes).
	func stop() -> void:
		if _thread == null: return
		_stopping = true
		_wake.post()
		_thread.wait_to_finish()
		_thread = null

	## Tests: waits until the newest request has a result.
	func settle(serial: int) -> Dictionary:
		var waited := 0
		while waited < 20000:
			_lock.lock()
			var done := _result
			_lock.unlock()
			if not done.is_empty() and int(done.get("serial", -1)) == serial: return take()
			OS.delay_msec(5)
			waited += 5
		return {}
