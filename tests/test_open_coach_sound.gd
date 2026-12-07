extends RefCounted
## Non-AC coaches ride with their windows open, and outside the train a joint's clack
## carries along the rail (game/listening_space.gd, game/platform_acoustics.gd).
const Space := preload("res://game/listening_space.gd")
const Acoustics := preload("res://game/platform_acoustics.gd")
const Base := preload("res://game/body_v2_model.gd")

func test_non_ac_coaches_are_known_by_class():
	for model in ["icf_gs", "icf_sl", "icf_2s", "lhb_gs", "lhb_sl", "lhb_2s", "ab2_gs", "ab2_slrd", "ir_antyodaya_gs", "ir_memu_dmc"]:
		if not Space.open_coach(model):return model + " is not treated as non-AC"
	for model in ["icf_3a", "icf_1a", "lhb_3a", "lhb_cc", "vb_mc", "ir_tejas_cc", "ir_ddeck", "wap7"]:
		if Space.open_coach(model):return model + " is treated as non-AC"
	return true

func test_the_aisle_of_a_non_ac_coach_hears_the_wheels_plainly():
	var aisle := Vector3(0, 2, 0)
	for pair in [["lhb_sl", "lhb_3a"], ["icf_gs", "icf_3a"]]:
		var open := Space.response(Space.compartment(pair[0], aisle, 24, 0), true, "track")
		var shut := Space.response(Space.compartment(pair[1], aisle, 24, 0), true, "track")
		if open.x < shut.x * 1.08:return "%s aisle not louder than %s: %s vs %s" % [pair[0], pair[1], open, shut]
		if open.y < shut.y * 2.0:return "%s aisle not brighter than %s: %s vs %s" % [pair[0], pair[1], open, shut]
	var window := Space.compartment("lhb_sl", Vector3(1.3, 2, 0), 24, 0)
	if window.exposure <= Space.compartment("lhb_sl", aisle, 24, 0).exposure:return "A window seat is not the most open place"
	return true

func test_another_train_is_heard_better_from_a_non_ac_coach():
	var open := Space.response(Space.compartment("icf_sl", Vector3(0, 2, 0), 23, 0), false, "track")
	var shut := Space.response(Space.compartment("icf_3a", Vector3(0, 2, 0), 23, 0), false, "track")
	return open.x > shut.x * 1.5 and open.y > shut.y * 2.0


func test_clack_voice_outside_and_aboard_and_rolling_voice_only_outside():
	var Voice := preload("res://game/outside_track_voice.gd")
	var Prefs := preload("res://game/audio_preferences.gd")
	Prefs.bus("RailImpacts", "Master");Prefs.bus("RailRolling", "Master")
	var counts := []
	# [outside, revised]: the clack EQ outside, its treble-flat twin aboard, the rolling EQ
	# outside only; with the changes switched off (Alt+B) none of them.
	for case in [[true, true], [false, true], [true, true], [false, false], [true, false]]:
		Voice.apply(case[0], case[1])
		var want := {"RailImpacts:eq": case[0] and case[1], "RailImpacts:eq_aboard": not case[0] and case[1], "RailRolling:eq": case[0]}
		var found := 0
		for name in ["RailImpacts", "RailRolling"]:
			var index := AudioServer.get_bus_index(name)
			for i in AudioServer.get_bus_effect_count(index):
				var tag := str(AudioServer.get_bus_effect(index, i).resource_name)
				if not tag.begins_with(Voice.TAG):continue
				found += 1
				var key: String = str(name) + ":" + tag.get_slice(":", 1)
				if AudioServer.is_bus_effect_enabled(index, i) != want[key]:return "%s on %s for %s" % [key, not want[key], case]
		counts.append(found)
	# Three EQs in all, made once and not again on each switch.
	return counts == [3, 3, 3, 3, 3]
