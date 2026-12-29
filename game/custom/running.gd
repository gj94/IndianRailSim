extends RefCounted
## Technical minimum running time of one train over one stretch of track, from
## the simulation's own physics and its own automatic driver.
##
## The train is a real Train configured by sim/stock/ported_stock.gd, so its
## mass, tractive effort (Train.traction_acceleration), running resistance
## (Train.running_resistance), service brake and maximum speed are the sim's.
## The track is a list of speed-limit pieces along the head's path, as the
## railway's edges carry them (line speed, curves, permanent restrictions,
## turnouts). The driving follows sim/automatic_control.gd: the train runs
## LIMIT_MARGIN under the lowest limit of every edge it occupies (so it holds a
## restriction until its tail clears it), brakes for each lower limit ahead on
## that file's comfort curve (with its anticipation), stops on its station
## curve, and keeps the station approach ceiling (arrival_target): once it brakes
## inside a station's approach zone, or its head is on the stopping road, it no
## longer speeds up. The sim has no vertical gradients (running resistance is the
## same everywhere), so none are modelled here.
##
## The integration is a speed profile over a 10 m grid of head positions (the
## train's speed squared grows by twice its acceleration times the distance),
## which takes about a millisecond for 10 km. The sim's 0.05 s steps of the same
## control law differ from it by a few seconds a run at most; the checks'
## validation (docs/tt-builder-check.md) compares the two.
const AutoControl := preload("res://sim/automatic_control.gd")
const Cues := preload("res://sim/departure_cues.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

const STEP := 10.0
## The driver's start: the handle moves from coast to full power at
## AutomaticAutoControl.HANDLE_RATE, which costs half its travel time against a
## train that had full power at once.
static func ramp_seconds() -> float:
	return .5 / AutoControl.HANDLE_RATE

## From the booked (released) departure to the train moving: the two horn
## calls of sim/departure_cues.gd, and the few 0.05 s slices before the
## released brake and the first traction move it (measured: 4.9 s in all).
const SLICES_TO_MOVE := .25
static func horn_seconds() -> float:
	return Cues.GAP + Cues.CALL_SECONDS + SLICES_TO_MOVE

## A Train with the stock's sim performance (Stock.configure), with its rake
## ("": the stock's first) and capped at cap_kmh (0: the stock's own maximum).
static func train_for(stock: String, cap_kmh: float = 0.0, rake: String = "") -> Train:
	var t := Train.new("ttb-check", 1.0)
	Stock.configure(t, stock, rake)
	if cap_kmh > 0.0:t.max_speed = minf(t.max_speed, cap_kmh / 3.6)
	return t

## pieces: [[from_x, to_x, limit_mps], ...] in order, covering at least
## [-train length, end_x] (head positions; the part behind 0 is where the train
## stands at the start). marks: head positions to time. stop_start: from a
## stand (else at the highest speed the track allows there); stop_end: a
## station stop at end_x, with the approach zone starting at zone_from (head
## position) and the stopping road from road_from.
## Returns {seconds (from the first movement), marks: [seconds at each mark],
## top_kmh, distance}.
static func run(t: Train, pieces: Array, end_x: float, stop_start: bool, stop_end: bool, marks: Array = [], road_from: float = INF, zone_from: float = INF, correct: bool = true) -> Dictionary:
	var length: float = t.length
	var vmax: float = t.max_speed
	var cells: int = maxi(1, ceili(end_x / STEP))
	var dx: float = end_x / cells
	var n := cells + 1
	# Where the train may run: the lowest limit over the edges under it, less the
	# driver's margin, and the train's own maximum.
	var envelope := PackedFloat64Array()
	envelope.resize(n)
	envelope.fill(maxf(0.0, vmax - AutoControl.LIMIT_MARGIN))
	var merged := _merged(pieces)
	for piece: Array in merged:
		var limit: float = piece[2]
		if limit >= vmax:continue
		var target := maxf(0.0, limit - AutoControl.LIMIT_MARGIN)
		var first := maxi(0, ceili(float(piece[0]) / dx - 1e-9))
		var last := mini(n - 1, floori((float(piece[1]) + length) / dx + 1e-9))
		for i in range(first, last + 1):
			if target < envelope[i]:envelope[i] = target
	# Braking for each lower limit ahead (speed_envelope's curve, 12 m before
	# the board, with the driver's anticipation of the current speed).
	var comfort: float = t.service_decel * AutoControl.COMFORT_FRACTION
	var reach := vmax * vmax / (2.0 * comfort) + vmax * AutoControl.ANTICIPATION_SECONDS + 12.0
	var previous := INF
	for piece: Array in merged:
		var limit: float = piece[2]
		var board: float = piece[0]
		if limit < previous and limit < vmax and board > 0.0:
			var end_speed := maxf(0.0, limit - AutoControl.LIMIT_MARGIN)
			var i := mini(n - 1, floori(board / dx - 1e-9))
			while i >= 0:
				var d: float = board - i * dx - 12.0
				var cap := _curve_inverse(comfort, maxf(0.0, d), end_speed)
				if cap >= vmax:break
				if cap < envelope[i]:envelope[i] = cap
				if board - i * dx > reach:break
				i -= 1
		previous = limit
	if stop_end:
		var final_decel := minf(.18, comfort)
		for k in n:
			var i := n - 1 - k
			var cap := _station_inverse(comfort, final_decel, end_x - i * dx)
			if cap >= envelope[i] and cap > vmax:break
			if cap < envelope[i]:envelope[i] = cap
	# Forward: full power up to the envelope (Train.acceleration at controller 1).
	var speed := PackedFloat64Array()
	speed.resize(n)
	speed[0] = 0.0 if stop_start else envelope[0]
	var ceiling := INF
	var top := 0.0
	for i in range(1, n):
		var v: float = speed[i - 1]
		var a := _power(t, v)
		var half := sqrt(maxf(0.0, v * v + a * dx))
		var next := sqrt(maxf(0.0, v * v + 2.0 * _power(t, half) * dx))
		var x := i * dx
		var limit := minf(envelope[i], ceiling)
		if next > limit:next = limit
		# The station approach ceiling: braking inside the zone, or on the road.
		if stop_end and x >= zone_from and ceiling == INF and v > 2.5 and (next < v - 1e-6 or x >= road_from):
			ceiling = v
		if ceiling != INF:
			ceiling = minf(ceiling, maxf(2.0, next))
		speed[i] = next
		top = maxf(top, next)
	# Time over each cell (exact for constant acceleration in a cell).
	var times := PackedFloat64Array()
	times.resize(n)
	times[0] = 0.0
	for i in range(1, n):
		var both: float = speed[i - 1] + speed[i]
		times[i] = times[i - 1] + (2.0 * dx / both if both > 1e-9 else 0.0)
	# The stop itself as the sim's driver makes it (stop_correction), spread
	# over the final braking.
	if stop_end and correct and n > 2:
		var j := n - 1
		while j > 0 and speed[j - 1] > speed[j] + 1e-6:j -= 1
		var correction := stop_correction(t, speed[j])
		var span: float = times[n - 1] - times[j]
		if span > 0.0:
			for i in range(j + 1, n):times[i] += correction * (times[i] - times[j]) / span
	var at := []
	for mark in marks:
		var m := clampf(float(mark), 0.0, end_x)
		var i := mini(n - 2, floori(m / dx))
		var w := (m - i * dx) / dx
		at.append(lerpf(times[i], times[i + 1], w))
	return {seconds = times[n - 1], marks = at, top_kmh = top * 3.6, distance = end_x, times = times, dx = dx}

static var _corrections := {}

## Seconds the sim's own driver takes over a station stop approached at v0
## (m/s), less what the speed profile above takes over the same stop. The
## driver steers towards its curves with a lag (AutomaticControl.RESPONSE_SECONDS
## and its handle rate), so it runs a little above them all the way in; this
## replays that stop with AutomaticControl.drive itself, at the sim's 0.05 s
## slices, once for each train and half a metre a second of approach speed.
static func stop_correction(t: Train, v0: float) -> float:
	var bucket := maxi(1, roundi(v0 * 2.0))
	var key := "%.0f|%.0f|%.3f|%.3f|%.3f|%.3f|%d" % [t.mass, t.max_power, t.max_accel, t.drag_factor, t.service_decel, t.max_speed, bucket]
	var kept = _corrections.get(key)
	if kept != null:return kept
	var speed := bucket * .5
	var lead := 50.0
	var comfort := t.service_decel * AutoControl.COMFORT_FRACTION
	var distance := lead + speed * speed / (2.0 * comfort) + speed * 1.6 + 40.0
	# The profile's stop: cruising at `speed`, then the station curve.
	var cruiser := _copy(t)
	cruiser.max_speed = minf(t.max_speed, speed + AutoControl.LIMIT_MARGIN)
	var profile := run(cruiser, [[-t.length - 1.0, distance, 1000.0]], distance, false, true, [], INF, INF, false)
	var correction := _replay_stop(t, speed, distance) - float(profile.seconds)
	_corrections[key] = correction
	return correction

## The sim's driver from `speed` (cruising) to a stop `distance` ahead.
static func _replay_stop(t: Train, speed: float, distance: float) -> float:
	var r := _copy(t)
	r.speed = speed
	r.controller = clampf(r.running_resistance() / r.traction_acceleration(), 0.0, 1.0)
	var tt := preload("res://sim/timetable.gd").new()
	tt.stops = [{block = "from", direction = 1}, {block = "to", direction = 1}]
	tt.index = 1
	tt.at_stop = false
	r.timetable = tt
	r.path = [{edge = "from", dir = 1}]
	var envelope := {target = speed, must_brake = false, horizon = 1000.0}
	var x := 0.0
	var time := 0.0
	var dt := .05
	while time < 1800.0:
		var stop_at := distance - x
		AutoControl.drive(null, r, stop_at, dt, envelope, stop_at, distance + 1000.0)
		r.update_speed(dt)
		x += r.speed * dt
		time += dt
		if absf(distance - x) <= 1.1 and r.speed <= .001:break
		if x > distance + 1.1:break
	return time

static func _copy(t: Train) -> Train:
	var r := Train.new("ttb-check", t.length)
	r.mass = t.mass
	r.max_power = t.max_power
	r.max_accel = t.max_accel
	r.drag_factor = t.drag_factor
	r.max_speed = t.max_speed
	r.service_decel = t.service_decel
	return r

## Acceleration at full power (Train.acceleration with the handle at +1).
static func _power(t: Train, v: float) -> float:
	var saved := t.speed
	t.speed = v
	var a := (t.traction_acceleration() if v < t.max_speed else 0.0) - t.running_resistance()
	t.speed = saved
	return a

## The speed at which AutomaticControl.curve(t, d, end) equals the train's own
## speed: the most it runs at `d` metres before a board for `end`.
static func _curve_inverse(comfort: float, d: float, end_speed: float) -> float:
	var anticipate := AutoControl.ANTICIPATION_SECONDS
	var v := -anticipate * comfort + sqrt(anticipate * anticipate * comfort * comfort + end_speed * end_speed + 2.0 * comfort * d)
	return maxf(end_speed, v) if d - anticipate * v >= 0.0 else end_speed

## The same for AutomaticControl.station_curve at `d` metres from the marker.
static func _station_inverse(comfort: float, final_decel: float, d: float) -> float:
	var final_speed := 2.5
	var final_distance := final_speed * final_speed / (2.0 * final_decel)
	var room := d - .35
	if room <= 0.0:return 0.0
	var slow := -1.6 * final_decel + sqrt(2.56 * final_decel * final_decel + 2.0 * final_decel * room)
	if room - 1.6 * slow < final_distance:return slow
	return -1.6 * comfort + sqrt(2.56 * comfort * comfort + final_speed * final_speed + 2.0 * comfort * (room - final_distance))

## Adjacent pieces of the same limit as one.
static func _merged(pieces: Array) -> Array:
	var out := []
	for piece: Array in pieces:
		if float(piece[1]) <= float(piece[0]):continue
		if not out.is_empty() and absf(float(out[-1][2]) - float(piece[2])) < 1e-6 and absf(float(out[-1][1]) - float(piece[0])) < .01:
			out[-1][1] = piece[1]
		else:
			out.append([float(piece[0]), float(piece[1]), float(piece[2])])
	return out
