extends RefCounted
## A short drive under way (docs/disruptions/drives.md): watches the journey's record
## (game/journey_record.gd) until the drive's last call and turns that part of it into a report
## with the goal's result. Owned by the journey book; it only reads.
const Drives := preload("res://persistence/short_drives.gd")
const Goals := preload("res://game/drive_goals.gd")
const Rules := preload("res://game/journey_assessment.gd")
## The drive ends this long after the train has come to a stand at its last call.
const SETTLE := 4.0

var drive := {}
var marks := {}                      # call -> the player's own loss when it was reached
var ended := false

static func begin(the_drive) -> RefCounted:
	if not Drives.valid(the_drive): return null
	var session = load("res://game/drive_session.gd").new()
	session.drive = the_drive.duplicate(true)
	return session

func to_save() -> Dictionary:
	return {drive = drive.duplicate(true), marks = marks.duplicate(), ended = ended}

static func from_save(saved) -> RefCounted:
	if not saved is Dictionary: return null
	var session = begin(saved.get("drive"))
	if session == null: return null
	if saved.get("marks") is Dictionary: session.marks = saved.marks.duplicate()
	session.ended = saved.get("ended", false) == true
	return session

## Looks at the record; true when the drive has reached its end.
func look(record, w: RailWorld) -> bool:
	if ended or record.data.service != drive.service: return false
	var data: Dictionary = record.data
	var last := int(drive.last)
	if last >= data.calls.size(): return false
	for i in range(int(drive.first) + 1, last + 1):
		if data.calls[i].arr >= 0.0 and not marks.has(str(i)): marks[str(i)] = Rules.own_loss(data)
	var call: Dictionary = data.calls[last]
	if call.result == "missed" or data.index > last: return true
	if call.arr < 0.0: return false
	if call.kind == "pass": return true
	var t: Train = w.trains.get(drive.service)
	return t != null and t.speed < .01 and w.clock_seconds() - call.arr >= SETTLE

## The drive's report: the journey's, cut to the drive's own calls, with the result in `drive`.
func report(record, w: RailWorld) -> Dictionary:
	var whole: Dictionary = record.report(w, "drive")
	var part := whole.duplicate(true)
	part.calls = part.calls.slice(int(drive.first), int(drive.last) + 1)
	part.start_call = 0
	part.start_note = ""
	part.passengers = {} # counted since the train began, not since the drive did
	if drive.get("edge", false): part.end.kind = "boundary"
	elif int(drive.last) == whole.calls.size() - 1: part.end.kind = "terminus"
	part.assessment = Rules.assess(part)
	part.drive = Goals.judge(drive, Drives.key(drive), whole, part, marks, _where(w))
	return part

## Where the drive's trouble was, as its place says it.
func _where(w: RailWorld) -> String:
	if drive.disruption.is_empty() or w.disruptions == null: return ""
	for row: Dictionary in w.disruptions.over + w.disruptions.runs.map(func(r): return r.state):
		if row.kind == drive.disruption.kind: return str(row.place.get("where", ""))
	return ""

# --- During the drive (game/drive_card.gd) --------------------------------------------------------

## The next time asked for: {text, left} with the seconds to it, or {} once all are behind.
func next_goal(record, now: float) -> Dictionary:
	for goal: Dictionary in drive.goals:
		if goal.kind not in ["clear", "arrive"]: continue
		if record != null and record.data.calls[int(goal.call)].arr >= 0.0: continue
		return {text = Goals.words(goal, drive), left = float(goal.by) - now}
	return {}
