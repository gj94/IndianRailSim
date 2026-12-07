extends RefCounted
## Ride by stock family, points, track quality, hunting and slack (docs/ride-dynamics.md).
const Body := preload("res://sim/ride_dynamics.gd")
const Profiles := preload("res://game/ride_profiles.gd")
const Slack := preload("res://game/ride_slack.gd")
const Contacts := preload("res://game/track_contacts.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Ride := preload("res://game/vehicle_ride.gd")

func _body(family: String) -> Body:
	var b := Body.new()
	b.profile = Profiles.FAMILIES[family]
	b.reset(0.0)
	return b

## Peak of a channel while a body runs `seconds` at `speed` after an impulse.
func _peak(b: Body, seconds: float, speed: float, lateral: float = 0.0, channel: String = "x") -> float:
	var peak := 0.0
	var at := b.distance
	for i in int(seconds * 60):
		at += speed / 60.0
		b.advance(1.0 / 60.0, at, speed, 0.0, lateral)
		var value: float = {"x": b.displacement.x, "y": b.displacement.y, "roll": b.angles.z, "yaw": b.angles.y}[channel]
		peak = maxf(peak, absf(value))
	return peak

func test_every_vehicle_of_every_choice_has_a_family():
	for choice in Stock.CHOICES:
		for entry in Stock.formation(choice):
			var family := Profiles.family(entry.model)
			if not Profiles.FAMILIES.has(family): return "%s/%s has no family" % [choice, entry.model]
	if Profiles.family("icf_sl") != "icf" or Profiles.family("lhb_3a") != "lhb" or Profiles.family("vb_mc") != "vb": return "coach families"
	if Profiles.family("wap7") != "loco" or Profiles.family("ir_wdm3a") != "diesel" or Profiles.family("ir_memu_dmc") != "unit": return "power families"
	if Profiles.coupling("icf") != "screw" or Profiles.coupling("lhb_wap5") != "cbc" or Profiles.coupling("vb8") != "none" or Profiles.coupling("memu3") != "none" or Profiles.coupling("ab2") != "none":
		return "couplings by stock"
	return true

func test_branch_codes_match_the_route_files():
	for line in Profiles.BRANCH_CODES:
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/routes/kerala_coast/lines/%s.json" % line))
		var codes := []
		for st in data.stations: codes.append(str(st.code))
		if codes != Profiles.BRANCH_CODES[line]: return "%s codes changed: %s" % [line, codes]
	return true

func test_track_quality_by_line_and_use():
	var main := {id = "TZH_KVTA_D1", speed_limit = 130 / 3.6, restriction = ""}
	var curve := {id = "TZH_KVTA_D2", speed_limit = 75 / 3.6, restriction = "curve"}
	var loop := {id = "KUL_P4", speed_limit = 35 / 3.6}
	var depot := {id = "ERS_DEPOT_RK_ROAD1", speed_limit = 15 / 3.6, depot = true}
	var branch := {id = "VNB_NIL_M0", speed_limit = 85 / 3.6, restriction = ""}
	var works := {id = "X_Y_D0", speed_limit = 30 / 3.6, restriction = "works:track renewal"}
	if Profiles.quality(main) != 1.0 or Profiles.quality(curve) != 1.0: return "main line or its curves not smooth"
	if not (Profiles.quality(loop) > 1.3 and Profiles.quality(depot) > Profiles.quality(loop)): return "loops and yards not rougher"
	if Profiles.quality(branch) < 1.4 or Profiles.quality(works) < 1.3: return "Nilambur branch or a work site not rougher"
	# Cant: none on turnouts, capped at 165 mm, balancing most of a curve's pull.
	if Profiles.cant_acceleration({speed_limit = 30 / 3.6}, 1.0 / 300.0) != 0.0: return "turnout canted"
	if absf(Profiles.cant_acceleration({speed_limit = 130 / 3.6}, 1.0 / 400.0) - 9.81 * .165 / 1.75) > 1e-6: return "cant not capped"
	return true

func test_suspension_order_icf_lhb_vb_on_the_same_track():
	var peaks := {}
	for family in ["icf", "lhb", "vb"]:
		var b := _body(family)
		# 600 m at 100 km/h over the same irregularities.
		peaks[family] = [_peak(b, 21.6, 27.78, 0.0, "x"), _peak(_body(family), 21.6, 27.78, 0.0, "y")]
	if not (peaks.icf[0] > peaks.lhb[0] and peaks.lhb[0] > peaks.vb[0]): return "sway not ICF > LHB > VB: %s" % peaks
	if not (peaks.icf[1] > peaks.lhb[1] and peaks.lhb[1] > peaks.vb[1]): return "bounce not ICF > LHB > VB: %s" % peaks
	return true

func test_icf_rolls_most_on_a_curve():
	var rolls := {}
	for family in ["icf", "lhb", "vb", "loco"]:
		var b := _body(family)
		for i in 240: b.advance(1.0 / 60.0, 0.0, 0.0, 0.0, .4)
		rolls[family] = absf(b.angles.z)
	if not (rolls.icf > rolls.lhb and rolls.lhb > rolls.vb and rolls.vb > rolls.loco): return "curve roll order %s" % rolls
	return true

func test_diverging_kick_throws_the_body_and_turns_it():
	var b := _body("icf")
	b.half = 7.39
	b.contact(8.33, .35, 1.0, 1.0, .0058)
	if b.velocity.x <= 0.0: return "no sideways throw to the kicked side"
	if b.angular_velocity.y >= 0.0: return "leading bogie kick did not yaw the nose that way"
	if b.angular_velocity.z >= 0.0: return "the body did not lean the way it was thrown"
	var lead := _body("icf")
	lead.contact(8.33, .35, 1.0, 1.0, .0058, .01)
	if lead.displacement.x <= 0.0: return "a late-applied impulse did not carry the body on"
	var vb := _body("vb")
	vb.contact(8.33, .35, 1.0, 1.0, .0058)
	return true if vb.velocity.x < b.velocity.x else "VB thrown as far as ICF"

func test_icf_hunts_above_its_onset_and_vb_never():
	var icf := _body("icf")
	var peak_fast := _peak(icf, 20.0, 105 / 3.6, 0.0, "x")
	var hunt_fast := 0.0
	for i in 600:
		icf.advance(1.0 / 60.0, icf.distance + 105 / 3.6 / 60.0, 105 / 3.6, 0.0, 0.0)
		hunt_fast = maxf(hunt_fast, absf(icf.hunt.x))
	var slow := _body("icf")
	for i in 600: slow.advance(1.0 / 60.0, slow.distance + 70 / 3.6 / 60.0, 70 / 3.6, 0.0, 0.0)
	var vb := _body("vb")
	var hunt_vb := 0.0
	for i in 600:
		vb.advance(1.0 / 60.0, vb.distance + 140 / 3.6 / 60.0, 140 / 3.6, 0.0, 0.0)
		hunt_vb = maxf(hunt_vb, absf(vb.hunt.x))
	if hunt_fast < .001: return "ICF does not hunt at 105 km/h (%.4f)" % hunt_fast
	if slow.hunt != Vector3.ZERO: return "ICF hunts at 70 km/h"
	if hunt_vb != 0.0: return "Vande Bharat hunts"
	return true if peak_fast > 0.0 else "no motion"

func test_points_contacts_keep_sound_fields_and_add_ride_fields():
	# A turnout: trunk along -x, the straight road on, the diverging road bending away.
	var g := TrackGraph.new()
	g.add_node("t", Vector3(-300, 0, 0)); g.add_node("s", Vector3(0, 0, 0)); g.add_node("n", Vector3(300, 0, 0))
	var bend := []
	for i in range(1, 60): bend.append(Vector3(i * 2.5, 0, (i * 2.5) * (i * 2.5) / (2 * 300.0)))
	g.add_node("r", Vector3(150, 0, 37.5))
	g.add_edge("trunk", "t", "s"); g.add_edge("straight", "s", "n"); g.add_edge("turn", "s", "r", bend)
	g.add_switch("s", "trunk", "straight", "turn")
	var layout := Contacts.new(g)
	var strengths := {"SRJ-L": .5, "SRJ-R": .5, "SW": .12, "ST": .58, "SH": .62, "LW-O": .045, "LW-I": .045, "CT": .68, "F": 1.05, "CH": .68, "EX": .58}
	var kinds := {"SW": "switch", "F": "frog", "LW-O": "weld", "LW-I": "weld"}
	var seen := {}
	for eid in ["straight", "turn"]:
		for c in layout.contacts[eid]:
			var label: String = str(c.label).get_slice("/", 1)
			if not strengths.has(label): continue
			if not is_equal_approx(c.strength, strengths[label]): return "%s %s strength changed" % [eid, label]
			if c.kind != kinds.get(label, "joint"): return "%s %s kind changed" % [eid, label]
			seen[eid + label] = c
	var turn_j: Dictionary = layout.junctions.turn[0]
	var straight_j: Dictionary = layout.junctions.straight[0]
	if not turn_j.diverging or straight_j.diverging: return "diverging road not found"
	if not seen.has("turnF") or not seen.has("straightF"): return "no crossing contacts"
	if not (seen.turnF.ride > seen.straightF.ride and seen.straightF.ride > 1.05): return "crossing nose not the hardest knock, diverging hardest"
	if absf(seen.turnSW.kick) < .005 or absf(seen.straightSW.kick) >= absf(seen.turnSW.kick): return "switch entry kick missing"
	# Thrown outward: the turning road bends towards +z, so its body is thrown to -z, which
	# is the left (-1) side going along +x (right = forward x up = +x x +y = +z).
	if signf(seen.turnSW.kick) != -1.0: return "switch entry kick thrown the wrong way: %s" % seen.turnSW.kick
	return true

## A screw-coupled 22-coach rake behind a locomotive, settled after its reset while coasting.
func _rake(coupling: String) -> Slack:
	var masses := PackedFloat64Array([123000.0])
	for i in 22: masses.append(50000.0)
	var chain := Slack.new(masses, Profiles.COUPLINGS[coupling])
	var order := PackedInt32Array()
	for i in 23: order.append(i)
	chain.arrange(order, 1)
	_run(chain, 2.0, 0.0, 0.0, 0.0, 15.0)
	return chain

## Runs a chain for `seconds` at 60 fps; returns [hits, peak jolt (m/s)].
func _run(chain: Slack, seconds: float, acceleration: float, traction: float, braking: float, speed: float) -> Array:
	var hits := []
	var peak := 0.0
	for frame in int(seconds * 60):
		var jolts := chain.advance(1.0 / 60.0, acceleration, traction, braking, speed)
		for k in jolts.size(): peak = maxf(peak, absf(jolts[k]))
		for hit in chain.hits: hits.append([frame, hit.ahead, hit.kind])
		chain.hits.clear()
	return [hits, peak]

func test_slack_runs_in_from_the_front_on_braking_and_out_on_starting():
	# Brake from steady running: the front brakes first, the rake runs in on it.
	var chain := _rake("screw")
	var first := {}
	for hit in _run(chain, 4.0, -.6, 0.0, -.6, 15.0)[0]:
		if not first.has(hit[1]): first[hit[1]] = [hit[0], hit[2]]
	if first.is_empty(): return "no run-in on braking"
	if not first.has(0) or first[0][1] != "run_in": return "locomotive coupling did not buff first: %s" % first
	var latest := 0
	for k in first: latest = maxi(latest, k)
	if latest < 5 or first[latest][0] <= first[0][0]: return "run-in did not travel down the train: %s" % first
	# Starting from a stand: taken up coupling by coupling.
	chain = _rake("screw")
	var out := 0
	for hit in _run(chain, 4.0, .4, .4, 0.0, 2.0)[0]: out += 1 if hit[2] == "run_out" else 0
	if out < 5: return "starting did not take up the slack coupling by coupling (%d)" % out
	var peak_screw: float = _run(_rake("screw"), 4.0, -.6, 0.0, -.6, 15.0)[1]
	var peak_cbc: float = _run(_rake("cbc"), 4.0, -.6, 0.0, -.6, 15.0)[1]
	return true if peak_cbc < peak_screw else "centre buffer couplers jolt as hard as screw couplings"

## The sound agent's runs (7 Dec 2026): a train appearing, or its ride reset, while it ran
## under power drew its slack out from nothing: 13 run-out knocks in 2 s. After a reset the
## chain stands in the steady state of what the train is doing, so nothing follows.
func test_a_reset_puts_the_slack_in_its_steady_state_without_knocks():
	for coupling in ["screw", "cbc"]:
		for case in [["power", .3, .3, 0.0, 26.0], ["brake", -.6, 0.0, -.6, 20.0], ["coast", -.02, 0.0, 0.0, 26.0], ["stand", 0.0, 0.0, 0.0, 0.0]]:
			var masses := PackedFloat64Array([123000.0])
			for i in 22: masses.append(50000.0)
			var chain := Slack.new(masses, Profiles.COUPLINGS[coupling])
			var order := PackedInt32Array()
			for i in 23: order.append(i)
			chain.arrange(order, 1)
			# The reading of the train's acceleration rises from nothing after a reset.
			var hits := []
			var peak := 0.0
			var reading := 0.0
			for frame in 300:
				reading += (float(case[1]) - reading) * (1.0 - exp(-(1.0 / 60.0) / .2))
				var scale: float = reading / float(case[1]) if case[1] != 0.0 else 0.0
				var jolts := chain.advance(1.0 / 60.0, reading, float(case[2]) * scale, float(case[3]) * scale, case[4])
				for k in jolts.size(): peak = maxf(peak, absf(jolts[k]))
				hits.append_array(chain.hits); chain.hits.clear()
			if not hits.is_empty(): return "%s/%s: %d knocks after a reset" % [coupling, case[0], hits.size()]
			if peak > .002: return "%s/%s: the chain still moved %.1f mm/s in a frame after settling" % [coupling, case[0], peak * 1000]
			# A held reset (cab change, a jump) does the same.
			chain.reset()
			hits = _run(chain, 3.0, float(case[1]), float(case[2]), float(case[3]), case[4])[0]
			if not hits.is_empty(): return "%s/%s: %d knocks after reset()" % [coupling, case[0], hits.size()]
		# Reset at a stand: the start that follows is a real one and takes up the slack.
		var standing := Slack.new(_rake(coupling).masses, Profiles.COUPLINGS[coupling])
		var line := PackedInt32Array()
		for i in 23: line.append(i)
		standing.arrange(line, 1)
		standing.advance(1.0 / 60.0, 0.0, 0.0, 0.0, 0.0)
		var start: Array = _run(standing, 4.0, .4, .4, 0.0, 2.0)[0]
		if start.size() < 5: return "%s: a start right after a reset at a stand took up no slack (%d knocks)" % [coupling, start.size()]
		# Drawn out under power, buffed up under the brakes.
		var drawn := _rake(coupling)
		_run(drawn, 2.0, .3, .3, 0.0, 26.0)
		drawn.reset(); drawn.settle(.3, 0.0)
		if drawn.shift(0) <= drawn.shift(22): return "%s under power: the locomotive not drawn ahead of the rake" % coupling
		drawn.settle(0.0, -.6)
		if drawn.shift(0) >= drawn.shift(22): return "%s under the brakes: the rake not run in on the locomotive" % coupling
		drawn.settle(0.0, 0.0)
		if absf(drawn.shift(0) - drawn.shift(22)) > 1e-6: return "%s coasting: the couplings not in their play" % coupling
	return true

func test_ride_motion_off_leaves_bodies_on_the_track():
	var b := _body("icf")
	b.contact(20, 1, 1, 1)
	b.advance(.05, 1, 20, 0, 0)
	var keep := Ride.motion_scale
	Ride.motion_scale = 0.0
	var view_offset := Transform3D(Basis.from_euler(b.angles * Ride.motion_scale), b.displacement * Ride.motion_scale)
	Ride.motion_scale = keep
	return true if view_offset == Transform3D.IDENTITY else "motion not removed"
