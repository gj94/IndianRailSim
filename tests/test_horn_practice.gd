extends RefCounted
## Indian Railways horn practice for AI-driven trains (game/horn_practice.gd,
## docs/horn-practice.md), on a small straight railway: no rendering, no audio.
const Practice := preload("res://game/horn_practice.gd")
const Timetable := preload("res://sim/timetable.gd")

## 6 km of straight line along +x, chainage = x: A-B (0-3000), B-C (3000-6000).
## A level crossing at 1500 with W/L boards 600 m each side; station STN centred
## at 4500 on road B-C.
func _world() -> RailWorld:
	var w := RailWorld.new()
	w.graph.add_node("A", Vector3(0, 0, 0))
	w.graph.add_node("B", Vector3(3000, 0, 0))
	w.graph.add_node("C", Vector3(6000, 0, 0))
	w.graph.add_edge("AB", "A", "B")
	w.graph.add_edge("BC", "B", "C")
	w.graph.edges.AB.chainage_start = 0.0; w.graph.edges.AB.chainage_end = 3000.0
	w.graph.edges.BC.chainage_start = 3000.0; w.graph.edges.BC.chainage_end = 6000.0
	w.stations.append({code = "STN", s = 4500.0, platform_tracks = ["BC"]})
	return w

func _practice(crossings: Array = [1500.0], tunnels: Array = []) -> Practice:
	var p := Practice.new()
	var rows := []
	var n := 0
	for c: float in crossings:
		n += 1
		rows.append({c = c, id = "lc%d" % n, number = n, point = Vector2(c, 0), boards = [Vector2(-600, 0), Vector2(600, 0)]})
	p.set_maps({crossings = rows, tunnels = tunnels})
	return p

func _train(w: RailWorld, s: float = 200.0, speed: float = 20.0) -> Train:
	var t := Train.new("T", 100.0)
	w.place_train(t, "AB", s, 1)
	t.speed = speed
	t.automatic = true
	return t

## Runs `t` on for `metres` at its speed, polling every `step` metres (real and
## railway time pass together). Returns [{odometer, kind, place}...].
func _run(p: Practice, w: RailWorld, t: Train, metres: float, step: float = 5.0, clock := {ms = 0}) -> Array:
	var out := []
	var travelled := 0.0
	while travelled < metres:
		t.advance(w.graph, step)
		travelled += step
		var seconds := step / maxf(t.speed, .1)
		w.time += seconds
		clock.ms += int(seconds * 1000.0)
		p.begin()
		var blast: Dictionary = p.poll(w, t, true, clock.ms)
		if not blast.is_empty(): out.append({odometer = t.odometer, kind = blast.kind, place = blast.place})
	return out

func _near(value: float, target: float, within: float = 12.0) -> bool:
	return absf(value - target) <= within

func test_intermittent_long_blasts_from_the_whistle_board_to_the_crossing():
	var w := _world()
	var t := _train(w)
	var blasts := _run(_practice(), w, t, 1400.0)
	var lc := blasts.filter(func(b): return b.kind == "level crossing")
	if lc.size() != 3: return "three blasts for the crossing: %s" % [blasts]
	# From the head at 200: the board (600 m before 1500) is 700 on, then 300 m and 80 m before.
	if not (_near(lc[0].odometer, 700) and _near(lc[1].odometer, 1000) and _near(lc[2].odometer, 1220)):
		return "board, half way, near: %s" % [lc]
	return true if lc[0].place == "LC 1" else "named by its number: " + str(lc[0].place)

func test_a_crossing_seen_first_inside_its_board_still_gets_its_last_blast():
	var w := _world()
	var t := _train(w, 1100.0)    # 400 m short of the crossing, past the board
	var lc := _run(_practice(), w, t, 500.0).filter(func(b): return b.kind == "level crossing")
	if lc.size() != 2: return "half way and near only, not the board late: %s" % [lc]
	return true

func test_running_through_a_station():
	var w := _world()
	var t := _train(w, 2600.0)    # no timetable: nowhere to stop
	var through := _run(_practice([]), w, t, 1950.0).filter(func(b): return b.kind == "running through")
	if through.size() != 3: return "three long blasts through the station: %s" % [through]
	if not (_near(through[0].odometer, 1400) and _near(through[1].odometer, 1650) and _near(through[2].odometer, 1900)):
		return "500 m, 250 m before its centre and at it: %s" % [through]
	return true if through[0].place == "STN" else "the station: " + str(through[0].place)

func _booked(t: Train, at_s: float) -> void:
	var tt := Timetable.new()
	tt.stops = [{block = "AB", name = "Origin", direction = 1, s = 100.0, minutes_from_origin = 0.0, dwell_minutes = 0.0},
		{block = "BC", name = "Station", direction = 1, s = at_s, minutes_from_origin = 10.0, dwell_minutes = 1.0}]
	tt.index = 1
	tt.at_stop = false
	t.timetable = tt

func test_arriving_to_stop_is_one_blast_entering_the_platform():
	var w := _world()
	var t := _train(w, 2600.0)
	_booked(t, 1700.0)
	var blasts := _run(_practice([]), w, t, 1700.0)
	if blasts.size() != 1 or blasts[0].kind != "arriving to stop": return "one blast arriving: %s" % [blasts]
	return true if _near(blasts[0].odometer, 1550) else "350 m before the station's centre: %s" % [blasts]

func test_a_slow_train_arriving_does_not_sound_but_a_slow_one_at_a_crossing_does():
	var w := _world()
	var t := _train(w, 2600.0, 3.0)   # about 11 km/h
	_booked(t, 1700.0)
	if not _run(_practice([]), w, t, 1700.0).is_empty(): return "creeping in to stop is quiet"
	var w2 := _world()
	var t2 := _train(w2, 200.0, 3.0)
	var lc := _run(_practice(), w2, t2, 1400.0, 2.0)
	return true if lc.size() == 3 else "a crossing is whistled for at any speed on the move: %s" % [lc]

func test_tunnel_portal():
	var w := _world()
	var t := _train(w, 1800.0)
	var tunnel := {start = 2500.0, end = 2700.0, id = "tn", name = "Test tunnel"}
	var blasts := _run(_practice([], [tunnel]), w, t, 800.0)
	if blasts.size() != 2 or blasts.any(func(b): return b.kind != "tunnel"): return "two blasts for the tunnel: %s" % [blasts]
	return true if _near(blasts[0].odometer, 450) and _near(blasts[1].odometer, 680) else "250 m before the portal and entering: %s" % [blasts]

func test_never_while_the_player_drives():
	var w := _world()
	var t := _train(w)
	t.automatic = false
	var p := _practice()
	if not _run(p, w, t, 1400.0).is_empty(): return "your horn is yours"
	# Handing back to the AI mid-way does not replay what was passed.
	t.automatic = true
	return true if _run(p, w, t, 200.0).is_empty() else "nothing passed is sounded late"

func test_crossings_close_together_keep_the_blasts_apart():
	var w := _world()
	var t := _train(w)
	var clock := {ms = 0}
	var blasts := _run(_practice([1500.0, 1530.0, 1560.0]), w, t, 1500.0, 5.0, clock)
	if blasts.size() < 4: return "close crossings still whistle intermittently: %s" % [blasts]
	# 20 m/s: a 2.4 s gap is 48 m of running.
	for i in range(1, blasts.size()):
		if blasts[i].odometer - blasts[i - 1].odometer < 45.0: return "blasts overlap: %s" % [blasts]
	return true

func test_held_at_a_signal_in_the_section_one_long_blast():
	var w := _world()
	var t := _train(w, 2000.0, 0.0)
	var p := _practice([])
	var count := 0
	for i in 400:
		w.time += 1.0
		p.begin()
		if not p.poll(w, t, true, i * 1000).is_empty(): count += 1
		if i == 100 and count != 0: return "not before two minutes"
	return true if count == 1 else "once a hold: %d" % count

func test_the_departure_calls_are_the_simulations_and_a_crossing_beyond_follows_them():
	var w := _world()
	var t := _train(w, 1400.0, 0.0)   # standing, crossing 100 m ahead
	var tt := Timetable.new()
	tt.stops = [{block = "AB", name = "Here", direction = 1, s = 1400.0, minutes_from_origin = 0.0, dwell_minutes = 0.0},
		{block = "BC", name = "Station", direction = 1, s = 1700.0, minutes_from_origin = 10.0, dwell_minutes = 1.0}]
	tt.index = 0; tt.at_stop = true
	t.timetable = tt
	t.horn_ready_at = w.clock_seconds() + 5.0
	var p := _practice()
	for i in 20:
		w.time += .5
		p.begin()
		if not p.poll(w, t, true, i * 500).is_empty(): return "nothing while standing for the departure calls"
	# Moving off after the calls: the crossing gets its blast.
	tt.at_stop = false; tt.index = 1
	t.speed = 4.0
	var blasts := _run(p, w, t, 60.0, 2.0, {ms = 20000})
	return true if blasts.size() == 1 and blasts[0].kind == "level crossing" else "one blast for the crossing after moving off: %s" % [blasts]

func test_a_crossing_just_beyond_the_stop_is_whistled_for_on_moving_off():
	var w := _world()
	var t := _train(w, 200.0)
	_booked(t, 0.0)
	# The stop is on A-B at 1450, 50 m short of the crossing.
	t.timetable.stops[1] = {block = "AB", name = "Halt", direction = 1, s = 1450.0, minutes_from_origin = 10.0, dwell_minutes = 1.0}
	var p := _practice()
	var before := _run(p, w, t, 1240.0)   # head to 1440, running in
	if not before.filter(func(b): return b.kind == "level crossing").is_empty(): return "not while running in to the stop: %s" % [before]
	return true

func test_the_shipped_crossings_lie_on_the_track():
	var maps := Practice.read_maps()
	if maps.crossings.size() < 250: return "level crossings read: %d" % maps.crossings.size()
	var boards := 0
	for lc: Dictionary in maps.crossings:
		boards += lc.boards.size()
	return true if boards > 400 and maps.tunnels.size() >= 1 else "boards %d tunnels %d" % [boards, maps.tunnels.size()]
