extends RefCounted
## The rules a journey report is judged by. All of them are here, in plain words in
## docs/journey-report.md, and generic: no station, train or line is named, and allowances
## grow with the time driven, so they hold for any service on any map.
##
## Only what the player did while driving is judged. Time the signals or other trains cost,
## lateness taken over, the AI's driving and time skips are told, never held against them.
const Clock := preload("res://sim/world_clock.gd")

## Raised when a rule changes. A stored report keeps the result it was given.
const RULES := 2

const GOOD := "good"
const FAIR := "fair"
const POOR := "poor"
const NONE := "none"                 # nothing of the player's to judge
const WORDS := {good = "Good", fair = "Fair", poor = "Needs work", none = "Not judged"}

## Driving less than this, with no stop made by hand, is too little to judge.
const MIN_DRIVEN := 300.0
## A train no later than this at the end is to time.
const TO_TIME := 60.0
## The driver's own loss (less what they won back): seconds for each hour driven, and the
## least allowance however short the drive.
const GOOD_LOSS := [240.0, 120.0]
const FAIR_LOSS := [600.0, 360.0]
## What running through a stop saves besides its booked time: the braking and the getting away.
const MISSED_RUN := 60.0
## Time won by speeding or by a stop left out counts from here (seconds) as time not won.
const TAKEN := 15.0
## The mean braking over the last second or two before the train stands (m/s²), what a
## standing passenger feels as the jolt; and the hardest second of the whole braking.
const GENTLE_FINAL := .4
const FIRM_FINAL := .65
const GENTLE_PEAK := .75
const FIRM_PEAK := 1.0
const GOOD_GENTLE_SHARE := .75
const FAIR_HARD_SHARE := .25
## Over the limit (counted beyond the 3 km/h the HUD allows): seconds, km/h over.
const GOOD_SPEED := [10.0, 6.0]
const FAIR_SPEED := [60.0, 12.0]
## The protection had to brake for a red signal, or for a warning not acknowledged: so often
## for each hour driven, and at least so often, is Fair; more is not. Never is Good. The
## emergency brake of the protection is as grave as a signal reached at danger.
const FAIR_HELPED := [2.0, 2.0]
## This near its mark a stop is "on the mark".
const ON_MARK := 10.0

# --- Words -----------------------------------------------------------------------------

static func span(seconds: float) -> String:
	var s := roundi(absf(seconds))
	if s < 90: return "%d s" % s
	var minutes := roundi(s / 60.0)
	if minutes < 60: return "%d min" % minutes
	return "%d h %02d min" % [minutes / 60, minutes % 60]

static func kmh(speed: float) -> int:
	return roundi(speed * 3.6)

static func plural(n: int, one: String, many: String = "") -> String:
	return "%d %s" % [n, one if n == 1 else (many if not many.is_empty() else one + "s")]

static func listed(names: Array) -> String:
	if names.is_empty(): return ""
	if names.size() == 1: return str(names[0])
	if names.size() > 3: return "%s, %s and %d more" % [names[0], names[1], names.size() - 2]
	return ", ".join(names.slice(0, -1)) + " and " + str(names[-1])

static func late_words(seconds: float) -> String:
	return "to time" if seconds <= TO_TIME else span(seconds) + " late"

const REASONS := {"overtake": "to let %s overtake", "crossing": "to cross %s", "traffic": "for %s to clear the line ahead",
	"signal": "at a red signal", "desk": "held at the dispatcher's desk, by your order", "doors": "before the doors were opened",
	"clear": "with a clear signal", "control": "for control, past a signal at danger", "missed": "past a stop that did not count"}

static func reason(wait: Dictionary) -> String:
	var text: String = REASONS.get(str(wait.get("reason", "")), "waiting")
	return text % str(wait.get("about", "another train")) if "%s" in text else text

const PARTIES := {railway = "the railway", desk = "the dispatcher's desk", driver = "you"}

# --- Facts worked out from a report -------------------------------------------------------

## The booked stops the player drove to (the first call is a start, not a stop), and any they
## ran through: map edges are timing points, not stops.
static func driven_stops(report: Dictionary) -> Array:
	var result := []
	for i in report.calls.size():
		var call: Dictionary = report.calls[i]
		if i > 0 and call.kind == "stop" and call.by == "driven" and not str(call.result).is_empty(): result.append(call)
	return result

## "gentle", "firm" or "hard"; "" where the stop was not watched closely enough to say.
static func stop_feel(call: Dictionary) -> String:
	if call.get("emergency", false): return "hard"
	if float(call.get("final", -1.0)) < 0.0: return ""
	if call.final > FIRM_FINAL or call.peak > FIRM_PEAK: return "hard"
	if call.final > GENTLE_FINAL or call.peak > GENTLE_PEAK: return "firm"
	return "gentle"

static func mark_words(offset: float) -> String:
	if absf(offset) < 1.5: return "on the mark"
	return "%d m %s" % [roundi(absf(offset)), "past the mark" if offset > 0.0 else "short of the mark"]

## Time won by leaving out what the timetable books, which is no good timekeeping: running
## above the limit, a stop run through (its booked time and MISSED_RUN), doors not open long enough
## (what was left of the booked time). {seconds, how: [words]}
static func time_taken(report: Dictionary) -> Dictionary:
	var how := []
	var seconds := 0.0
	if report.speed.get("gained", 0.0) > 0.0:
		seconds += report.speed.gained
		how.append("speeding")
	var left_out := []
	for call: Dictionary in driven_stops(report):
		var booked := maxf(0.0, float(call.booked_dep) - float(call.booked_arr))
		if call.result == "missed": seconds += booked + MISSED_RUN; left_out.append(call.name)
		elif call.result == "unserved" and call.dep >= 0.0 and call.arr >= 0.0: seconds += maxf(0.0, booked - (float(call.dep) - float(call.arr))); left_out.append(call.name)
	if not left_out.is_empty(): how.append("leaving out " + listed(left_out))
	return {seconds = seconds, how = how}

## The driver's own effect on the time: what they lost less what they won back.
static func own_loss(report: Dictionary) -> float:
	return float(report.lost.driver) - float(report.won.driver)

static func allowance(rule: Array, driven: float) -> float:
	return maxf(rule[1], rule[0] * driven / 3600.0)

# --- The assessment ---------------------------------------------------------------------------

## {rules, judged, tone, headline, summary, areas: [{id, title, grade, line, detail}]}
static func assess(report: Dictionary) -> Dictionary:
	var stops := driven_stops(report)
	var judged: bool = report.time.driven >= MIN_DRIVEN or not stops.is_empty()
	var areas := [_timekeeping(report, judged), _stops(report, stops), _speed(report, judged), _signals(report, judged)]
	var poor := areas.filter(func(a): return a.grade == POOR)
	var fair := areas.filter(func(a): return a.grade == FAIR)
	var over: bool = str(report.end.kind) != ""
	var headline: String; var tone: String
	if not judged:
		headline = "Too little driving to judge" if report.time.driven >= 30.0 else ("The train was driven for you" if over else "Nothing driven yet")
		tone = NONE
	elif poor.size() > 1: headline = "A rough run"; tone = POOR
	elif poor.size() == 1:
		headline = {time = "A slow run", stops = "Stops need work", speed = "Too fast", signals = "Trouble at a signal"}[poor[0].id]; tone = POOR
	elif fair.is_empty():
		headline = "A well-driven run"; tone = GOOD
		if report.end_late >= 300.0 and report.lost.railway >= maxf(120.0, .5 * (report.end_late - report.start_late)): headline = "A well-driven run, held up by the railway"
		elif report.end_late >= 300.0 and report.start_late >= 300.0: headline = "A well-driven run of a late train"
	else:
		headline = "A good run, with " + ("one thing" if fair.size() == 1 else "a few things") + " to tidy up"; tone = GOOD if fair.size() == 1 else FAIR
	return {rules = RULES, judged = judged, tone = tone, headline = headline, summary = _summary(report, over), areas = areas}

## One line on how the train itself did.
static func _summary(report: Dictionary, over: bool) -> String:
	var last: Dictionary = {}
	for call: Dictionary in report.calls:
		if call.arr >= 0.0 or call.dep >= 0.0: last = call
	if last.is_empty(): return "Not yet away from %s." % report.calls[0].name
	if not over: return "Last at %s, %s." % [last.name, late_words(report.end_late)]
	if str(report.end.kind) == "boundary": return "Left the map %s, bound for %s." % [late_words(report.end_late), report.destination]
	if str(report.end.kind) == "left": return "You left the train %s, %s." % [str(report.end.place), late_words(report.end_late)]
	return "Reached %s %s." % [last.name, late_words(report.end_late)]

static func _area(id: String, title: String, grade: String, line: String, detail: Array = []) -> Dictionary:
	return {id = id, title = title, grade = grade, line = line, detail = " ".join(detail)}

static func _timekeeping(report: Dictionary, judged: bool) -> Dictionary:
	var detail := []
	var taken := time_taken(report)
	var counted: float = taken.seconds if taken.seconds >= TAKEN else 0.0
	if counted > 0.0: detail.append("About %s was won by %s: it does not count." % [span(counted), " and ".join(taken.how)])
	var own := own_loss(report) + counted
	if report.start_late > TO_TIME: detail.append("%s late when you joined." % span(report.start_late))
	if report.lost.railway >= 30.0: detail.append("Signals and other trains cost %s: not yours." % span(report.lost.railway))
	if report.lost.auto >= 60.0: detail.append("%s went while the train drove itself." % span(report.lost.auto))
	if report.won.station >= 60.0: detail.append("Shorter stops won back %s." % span(report.won.station))
	var early := []
	for call: Dictionary in report.calls:
		if call.early > 0.0: early.append(call.name)
	if not early.is_empty(): detail.append("Left %s before time." % listed(early))
	if not judged: return _area("time", "Timekeeping", NONE, "The railway kept the time", detail)
	var grade := GOOD
	if report.end_late + counted > TO_TIME or str(report.end.kind).is_empty():
		if own > allowance(FAIR_LOSS, report.time.driven): grade = POOR
		elif own > allowance(GOOD_LOSS, report.time.driven): grade = FAIR
	if counted > 0.0 and grade == GOOD: grade = FAIR # such time never earns a Good
	if not early.is_empty() and grade == GOOD: grade = FAIR
	var line := "You lost no time"
	if own >= 30.0: line = "You lost " + span(own)
	elif own <= -30.0: line = "You won back " + span(own)
	return _area("time", "Timekeeping", grade, line, detail)

static func _stops(_report: Dictionary, stops: Array) -> Dictionary:
	if stops.is_empty(): return _area("stops", "Stops", NONE, "No stops made by you")
	var missed := []; var shut := []; var made := []
	for call: Dictionary in stops:
		if call.result == "missed": missed.append(call.name)
		elif call.result == "unserved": shut.append(call.name)
		else: made.append(call)
	var feels := {gentle = 0, firm = 0, hard = 0}
	var offsets := 0.0; var furthest: Dictionary = {}
	for call: Dictionary in made:
		var feel := stop_feel(call)
		if not feel.is_empty(): feels[feel] += 1
		offsets += absf(call.offset)
		if furthest.is_empty() or absf(call.offset) > absf(furthest.offset): furthest = call
	var watched: int = feels.gentle + feels.firm + feels.hard
	var line := "Every stop made" if stops.size() > 1 else "The stop made"
	if made.size() < stops.size(): line = "%d of %s made" % [made.size(), plural(stops.size(), "stop")]
	elif watched > 0 and feels.gentle == watched: line += ", all gently" if watched > 1 else ", gently"
	var detail := []
	if not missed.is_empty(): detail.append("Missed %s." % listed(missed))
	if not shut.is_empty(): detail.append("Doors not open long enough at %s." % listed(shut))
	if watched > 0:
		var parts := []
		for feel in ["gentle", "firm", "hard"]:
			if feels[feel] > 0: parts.append("%d %s" % [feels[feel], feel])
		detail.append("%s." % ", ".join(parts))
	if not made.is_empty():
		detail.append("%s from the mark on average." % ("%d m" % roundi(offsets / made.size())) if absf(furthest.offset) >= ON_MARK else "All within %d m of the mark." % ON_MARK)
		if absf(furthest.offset) >= ON_MARK: detail.append("Furthest: %s at %s." % [mark_words(furthest.offset), furthest.name])
	var failed := missed.size() + shut.size()
	var grade := GOOD
	if failed > 1 or (failed == 1 and stops.size() == 1) or (watched > 1 and feels.hard > watched * FAIR_HARD_SHARE): grade = POOR
	elif failed == 1 or feels.hard > 0 or (watched > 0 and feels.gentle < watched * GOOD_GENTLE_SHARE): grade = FAIR
	return _area("stops", "Stops", grade, line, detail)

static func _speed(report: Dictionary, judged: bool) -> Dictionary:
	var over: Dictionary = report.speed
	if over.over_s <= 0.0: return _area("speed", "Speed", GOOD if judged else NONE, "Within the limits throughout" if judged else "Not driven by you")
	var by := kmh(over.worst)
	var grade := POOR
	if over.over_s <= GOOD_SPEED[0] and by <= GOOD_SPEED[1]: grade = GOOD
	elif over.over_s <= allowance([FAIR_SPEED[0], FAIR_SPEED[0]], report.time.driven) and by <= FAIR_SPEED[1]: grade = FAIR
	return _area("speed", "Speed", grade, "Over the limit for %s" % span(over.over_s),
		["At worst %d km/h where the limit was %d, %s at %s." % [kmh(over.limit + over.worst), kmh(over.limit), over.place, Clock.format_time(over.clock).left(5)]])

static func _times(n: int) -> String:
	return "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)

static func _signals(report: Dictionary, judged: bool) -> Dictionary:
	var own: Array = report.signals.filter(func(s): return s.by == "driven")
	var trouble: Array = report.incidents.filter(func(s): return s.by == "driven")
	var detail := []
	for s: Dictionary in own.slice(0, 2):
		var after := ": the protection stopped the train" if s.get("held", false) else (": run past" if not s.get("sent_back", false) else ": the emergency brake stopped the train beyond it and control sent it back")
		detail.append("%s, %s%s." % [Clock.format_time(s.clock).left(5), s.place, after])
	if not trouble.is_empty(): detail.append(str(trouble[0].text) + ".")
	var act: Dictionary = report.get("protection", {service = 0, emergency = 0, ignored = 0})
	var helped: int = act.service + act.ignored
	if act.emergency > 0 and (not own.is_empty() or not trouble.is_empty()): detail.append("The protection put the emergency brake on %s." % _times(act.emergency))
	if act.service > 0: detail.append("The protection braked for a red signal %s." % _times(act.service))
	if act.ignored > 0: detail.append("%s not acknowledged." % plural(act.ignored, "warning"))
	if report.emergency_brakes > own.size() + trouble.size() + act.emergency:
		detail.append("Emergency brake used %s." % ("once" if report.emergency_brakes == 1 else plural(report.emergency_brakes, "time")))
	if not own.is_empty(): return _area("signals", "Signals", POOR, "%s reached at danger" % plural(own.size(), "signal"), detail)
	if not trouble.is_empty(): return _area("signals", "Signals", POOR, "The train had to be stopped" if trouble[0].get("kind", "") == "safety" else "The line was damaged", detail)
	if act.emergency > 0: return _area("signals", "Signals", POOR, "The protection had to stop the train", detail)
	if helped > 0: return _area("signals", "Signals", FAIR if helped <= allowance(FAIR_HELPED, report.time.driven) else POOR, "The protection braked for you %s" % _times(helped), detail)
	return _area("signals", "Signals", GOOD if judged else NONE, "Every signal obeyed" if judged else "Not driven by you", detail)
