extends RefCounted
## What trains ask before they do something out of the ordinary: one list for a desk, whatever the
## reason. Behind it are two things that know nothing of each other:
##
## - a disruption: a train stands at a signal that has failed and asks to pass it, or a kind asks
##   for something of its own (authority.gd; only on a railway with disruptions). Its driver reads it on
##   the card for what is wrong (game/disruption_card.gd);
## - a red signal passed by the player's mistake: control is told, answers in its own time, and
##   sends the train back behind the signal (game/cab_protection.gd; on every railway). Its driver
##   reads passed() on the panel of the cab's warnings.
##
## The player meets one way: the train stands, control is told by itself, the answer comes in
## words that begin "Control:", and nothing moves before it. Only reads, but for answer().
const PASS := "pass_signal"
const BACK := "set_back"

## The requests nobody has answered, all or one train's: {number, what, train, signal_id, text, asked, due,
## yours}. `due`: the railway's clock when the answer comes by itself. `yours`: whether the player
## may answer it; not the one after a red signal passed: that wait is the driver's own doing, and
## control's to end.
static func open(w: RailWorld, train: String = "") -> Array:
	var rows := []
	if w.disruptions != null:
		for r: Dictionary in w.disruptions.authority.open(train): rows.append(r.merged({yours = true}))
	for t: Train in w.active_trains():
		if not (train.is_empty() or t.id == train): continue
		var i := _incident(t)
		if i.get("stage", "") != "waiting" or i.wait <= 0.0: continue
		rows.append({number = _number(t.id), what = BACK, run = 0, train = t.id, signal_id = i.sid, yours = false,
			text = "%s has passed signal %s at danger and stands beyond it. Control has been told." % [t.id, i.sid],
			asked = -1.0, due = w.clock_seconds() + i.wait, answer = "", by = "", data = {}})
	return rows

## The player's answer at the desk: {ok, reason}.
static func answer(w: RailWorld, number: int, give: bool) -> Dictionary:
	if number < 0: return {ok = false, reason = "Control answers this one itself, when it has spoken to the driver"}
	if w.disruptions == null: return {ok = false, reason = "This request is no longer open"}
	return w.disruptions.authority.answer(number, give)

## Below 0, so that it is never one of authority.gd's.
static func _number(train: String) -> int: return -1 - (train.hash() & 0xffffff)

static func _incident(t: Train) -> Dictionary:
	var i = t.cab.get("incident")
	return i if i is Dictionary else {}

## What the driver reads who has passed a red signal, or {}: {state, title, text}. States: "stopping",
## "passed" (control is told), "way_back" (answered, the line behind is not clear yet), "back".
static func passed(t: Train) -> Dictionary:
	var i := _incident(t)
	if i.is_empty(): return {}
	var title := "SIGNAL %s PASSED AT DANGER" % i.sid
	match i.stage:
		"stopping": return {state = "stopping", title = title, text = "The emergency brake is stopping the train."}
		"waiting":
			if i.wait > 0.0: return {state = "passed", title = title, text = "Reported to control. Stay where you are: an answer in about %s." % _span(i.wait)}
			return {state = "way_back", title = title, text = "Control: wait until the line behind is clear, then the train goes back behind the signal."}
	return {state = "back", title = title, text = "Control: the line behind is clear. The train goes back behind the signal."}

static func _span(seconds: float) -> String:
	return "%d min" % ceili(seconds / 60.0) if seconds > 60.0 else "%d s" % ceili(maxf(1.0, seconds))
