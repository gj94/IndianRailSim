extends SceneTree
## Every kind of chaos as the player is told of it (docs/chaos-screens.md): one put ahead of a service of the shipped day,
## driven by hand through it; what his card says at each turn, the desk, passengers, platform, the mark on the line
## ahead, and the journey report's words. Headless, nothing is written:
##   <godot> --headless --path . --script res://tools/chaos_words.gd -- [--service=V016,V001] [--only=flood] [--metres=2500] [--quiet-horn] [--mends=yes|no] [--asks]
## --asks: he is his own desk and gives himself leave as soon as it is on offer.
const Dev := preload("res://game/dev_launch.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Account := preload("res://game/disruption_account.gd")
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Drive := preload("res://tests/journey_drive.gd")
var failures := 0

func _initialize() -> void:
	for kind: String in Dev.CHAOS_KINDS:
		if _arg("only", kind) != kind: continue
		var said := ""
		for service: String in _arg("service", "V016,V001,V011,L002,K1,V009").split(","): # the first with a place for it
			said = one(service, kind)
			if said.is_empty(): break
		if not said.is_empty(): fail("%s: %s" % [kind, said])
	print("Chaos words: %d failures" % failures)
	quit(1 if failures > 0 else 0)

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func fail(text: String) -> void: failures += 1; print("FAIL ", text)

## "" or why it cannot be there.
func one(service: String, kind: String) -> String:
	var made := Dev.prepare(Dev.parse(["--dev-service=" + service, "--dev-drive"]).request)
	if not made.ok: return made.reason
	var w: RailWorld = made.world
	var t: Train = w.trains[service]
	var began := Chaos.begin(w, "steady", service, true)
	var put := Chaos.put(w, service, kind + "@" + _arg("metres", "2500")) if began.ok else began
	print("\n=== ", kind, " ", service, " ", w.clock_text(), "  ", put)
	if not put.ok: return put.reason
	var number: int = put.number
	var record := Record.new()
	record.begin(w, service)
	var hand := Drive.Hand.new(w, t)
	var told := {}
	var others := {}
	var seq := 0
	var whistled := "--quiet-horn" in OS.get_cmdline_user_args()
	var until := w.clock_seconds() + 6000.0
	var i := 0
	var speed_for := -1.0
	var room := 0.0
	while w.clock_seconds() < until:
		i += 1
		hand.drive(.1)
		# He slows down for what he is only told (cattle): nothing else does it for him.
		if speed_for >= 0.0 and t.speed > sqrt(speed_for * speed_for + 2.0 * .4 * maxf(0.0, room)): t.controller = -1.0
		w.step(.1)
		room -= t.speed * .1
		record.observe(w, "driven")
		if i % 20 != 0: continue
		var run = w.disruptions.run(number)
		if run != null and run.data.has("mends") and run.data.stopped < 0.0 and not _arg("mends", "").is_empty(): run.data.mends = _arg("mends", "") == "yes" # either end of it
		for said: Dictionary in Facts.aboard(w, service, seq):
			seq = maxi(seq, said.seq); print("  ABOARD   ", w.clock_text(), "  ", said.text)
		if run == null and Facts.driver(w, service).is_empty(): break
		speed_for = -1.0
		for row: Dictionary in Facts.driver(w, service):
			if kind == "cattle" and row.kmh >= 0: speed_for = row.kmh / 3.6; room = maxf(0.0, row.metres) - 60.0
			var key := "%s %s %s" % [row.key, row.state, row.title]
			if told.has(key): continue
			told[key] = true
			print("  CARD     ", w.clock_text(), " %d km/h  " % roundi(t.speed * 3.6), " | ".join([row.title, row.text, "%d km/h" % row.kmh, "%s %s" % [Facts.far(row.metres), row.where_to] if row.metres >= 0.0 else "", "NOW " + row.now, "NEXT " + row.next, "%s" % [row.answers.map(func(a): return a.text)]]))
			if "chaos" in str(row).to_lower().replace("chaos_", ""): fail("the cab says chaos")
			if str(row.title).is_empty() or str(row.now).is_empty(): fail("a row without words")
			if "--asks" in OS.get_cmdline_user_args() and not row.answers.is_empty(): print("  ASKS     ", w.clock_text(), "  ", Facts.answer(w, row.answers[0].id))
			if not whistled and kind == "cattle" and row.metres < 1500.0:
				whistled = true
				print("  HORN     ", w.clock_text()); preload("res://disruptions/lineside.gd").whistled(w, service); Account.whistled(record, w, t)
		if i % 300 == 0 and run != null: # what other drivers are told of it
			for other: Train in w.active_trains():
				if other.id == service: continue
				for row: Dictionary in Facts.driver(w, other.id).filter(func(r): return r.run == number):
					var key := "other %s %s" % [other.id, row.state]
					if not others.has(key): others[key] = true; print("  OTHERS   ", w.clock_text(), "  ", other.id, " on ", other.path[0].edge, ": ", row.title, " | ", row.now)
		for row: Dictionary in Facts.desk(w):
			var key := "%s %s" % [row.stage, row.text]
			if others.has(key) or row.run != number: continue
			others[key] = true
			print("  DESK     ", w.clock_text(), "  ", " | ".join([row.title, row.where, row.stage, "until " + Facts.hhmm(row.until), row.text, "holds %s" % [row.holds]]))
		for line: String in Facts.platform(w, [service], str(put.place.get("station", ""))):
			var key := line.left(40)
			if not others.has(key): others[key] = true; print("  PLATFORM ", w.clock_text(), "  ", line)
	for k in 300: hand.drive(.1); w.step(.1); record.observe(w, "driven")
	var report: Dictionary = record.report(w, "left")
	report.assessment = Rules.assess(report)
	print("  REPORT   ", Account.chaos_words(report.get("chaos", {})))
	for row: Dictionary in report.get("troubles", []): print("           ", Account.words(row), "  ", row.get("handled", {}))
	print("           lost ", report.lost, "  ", report.assessment.areas.map(func(a): return a.title + ": " + a.grade + ", " + a.line))
	if report.lost.driver > 60.0: fail("charged to the driver: %s" % report.lost)
	return ""
