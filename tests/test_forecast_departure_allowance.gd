extends RefCounted
## The forecast's departure allowance for a train sounding its departure horns
## (sim/dispatch_forecast_input.gd train_item): the horn cue's time is on the
## clock (sim/departure_cues.gd, called with clock_seconds()), so what is left of
## it is measured on the clock too. Measured against the world's running time it
## was off by the clock's start: a journey begun at 17:00 saw a train about to
## leave as leaving some 17 hours later, and its forecast comparisons made
## absurd gains (a 60,557 s "saving" for an express, 8 Dec 2026).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const InputData := preload("res://sim/dispatch_forecast_input.gd")

func test_departure_allowance_is_measured_on_the_clock():
	var w := Kerala.build(false)
	w.clock_start = 17.0 * 3600.0
	var t := Trial.service(w, "LOC", "memu3", [["AFK", -1], ["KUC", -1], ["KRAN", -1]], "17:00", 60.0, false)
	if t == null: return "not bookable"
	t.lifecycle = "active"
	t.horn_ready_at = w.clock_seconds() + 3.0
	var item: Dictionary = InputData.train(w, t)
	if absf(float(item.departure_allowance) - 3.0) > .01: return "allowance %.1f s, expected 3 s" % item.departure_allowance
	t.horn_ready_at = -1.0
	if float(InputData.train(w, t).departure_allowance) != 5.0: return "no horns: allowance should stay 5 s"
	return true
