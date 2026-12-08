extends RefCounted
## The weather screen and its overview of the whole railway (docs/weather.md "Choosing the
## weather"). Presentation only: nothing here touches the railway.
const Overview := preload("res://game/weather_overview.gd")
const Screen := preload("res://game/weather_screen.gd")
const Field := preload("res://game/weather_field.gd")
const Weather := preload("res://game/weather.gd")
const Options := preload("res://game/graphics_options.gd")

func _overview(size := Vector2(800, 760)) -> Control:
	var view: Control = Overview.new()
	view.size = size
	Overview.warm()
	return view

func test_the_list_has_every_preset_then_the_fixed_levels():
	var rows: Array = Screen.choices()
	var ids: Array = rows.map(func(r): return r.id)
	for preset: Dictionary in Field.presets():
		if not preset.id in ids: return "preset %s missing" % preset.id
	for level in Weather.NAMES:
		if not level in ids: return "fixed level %s missing" % level
	var seen_level := false
	for row: Dictionary in rows:
		if row.kind == "level": seen_level = true
		elif seen_level: return "a preset (%s) after the fixed levels" % row.id
		if str(row.summary).is_empty(): return "%s has no line saying what to expect" % row.id
	if ids.size() != Field.presets().size() + Weather.NAMES.filter(func(n): return not Field.has_preset(n)).size(): return "duplicates in %s" % [ids]
	return true

func test_the_grid_lands_on_the_picture_where_the_rain_is():
	var view := _overview()
	view.show_choice("widespread", 7, 15.0 * 3600.0)
	view.settle()
	if view._image == null: return "no picture made"
	var bounds: Rect2 = view._shown_area
	if not bounds.encloses(Overview._bounds): return "the picture %s does not cover the railway %s" % [bounds, Overview._bounds]
	var cells: Vector2i = view._rain_cells
	# The rain shown is the field's grid over the picture's ground, cell for cell.
	var grid := Field.make("widespread", 7).grid(bounds.position, bounds.end, cells.x, cells.y, 15.0 * 3600.0)
	if grid != view._rain: return "the picture's rain is not the field's grid"
	# And the picture is densest where the rain is: a heavy cell strongly shaded, a dry one
	# at most the faint cloud veil.
	var wet := 0
	for row in range(0, cells.y, 3):
		for col in range(0, cells.x, 3):
			var place := bounds.position + (Vector2(col, row) + Vector2(.5, .5)) * bounds.size / Vector2(cells)
			var r := grid[row * cells.x + col]
			var got: Color = view.shade_at(place)
			if r > .6 and got.a < Overview.rain_colour(.4).a: return "heavy rain %.2f at %s shaded only %.2f" % [r, place, got.a]
			if r > .6: wet += 1
	if wet == 0: return "widespread rain has no heavy cell"
	var sea := Vector2(-150000, 150000)
	if bounds.has_point(sea) and view.rain_at(sea) == 0.0 and view.shade_at(sea).a > Overview.veil_colour(1.0).a + .05: return "dry sea shaded %.2f" % view.shade_at(sea).a
	# North is up: a place further south is lower on the control, and the railway fits inside.
	var a: Vector2 = view.to_control(Vector2(0, -100000))
	var b: Vector2 = view.to_control(Vector2(0, 100000))
	if b.y <= a.y: return "south is not down"
	for corner in [Overview._bounds.position, Overview._bounds.end]:
		var p: Vector2 = view.to_control(corner)
		if p.x < -1 or p.y < -1 or p.x > view.size.x + 1 or p.y > view.size.y + 1: return "the railway runs off the control at %s" % p
	if view.to_map(view.to_control(Vector2(12345, -6789))).distance_to(Vector2(12345, -6789)) > 1.0: return "to_map is not to_control's inverse"
	# The line under the map names its places in plain words.
	# (The tests run on the R101 map, without the Palakkad line.)
	if not "Ernakulam" in view.places_text or view.places_text.split("   ·   ").size() < 3: return "the line under the map says %s" % view.places_text
	view.free()
	return true

func test_rain_reads_as_rain_and_has_no_edge():
	# A cool blue-teal (green and blue over red), not grey-white fog.
	for r in [.1, .5, 1.0]:
		var c := Overview.rain_colour(r)
		if not (c.g > c.r + .05 and c.b > c.r + .05): return "rain %.1f is %s, not blue-teal" % [r, c]
	# No step at any rate: the edge of a shower is soft.
	var last := 0.0
	for i in range(1, 101):
		var a := Overview.rain_colour(i / 100.0).a
		if a - last > .12: return "a step of %.2f in density at rain %.2f" % [a - last, i / 100.0]
		last = a
	return true
func test_rain_shades_rise_with_the_rain():
	if Overview.rain_colour(0.0).a != 0.0: return "dry ground is shaded"
	var last := 0.0
	for r in [.1, .25, .5, .75, 1.0]:
		var a := Overview.rain_colour(r).a
		if a <= last: return "rain %.2f is no denser than less rain" % r
		last = a
	return true

func test_a_fixed_level_shades_the_whole_map_evenly():
	var view := _overview()
	view.show_choice("heavy", 1, 12.0 * 3600.0)
	view.settle()
	if absf(view._shown_level - float(Weather.PRESETS.heavy.rain)) > .001: return "heavy shows rain %.2f" % view._shown_level
	if view._task >= 0: return "a fixed level asked the worker for a picture"
	view.show_choice("clear", 1, 12.0 * 3600.0)
	if view._shown_level != 0.0: return "clear shows rain"
	view.free()
	return true

func test_the_controller_picks_a_preset_and_applies_it():
	var screen: Control = Screen.new()
	screen.size = Vector2(1488, 820)
	screen.open("clear")
	var chosen := []
	screen.applied.connect(func(choice): chosen.append(choice))
	var start: int = screen.row
	if screen.current().id != "clear": return "opened on %s, not the choice in use" % screen.current().id
	# Up from Clear, to the last preset over the whole map.
	screen.navigate(Vector2i.UP)
	var picked: Dictionary = screen.current()
	if screen.row != start - 1: return "up moved %d rows" % (screen.row - start)
	if picked.kind != "preset": return "up from Clear is %s" % picked.id
	if screen.overview.choice != picked.id: return "the map did not follow: it shows %s" % screen.overview.choice
	# Left and right move the clock; the choice stays.
	var before: float = screen.clock
	screen.navigate(Vector2i.RIGHT)
	if absf(fposmod(screen.clock - before, 86400.0) - Screen.SCRUB) > 1.0: return "right moved the clock %.0f s" % (screen.clock - before)
	if screen.current().id != picked.id: return "right changed the choice"
	# A (or Enter) uses it.
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	screen._gui_input(accept)
	if chosen != [picked.id]: return "applied %s, want [%s]" % [chosen, picked.id]
	if screen.in_use != picked.id: return "not marked in use"
	# Down wraps round the list.
	for i in screen.rows.size(): screen.navigate(Vector2i.DOWN)
	if screen.current().id != picked.id: return "a full turn down landed on %s" % screen.current().id
	screen.free()
	return true

func test_the_settings_keep_a_preset_and_name_it():
	var options = Options.new()
	options.settings_path = "user://test_weather_overview_graphics.cfg"
	if not options.set_option("weather", "ghat_storms"): return "a preset was refused"
	if options.label_for("weather") != str(Field.preset_info("ghat_storms").name): return "labelled %s" % options.label_for("weather")
	if options.set_option("weather", "no_such_weather"): return "an unknown weather was kept"
	if not options.set_option("weather", "stormy") or options.label_for("weather") != "Stormy": return "the fixed levels no longer work"
	options.set_option("weather", "coast")
	options.save()
	var again = Options.new()
	again.settings_path = options.settings_path
	again.restore(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(options.settings_path))
	if again.values.weather != "coast": return "a saved preset came back as %s" % again.values.weather
	return true

func test_the_rain_on_the_map_follows_the_clock():
	var rain = preload("res://game/weather_map_rain.gd").new()
	var field = Field.make("widespread", 7)
	var seen := Rect2(-60000, -150000, 200000, 350000)
	var t0 := 15.0 * 3600.0
	rain.update(field, seen, t0)
	rain.settle()
	if not rain.shown() or rain.clock != t0: return "no picture for %.0f (clock %.0f)" % [t0, rain.clock]
	if not rain.area.encloses(seen): return "the picture %s does not cover the view %s" % [rain.area, seen]
	var first: PackedByteArray = rain._image.get_data()
	# Ten railway seconds later: the same picture, nothing asked of the worker.
	rain.update(field, seen, t0 + 10.0)
	if rain._task >= 0: return "a new picture after ten seconds"
	# Half an hour later the cells have moved: a new picture for the new clock.
	rain.update(field, seen, t0 + 1800.0)
	if rain._task < 0: return "no new picture after half an hour"
	rain.settle()
	if rain.clock != t0 + 1800.0: return "the picture is for %.0f" % rain.clock
	if rain._image.get_data() == first: return "the rain did not move in half an hour"
	# Zoomed right in: a finer picture of the smaller view.
	var close := Rect2(10000, -10000, 20000, 12000)
	rain.update(field, close, t0 + 1800.0)
	rain.settle()
	if rain.area.size.x > close.size.x * 2.0: return "zooming in kept the coarse picture over %s" % rain.area
	# No field (a fixed level): nothing drawn.
	rain.update(null, seen, t0)
	var still: bool = rain.shown()
	rain.release()
	if still: return "rain shown without a field"
	return true

func test_the_desk_draws_the_journeys_own_field():
	var State := preload("res://game/weather_state.gd")
	var kept = State.field
	var map = preload("res://game/dispatch_plan_map.gd").new()
	State.field = Field.make("coast", 11)
	var result = true
	if map.rain_field() != null: result = "a map that is not the desk's took the journey's field"
	map.run_weather = true
	if result is bool and map.rain_field() != State.field: result = "the desk does not draw the journey's field"
	var own = Field.make("break", 2)
	map.weather_field = own
	if result is bool and map.rain_field() != own: result = "a field given to the map (Explore by time) is not the one drawn"
	State.field = kept
	map.free()
	return result
func test_the_console_names_the_field_and_the_nearest_cells():
	var Console := preload("res://game/debug_console.gd")
	var State := preload("res://game/weather_state.gd")
	var kept := [State.field, State.cells, State.place, State.cells_clock]
	var field = Field.make("ghat_storms", 42)
	var clock := 16.0 * 3600.0
	State.field = field
	State.cells_clock = clock
	# A dry place with cells round it.
	var place := Vector2.ZERO
	for x in range(-40000, 80000, 4000):
		var p := Vector2(x, -60000)
		if float(field.sample(p, clock).rain) == 0.0 and not field.cells_near(p, clock).is_empty():
			place = p
			break
	State.place = place
	State.cells = field.cells_near(place, clock)
	var console = Console.new()
	console._reach_since = -100000.0
	console._reach_update(State.cells)
	# (Waited for by the console itself, which takes the finished task.)
	while console._reach_task >= 0 and not WorkerThreadPool.is_task_completed(console._reach_task): OS.delay_msec(5)
	console._reach_since = Time.get_ticks_msec()
	console._reach_update(State.cells)
	var text := "\n".join(console.field_lines())
	var reach: Dictionary = console._reach_shown.duplicate()
	console.free()
	var first: Dictionary = State.cells[0]
	State.field = kept[0]; State.cells = kept[1]; State.place = kept[2]; State.cells_clock = kept[3]
	for want in ["ghat_storms", "seed 42", "gloom here", "gloom ", "approaching" if "approaching" in text else "moving away"]:
		if not want in text: return "the console lacks %s:\n%s" % [want, text]
	# The distance is to where it rains, never nearer than the cell's bounding circle.
	var to_rain = reach.get(int(first.id))
	if to_rain == null: return "no distance to rain worked out:\n%s" % text
	if float(to_rain) >= 0.0 and float(to_rain) < float(first.distance) - 300.0: return "rain at %.0f m, inside the bounding circle's %.0f m" % [to_rain, first.distance]
	if float(to_rain) > 0.0 and float(field.sample(place + (first.centre - place).normalized() * float(to_rain), clock).rain) < .05: return "no rain where the console says it starts"
	if Console.compass(Vector2(0, -1)) != "N" or Console.compass(Vector2(1, 0)) != "E" or Console.compass(Vector2(0, 1)) != "S" or Console.compass(Vector2(-1, -1)) != "NW": return "compass points wrong"
	return true

func test_storm_dark_stands_out_from_heavy_rain():
	var heavy := Overview.rain_colour(.9)
	var dark := Overview.storm_dark(heavy, .9)
	if dark.get_luminance() > heavy.get_luminance() * .6: return "a storm's dark core (%.2f) is not much darker than heavy rain (%.2f)" % [dark.get_luminance(), heavy.get_luminance()]
	if dark.a < heavy.a: return "the dark core is thinner than the rain round it"
	if Overview.words({rain = .9, gloom = .7}, 15 * 3600.0) != "severe storm": return "gloom over .5 is not a severe storm"
	return true