extends RefCounted
## The weather for your journey (docs/weather.md "The weather for your journey"): the step
## between choosing a service and its start. Presentation only: nothing here touches the railway.
const Prompt := preload("res://game/weather_prompt.gd")
const Forecast := preload("res://game/weather_forecast.gd")
const Overview := preload("res://game/weather_overview.gd")
const Field := preload("res://game/weather_field.gd")
const Starts := preload("res://persistence/service_starts.gd")

## The browser with its start recorded instead of loading the railway.
class Browser extends "res://game/launch.gd":
	var begun: Array = []
	func _begin(kind: String, row: Dictionary) -> void:
		begun.append([kind, row])

func _service(id: String = "V001") -> Dictionary:
	var catalogue := Starts.catalogue()
	if not catalogue.ok: return {}
	for row: Dictionary in catalogue.data.services:
		if row.id == id: return row
	return {}

func _railway() -> void:
	Overview.warm()
	var waited := 0
	while not Overview.railway_ready() and waited < 20000:
		OS.delay_msec(10)
		waited += 10

## Waits for the prompt's newest forecast and shows it.
func _settle(prompt) -> Dictionary:
	var done: Dictionary = prompt._runner.settle(prompt._serial)
	if not done.is_empty(): prompt._show_result(done)
	return done

func _prompt(choice: String = "severe"):
	_railway()
	Prompt.last_choice = ""; Prompt.last_seed = -1; Prompt.last_tuning = {}
	var prompt = Prompt.new()
	prompt.size = Vector2(1504, 836)
	prompt._build()
	prompt.open(_service(), false, choice)
	_settle(prompt)
	return prompt

func test_the_forecast_is_the_fields_at_each_booked_call():
	_railway()
	var row := _service()
	if row.is_empty(): return "no V001 in the catalogue"
	var stops := Forecast.stops(row.calls)
	if stops.size() < row.calls.size() - 2: return "only %d of %d calls placed on the map" % [stops.size(), row.calls.size()]
	var places := PackedVector2Array()
	var clocks := PackedFloat64Array()
	for stop: Dictionary in stops:
		places.append(stop.place); clocks.append(stop.clock)
	var result := Forecast.compute("severe", 5, {}, stops)
	var field := Field.make("severe", 5)
	var want: Array = field.forecast(places, clocks) if field.has_method("forecast") else []
	if result.calls.size() != stops.size(): return "%d forecasts for %d stops" % [result.calls.size(), stops.size()]
	for k in want.size():
		if absf(float(result.calls[k].rain) - float(want[k].rain)) > .0001: return "call %d (%s): rain %.3f, the field says %.3f" % [k, stops[k].name, result.calls[k].rain, want[k].rain]
	if str(result.sentence).is_empty() or str(result.detail).is_empty(): return "no sentence"
	return true

func test_start_hands_exactly_what_was_shown():
	var prompt = _prompt("severe")
	var started := []
	prompt.start_requested.connect(func(c, s, t): started.append([c, s, t]))
	prompt.regenerate()
	_settle(prompt)
	prompt.pad_button(JOY_BUTTON_A)
	var shown: Dictionary = prompt.result
	var result = true
	if started.size() != 1: result = "A started %d times" % started.size()
	elif started[0][0] != "severe" or started[0][1] != prompt.seed_value or started[0][2] != prompt.tuning: result = "started %s, shown severe / %d / %s" % [started[0], prompt.seed_value, prompt.tuning]
	elif int(shown.get("seed", -1)) != prompt.seed_value: result = "the forecast shown is for weather map %d, the start for %d" % [shown.get("seed", -1), prompt.seed_value]
	elif Prompt.last_choice != "severe" or Prompt.last_seed != prompt.seed_value: result = "the next prompt would not open on this weather"
	prompt.free()
	return result

func test_regenerate_changes_the_map_and_the_forecast():
	var prompt = _prompt("widespread")
	var first: int = prompt.seed_value
	var before: Array = prompt.result.calls.map(func(c): return snappedf(c.rain, .001))
	var changed := false
	for i in 4:
		prompt.pad_button(JOY_BUTTON_Y)
		_settle(prompt)
		if prompt.result.calls.map(func(c): return snappedf(c.rain, .001)) != before:
			changed = true
			break
	var seed_now: int = prompt.seed_value
	prompt.free()
	if seed_now == first: return "Y kept weather map %d" % first
	if not changed: return "four new weather maps gave the same forecast"
	return true

func test_a_fixed_level_has_no_seed_and_no_sliders():
	var prompt = _prompt("heavy")
	var result = true
	if not prompt.result.get("fixed", false): result = "Heavy rain forecast as a weather map"
	elif prompt._seed_label.visible: result = "a seed shown for a fixed level"
	else:
		var levels := {}
		for c: Dictionary in prompt.result.calls: levels[c.level] = true
		if levels.size() != 1: result = "a fixed level differs between calls: %s" % levels.keys()
		var seed_before: int = prompt.seed_value
		prompt.pad_button(JOY_BUTTON_RIGHT_SHOULDER)
		if prompt.section != 0: result = "the sliders opened for a fixed level"
		prompt.pad_button(JOY_BUTTON_Y)
		if prompt.seed_value != seed_before: result = "Y drew a new map for a fixed level"
	prompt.free()
	return result

func test_the_controller_reaches_every_control():
	var prompt = _prompt("severe")
	var result = true
	# Down the list: the weather changes at once.
	var before: String = prompt.choice
	prompt.pad_button(JOY_BUTTON_DPAD_DOWN)
	if prompt.choice == before: result = "down did not change the weather"
	prompt.choose(prompt.rows.map(func(r): return r.id).find("severe"))
	# The sliders: RB opens them, down reaches each and the reset, right moves one.
	prompt.pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	if result is bool and prompt.section != 1: result = "RB did not open the sliders"
	if result is bool and not prompt._sliders.is_empty():
		prompt.pad_button(JOY_BUTTON_DPAD_RIGHT)
		if prompt.tuning.is_empty(): result = "right did not move the first slider"
		for i in prompt._sliders.size(): prompt.pad_button(JOY_BUTTON_DPAD_DOWN)
		if result is bool and prompt.slider_index != prompt._sliders.size(): result = "down did not reach the reset"
		prompt.pad_button(JOY_BUTTON_A)
		if result is bool and not prompt.tuning.is_empty(): result = "A on reset kept %s" % prompt.tuning
	prompt.pad_button(JOY_BUTTON_LEFT_SHOULDER)
	if result is bool and prompt.section != 0: result = "LB did not go back to the weathers"
	# Y and X.
	var seed_before: int = prompt.seed_value
	prompt.pad_button(JOY_BUTTON_Y)
	if result is bool and prompt.seed_value == seed_before: result = "Y did not draw a new weather map"
	_settle(prompt)
	prompt.pad_button(JOY_BUTTON_X)
	if result is bool and not prompt._status.text.begins_with("Looking for"): result = "X did not look: %s" % prompt._status.text
	_settle(prompt)
	if result is bool and not ("Found" in prompt._status.text or "No weather map" in prompt._status.text): result = "X gave no answer: %s" % prompt._status.text
	prompt.free()
	return result

func test_drive_and_ride_ask_for_the_weather_and_a_starts():
	_railway()
	var row := _service()
	for passenger in [false, true]:
		var browser := Browser.new()
		browser.page = "services"
		browser.selected = row
		browser.start_selected(passenger)
		var shown: bool = browser.weather_open()
		var begun_before: int = browser.begun.size()
		browser.weather_prompt.pad_button(JOY_BUTTON_A)
		var begun: Array = browser.begun.duplicate()
		var open_after: bool = browser.weather_open()
		browser.free()
		if not shown: return "%s did not ask for the weather" % ("Ride" if passenger else "Drive")
		if begun_before != 0: return "the journey started before the weather was chosen"
		if begun.size() != 1 or begun[0][0] != "service" or bool(begun[0][1].get("passenger_start", false)) != passenger: return "A started %s" % [begun]
		if open_after: return "the weather step stayed up after A"
	return true
