extends RefCounted
## What went wrong on a journey, in its report (game/disruption_account.gd): told, and never counted
## against the driver, a fault of his own train included.
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Account := preload("res://game/disruption_account.gd")

## The train stands by its own brake until the driver pushes the button.
class Fault extends "res://disruptions/kind.gd":
	func id() -> String: return "report_fault"
	func title() -> String: return "Made-up fault"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		run.data.tried = []
		run.stand(run.place.train, "a made-up fault", true)
	func offers(run) -> Array: return [{id = "push", text = "Push the button", seconds = 40.0}] if run.data.tried.is_empty() else []
	func attempt(run, action: String) -> Dictionary:
		run.data.tried.append(action); run.lift("standing")
		run.tell(["driver"], "The lamp is out. Go on.", run.place.train, "clear"); run.finish()
		return {ok = true, reason = ""}

func _init() -> void: Registry.add(Fault.new())
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: Registry.remove("report_fault")

func test_time_lost_to_a_disruption_is_never_the_drivers():
	var d = preload("res://tests/journey_drive.gd").new(2)
	var w: RailWorld = d.w
	d.begin()
	Disruptions.choose(w, {mode = "one", kind = "report_fault", place = {train = "K1"}, after = 150.0, minutes = 20.0, seed = 1})
	while not d.t.service_complete and w.clock_seconds() < w.clock_start + 7200.0:
		d.step()
		if w.disruptions.runs.size() > 0 and w.disruptions.runs[0].lasted() > 840.0 and w.disruptions.runs[0].data.tried.is_empty():
			var row: Dictionary = Facts.driver(w, "K1")[0]
			Account.note(d.record, w, row.run, Facts.answer(w, row.answers[0].id).said)
	if not d.t.service_complete: return "did not arrive"
	var hurt: Dictionary = d.report()
	if hurt.end_late < 300.0: return "the fault cost nothing: %s" % hurt.end_late
	if hurt.lost.driver > 5.0 or hurt.lost.railway < 300.0: return "the driver is charged: %s" % hurt.lost
	if hurt.emergency_brakes != 0: return "the fault's brake is the driver's"
	var time: Dictionary = hurt.assessment.areas[0]
	if time.grade != "good": return str(time)
	var row: Dictionary = hurt.troubles[0]
	var words := Account.words(row)
	if not row.own or row.stood < 300.0 or not "You tried: push the button" in words[1] or not "The lamp is out" in words[1]: return "%s %s" % [row, words]
	# As the logbook keeps it, and on the page.
	var kept: Dictionary = JSON.parse_string(JSON.stringify(hurt))
	var page = preload("res://game/journey_pages.gd").new()
	Engine.get_main_loop().root.add_child(page)
	page.show_report(kept, [["Carry on", "report:resume"]])
	var said: Array = page.find_children("*", "Label", true, false).map(func(l): return l.text)
	page.free() # now: the tests run in one frame, and it takes Escape from the next
	return true if words[0] in said and "WHAT WENT WRONG" in said else str(said)
