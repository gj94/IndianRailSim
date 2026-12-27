extends RefCounted
## Whether a short drive's goal was met (docs/disruptions/drives.md), judged from the journey's
## own record: its facts (calls, signals passed, time over the limit, who lost the time), not
## the marks or the words of the assessment, so a change of the report's rules changes no goal.
## Every drive has the same few kinds of goal, and a time that was missed is only the player's
## when the player lost it: what the signals and other trains cost never counts against them.
const Rules := preload("res://game/journey_assessment.gd")
const Clock := preload("res://sim/world_clock.gd")

## Late for a time asked, a player who has lost no more than this has still done their part.
const OWN := {arrive = Rules.GOOD_LOSS, clear = [0.0, 45.0]}
## More than this driven by the AI or skipped, and it is not the player's drive.
const NOT_YOURS := 60.0
## Over the limit for no more than so many seconds an hour, by no more than so many km/h.
const OVER := [60.0, 12.0]

static func hhmm(clock: float) -> String:
	return Clock.format_time(clock).left(5)

## A goal in words, for the page before the drive and the card during it.
static func words(goal: Dictionary, drive: Dictionary) -> String:
	match str(goal.kind):
		"clear": return "Standing at %s by %s" % [str(goal.get("name", drive.to)), hhmm(goal.by)]
		"arrive": return ("Off the map by %s" % hhmm(goal.by)) if drive.get("edge", false) else "At %s by %s" % [drive.to, hhmm(goal.by)]
		"stops": return "Every stop made, none of them hard"
		"speed": return "Within the speed limits"
		"signals": return "No signal passed at danger"
	return str(goal.kind).capitalize()

## The result of a drive: {id, key, kind, title, counted, done, rank, headline, own_loss, goals:
## [{text, met, note}], happened}. `report`: the whole journey's record (its calls numbered as
## the service's); `part`: the drive's own part of it, assessed; `marks`: call -> the player's
## own loss when it was reached; `where`: the place of the drive's trouble in words, if it has one.
static func judge(drive: Dictionary, key: String, report: Dictionary, part: Dictionary, marks: Dictionary, where: String = "") -> Dictionary:
	var result := {id = drive.id, key = key, kind = drive.kind, title = drive.title, service = drive.service,
		counted = part.time.auto + part.time.skipped <= NOT_YOURS, done = false, rank = 0, headline = "", own_loss = Rules.own_loss(part), goals = [], happened = _happened(drive, report) if drive.get("disruption", {}).is_empty() else _trouble(drive, part, where)}
	var met := 0
	for goal: Dictionary in drive.goals:
		var row := {text = words(goal, drive), met = false, note = ""}
		match str(goal.kind):
			"arrive", "clear": _by(goal, drive, report, part, marks, row)
			"stops": _stops(part, row)
			"speed":
				row.met = _within_limits(part)
				row.note = "Over the limit for %s" % Rules.span(part.speed.over_s) if part.speed.over_s > 0.0 else "Never over the limit"
			"signals":
				var passed: int = part.signals.filter(func(e): return e.by == "driven").size()
				var stopped: Array = part.incidents.filter(func(e): return e.by == "driven")
				row.met = passed == 0 and stopped.is_empty()
				row.note = "" if row.met else (Rules.plural(passed, "signal") + " reached at danger" if passed > 0 else str(stopped[0].text))
		if row.met: met += 1
		result.goals.append(row)
	var all: bool = met == result.goals.size()
	if not result.counted: result.headline = "Not counted: the train drove itself for part of it"
	elif all:
		result.done = true
		result.rank = 3 if part.assessment.tone == Rules.GOOD else 2
		result.headline = "Done, and well driven" if result.rank == 3 else "Done"
	else:
		result.rank = 1
		result.headline = "Not this time: %d of %d met" % [met, result.goals.size()]
	return result

static func _left_out(part: Dictionary) -> Array:
	return Rules.driven_stops(part).filter(func(c): return c.result != "served").map(func(c): return c.name)

static func _stops(part: Dictionary, row: Dictionary) -> void:
	var stops := Rules.driven_stops(part)
	var hard := stops.filter(func(c): return Rules.stop_feel(c) == "hard")
	var out := _left_out(part)
	row.met = not stops.is_empty() and out.is_empty() and hard.is_empty()
	if not out.is_empty(): row.note = "Left out %s" % Rules.listed(out)
	elif not hard.is_empty(): row.note = "Hard at %s" % Rules.listed(hard.map(func(c): return c.name))
	else: row.note = Rules.plural(stops.size(), "stop")

static func _within_limits(part: Dictionary) -> bool:
	var over: Dictionary = part.speed
	return over.over_s <= Rules.allowance([OVER[0], OVER[0]], part.time.driven) and over.worst * 3.6 <= OVER[1]

static func _by(goal: Dictionary, drive: Dictionary, report: Dictionary, part: Dictionary, marks: Dictionary, row: Dictionary) -> void:
	var call: Dictionary = report.calls[int(goal.call)]
	if call.result == "missed": row.note = "Run through without stopping"; return
	if call.arr < 0.0: row.note = "Not reached"; return
	var late: float = call.arr - float(goal.by)
	# In time by running through stops or far over the limit is not in time.
	if goal.kind == "arrive":
		var out := _left_out(part)
		if not out.is_empty(): row.note = "There at %s, but without stopping at %s" % [hhmm(call.arr), Rules.listed(out)]; return
		if not _within_limits(part): row.note = "There at %s, but far over the limit on the way" % hhmm(call.arr); return
	if late <= 0.0:
		row.met = true
		row.note = "%s at %s%s" % ["Out" if call.kind == "pass" else "There", hhmm(call.arr), ", %s in hand" % Rules.span(-late) if late <= -30.0 else ""]
		return
	var own := float(marks.get(str(int(goal.call)), Rules.own_loss(part)))
	row.met = own <= Rules.allowance(OWN[goal.kind], part.time.driven)
	row.note = "%s at %s, %s late: %s" % ["Out" if call.kind == "pass" else "There", hhmm(call.arr), Rules.span(late),
		"the railway's delay, not yours" if row.met else "you lost %s" % Rules.span(own)]

## What went wrong on the way and what it cost: told, never judged.
static func _trouble(drive: Dictionary, part: Dictionary, where: String) -> String:
	var lost: float = part.lost.railway
	return "%s%s. %s" % [drive.disruption.title, " " + where if not where.is_empty() else "",
		"It and the traffic it held up cost you %s: none of that counts against you." % Rules.span(lost) if lost >= 30.0 else "You lost no time by it."]

## What the drive promised of another train, and whether it came: told, never judged.
static func _happened(drive: Dictionary, report: Dictionary) -> String:
	var promise: Dictionary = drive.promise
	if promise.is_empty(): return ""
	if promise.kind == "crossing": return "" # the record lists no meetings; the wait names the train
	for p: Dictionary in report.passes:
		if p.other == promise.other: return "%s %s %s, %s." % ["You passed" if p.kind == "overtook" else "You were passed by", p.other, "at " + hhmm(p.clock), p.place]
	return "The railway changed its plan: %s did not pass here." % promise.other
