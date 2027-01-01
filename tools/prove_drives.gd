extends SceneTree
## Makes the day's list of short drives (docs/disruptions/drives.md), in three steps:
##   --find                 finds them (a few more than wanted) into <out>/found.json, and to every kind of
##                          disruption there is a few drives with it (persistence/drive_troubles.gd)
##   --prove [--shard=0/2]  drives every one from its own recorded state, by hand as a player
##                          would (tests/journey_drive.gd's driver), with the real brake and the
##                          protection in the cab (docs/disruptions/brakes.md), headless, and writes what
##                          came of it to <out>/proof/<id>.json. Stopped and started again, it
##                          goes on with those that are left.
##   --install              keeps those that did what they promise, writes the day's
##                          drives.json and <out>/drives.md, and says what was dropped and why
##                          --kept: only those of the installed list
## Options: --day=round_the_clock, --out=res://.local/drives, --only=<parts of ids, with commas>
##   <godot> --headless --path . --script res://tools/prove_drives.gd -- --find
const Drives := preload("res://persistence/short_drives.gd")
const Finder := preload("res://persistence/drive_finder.gd")
const Day := preload("res://persistence/drive_day.gd")
const Days := preload("res://persistence/operating_days.gd")
const Record := preload("res://game/journey_record.gd")
const Session := preload("res://game/drive_session.gd")
const Goals := preload("res://game/drive_goals.gd")
const Protection := preload("res://game/cab_protection.gd")
const STEP := .2
const SPARE := 1.35
const PER_KIND := 2 # drives with each kind of trouble that are driven, for the best to be kept
## A drive that has not ended this long after its time is given up.
const GIVE_UP := 1500.0

func _initialize() -> void: call_deferred("run")

func _arg(name: String, fallback: String = "") -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	var given := OS.get_cmdline_user_args()
	var day := Days.definition(_arg("day", "round_the_clock"))
	var out := _arg("out", "res://.local/drives")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.path_join("proof")))
	var ok := true
	if "--find" in given: ok = find(day, out)
	if ok and "--prove" in given: ok = prove(day, out)
	if ok and "--install" in given: ok = install(day, out)
	quit(0 if ok else 1)

func find(day: Dictionary, out: String) -> bool:
	var began := Time.get_ticks_msec()
	var kinds: Dictionary = preload("res://disruptions/registry.gd").kinds()
	var found := Drives.find(day, SPARE, kinds.keys().filter(func(id): return not kinds[id].example()), PER_KIND)
	if not found.ok: printerr(found.reason); return false
	_write(out.path_join("found.json"), Drives.encode(found.drives, Day.stamp(day), false))
	print("DRIVES found %d in %.1f s" % [found.drives.size(), (Time.get_ticks_msec() - began) * .001])
	return true

func _found(day: Dictionary, out: String) -> Array:
	return Drives.decode(FileAccess.get_file_as_string(out.path_join("found.json")), Day.stamp(day)).drives

func _proof(out: String, drive: Dictionary):
	var path := out.path_join("proof").path_join(str(drive.id) + ".json")
	var had = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return had if had is Dictionary and had.get("drive") == _mark(drive) else null

## What a proof is of: the same train, calls, clocks and goals. The wording may change.
static func _mark(drive: Dictionary) -> String:
	var bare := {}
	for key in ["id", "service", "first", "last", "state", "state_clock", "clock", "leaves", "arrives", "goals", "promise"]: bare[key] = drive[key]
	if not drive.disruption.is_empty(): bare.disruption = drive.disruption # (without: the proofs made before there were any still hold)
	return JSON.stringify(bare).sha256_text()

func prove(day: Dictionary, out: String) -> bool:
	var shard := int(_arg("shard", "0/1").get_slice("/", 0)); var shards := maxi(1, int(_arg("shard", "0/1").get_slice("/", 1)))
	var only := _arg("only")
	var drives := _found(day, out)
	if "--kept" in OS.get_cmdline_user_args():
		# (Its ids only: it may be of older rules.)
		var kept: Array = JSON.parse_string(FileAccess.get_file_as_string(Drives.shipped_path(day))).drives.map(func(d): return d.id)
		drives = drives.filter(func(d): return d.id in kept)
	if drives.is_empty(): printerr("No drives found yet: --find first"); return false
	for i in drives.size():
		var drive: Dictionary = drives[i]
		if i % shards != shard or (not only.is_empty() and not Array(only.split(",")).any(func(part): return part in drive.id)) or _proof(out, drive) != null: continue
		var began := Time.get_ticks_msec()
		var proof := drive_it(drive, day)
		proof.drive = _mark(drive)
		proof.wall = (Time.get_ticks_msec() - began) * .001
		_write(out.path_join("proof").path_join(str(drive.id) + ".json"), JSON.stringify(proof, "\t"))
		print("PROOF %s %s: %s (%.0f s)" % ["ok  " if proof.ok else "FAIL", drive.id, proof.text, proof.wall])
	return true

## One drive from its start to its end, by hand.
func drive_it(drive: Dictionary, day: Dictionary) -> Dictionary:
	var prepared := Drives.prepare(drive, day)
	if not prepared.ok: return {ok = false, text = "does not start: " + str(prepared.reason)}
	var w: RailWorld = prepared.world
	var t: Train = w.trains[drive.service]
	var loaded := Time.get_ticks_msec()
	w.dispatcher().predictive.asynchronous = false; w.dispatcher().predictive.offline_workers = 2
	w.cab = Protection.new(); w.cab.level = Protection.STANDARD # as the player finds it
	var driver: RefCounted = preload("res://tests/journey_drive.gd").Hand.new(w, t)
	var record := Record.new(); record.begin(w, t.id)
	var session: Session = Session.begin(drive)
	var events: int = w._event_seq
	var meeting := {}
	var give_up: float = drive.arrives + GIVE_UP
	while not session.look(record, w):
		if w.clock_seconds() > give_up: return {ok = false, text = "never got there: %s at %s" % [t.status, w.clock_text()]}
		driver.drive(STEP)
		w.step(STEP)
		record.observe(w, Record.DRIVEN)
		if drive.promise.get("kind", "") == "crossing" and meeting.get("clock", -1.0) < 0.0: _meeting(w, t, drive, meeting)
	var report := session.report(record, w)
	var last: Dictionary = report.calls[-1]
	var said := PackedStringArray(); var ok := true
	said.append("%s %s, asked by %s" % ["out" if last.kind == "pass" else "there", Goals.hhmm(last.arr), Goals.hhmm(_goal(drive, "arrive").by)])
	if last.arr > _goal(drive, "arrive").by and drive.disruption.is_empty(): ok = false; said.append("LATE")
	for goal: Dictionary in report.drive.goals:
		if not goal.met: ok = false; said.append("NOT MET %s (%s)" % [goal.text, goal.note])
	var promised := _promised(drive, record, meeting)
	if not promised.is_empty(): said.append(promised.text); ok = ok and promised.ok
	if not drive.disruption.is_empty():
		var met := _met(w, record, drive)
		said.append(met.text); ok = ok and met.ok
	for e: Dictionary in w.events:
		if e.seq > events and e.get("train", "") == t.id and e.kind in ["spad", "safety", "protection", "control"]: ok = false; said.append("EVENT " + str(e.text))
	var helped: Dictionary = report.protection
	if helped.service + helped.ignored + helped.emergency > 0: ok = false; said.append("THE PROTECTION BRAKED %s" % helped)
	return {ok = ok, text = "; ".join(said), arrived = last.arr, left = record.data.calls[int(drive.first)].dep, minutes = (last.arr - float(drive.clock)) / 60.0, rank = report.drive.rank,
		own_loss = report.drive.own_loss, railway = report.lost.railway, happened = promised.get("text", ""), headline = report.assessment.headline}

## Whether the trouble was one for a short drive: the train met it (it cost time, or was the train's own), it
## did not cost too much, and what it cost was not laid at the driver's door.
static func _met(w: RailWorld, record: Record, drive: Dictionary) -> Dictionary:
	var row: Dictionary = {}
	for one: Dictionary in w.disruptions.over + w.disruptions.runs.map(func(r): return r.state): row = one
	var lost: float = record.data.lost.railway
	var own: bool = row.place.get("train", "") == drive.service
	var began: float = row.get("began", -1.0)
	var text := "%s %s from %s; it cost %d s, the driver's own loss %d s" % [drive.disruption.title, row.place.get("where", "on the train itself" if own else ""), Goals.hhmm(began) if began >= 0.0 else "never", roundi(lost), roundi(record.data.lost.driver - record.data.won.driver)]
	# Met: its driver was told of it, and it cost him something.
	var told: bool = w.disruptions.feed.rows.any(func(r): return "driver" in r.to and r.train == drive.service)
	if began < 0.0 or not own and lost < (20.0 if told else 45.0): return {ok = false, text = text + " NOT MET"}
	if lost > Drives.Troubles.MOST_COST: return {ok = false, text = text + " TOO MUCH FOR A SHORT DRIVE"}
	return {ok = true, text = text}

static func _goal(drive: Dictionary, kind: String) -> Dictionary:
	for goal: Dictionary in drive.goals:
		if goal.kind == kind: return goal
	return {}

## The other train of a crossing passes this one: noted with the clock and where it stood.
static func _meeting(w: RailWorld, t: Train, drive: Dictionary, meeting: Dictionary) -> void:
	var other: Train = w.trains.get(drive.promise.other)
	if other == null or other.lifecycle != "active" or other.path.is_empty(): return
	var own := Record._extent(w, t); var theirs := Record._extent(w, other)
	if own.is_empty() or theirs.is_empty() or own.slot != theirs.slot or own.way == theirs.way: return
	# Both along this train's way, which the other runs down: they meet when the fronts are level.
	var ahead: bool = -theirs.front > own.front
	if not ahead and meeting.get("ahead", false):
		meeting.clock = w.clock_seconds(); meeting.standing = t.timetable != null and t.timetable.at_stop and t.timetable.index == int(drive.promise.at)
	meeting.ahead = ahead

## Whether the other train did what the drive says of it.
static func _promised(drive: Dictionary, record: Record, meeting: Dictionary) -> Dictionary:
	var promise: Dictionary = drive.promise
	if promise.is_empty(): return {}
	var at := int(promise.get("at", -1))
	if promise.kind == "crossing":
		if meeting.get("clock", -1.0) < 0.0: return {ok = false, text = "NO CROSSING with " + promise.other}
		var early: float = meeting.clock - record.data.calls[at].arr
		return {ok = meeting.standing and early > 0.0, text = "%s crossed at %s%s, %d s after this train stood" % [promise.other, Goals.hhmm(meeting.clock), "" if meeting.standing else " NOT AT THE STATION", early]}
	for p: Dictionary in record.data.passes:
		if p.other != promise.other: continue
		if promise.by_you: return {ok = p.kind == "overtook", text = "passed %s at %s, %s" % [p.other, Goals.hhmm(p.clock), p.place]}
		var call: Dictionary = record.data.calls[at]
		var standing: bool = p.clock > call.arr and (call.dep < 0.0 or p.clock <= call.dep + 5.0)
		return {ok = p.kind == "overtaken" and standing, text = "%s went by at %s, %d s after this train stood%s" % [p.other, Goals.hhmm(p.clock), p.clock - call.arr, "" if standing else " NOT IN THE LOOP"]}
	return {ok = false, text = "NO OVERTAKE by " + ("this train of " if promise.by_you else "") + promise.other}

# --- The list ---------------------------------------------------------------------------------------------

func install(day: Dictionary, out: String) -> bool:
	var drives := _found(day, out)
	var kept := []; var dropped := []; var left := {}; var undriven := []; var spare := []
	for kind: String in Finder.KINDS: left[kind] = int(Finder.KINDS[kind][1])
	left[Drives.Troubles.KIND] = Drives.Troubles.MOST
	var troubles := {} # kind of disruption -> drives kept: no more of one than its share
	for drive: Dictionary in drives:
		if not drive.disruption.is_empty(): troubles[drive.disruption.kind] = 0
	# The best of each kind first; the spare ones stand in for any that failed.
	var ranked := drives.duplicate(); ranked.sort_custom(func(a, b): return a.pick < b.pick)
	# Of those with a trouble one of each kind of disruption, then second ones until the list is full.
	var seconds := []
	var firsts := {}
	for drive: Dictionary in ranked:
		var proof = _proof(out, drive)
		if drive.disruption.is_empty() or proof == null or not proof.ok: continue
		if firsts.has(drive.disruption.kind): seconds.append(drive)
		firsts[drive.disruption.kind] = true
	ranked = ranked.filter(func(d): return d not in seconds) + seconds
	for drive: Dictionary in ranked:
		var proof = _proof(out, drive)
		if proof == null: undriven.append(drive.id); continue
		if not proof.ok: dropped.append([drive, proof]); continue
		if left[drive.kind] <= 0: spare.append([drive, proof]); continue
		if not drive.disruption.is_empty():
			if troubles[drive.disruption.kind] >= PER_KIND: continue
			troubles[drive.disruption.kind] += 1
		left[drive.kind] -= 1
		kept.append([drive, proof])
	every_rake(kept, spare)
	for entry: Array in kept: entry[0].proof = {arrived = entry[1].arrived, minutes = snappedf(entry[1].minutes, .1), happened = entry[1].happened}
	# Those nobody has driven are left out; the list is only made without them when it is full all the same.
	if not undriven.is_empty(): print("NOT DRIVEN %s" % ", ".join(undriven))
	for kind: String in Finder.KINDS:
		if left[kind] > 0 and undriven.any(func(id): return id.ends_with("-" + kind)): printerr("Not enough of the kind %s: drive the rest first" % kind); return false
	kept.sort_custom(func(a, b): return drives.find(a[0]) < drives.find(b[0]))
	_write(Drives.shipped_path(day), Drives.encode(kept.map(func(k): return k[0]), Day.stamp(day), true))
	var lines := PackedStringArray(["| Drive | Train and stock | From, to | Starts, length | What is asked | Driven to prove it |", "| --- | --- | --- | --- | --- | --- |"])
	var last := ""
	for entry: Array in kept:
		var d: Dictionary = entry[0]
		if d.kind != last: last = d.kind; lines.append("| **%s** | | | | | |" % Finder.kind_name(d.kind))
		lines.append("| %s | %s, %s | %s to %s | %s, %d min, %.0f km, %s | %s | %s |" % [d.title, d.service, load("res://game/launch.gd").STOCK.get(d.stock, d.stock), d.from, d.to, Goals.hhmm(d.clock), int(d.minutes), d.km, "1 stop" if int(d.stops) == 1 else "%d stops" % int(d.stops), d.words, entry[1].text])
	_write(out.path_join("drives.md"), "\n".join(lines) + "\n")
	for entry: Array in dropped: print("DROPPED %s: %s" % [entry[0].id, entry[1].text])
	print("DRIVES %d kept, %d dropped, %d spare; %s" % [kept.size(), dropped.size(), drives.size() - kept.size() - dropped.size(), Drives.shipped_path(day)])
	return true

## A rake that only a spare drive has comes into the list, in the place of the last drive of the same kind whose rake
## the list has twice. (Entries: [drive, proof]. Drives with a disruption stay: they are chosen by its kind.)
static func every_rake(kept: Array, spare: Array) -> void:
	for entry: Array in spare:
		var drive: Dictionary = entry[0]
		if not drive.disruption.is_empty() or kept.any(func(k): return k[0].stock == drive.stock): continue
		var out := -1
		for i in kept.size():
			var d: Dictionary = kept[i][0]
			if d.kind != drive.kind or not d.disruption.is_empty() or kept.filter(func(k): return k[0].stock == d.stock).size() < 2: continue
			if out < 0 or d.pick > kept[out][0].pick: out = i
		if out >= 0: kept[out] = entry

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text); file.close()
