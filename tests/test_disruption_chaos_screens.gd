extends RefCounted
## Chaos on the screens (docs/chaos-screens.md): the row on "The weather for your journey", how a start
## hands the level on, the developer flags, and the journey report. What chaos does on the railway:
## tests/test_chaos*.gd; the whole game scene: tools/check_disruption_screens.gd.
const Chaos := preload("res://game/disruption_chaos.gd")
const Choice := preload("res://game/disruption_choice.gd")
const Account := preload("res://game/disruption_account.gd")
const Prompt := preload("res://game/weather_prompt.gd")
const Dev := preload("res://game/dev_launch.gd")
const FILE := "user://test-chaos-choice.cfg"

class Browser extends "res://game/launch.gd":
	var begun: Array = []
	func _begin(kind: String, row: Dictionary) -> void: begun.append([kind, row])

const CALLS := [{name = "Kayamkulam", arrival = 28800.0, departure = 28800.0}, {name = "Kollam", arrival = 32000.0, departure = 32060.0}, {name = "Thiruvananthapuram", arrival = 39600.0, departure = 39600.0}]

func _prompt(level: String = "off"):
	var prompt = Prompt.new()
	prompt.size = Vector2(1504, 836)
	prompt._build()
	if not level.is_empty(): prompt.offer_chaos(level)
	prompt.open({id = "K1", name = "Express", calls = CALLS}, false, "severe")
	return prompt

func test_off_the_first_time_and_remembered_beside_the_other_choice():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	if Chaos.chosen(FILE) != "off": return "not Off the first time"
	Choice.remember("few", FILE); Chaos.remember("steady", FILE)
	var kept := [Chaos.chosen(FILE), Choice.chosen(FILE)]
	Choice.remember("none", FILE)
	kept.append(Chaos.chosen(FILE))
	var config := ConfigFile.new(); config.load(FILE); config.set_value("chaos", "level", "dreadful"); config.save(FILE)
	kept.append(Chaos.chosen(FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	return true if kept == ["steady", "few", "steady", "off"] else str(kept)

func test_the_running_time_is_first_departure_to_last_arrival():
	return true if Chaos.booked(CALLS) == 180.0 and Chaos.booked([]) == 0.0 and Chaos.booked([CALLS[0]]) == 0.0 else str(Chaos.booked(CALLS))

func test_a_page_that_does_not_ask_has_no_such_row():
	var prompt = _prompt("")
	var result = true
	if prompt._chaos_row != null or prompt._sections_hint.text.contains("Chaos"): result = "the row is there"
	prompt.choose(prompt.rows.size() - 1)
	prompt.navigate(Vector2i.DOWN)
	if prompt.row_index != 0 or prompt.section != 0: result = "down from the last weather no longer goes to the first"
	prompt.choose(prompt.rows.map(func(r): return r.id).find("severe"))
	for want in [1, 0, 1]:
		prompt.pad_button(JOY_BUTTON_LEFT_SHOULDER)
		if prompt.section != want: result = "LB went to section %d" % prompt.section
	prompt.free()
	return result

func test_mouse_keyboard_and_controller_reach_the_levels():
	var prompt = _prompt()
	var said := []
	# LB is one step back from the weathers: the row at once.
	prompt.pad_button(JOY_BUTTON_LEFT_SHOULDER); said.append(prompt.section)
	for i in 5: prompt.pad_button(JOY_BUTTON_DPAD_RIGHT)
	said.append(prompt.chaos_level)
	prompt.pad_button(JOY_BUTTON_DPAD_LEFT); said.append(prompt.chaos_level)
	var weather: String = prompt.choice
	prompt.pad_button(JOY_BUTTON_DPAD_UP); said.append(prompt.section)
	if prompt.choice != weather: said.append("the weather changed")
	# RB: weather, sliders, chaos, weather.
	for i in 3: prompt.pad_button(JOY_BUTTON_RIGHT_SHOULDER); said.append(prompt.section)
	# A fixed weather has no sliders.
	prompt.choose(prompt.rows.map(func(r): return r.id).find("clear"))
	for i in 2: prompt.pad_button(JOY_BUTTON_RIGHT_SHOULDER); said.append(prompt.section)
	# Down past the last weather; keys do what the D-pad does.
	prompt.choose(prompt.rows.size() - 1)
	prompt.navigate(Vector2i.DOWN); said.append([prompt.section, prompt.row_index == prompt.rows.size() - 1])
	var key := InputEventKey.new(); key.keycode = KEY_LEFT; key.physical_keycode = KEY_LEFT; key.pressed = true
	prompt._gui_input(key); said.append(prompt.chaos_level)
	# The mouse.
	prompt._chaos_buttons[3].pressed.emit(); said.append([prompt.chaos_level, prompt.section])
	prompt._buttons[0].pressed.emit(); said.append(prompt.section)
	prompt.free()
	var want := [2, "full", "steady", 0, 1, 2, 0, 2, 0, [2, true], "light", ["full", 2], 0]
	return true if said == want else "%s, not %s" % [said, want]

func test_drive_and_ride_hand_the_level_on():
	for passenger in [false, true]:
		var browser := Browser.new()
		browser.page = "services"
		browser.selected = {id = "K1", name = "Express", calls = CALLS}
		browser.start_selected(passenger)
		var level: String = browser.weather_prompt.chaos_level
		browser.weather_prompt.pad_button(JOY_BUTTON_A)
		var begun: Array = browser.begun.duplicate()
		browser.free()
		if level != Chaos.chosen(): return "the page opens on %s, not on what was chosen last" % level
		if begun.size() != 1 or begun[0][1].get("chaos", "") != level: return str(begun)
	return true

func test_the_developer_flags():
	var one := Dev.parse(["--dev-service=K1", "--dev-chaos=Full"])
	if not one.ok or one.request.chaos != "full" or one.request.chaos_now != "": return str(one)
	var now := Dev.parse(["--dev-service=K1", "--dev-chaos-now=chaos_flood@1500"])
	if not now.ok or now.request.chaos != "light" or now.request.chaos_now != "flood@1500": return str(now)
	for bad: Array in [["--dev-service=K1", "--dev-chaos=much"], ["--dev-service=K1", "--dev-chaos-now=meteor"], ["--dev-service=K1", "--dev-chaos-now=tree@near"], ["--dev-save=quick", "--dev-chaos=full"], ["--dev-chaos=full"]]:
		if Dev.parse(bad).ok: return "%s was accepted" % [bad]
	return true

func test_the_line_ahead_shows_it_between_the_stations():
	var Card := preload("res://game/line_ahead_card.gd")
	var stop := {code = "KYJ", name = "Kayamkulam", stop = true, route_set = true, distance_m = 9000.0, road = 1, face = true, roads = []}
	var run := {code = "OCR", name = "Ochira", stop = false, route_set = true, distance_m = 2500.0, road = 1, face = true, roads = []}
	var journey := {scheduled = true, distance_m = 9000.0, estimated_seconds = 600.0}
	var kinds := func(line): return Card.plan(journey, line, func(_a): return true).map(func(i): return i.kind)
	var line := {rows = [run, stop]}
	if kinds.call(line) != ["train", "run", "stop"]: return "without: " + str(kinds.call(line))
	for case: Array in [[1000.0, 1], [4000.0, 2], [12000.0, 3]]:
		line.trouble = {text = "Track work", metres = case[0], stop = false}
		if kinds.call(line).find("trouble") != case[1]: return "%s m: %s" % [case[0], kinds.call(line)]
	return true

## The points of the line, under the name chaos has for them.
class Points extends "res://disruptions/kinds/points_stuck.gd":
	func id() -> String: return "chaos_points"
	func title() -> String: return "Points stuck"

func test_a_driver_who_waits_for_stuck_points_is_told_how_far_they_are():
	const Registry := preload("res://disruptions/registry.gd")
	const Facts := preload("res://game/disruption_facts.gd")
	var was = Registry.kinds().get("chaos_points")
	Registry.add(Points.new())
	var result: Variant = _wait_for_points(Facts)
	if was != null: Registry.add(was)
	else: Registry.remove("chaos_points")
	return result

func _wait_for_points(Facts: Script) -> Variant:
	var w: RailWorld = preload("res://tests/disruption_trial.gd").single_line()
	var made := preload("res://disruptions/control.gd").choose(w, {mode = "one", kind = "chaos_points", place = {points = "PA_b", station = "PA", where = "at PA"}, minutes = 60.0, seed = 1})
	if not made.ok: return made.reason
	var asked := {}
	for i in 3600:
		for k in 5: w.step(.2)
		for r: Dictionary in w.disruptions.authority.open():
			if r.what == "wind": asked = r
		if not asked.is_empty(): break
	if asked.is_empty(): return "nobody had to wait"
	var rows: Array = Facts.driver(w, asked.train)
	if rows.is_empty() or rows[0].title != "Wait at signal %s" % w.next_signal(w.trains[asked.train]).id or rows[0].answers.size() != 1 or rows[0].kmh != 0: return "asked: %s" % [rows]
	var desk: Array = Facts.desk(w)
	if desk[0].stage != "worked by hand": return "the desk's word: " + desk[0].stage
	if desk.size() != 1 or desk[0].offers.size() != 1 or desk[0].offers[0].text != "Have them wound over now": return "the desk: %s" % [desk]
	var done: Dictionary = Facts.answer(w, rows[0].answers[0].id)
	if not done.ok or done.said != "You asked control for leave": return str(done)
	for k in 10: w.step(.2)
	if w.disruptions.runs[0].stage != "being wound over": return "stage " + w.disruptions.runs[0].stage
	return true

const HANDLED := {kind = "chaos_works", asked = 20, fastest = 22, whistled = false, clear = 100.0, moved = 12.0}
func _row(more: Dictionary, handled: Dictionary = {}) -> Dictionary:
	return {run = 3, title = "Track work", where = "between Ochira and Kayamkulam", clock = 30000.0, ended = 30900.0, stood = 400.0, cost = 500.0, own = false, did = [], how = "The line is open again.", handled = HANDLED.merged(handled, true)}.merged(more, true)

func test_the_report_says_how_he_handled_it():
	var text: String = Account.words(_row({}))[1]
	for part in ["You kept to the 20 km/h asked for.", "You moved off 12 s after it was clear.", "The line is open again."]:
		if part not in text: return "%s: not in %s" % [part, text]
	if "whistle" in text: return "a gang is not cattle: " + text
	text = Account.words(_row({}, {kind = "chaos_cattle", asked = 30, fastest = 47, moved = -1.0}))[1]
	if "up to 47 km/h where 30 was asked for" not in text or "You did not whistle." not in text or "moved off" in text: return text
	text = Account.words(_row({}, {whistled = true, moved = 0.0}))[1]
	return true if "You whistled." in text and "as soon as it was clear" in text else text

func test_the_report_tells_what_chaos_did_on_the_whole_railway():
	var chaos := {level = "steady", planned = 4, came = 2, dropped = 1, events = [
		{kind = "chaos_works", title = "Track work", where = "between Ochira and Kayamkulam", began = 29900.0, ended = 30900.0, held = ["K1", "L035", "S038"], early = false},
		{kind = "chaos_tree", title = "Tree across the line", where = "near Kollam", began = 33000.0, ended = 33600.0, held = ["L035"], early = false}]}
	var said := Account.chaos_words(chaos)
	if said != ["4 drawn for this journey: 2 came, 1 left out, as there was no safe place for it in time, 1 not yet.", "3 trains were held on the whole railway."]: return str(said)
	said = Account.chaos_words({level = "full", planned = 1, came = 0, dropped = 1, events = []})
	if said != ["1 drawn for this journey: none came, 1 left out, as there was no safe place for it in time."]: return str(said)
	said = Account.chaos_words(chaos.merged({stopped = 31000.0}))
	if "You ended it at 08:36." not in said or "not yet" in said[0]: return str(said)
	# On the page, also as the logbook gives it back; without chaos the page is as it was.
	var d = preload("res://tests/journey_drive.gd").new(2)
	d.begin(); d.step()
	var report: Dictionary = d.report()
	var plain := _labels(report)
	if plain.any(func(t): return t.begins_with("CHAOS") or t == "WHAT WENT WRONG") or report.has("chaos"): return "without chaos: " + str(plain)
	report.troubles = [_row({})]; report.chaos = chaos
	var shown := _labels(JSON.parse_string(JSON.stringify(report)))
	for part in ["CHAOS: STEADY", "WHAT WENT WRONG", "Your train was not held up by it. Train held: L035.", "Time lost to these is not counted against you."]:
		if part not in shown: return "%s: not in %s" % [part, shown]
	if not shown.any(func(t): return t.ends_with("Trains held: K1, L035, S038.")): return str(shown)
	return true

func _labels(report: Dictionary) -> Array:
	var page = preload("res://game/journey_pages.gd").new()
	Engine.get_main_loop().root.add_child(page)
	page.show_report(report, [["Carry on", "report:resume"]])
	var said: Array = page.find_children("*", "Label", true, false).map(func(l): return l.text)
	page.free()
	return said
