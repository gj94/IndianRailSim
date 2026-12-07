extends SceneTree
## Re-derives the service browser's facts (calls, distance, average speed, departure
## advice: persistence/service_briefing.gd) of a made day's services from their saved
## start states, exactly as tools/prepare_timetable_variant.gd writes them at the origin.
##   <godot> --headless --path . --script res://tools/refill_service_rows.gd -- --folder=res://.local/overtakes/rtc [--check]
## Prints one "ROW <id> <json>" line for every service whose row has no calls. With
## --check it also recomputes every row that has them and counts the ones that differ
## (0 proves the saved state gives what the maker wrote).
## Written on 5 December 2026: the new day's twelve reversing services were made
## before the briefing measured the leg out of a reversal, and had no facts.
const Starts := preload("res://persistence/service_starts.gd")
const Briefing := preload("res://persistence/service_briefing.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _initialize() -> void:
	var folder := "res://.local/overtakes/rtc"
	var check := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--folder="): folder = arg.trim_prefix("--folder=")
		if arg == "--check": check = true
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/starts/catalogue.json"))
	var filled := 0; var checked := 0; var differ := 0
	for row: Dictionary in catalogue.services:
		var missing: bool = not row.has("calls")
		if not missing and not check: continue
		var loaded := Starts.load_start(row, folder + "/starts")
		if not loaded.ok:
			printerr("%s: %s" % [row.id, loaded.get("reason", loaded.get("error", "could not load"))]); quit(1); return
		var facts: Dictionary = Briefing.describe(loaded.world, loaded.world.trains[row.id])
		if facts.is_empty():
			printerr("%s: no facts (a call cannot be reached from the one before)" % row.id); quit(1); return
		var text := JSON.stringify(facts)
		if missing:
			print("ROW %s %s" % [row.id, text]); filled += 1
		else:
			checked += 1
			var stored := {}
			for key: String in facts: stored[key] = row.get(key)
			if JSON.stringify(JSON.parse_string(text)) != JSON.stringify(stored):
				differ += 1; print("DIFFERS %s" % row.id)
	print("REFILL filled=%d checked=%d differ=%d" % [filled, checked, differ])
	quit(0 if differ == 0 else 1)
