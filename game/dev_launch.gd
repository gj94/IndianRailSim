extends RefCounted
## The development launcher (docs/dev-launcher.md): flags after `--` that start the game
## straight in a journey, with no menus on the way. The user, 5 Dec 2026: "a development
## launcher that jumps into a save or a service at a given time under AI control without
## the UI". tools/dev-launch.ps1 starts it; the packaged game takes the same flags
## (TrainGame.exe -- --dev-service=V001 --dev-time=07:20 --dev-view=headout).
##
## Three steps, each on the game's own paths:
##   parse()    the flags to a request, checked before anything loads (game/launch.gd)
##   prepare()  on the loading thread: the save, the service's prepared start or the railway
##              at the time (Explore by time's five-minute states, run on under the AI to the
##              minute asked for), the train and the place
##   Runner     in the journey (game/main.gd), once it is built: the view, who drives, the
##              speed, and a picture when one is asked for
## Anything wrong is said on screen (Home's card, or a toast in the journey) and in the log,
## on a line beginning "DEVLAUNCH".
const Starts := preload("res://persistence/service_starts.gd")
const Times := preload("res://persistence/railway_times.gd")
const Days := preload("res://persistence/operating_days.gd")
const Store := preload("res://persistence/save_store.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Clock := preload("res://sim/world_clock.gd")
const Trackside := preload("res://game/trackside_start.gd")
const Coaches := preload("res://game/coach_directory.gd")

## Every flag, with whether it takes a value, and its one-line help.
const FLAGS := {
	"--dev-save": [true, "<slot>[:backup] | latest | <file.tgs>   a saved journey (slots quick, 1-5, auto1-3)"],
	"--dev-service": [true, "<id>   a service of the day: its prepared start, or with --dev-time where it is then"],
	"--dev-time": [true, "HH:MM[:SS] | D2-HH:MM   the railway at that time (day 2 runs to 07:45)"],
	"--dev-view": [true, "cab | headout[:left|right][:back] | passenger[:first|middle|last] | seat:<coach>[:<seat>] | platform:<station>[:<number>] | track:<edge>:<metres> | free | tied | outside[:close|far|tail] | desk"],
	"--dev-ai": [false, "the AI drives your train (the default for a service or a time)"],
	"--dev-drive": [false, "you drive (cab, head out, outside, tied, free or desk views)"],
	"--dev-speed": [true, "1 | 2 | 4 | 8 | 16 | 32   fast-forward from the start"],
	"--dev-paused": [false, "start paused, as a normal start does"],
	"--dev-clean": [false, "hide the HUD (F4)"],
	"--dev-weather": [true, "clear | hazy | overcast | light | medium | heavy | stormy | <preset>[:<seed>]   for this run, not saved (monsoon = heavy; presets of the weather over the map: break, scattered, changing, coast, ghat_storms, widespread, stormy_night; the seed fixes its showers)"],
	"--dev-graphics": [true, "Performance | Balanced | High | Epic   for this run, not saved"],
	"--dev-chaos": [true, "off | light | steady | full   the chaos on your route (docs/chaos-screens.md); --chaos-seed=N repeats one"],
	"--dev-chaos-now": [true, "works | signal | rockfall | flood | tree | cattle | points [@metres]   one ahead of your train at once and nothing else, 3000 m if no metres are given"],
	"--dev-shot": [true, "<file.png>   once the place has loaded, save the game's picture and quit"],
	"--dev-shot-after": [true, "<seconds>   how long to let it run before the picture (default 5)"],
}
## The flags that say where to start; the rest only change a start.
const PLACE := ["--dev-save", "--dev-service", "--dev-time", "--dev-view"]
const VIEWS := ["cab", "headout", "passenger", "seat", "platform", "track", "free", "tied", "outside", "desk"]
## Views a player can drive from (the others hand the train to the AI, as the game does).
const DRIVABLE := ["cab", "headout", "outside", "tied", "free", "desk"]
const SPEEDS := [1, 2, 4, 8, 16, 32]
## game/weather.gd's levels; "monsoon" (the old single rain level) still means heavy rain.
## The presets of the weather over the map (game/weather_field.gd) are choices too, with an
## optional seed: --dev-weather=coast:1234.
const WEATHER := ["clear", "hazy", "overcast", "light", "medium", "heavy", "stormy", "changing", "monsoon"]

## The weather choices --dev-weather takes.
static func weather_choices() -> Array:
	var out := WEATHER.duplicate()
	for id in preload("res://game/weather_field.gd").preset_ids():
		if id not in out: out.append(id)
	return out
const Chaos := preload("res://game/disruption_chaos.gd")
const CHAOS_KINDS := ["works", "signal", "rockfall", "flood", "tree", "cattle", "points"]
const GRAPHICS := ["Performance", "Balanced", "High", "Epic"]
## A place on its own, with no time or service, is the railway at 08:00.
const DEFAULT_TIME := 8 * 3600.0
## The free camera's place: over the track ahead of the train's head, looking back down
## along the train. Over the track because the railway keeps that space clear: 28 m off to
## the side and 9 m up stood inside a tree at Ernakulam (6 Dec 2026); 18 m clears the masts,
## the wires and the platform roofs.
const FREE_AHEAD := 35.0
const FREE_UP := 18.0
const FREE_LOOK_BACK := 60.0

## The flags in `args` (OS.get_cmdline_user_args()) as a start request:
## {} when there is no --dev- flag; {ok=false, reason} when they cannot work;
## {ok=true, launch, request} otherwise. `launch` is false when only the weather or the
## graphics were given (they apply to any journey; no start is made).
static func parse(args: Array) -> Dictionary:
	var given := {}
	for raw in args:
		var arg := str(raw)
		if not arg.begins_with("--dev-"): continue
		var name := arg.get_slice("=", 0)
		var has_value := "=" in arg
		var value := arg.substr(name.length() + 1).strip_edges() if has_value else ""
		if not FLAGS.has(name):
			return _error("unknown flag %s. Known flags: %s." % [name, ", ".join(FLAGS.keys())])
		if FLAGS[name][0] and value.is_empty():
			return _error("%s needs a value: %s=%s" % [name, name, FLAGS[name][1].get_slice("   ", 0)])
		if not FLAGS[name][0] and has_value:
			return _error("%s takes no value (%s)" % [name, arg])
		given[name] = value
	if given.is_empty(): return {}
	var request := {save = "", backup = false, service = "", time = -1.0, view = {kind = ""}, driver = "",
		speed = 0, paused = given.has("--dev-paused"), clean = given.has("--dev-clean"), shot = "", shot_after = 5.0,
		weather = "", weather_seed = -1, graphics = "", chaos = "", chaos_now = "", args = " ".join(given.keys().map(func(k): return k + ("=" + given[k] if not given[k].is_empty() else "")))}
	if given.has("--dev-save"):
		var text: String = given["--dev-save"]
		if text.to_lower().ends_with(":backup"):
			request.backup = true
			text = text.left(text.length() - 7)
		if text.to_lower() in Store.SLOTS or text.to_lower() == "latest":
			request.save = text.to_lower()
		elif text.is_absolute_path() or text.begins_with("user://"):
			if request.backup: return _error("--dev-save=<file>:backup: give the .bak file itself instead")
			request.save = text
		else:
			return _error("--dev-save=%s is not a slot (quick, 1-5, auto1-3, latest) or a full path to a save file" % text)
		if given.has("--dev-service") or given.has("--dev-time"):
			return _error("--dev-save restores its own railway: it cannot be combined with --dev-service or --dev-time")
	if given.has("--dev-service"):
		var id: String = given["--dev-service"].to_upper()
		if not id.is_valid_identifier(): return _error("--dev-service=%s is not a service id (like K1, V001, L045)" % given["--dev-service"])
		request.service = id
	if given.has("--dev-time"):
		request.time = parse_time(given["--dev-time"])
		if request.time < 0.0: return _error("--dev-time=%s: give HH:MM or HH:MM:SS (07:20), or D2-HH:MM for the second morning" % given["--dev-time"])
	if given.has("--dev-view"):
		var view := parse_view(given["--dev-view"])
		if not view.ok: return _error(view.reason)
		request.view = view.view
	if given.has("--dev-ai") and given.has("--dev-drive"):
		return _error("--dev-ai and --dev-drive both given: choose one")
	if given.has("--dev-ai"): request.driver = "ai"
	if given.has("--dev-drive"):
		request.driver = "drive"
		if not request.view.kind.is_empty() and request.view.kind not in DRIVABLE:
			return _error("--dev-drive cannot drive from the %s view: the AI drives while you ride or stand (use cab, headout, outside, tied, free or desk)" % request.view.kind)
	if given.has("--dev-speed"):
		var speed := str(given["--dev-speed"]).to_lower().trim_prefix("x").trim_prefix("×")
		if not speed.is_valid_int() or int(speed) not in SPEEDS:
			return _error("--dev-speed=%s: choose one of 1, 2, 4, 8, 16, 32" % given["--dev-speed"])
		request.speed = int(speed)
	if given.has("--dev-weather"):
		var text := str(given["--dev-weather"]).to_lower()
		request.weather = text.get_slice(":", 0)
		if request.weather not in weather_choices(): return _error("--dev-weather=%s: choose %s (monsoon = heavy)" % [given["--dev-weather"], ", ".join(weather_choices().filter(func(w): return w != "monsoon"))])
		if ":" in text:
			var seed_text := text.get_slice(":", 1)
			if not preload("res://game/weather_field.gd").has_preset(request.weather): return _error("--dev-weather=%s: only a preset of the weather over the map takes a seed" % given["--dev-weather"])
			if not seed_text.is_valid_int() or int(seed_text) < 0: return _error("--dev-weather=%s: the seed is a whole number, 0 or more" % given["--dev-weather"])
			request.weather_seed = int(seed_text)
	if given.has("--dev-graphics"):
		request.graphics = graphics_preset(given["--dev-graphics"])
		if request.graphics.is_empty(): return _error("--dev-graphics=%s: choose Performance, Balanced, High or Epic" % given["--dev-graphics"])
	if given.has("--dev-chaos"):
		request.chaos = str(given["--dev-chaos"]).to_lower()
		if request.chaos not in Chaos.ORDER: return _error("--dev-chaos=%s: choose %s" % [given["--dev-chaos"], ", ".join(Chaos.ORDER)])
	if given.has("--dev-chaos-now"):
		var what := str(given["--dev-chaos-now"]).to_lower().trim_prefix("chaos_")
		if what.get_slice("@", 0) not in CHAOS_KINDS or ("@" in what and not what.get_slice("@", 1).is_valid_float()):
			return _error("--dev-chaos-now=%s: give one of %s, with @metres if wanted (works@1500)" % [given["--dev-chaos-now"], ", ".join(CHAOS_KINDS)])
		request.chaos_now = what
		if request.chaos in ["", "off"]: request.chaos = "light"
	if not request.chaos.is_empty() and not request.save.is_empty(): return _error("--dev-chaos: a save keeps the chaos it was saved with")
	if given.has("--dev-shot"):
		var shot: String = given["--dev-shot"]
		if not shot.to_lower().ends_with(".png"): return _error("--dev-shot=%s: the picture is a .png file" % shot)
		if not (shot.is_absolute_path() or shot.begins_with("user://")): return _error("--dev-shot=%s: give a full path (tools/dev-launch.ps1 makes one for you)" % shot)
		request.shot = shot
	if given.has("--dev-shot-after"):
		var after := str(given["--dev-shot-after"])
		if not after.is_valid_float() or float(after) < 0.0 or float(after) > 3600.0: return _error("--dev-shot-after=%s: seconds, 0 to 3600" % after)
		if request.shot.is_empty(): return _error("--dev-shot-after needs --dev-shot=<file.png>")
		request.shot_after = float(after)
	var place := PLACE.any(func(flag): return given.has(flag))
	if not place:
		var start_only: Array = given.keys().filter(func(flag): return flag not in ["--dev-weather", "--dev-graphics"])
		if not start_only.is_empty():
			return _error("%s changes a start, but no start was given: add --dev-service, --dev-time, --dev-save or --dev-view" % start_only[0])
		return {ok = true, launch = false, request = request}
	return {ok = true, launch = true, request = request}

static func _error(text: String) -> Dictionary:
	return {ok = false, reason = "Developer start: " + text}

## "07:20", "7:20", "07:20:30", "31:20" (hours past midnight into day 2) or "D2-07:20":
## railway seconds from the day's first midnight, or -1.
static func parse_time(text: String) -> float:
	var rest := text.strip_edges()
	var day := 1
	if rest.to_upper().begins_with("D") and "-" in rest:
		var number := rest.substr(1, rest.find("-") - 1)
		if not number.is_valid_int(): return -1.0
		day = int(number)
		rest = rest.substr(rest.find("-") + 1)
		if day < 1 or day > 2: return -1.0
	var parts := rest.split(":")
	if parts.size() not in [2, 3]: return -1.0
	for part in parts:
		if part.is_empty() or part.length() > 2 or not part.is_valid_int(): return -1.0
	var hour := int(parts[0])
	var minute := int(parts[1])
	var second := int(parts[2]) if parts.size() == 3 else 0
	if minute > 59 or second > 59 or hour < 0 or hour > (23 if day > 1 else 47): return -1.0
	return (day - 1) * Clock.DAY + hour * 3600.0 + minute * 60.0 + second

## "07:20" on the first day, "D2 07:20" on the second; seconds shown only when not whole minutes.
static func time_text(clock: float) -> String:
	var text := Clock.format_time(clock)
	if text.ends_with(":00"): text = text.left(5)
	return ("D%d " % Clock.day(clock) if Clock.day(clock) > 1 else "") + text

## A --dev-view value: {ok, view} or {ok=false, reason}.
static func parse_view(text: String) -> Dictionary:
	var parts := Array(text.strip_edges().split(":"))
	var kind := str(parts[0]).to_lower()
	var extra := parts.slice(1).map(func(p): return str(p).strip_edges())
	var view := {kind = kind}
	var usage: String = FLAGS["--dev-view"][1]
	match kind:
		"cab", "free", "tied", "desk":
			if not extra.is_empty(): return {ok = false, reason = "Developer start: --dev-view=%s takes nothing after it" % text}
		"outside":
			# The game's own outside cameras (game/controller_camera.gd): chase, far chase, rear.
			view.preset = "close"
			if extra.size() > 1 or (extra.size() == 1 and extra[0].to_lower() not in ["close", "far", "tail"]):
				return {ok = false, reason = "Developer start: --dev-view=%s: outside takes close, far or tail" % text}
			if extra.size() == 1: view.preset = extra[0].to_lower()
		"headout":
			view.side = -1
			view.back = false
			for word: String in extra:
				match word.to_lower():
					"left": view.side = -1
					"right": view.side = 1
					"back": view.back = true
					_: return {ok = false, reason = "Developer start: --dev-view=%s: headout takes left, right and back (headout:right:back)" % text}
		"passenger":
			view.which = "first"
			if extra.size() > 1 or (extra.size() == 1 and extra[0].to_lower() not in ["first", "middle", "last"]):
				return {ok = false, reason = "Developer start: --dev-view=%s: passenger takes first, middle or last" % text}
			if extra.size() == 1: view.which = extra[0].to_lower()
		"seat":
			if extra.is_empty() or extra.size() > 2 or extra.any(func(p): return not p.is_valid_int() or int(p) < 1):
				return {ok = false, reason = "Developer start: --dev-view=%s: give seat:<coach>[:<seat>], numbered as on the seat map (seat:3:41)" % text}
			view.coach = int(extra[0])
			view.seat = int(extra[1]) if extra.size() == 2 else 0
		"platform":
			if extra.is_empty() or extra[0].is_empty() or extra.size() > 2:
				return {ok = false, reason = "Developer start: --dev-view=%s: give platform:<station code or name>[:<platform number>] (platform:ERS:3)" % text}
			view.station = extra[0]
			view.platform = 0
			if extra.size() == 2:
				if not extra[1].is_valid_int() or int(extra[1]) < 1: return {ok = false, reason = "Developer start: --dev-view=%s: the platform is a number" % text}
				view.platform = int(extra[1])
		"track":
			if extra.size() < 2 or not extra[-1].is_valid_float() or float(extra[-1]) < 0.0:
				return {ok = false, reason = "Developer start: --dev-view=%s: give track:<edge>:<metres along it> (track:E_ERS_DN_3:250)" % text}
			view.edge = ":".join(extra.slice(0, extra.size() - 1))
			view.s = float(extra[-1])
			if view.edge.is_empty(): return {ok = false, reason = "Developer start: --dev-view=%s: the edge is missing" % text}
		_:
			return {ok = false, reason = "Developer start: --dev-view=%s: unknown view. Views: %s" % [text, usage]}
	return {ok = true, view = view}

static func graphics_preset(text: String) -> String:
	for name: String in GRAPHICS:
		if name.to_lower() == text.strip_edges().to_lower(): return name
	return ""

## What the start is, for the loading screen and the log ("V001 · 07:20 · head out, left").
static func describe(request: Dictionary) -> String:
	var words := []
	if not str(request.save).is_empty(): words.append(("save " if request.save in Store.SLOTS or request.save == "latest" else "") + str(request.save) + (" (backup)" if request.backup else ""))
	if not str(request.service).is_empty(): words.append(request.service)
	if float(request.time) >= 0.0: words.append(time_text(request.time))
	if not str(request.view.kind).is_empty(): words.append(view_text(request.view))
	if request.driver == "drive": words.append("you drive")
	elif request.driver == "ai": words.append("AI driving")
	if int(request.speed) > 1: words.append("×%d" % request.speed)
	if not str(request.get("chaos", "")).is_empty(): words.append("chaos " + request.chaos + (", now " + str(request.chaos_now) if not str(request.chaos_now).is_empty() else ""))
	return " · ".join(words)

static func view_text(view: Dictionary) -> String:
	match str(view.kind):
		"headout": return "head out, " + ("right" if view.side > 0 else "left") + (", looking back" if view.back else "")
		"passenger": return "passenger, %s coach" % view.which
		"seat": return "coach %d, seat %s" % [view.coach, str(view.seat) if view.seat > 0 else "any"]
		"platform": return "platform at %s%s" % [view.station, (" %d" % view.platform) if view.platform > 0 else ""]
		"track": return "beside %s at %.0f m" % [view.edge, view.s]
		"free": return "free camera"
		"tied": return "free camera tied to the train"
		"outside": return {close = "chase camera", far = "far chase camera", tail = "rear camera"}.get(str(view.get("preset", "close")), "outside view")
		"desk": return "dispatcher's desk"
	return str(view.kind)

## Hands what prepare() loaded to the journey: a save as the saved-journeys page does, a
## start as Explore by time does, and the request for the Runner (game/launch.gd).
static func stage(tree: SceneTree, result: Dictionary, request: Dictionary) -> void:
	var dev := request.duplicate(true)
	dev.chosen = result.get("chosen", false)
	if result.has("session"):
		if result.has("spot"): dev.spot = result.spot
		tree.set_meta("resume_session", result)
	else:
		Days.stage_start(tree, result)
	if not str(request.get("chaos", "")).is_empty(): tree.set_meta(Chaos.META, request.chaos)
	if not str(request.get("chaos_now", "")).is_empty(): tree.set_meta(Chaos.NOW, request.chaos_now)
	tree.set_meta("dev_launch", dev)

## Prints the line scripts look for, and returns the text.
static func report(text: String, failed: bool = false) -> String:
	if failed:
		print("DEVLAUNCH error: ", text)
		push_warning(text)
	else:
		print("DEVLAUNCH ", text)
	return text

# --- On the loading thread -------------------------------------------------------------

## The railway for the request (worker thread; nothing in the scene is touched).
## `progress` is called with the railway clock while it runs on to the time asked for;
## `cancelled` returns true to stop. A prepared start: {ok, dev, world, service, mode, ...}
## as Explore by time stages it; a save: {ok, dev, world, session}; or {ok=false, reason}.
static func prepare(request: Dictionary, day_id: String = "round_the_clock", progress: Callable = Callable(), cancelled: Callable = Callable()) -> Dictionary:
	if not str(request.save).is_empty(): return _prepare_save(request)
	var day := Days.definition(day_id)
	var row := {}
	if not str(request.service).is_empty():
		var starts := Starts.catalogue(day.starts)
		if not starts.ok: return _error(str(starts.reason))
		for entry: Dictionary in starts.data.services:
			if str(entry.id).to_upper() == request.service: row = entry; break
		if row.is_empty(): return _error("there is no service %s in %s. %s" % [request.service, day.name, _similar(starts.data.services, request.service)])
	if float(request.time) < 0.0 and not row.is_empty(): return _prepare_service_start(request, day, row)
	return _prepare_time(request, day, row, progress, cancelled)

## Service ids sharing the asked one's letters, to say what there is instead.
static func _similar(services: Array, id: String) -> String:
	var letters := ""
	for c in id:
		if c.unicode_at(0) >= 65 and c.unicode_at(0) <= 90: letters += c
		else: break
	var ids := []
	for entry: Dictionary in services:
		if not letters.is_empty() and str(entry.id).begins_with(letters): ids.append(str(entry.id))
	if ids.is_empty():
		for entry: Dictionary in services.slice(0, 8): ids.append(str(entry.id))
		return "Ids look like " + ", ".join(ids) + "."
	ids.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return "%s services run: %s." % [letters, ", ".join(ids.slice(0, 12)) + (" … " + ids[-1] if ids.size() > 12 else "")]

## The service standing at its origin, as the departures browser loads it.
static func _prepare_service_start(request: Dictionary, day: Dictionary, row: Dictionary) -> Dictionary:
	var result := Starts.load_start(row, day.starts)
	if not result.ok: return _error(str(result.reason))
	var w: RailWorld = result.world
	if w.dispatcher().predictive.enabled != (day.dispatcher == "predictive"): return _error("the prepared start uses a different dispatcher. Update the game.")
	if request.driver == "drive": Starts.select(w, row.id)
	var staged := {ok = true, dev = true, world = w, service = str(row.id), mode = "departure", timetable_id = day.id, passenger_start = false}
	return _place(staged, request)

## The railway at the time: Explore by time's five-minute state at or before it, run on
## under the AI to the second asked for.
static func _prepare_time(request: Dictionary, day: Dictionary, row: Dictionary, progress: Callable, cancelled: Callable) -> Dictionary:
	var times := Times.catalogue(day.times)
	if not times.ok: return _error(str(times.reason))
	if times.data.get("dispatcher", "classic") != day.dispatcher: return _error("this operating day needs matching dispatcher data. Update the game.")
	var states: Array = times.data.states
	var clock: float = float(request.time) if float(request.time) >= 0.0 else DEFAULT_TIME
	var first: float = float(states[0].clock)
	var last: float = float(states[-1].clock)
	if clock < first or clock >= last + 300.0:
		return _error("%s is outside the prepared day, which runs from %s to %s" % [time_text(clock), time_text(first), time_text(last + 300.0)])
	var state: Dictionary = states[clampi(floori((clock - first) / 300.0), 0, states.size() - 1)]
	var loaded := Times.load_state(state, day.times)
	if not loaded.ok: return _error(str(loaded.reason))
	var w: RailWorld = loaded.world
	if w.dispatcher().predictive.enabled != (day.dispatcher == "predictive"): return _error("the prepared time uses a different dispatcher. Update the game.")
	# On under the AI, as the day ran when it was made.
	var shown := -INF
	while w.clock_seconds() < clock - .0005:
		if cancelled.is_valid() and cancelled.call(): return _error("cancelled")
		w.step(minf(.25, clock - w.clock_seconds()))
		if progress.is_valid() and w.clock_seconds() - shown >= 5.0:
			shown = w.clock_seconds()
			progress.call(shown)
	var running: Array = Times.available(w)
	var id := ""
	if not row.is_empty():
		if not running.any(func(t): return t.id == row.id): return _error(_not_running(row, clock))
		id = str(row.id)
	var staged := {ok = true, dev = true, world = w, mode = "ride", timeline = str(state.id), timetable_id = day.id, passenger_start = false}
	var placed := _place(staged, request)
	if not placed.ok: return placed
	if id.is_empty():
		if running.is_empty(): return _error("no passenger service is running at %s to start with" % time_text(clock))
		var spot: Dictionary = placed.get("spot", {})
		if spot.has("eye") and str(placed.get("mode", "")) == "station":
			# On a platform, on no train: the next train due there holds the session (game/on_foot.gd).
			var anchor := preload("res://game/on_foot.gd").anchor(w, int(placed.get("station", -1)), str(spot.get("road", "")), running, spot.eye)
			running.sort_custom(func(a, b): return a.id == anchor and b.id != anchor)
		elif spot.has("eye"):
			# A place on its own: the train nearest it, as Explore by time chooses.
			var at: Vector3 = spot.eye
			running.sort_custom(func(a, b): return w.graph.position(a.path[0].edge, a.head_s).distance_squared_to(at) < w.graph.position(b.path[0].edge, b.head_s).distance_squared_to(at))
		else:
			# A train view: the fastest running service, the same one every time (as the benchmark).
			running.sort_custom(func(a, b): return a.speed > b.speed or (a.speed == b.speed and a.id < b.id))
		id = running[0].id
		placed.chosen = true
	placed.service = id
	return placed

## Why a service is not on the railway at a time, and a time when it is.
static func _not_running(row: Dictionary, clock: float) -> String:
	var calls: Array = row.get("calls", [])
	var start := float(row.get("departure", row.start_clock))
	var end := float(calls[-1].arrival) if not calls.is_empty() else start + float(row.get("duration", 0.0))
	var suggest := ceilf(start / 300.0) * 300.0 + 300.0
	if suggest > end - 60.0: suggest = ceilf(start / 60.0) * 60.0
	var when := "has finished by then" if clock > end else ("has not started by then" if clock < start else "is not out on the railway then")
	return "%s %s: it runs from %s to %s. Try --dev-time=%s" % [row.id, when, time_text(start), time_text(end), time_text(suggest).replace("D2 ", "D2-")]

## A save: its railway and session, read and checked as the saved-journeys page does.
static func _prepare_save(request: Dictionary) -> Dictionary:
	var store := Store.new()
	var slot: String = request.save
	var read: Dictionary
	if slot == "latest":
		var newest := {}
		for entry: Dictionary in store.slots():
			for backup: bool in [false, true]:
				if not (entry.backup if backup else entry.ok): continue
				var summary: Dictionary = entry.backup_summary if backup else entry.summary
				if newest.is_empty() or str(summary.get("saved_at", "")) > str(newest.saved_at):
					newest = {slot = entry.id, backup = backup, saved_at = str(summary.get("saved_at", ""))}
		if newest.is_empty(): return _error("there are no readable saves in " + ProjectSettings.globalize_path(store.directory))
		read = store.read_slot(newest.slot, newest.backup)
		report("latest save is %s%s, saved %s" % [Store.label(newest.slot), " (backup)" if newest.backup else "", newest.saved_at])
	elif slot in Store.SLOTS:
		if not FileAccess.file_exists(store.path(slot, request.backup)): return _error("%s%s is empty (%s)" % [Store.label(slot), " backup" if request.backup else "", ProjectSettings.globalize_path(store.path(slot, request.backup))])
		read = store.read_slot(slot, request.backup)
	else:
		if not FileAccess.file_exists(slot): return _error("no save file at " + slot)
		read = store.read_file(slot)
	if not read.ok: return _error(str(read.reason))
	var result := Snapshot.restore(read.data.checkpoint)
	if not result.ok: return _error(str(result.reason))
	var issue := preload("res://game/save_validation.gd").check(result.world, result.session)
	if not issue.is_empty(): return _error(issue)
	result.dev = true
	return _place(result, request)

## A start on a platform or beside a track: the place, found on the loaded railway.
## (Prepared starts become Explore by time's "station" and "track" starts; a save takes
## the place in the journey.)
static func _place(staged: Dictionary, request: Dictionary) -> Dictionary:
	var view: Dictionary = request.view
	var w: RailWorld = staged.world
	var spot := {}
	match str(view.kind):
		"platform":
			var found := find_station(w, view.station)
			if not found.ok: return found
			var station: Dictionary = w.stations[found.index]
			if int(view.platform) > 0:
				var road := ""
				var numbers := []
				for entry: Dictionary in Trackside.platforms(station):
					var listed: Array = station.get("platform_details", {}).get(entry.road, {}).get("platform_numbers", [])
					for n in listed: numbers.append(int(n))
					if listed.any(func(n): return int(n) == int(view.platform)): road = entry.road
				if road.is_empty():
					numbers.sort()
					return _error("%s has no platform %d%s" % [station.name, view.platform, (": its platforms are " + ", ".join(numbers.map(func(n): return str(n)))) if not numbers.is_empty() else " (no platforms to stand on)"])
				spot = Trackside.platform_spot(w, found.index, road)
			else:
				spot = Times.station_spot(w, found.index)
			if spot.is_empty(): return _error("%s has no platform to stand on in this map" % station.name)
			staged.station = found.index
		"track":
			var edge := str(view.edge)
			if not w.graph.edges.has(edge):
				for id: String in w.graph.edges:
					if id.to_lower() == edge.to_lower(): edge = id; break
			if not w.graph.edges.has(edge): return _error("there is no track edge %s (edge names are on the dispatcher's map and in tools/look.gd's LOOK lines)" % view.edge)
			var length: float = w.graph.edges[edge].length
			if float(view.s) > length: return _error("edge %s is %.0f m long: give 0 to %.0f" % [edge, length, length])
			spot = Trackside.spot(w, edge, float(view.s))
	if spot.is_empty(): return staged
	staged.spot = spot
	if staged.has("session"): return staged # a save is placed in the journey (Runner)
	staged.mode = "station" if view.kind == "platform" else "track"
	return staged

## A station by its code (ERS) or its name, whole or a unique part ("Kottayam").
static func find_station(w: RailWorld, text: String) -> Dictionary:
	var key := text.strip_edges().to_lower()
	for i in w.stations.size():
		if str(w.stations[i].get("code", "")).to_lower() == key or str(w.stations[i].name).to_lower() == key: return {ok = true, index = i}
	var matches := []
	for i in w.stations.size():
		if key in str(w.stations[i].name).to_lower() and w.stations[i].get("passenger_open", true): matches.append(i)
	if matches.size() == 1: return {ok = true, index = matches[0]}
	if matches.size() > 1:
		return _error("\"%s\" could be %s: give the code" % [text, ", ".join(matches.slice(0, 6).map(func(i): return "%s (%s)" % [w.stations[i].name, w.stations[i].get("code", "")]))])
	return _error("there is no station \"%s\". Give a code like ERS, KTYM, SRR or TVC, or a name" % text)

# --- In the journey ---------------------------------------------------------------------

## The node main.gd adds when a journey was started by the launcher (game/dev_launch_runner.gd).
static func runner(game, request: Dictionary) -> Node:
	var node: Node = load("res://game/dev_launch_runner.gd").new()
	node.game = game
	node.request = request
	return node

## A coach's number as the seat map shows it ("Coach 3", "Car 2").
static func coach_number(tv, index: int) -> int:
	if tv.get("formation") == null: return index + 1
	var title := Coaches.name(str(tv.formation[index].model), index)
	var digits := ""
	for i in range(title.length() - 1, -1, -1):
		if title[i].is_valid_int(): digits = title[i] + digits
		else: break
	return int(digits) if not digits.is_empty() else index + 1

# --- Graphics for this run (game/main.gd, before the options are applied) --------------

## --dev-graphics and --dev-weather change this run's graphics, not the saved preferences:
## those of the start being made (`started`, the request staged for main.gd, which may come
## from Home's developer page), else those on the command line.
static func graphics(options, started: Dictionary = {}) -> void:
	var request := started
	if request.is_empty():
		var parsed := parse(OS.get_cmdline_user_args())
		if parsed.is_empty() or not parsed.ok: return
		request = parsed.request
	if not str(request.graphics).is_empty(): options.preset(request.graphics)
	if not str(request.weather).is_empty() and not options.set_option("weather", preload("res://game/weather.gd").canonical(request.weather)):
		report("the weather %s was refused" % request.weather, true)
	# A preset's seed: the journey's field takes it instead of a new random one.
	preload("res://game/weather_driver.gd").dev_seed = int(request.get("weather_seed", -1))
