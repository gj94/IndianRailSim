extends RefCounted
## Job D: the railway step at fast-forward. What the native library computes in
## place of the step's script loops must be the same numbers.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const NativeCore := preload("res://sim/native_core.gd")

## Steps that skip reading the signals (RailWorld.trust_signal_writes) must find
## what reading them would: two minutes of traffic, every trusted step checked.
func test_trusted_steps_match_reading_every_signal():
	if not NativeCore.available():return true
	var world_script = load("res://sim/rail_world.gd")
	var w := Kerala.build_traffic()
	w.native_core = true
	world_script.verify_signal_trust = true
	world_script.signal_trust_mismatches = 0; world_script.signal_trust_steps = 0
	for i in 2400:w.step(.05)
	world_script.verify_signal_trust = false
	if world_script.signal_trust_steps < 600:return "Only %d of 2400 steps were trusted" % world_script.signal_trust_steps
	return true if world_script.signal_trust_mismatches == 0 else "%d trusted steps differed" % world_script.signal_trust_mismatches

## The script's own sums over the signals, as RailWorld.step computed them.
func script_sums(w: RailWorld) -> Array:
	var route_stamp := 0; var routed := 0; var flags := 0
	for sig in w.signals.values():
		if sig.route.is_empty():continue
		routed += 1
		route_stamp += w._route_stamp(sig)
		flags += (5308455 if sig.cleared else 0) + (39083849 if sig.owner != "" else 0) + (7481 if sig.cancel_pending else 0)
	return [route_stamp, routed, flags]

func test_the_native_route_fingerprint_equals_the_script_loop():
	if not NativeCore.available():return true
	var w := Kerala.build_traffic()
	w.native_core = true
	w.step(.05)
	if w._core == null:return "No native core after a step"
	var checked := 0
	for i in 400:
		w.step(.05)
		if i % 40 != 0:continue
		# A route changed behind the world's back still counts.
		if i == 200:
			for sig in w.signals.values():
				if not sig.route.is_empty():sig.cancel_pending = true; sig.owner = "X"; break
		var expected := script_sums(w)
		var native: PackedInt64Array = w._core.script_route_stamp(w.signals)
		if expected[1] == 0:return "No routes set to compare"
		if native[0] != expected[0] or native[1] != expected[1] or native[2] != expected[2]:
			return "At %.2f s native %s, script %s" % [w.time, str(native), str(expected)]
		var listed := {}
		w._core.list_routed(w.signals, listed)
		var expected_list := {}
		for sig in w.signals.values():
			if not sig.route.is_empty():expected_list[sig.id] = sig
		if listed.keys() != expected_list.keys():return "Routed signals listed differently at %.2f s" % w.time
		if not listed.keys().all(func(id):return is_same(listed[id], w.signals[id])):return "Listed signals are copies, not the world's own"
		checked += 1
	return checked > 0
