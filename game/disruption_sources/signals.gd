extends RefCounted
## What disruptions/signal_working.gd (next/gw-signal) says to a driver, as rows for the card
## (game/disruption_facts.gd). Without that file this one says nothing and the base's words stand.
## All there is to say of a signal ahead is said there (that one shows no light nobody sees from afar).
const OWNS := ["signal"]
const FILE := "res://disruptions/signal_working.gd"
var _working

func usable() -> bool:
	if ResourceLoader.exists(FILE): _working = load(FILE)
	return _working != null

func driver(w: RailWorld, id: String) -> Array:
	var card: Dictionary = _working.card(w, id)
	if card.is_empty(): return []
	var Facts := load("res://game/disruption_facts.gd")
	var row := {key = "signal", run = w.disruptions.run_at(card.signal_id), rank = 0, tone = "stop" if card.kmh == 0 else "slow", title = card.title, text = "", now = card.text, next = "",
		kmh = card.kmh, metres = card.metres, state = card.state, answers = []}
	match str(card.state):
		"waiting":
			row.next = "Then slowly, at the speed control names."
			if not w.is_automatic(card.signal_id):
				row.now = "Ask control for leave to pass it."
				row.next = "Control answers by itself at %s at the latest. Then slowly past it." % Facts.hhmm(card.due + 59.0)
			for r: Dictionary in w.disruptions.authority.open(id):
				if r.signal_id == card.signal_id: row.answers.append({id = "ask:%d" % r.number, text = "Ask control"})
		"turn": row.next = "Then slowly past it."
		"road_set": row.next = "Normal speed again when your whole train is clear."
		"caution": row.where_to = "more"; row.rank = 5; row.next = ""
	var why: String = Facts._upper(str(w.disruptions.why_red(card.signal_id)))
	if not why.is_empty() and not str(row.now).begins_with(why.left(13)): row.text = why + "."
	_chaos(w, id, row)
	return [row]

## At a signal that chaos put on his way (disruptions/kinds/chaos_signal.gd) he is told what the maintainer does and the time that is
## kept: when he is let past, or when it works again. Leave that the desk gives sooner waits for the man: the card says so.
static func _chaos(w: RailWorld, id: String, row: Dictionary) -> void:
	var run = w.disruptions.run(row.run)
	if run == null or run.kind().id() != "chaos_signal" or row.state not in ["waiting", "turn"]: return
	var chaos = w.disruptions.chaos
	if chaos == null or chaos.whose(run.number()).service != id or run.data.get("stopped") == null: return
	var Facts := load("res://game/disruption_facts.gd")
	var kind = run.kind()
	var d: Dictionary = run.data
	var there: bool = d.there >= 0.0
	var ready: float = (d.there if there else minf(d.at_signal, (d.stopped if d.stopped >= 0.0 else run.now()) + kind.HURRY)) + kind.THERE # from then on leave is worth something
	row.text = "It has failed. " + ("The maintainer is working on it." if there else "The maintainer is on his way to it.")
	if row.state == "waiting":
		row.now = "Ask control for leave to pass it, or wait."
		row.next = "Control looks how long it will take." if d.stopped < 0.0 else ("It should work again at about %s. Then go by the signal." if d.mends else "Control lets you past at about %s, slowly.") % Facts.hhmm(d.leave_at)
		return
	row.next = "Then slowly past it, at 15 km/h at most."
	if run.now() >= ready: row.now = "You have leave to pass it. Wait until your road is set."; return
	row.state = "turn, he has just come" if there else "turn, he is not there" # (a folded card opens again)
	row.now = ("You have leave. Wait until about %s: the maintainer has just come, and has to stand clear first." if there else "You have leave. Wait until about %s: the maintainer has to be there first.") % Facts.hhmm(ready + 30.0)
