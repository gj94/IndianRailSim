extends RefCounted
## The protection in the cab of a train driven by hand (docs/disruptions/brakes.md): a warning
## at a yellow or red signal, to be acknowledged; the brake put on if it is not, or if the train
## is too fast to stop; and, past a red signal, the emergency brake, a report to control and the
## way back behind the signal.
##
## One object for a railway (RailWorld.cab, put there by game/cab_desk.gd). It runs inside the
## railway's step, a slice at a time, and is only ever asked about a train driven by hand
## (`takes`): a train the computer drives never comes here. All it remembers is in the train's
## `cab`, plain values saved with the railway.
const Brake := preload("res://game/cab_brake.gd")
const Requests := preload("res://disruptions/requests.gd")

const BEGINNER := "beginner"
const STANDARD := "standard"
const STRICT := "strict"
const LEVELS := [BEGINNER, STANDARD, STRICT]
const LEVEL_NAMES := {beginner = "Beginner", standard = "Standard", strict = "Strict"}
const LEVEL_HELP := {
	beginner = "Nothing to acknowledge. The train brakes by itself for a red signal if you do not.",
	standard = "Acknowledge the warning at each yellow and red signal (K, controller A). The train brakes by itself if you do not, or if you are too fast to stop at a red one.",
	strict = "Acknowledge each warning, or the emergency brake stops you. The rest is yours: nothing slows you for a red signal, and passing one stops the train and brings in control."}
const DEFAULT := BEGINNER
const FILE := "user://cab.cfg"

const WARN_AT := 400.0             # metres before a signal (assumed)
const WARN_SPEED := 1.0            # m/s; below it there is nothing to warn of
const ACK_SECONDS := 5.0           # to acknowledge (assumed; real equipment allows 2 to 5)
const NOTICE_SECONDS := 8.0        # "brake now" shows this long before the train would do it
const STOP_SHORT := 3.0            # metres before a red signal the protection stops a train
const CLEAR_OF := 2.0              # metres kept to an occupied or conflicting section
const CONTROL_WAIT := {beginner = 120.0, standard = 120.0, strict = 300.0} # at a stand, before control answers (assumed)
const OVER_CAUTION := 5.0 / 3.6     # m/s above the speed a signal at danger may be passed at: it brakes
const BACK_SPEED := 3.0            # m/s, setting back behind the signal
const BACK_BEHIND := 10.0          # metres behind it
const BACK_BLOCKED := 900.0        # the way back blocked this long: go forward instead

var level := DEFAULT

# --- The choice ------------------------------------------------------------------------------

func load_level(path: String = FILE) -> void:
	var config := ConfigFile.new()
	var kept = config.get_value("cab", "protection", DEFAULT) if config.load(path) == OK else DEFAULT
	level = kept if kept in LEVELS else DEFAULT

func save_level(value: String, path: String = FILE) -> int:
	if value in LEVELS: level = value
	var config := ConfigFile.new()
	config.set_value("cab", "protection", level)
	return config.save(path)

func next_level() -> String:
	return LEVELS[(LEVELS.find(level) + 1) % LEVELS.size()]

# --- What the railway asks (sim/rail_world.gd) -------------------------------------------------

## Whether this train's brake and protection are the ones here: driven by hand, or handed to
## the AI while an emergency brake of the protection, or a report to control, is still open.
func takes(t: Train) -> bool:
	return not t.automatic or t.cab.has("incident") or t.cab.get("tripped", false)

## Why the emergency brake may not be released, or the ends changed, now; "" when they may.
func refuses(t: Train) -> String:
	if not t.cab.has("incident"): return ""
	return "Signal %s was passed at danger: wait for control to send the train back behind it" % t.cab.incident.sid

## One slice of a train's brake: the warnings, the protection, then the speed. True when the
## train has been moved here (setting back) and must not be moved again.
func brake(w, t: Train, dt: float) -> bool:
	var cab := _state(w, t, dt)
	if cab.has("incident") and _incident(w, t, cab, dt): return true
	if not t.emergency: cab.tripped = false
	elif t.automatic and cab.tripped and not cab.has("incident") and t.speed <= 0.0:
		# Handed to the AI after the protection stopped it: nothing else would release it.
		t.emergency = false; cab.tripped = false
	if t.automatic or not w.protection: cab.warn = {}; cab.penalty = {}; cab.near = false
	elif level == BEGINNER: cab.warn = {} # (the setting changed while one was up)
	if w.disruptions != null: _on_leave(w, t, cab)
	if not t.emergency:
		if t.speed > 0.0: _supervise(w, t, cab, dt)
		_ease(w, t, cab)
	var wanted := 0.0
	if t.emergency: wanted = Brake.emergency_force(t)
	elif not cab.penalty.is_empty(): wanted = 1.0
	elif t.controller < 0.0: wanted = -t.controller
	Brake.move(t, cab, wanted, t.emergency, dt)
	var a := 0.0
	if t.controller > 0.0 and not t.emergency and cab.penalty.is_empty() and t.speed < t.max_speed: a = t.controller * t.traction_acceleration()
	t.speed = maxf(0.0, t.speed + (a - cab.force * t.service_decel - t.running_resistance()) * dt)
	return false

## Control has let the train past a signal that has failed (disruptions/authority.gd): the signal
## stays red, but it is not a red one for this train (RailWorld.is_red goes by the road). What it
## was warned of before the leave came is settled, and the speed it was given is watched.
func _on_leave(w, t: Train, cab: Dictionary) -> void:
	if not cab.warn.is_empty() and _has_leave(w, t, cab.warn.sid): cab.warn = {}
	if t.automatic or not w.protection: return
	var most: Dictionary = w.disruptions.caution.get(t.id, {})
	if not most.is_empty() and cab.penalty.is_empty() and t.speed > most.speed + OVER_CAUTION: cab.penalty = {kind = "caution", sid = most.signal_id}

static func _has_leave(w, t: Train, sid: String) -> bool:
	return w.disruptions != null and w.disruptions.passing.get(sid, "") == t.id

## Whether a train driven by hand would be caught out by signal `sid` going to danger now: too near
## for its real brake and a driver who has yet to see it. A failure waits for it to be past
## (disruptions/control.gd), as RailWorld._approach_locked does for the others.
func too_near(w, t: Train, sid: String) -> bool:
	if t.path.is_empty() or not takes(t) or t.speed <= .1: return false
	var reach := 1.3 * Brake.stop_distance(t, t.speed, t.cab.get("force", 0.0), false) + t.speed * 10.0 + 25.0
	var sig: Dictionary = w.signals[sid]
	var at: Dictionary = t.path[0]
	var from: float = t.head_s
	var gone := 0.0
	while gone < reach:
		if at.edge == sig.edge and at.dir == sig.dir and (sig.s - from) * at.dir >= 0.0: return gone + absf(sig.s - from) < reach
		gone += absf(w.graph.exit_s(at.edge, at.dir) - from)
		at = w.graph.next(at.edge, at.dir)
		if at.is_empty(): return false
		from = w.graph.entry_s(at.edge, at.dir)
	return false

## A signal is being passed. True: a red one (or one beyond it) has been passed by mistake, and
## the signal is left exactly as it stands, since the train will go back behind it.
func passing(w, t: Train, sig_id: String) -> bool:
	var cab: Dictionary = t.cab
	if cab.has("incident"):
		if sig_id not in cab.incident.passed: cab.incident.passed.append(sig_id)
		return true
	if not w.is_red(sig_id): return false
	cab.tally.danger += 1
	if not w.protection: return false # switched off: told, as before, and nothing else
	cab.warn = {}; cab.penalty = {}; cab.near = false
	cab.tripped = true
	cab.incident = {sid = sig_id, passed = [sig_id], stage = "stopping", wait = float(CONTROL_WAIT[level]), blocked = 0.0,
		line = t.path.duplicate(true)}
	return true

# --- What the player does ------------------------------------------------------------------------

## The warning is acknowledged; false when there is none.
func acknowledge(t: Train) -> bool:
	if t == null or t.automatic or not t.cab.has("force"): return false
	if t.cab.warn.is_empty(): return false
	t.cab.warn = {}
	return true

## What the cab shows: {} for nothing, or {tone: "warn"/"brake"/"stop"/"control"/"go", title, line, ack}.
## A signal that has failed, and the leave to pass it, are on the card for what is wrong
## (game/disruption_card.gd); nothing is said of them here.
func display(w, t: Train) -> Dictionary:
	if t == null or not Brake.real(t): return {}
	var cab: Dictionary = t.cab
	if cab.has("incident"):
		var said: Dictionary = Requests.passed(t)
		return {tone = "stop" if said.state == "stopping" else "control", title = said.title, line = said.text, ack = false}
	if t.emergency:
		if not cab.tripped: return {}
		return {tone = "stop", title = "EMERGENCY BRAKE", line = str(cab.why) + (" Release it once you have stopped (Space)." if t.speed > 0.0 else " Release it to go on (Space)."), ack = false}
	if not cab.warn.is_empty():
		var warn: Dictionary = cab.warn
		var held: bool = str(cab.penalty.get("kind", "")) == "ack"
		return {tone = "warn", title = "SIGNAL %s · %s" % [warn.sid, "RED" if warn.red else "YELLOW"],
			line = "The brake is on until you acknowledge." if held else "Acknowledge within %d s." % ceili(warn.left), ack = true}
	if not cab.penalty.is_empty():
		var line := "The train is braking for you: too fast to stop at signal %s." % cab.penalty.sid
		if cab.penalty.kind == "control": line = "Behind the signal again. Wait for it to clear."
		elif cab.penalty.kind == "ack": line = "The warning was not acknowledged."
		elif cab.penalty.kind == "caution": line = "Too fast past a signal at danger: %d km/h at most." % _leave_kmh(w, t)
		if t.controller > 0.0: line += " Bring the handle back to coast."
		return {tone = "brake", title = "PROTECTION BRAKE", line = line, ack = false}
	if cab.near: return {tone = "warn", title = "BRAKE NOW", line = "Signal ahead is red.", ack = false}
	return {}

static func _leave_kmh(w, t: Train) -> int:
	return roundi(w.disruptions.caution.get(t.id, {speed = 0.0}).speed * 3.6) if w.disruptions != null else 0

# --- State -------------------------------------------------------------------------------------------

static func blank() -> Dictionary:
	return {version = 1, at = -1.0, force = 0.0, reach = 0.0, way = 0, tripped = false, why = "", near = false,
		warn = {}, seen = {}, penalty = {}, last = "",
		# How often, for the journey report: put on by the protection, in full or in emergency,
		# for a warning not acknowledged; red signals passed.
		tally = {service = 0, emergency = 0, ignored = 0, danger = 0}}

## The train's cab, made or put right. After a while in other hands (the AI, a time skip) the
## brake is taken over as it stands: what the handle orders.
func _state(w, t: Train, dt: float) -> Dictionary:
	if not _sound(t.cab, w): t.cab = blank()
	var cab: Dictionary = t.cab
	if absf(w.time - dt - cab.at) > .01 and not cab.has("incident"):
		cab.force = Brake.emergency_force(t) if t.emergency else maxf(0.0, -t.controller)
		cab.reach = 0.0; cab.way = 0; cab.warn = {}; cab.penalty = {}; cab.near = false; cab.seen = {}; cab.last = ""
	cab.at = w.time
	return cab

## Whether `cab` is one this code can go on from (a save is only data).
static func _sound(cab: Dictionary, w) -> bool:
	var shape := blank()
	for key in shape:
		if typeof(cab.get(key)) != typeof(shape[key]): return false
	if cab.version != 1 or not is_finite(cab.force) or cab.force < 0.0 or cab.force > 5.0: return false
	for key in shape.tally:
		if not cab.tally.get(key) is int: return false
	if not cab.warn.is_empty() and not (cab.warn.get("sid") is String and cab.warn.get("red") is bool and cab.warn.get("left") is float): return false
	if not cab.penalty.is_empty() and not (cab.penalty.get("sid") is String and cab.penalty.get("kind") is String): return false
	if not cab.has("incident"): return true
	var i = cab.incident
	if not i is Dictionary or not i.get("sid") is String or not w.signals.has(i.sid) or not i.get("passed") is Array: return false
	if i.get("stage") not in ["stopping", "waiting", "back"] or not i.get("wait") is float or not i.get("blocked") is float or not i.get("line") is Array: return false
	for entry in i.line:
		if not entry is Dictionary or not w.graph.edges.has(entry.get("edge", "")) or entry.get("dir", 0) not in [-1, 1]: return false
	return i.line.any(func(e): return e.edge == w.signals[i.sid].edge)

# --- Before the signal ---------------------------------------------------------------------------------

func _supervise(w, t: Train, cab: Dictionary, dt: float) -> void:
	var v := t.speed
	var quick := Brake.stop_distance(t, v, cab.force, true)
	# Kept whatever the setting, and with the protection switched off: the train is stopped by
	# its own brake before a section another train is in or has been given.
	if quick > _clear_ahead(w, t, quick + 100.0) - CLEAR_OF:
		_trip(w, t, cab, "The line ahead is occupied or set for another train.")
		return
	if not w.protection: return
	var ahead: Dictionary = w.next_signal(t)
	var shown: int = w.aspect(ahead.id) if not ahead.is_empty() else RailWorld.Aspect.GREEN
	if level != BEGINNER: _warn(w, t, cab, ahead, shown, dt)
	if t.emergency or level == STRICT: cab.near = false; return
	var full := Brake.stop_distance(t, v, cab.force, false)
	var red: Dictionary = _red_ahead(w, t, ahead, full + v * NOTICE_SECONDS + 50.0)
	if red.is_empty(): cab.near = false; return
	var room: float = red.distance - STOP_SHORT
	if quick > red.distance:
		_trip(w, t, cab, "Signal %s ahead is red." % red.id)
	elif full > room:
		if cab.penalty.is_empty():
			cab.penalty = {kind = "speed", sid = red.id}
			if cab.last != red.id: cab.tally.service += 1; cab.last = red.id
	cab.near = cab.penalty.is_empty() and -t.controller < .9 and v > WARN_SPEED and full + v * NOTICE_SECONDS > room

func _warn(w, t: Train, cab: Dictionary, ahead: Dictionary, shown: int, dt: float) -> void:
	if not cab.warn.is_empty():
		var warn: Dictionary = cab.warn
		if not ahead.is_empty() and ahead.id == warn.sid and shown == RailWorld.Aspect.GREEN:
			cab.warn = {} # it has cleared: nothing left to warn of
		elif warn.left > 0.0:
			warn.left = maxf(0.0, warn.left - dt)
			if warn.left <= 0.0:
				cab.tally.ignored += 1
				if level == STRICT: _trip(w, t, cab, "The warning at signal %s was not acknowledged." % warn.sid)
				elif cab.penalty.is_empty(): cab.penalty = {kind = "ack", sid = warn.sid}
	if ahead.is_empty() or shown == RailWorld.Aspect.GREEN or t.speed < WARN_SPEED or ahead.distance > WARN_AT: return
	var red: bool = shown == RailWorld.Aspect.RED
	if _has_leave(w, t, ahead.id): return # control has let it past, and the card says how
	# Once for each signal, and once more if it goes from yellow to red.
	if cab.seen.get("sid", "") == ahead.id and (cab.seen.red or not red): return
	cab.seen = {sid = ahead.id, red = red}
	cab.warn = {sid = ahead.id, red = red, left = ACK_SECONDS}

## The protection's brake comes off when what it was put on for is over and the driver has
## taken the handle off power.
func _ease(w, t: Train, cab: Dictionary) -> void:
	if cab.penalty.is_empty(): return
	var over := false
	var cleared := false
	match str(cab.penalty.kind):
		"ack": over = cab.warn.is_empty()
		"caution":
			var most: Dictionary = w.disruptions.caution.get(t.id, {}) if w.disruptions != null else {}
			over = most.is_empty() or t.speed <= most.speed
		"speed":
			var full := Brake.stop_distance(t, t.speed, cab.force, false)
			var red: Dictionary = _red_ahead(w, t, w.next_signal(t), full + 500.0)
			cleared = red.is_empty()
			over = cleared or t.speed <= 0.0 or full + t.speed * 4.0 < red.distance - STOP_SHORT
		_: over = true
	if over and (t.controller <= 0.0 or (cleared and level == BEGINNER)): cab.penalty = {}

func _trip(w, t: Train, cab: Dictionary, why: String) -> void:
	t.emergency = true
	cab.tripped = true; cab.why = why; cab.near = false; cab.warn = {}; cab.penalty = {}
	cab.tally.emergency += 1
	w._event("protection", "Train %s: emergency brake. %s" % [t.id, why], t.id)

## The first red signal within `reach` metres: {id, distance}, or {}.
static func _red_ahead(w, t: Train, ahead: Dictionary, reach: float) -> Dictionary:
	if ahead.is_empty(): return {}
	if w.is_red(ahead.id): return ahead if ahead.distance <= reach else {}
	var distance: float = w._distance_to_red(t, reach)
	if distance > reach: return {}
	var id: String = ahead.id
	for guard in 16:
		id = w.signals[id].destination
		if not w.signals.has(id): return {}
		if w.is_red(id): return {id = id, distance = distance}
	return {}

## Metres to the first section the train must not enter: occupied, set the other way, with its
## points against, or, beyond a red signal, locked for another train's route.
static func _clear_ahead(w, t: Train, reach: float) -> float:
	var clear: float = w._distance_to_obstruction(t, reach)
	var cur: Dictionary = t.path[0]
	var from_s := t.head_s
	var distance := 0.0
	var mine := {}
	var past_red := t.cab.has("incident")
	for guard in 64:
		for sid in w._signals_on.get(w._key(cur.edge, cur.dir), []):
			if (w.signals[sid].s - from_s) * cur.dir < 0.0: continue
			mine[sid] = true
			past_red = past_red or w.is_red(sid)
		distance += absf(w.graph.exit_s(cur.edge, cur.dir) - from_s)
		if distance >= minf(clear, reach): return clear
		var nxt: Dictionary = w.graph.next(cur.edge, cur.dir)
		if nxt.is_empty(): return clear
		if past_red:
			var holder: String = w.route_holder(nxt.edge)
			if not holder.is_empty() and not mine.has(holder) and w.signals[holder].owner != t.id and not (t.cab.has("incident") and holder in t.cab.incident.passed): return minf(clear, distance)
		cur = nxt
		from_s = w.graph.entry_s(cur.edge, cur.dir)
	return clear

# --- Past it -----------------------------------------------------------------------------------------------

## The report to control and the way back. True when the train was moved here.
func _incident(w, t: Train, cab: Dictionary, dt: float) -> bool:
	var i: Dictionary = cab.incident
	_lengthen(i.line, t.path)
	match i.stage:
		"stopping":
			t.emergency = true
			if t.speed > 0.0: return false
			i.stage = "waiting"
			w._event("control", "Control: %s has passed signal %s at danger. Stay where you are." % [t.id, i.sid], t.id)
		"waiting":
			t.emergency = true
			if i.wait > 0.0: i.wait = maxf(0.0, i.wait - dt); return false
			if _way_back(w, t, i, true):
				i.stage = "back"; i.blocked = 0.0; cab.force = 0.0
				t.speed = BACK_SPEED # (from the next slice: the railway notes the sections of a train that moves)
				w._event("control", "Control: the line behind is clear. %s goes back behind signal %s." % [t.id, i.sid], t.id)
				return true
			i.blocked += dt
			if i.blocked >= BACK_BLOCKED: _go_forward(w, t, cab)
		"back":
			if not _way_back(w, t, i, false):
				i.stage = "waiting"; t.speed = 0.0 # another train has come: wait for it
				return true
			var to_go := _beyond(w, t, i) + BACK_BEHIND
			var d := minf(BACK_SPEED * dt, to_go)
			_move_back(w, t, i.line, d)
			t.speed = BACK_SPEED
			if to_go - d > .001: return true
			t.speed = 0.0
			_finish(t, cab)
			cab.penalty = {kind = "control", sid = i.sid}
			w._event("control", "Control: %s stands behind signal %s. Wait for it to clear." % [t.id, i.sid], t.id)
			return true
	return false

func _finish(t: Train, cab: Dictionary) -> void:
	cab.erase("incident")
	cab.tripped = false; cab.seen = {}; cab.last = ""
	t.emergency = false
	cab.force = 1.0; cab.reach = 0.0; cab.way = 0

## The line the train has covered, head first, from its place at the signal on: what it goes
## back over, whatever the points behind it have been turned to since.
static func _lengthen(line: Array, path: Array) -> void:
	var ahead := []
	for part in path:
		if part.edge == line[0].edge: break
		ahead.append({edge = part.edge, dir = part.dir})
	if ahead.size() == path.size(): return # (not on it at all: a train put elsewhere)
	for i in range(ahead.size() - 1, -1, -1): line.push_front(ahead[i])

## Metres the head stands past the signal.
static func _beyond(w, t: Train, i: Dictionary) -> float:
	var sig: Dictionary = w.signals[i.sid]
	if t.path[0].edge == sig.edge: return (t.head_s - float(sig.s)) * sig.dir
	var distance: float = absf(t.head_s - w.graph.entry_s(t.path[0].edge, t.path[0].dir))
	for n in range(_place(i.line, t.path[0].edge) + 1, i.line.size()):
		var part: Dictionary = i.line[n]
		if part.edge == sig.edge: return distance + absf(w.graph.exit_s(part.edge, part.dir) - float(sig.s))
		distance += w.graph.edges[part.edge].length
	return distance

static func _place(line: Array, edge: String) -> int:
	for n in line.size():
		if line[n].edge == edge: return n
	return 0

## Whether the sections the tail will need are free: none with another train in it or given to
## one. `whole`: all of them, before the train starts; otherwise the next one. Points turned
## since are turned back, if nothing locks them.
func _way_back(w, t: Train, i: Dictionary, whole: bool) -> bool:
	var line: Array = i.line
	var tail := _place(line, t.path[-1].edge)
	var room: float = (_beyond(w, t, i) + BACK_BEHIND) if whole else BACK_SPEED * .1
	room -= t._available_behind(w.graph, t.path.size() - 1) - _covered_of_last(w, t)
	var occupied: Dictionary = w.occupancy()
	var n := tail
	while room > 0.0:
		n += 1
		if n >= line.size():
			# Beyond what it stood on at the signal: the line as it lies.
			var back: Dictionary = w.graph.next(line[-1].edge, -int(line[-1].dir))
			if back.is_empty(): return true
			line.append({edge = back.edge, dir = -int(back.dir)})
		var part: Dictionary = line[n]
		if str(occupied.get(part.edge, t.id)) != t.id: return false
		var holder: String = w.route_holder(part.edge)
		if not holder.is_empty() and w.signals[holder].owner != t.id: return false
		var on: Dictionary = w.graph.next(part.edge, part.dir)
		if on.is_empty() or on.edge != line[n - 1].edge or on.against:
			if not w.throw_switch(w.graph.exit_node(part.edge, part.dir)).ok: return false
			w._point_revision += 1
			on = w.graph.next(part.edge, part.dir)
			if on.is_empty() or on.edge != line[n - 1].edge: return false
		room -= w.graph.edges[part.edge].length
	return true

## Metres of its last section the train covers.
static func _covered_of_last(w, t: Train) -> float:
	var rest := t.length
	for n in t.path.size() - 1: rest -= t._available_behind(w.graph, n)
	return minf(rest, t._available_behind(w.graph, t.path.size() - 1))

static func _move_back(w, t: Train, line: Array, d: float) -> void:
	var n := _place(line, t.path[0].edge)
	var s: float = t.head_s
	var rest := d
	while true:
		var behind := absf(s - w.graph.entry_s(line[n].edge, line[n].dir))
		if rest <= behind or n + 1 >= line.size(): break
		rest -= behind
		n += 1
		s = w.graph.exit_s(line[n].edge, line[n].dir)
	s -= int(line[n].dir) * rest
	var path := []
	var covered := 0.0
	for k in range(n, line.size()):
		path.append({edge = line[k].edge, dir = line[k].dir})
		covered += absf(s - w.graph.entry_s(line[k].edge, line[k].dir)) if k == n else float(w.graph.edges[line[k].edge].length)
		if covered >= t.length: break
	t.path = path
	t.head_s = s
	t.odometer -= d

## The way back stays blocked: control lets the train go on instead, looking out, to the next
## signal. The signals it passed are taken as passed in the ordinary way, so that their routes
## are let go behind it.
func _go_forward(w, t: Train, cab: Dictionary) -> void:
	var i: Dictionary = cab.incident
	for sid in i.passed:
		var sig: Dictionary = w.signals[sid]
		if sig.route.is_empty() or (sig.owner != "" and sig.owner != t.id): continue
		sig.cleared = false; sig.owner = t.id
		for r in sig.route:
			if i.line.any(func(e): return e.edge == r.edge): r.seen = true
		w._claims_dirty = true
		w._native_signal(sig)
	_finish(t, cab)
	cab.penalty = {kind = "control", sid = i.sid}
	w._event("control", "Control: the line behind stays blocked. %s may go on, slowly, to the next signal." % t.id, t.id)
