extends RefCounted
## The timetable builder's document (docs/tt-builder.md, "The file format"): times,
## load and save, structural validation.
const Document := preload("res://tools/tt_builder/core/document.gd")
const SAMPLE := "res://tools/tt_builder/samples/ernakulam-thrissur.ttb.json"

static func cat():
	return preload("res://tests/test_ttb_core_catalogue.gd").cat()

func test_time_text_and_parse_time_round_trip():
	var cases := {"06:30": 23400, "00:00": 0, "23:59:59": 86399, "06:30:15": 23415, "00:30+1": 88200, "12:00+2": 216000}
	for text: String in cases:
		if Document.parse_time(text) != cases[text]:return "%s read as %d" % [text, Document.parse_time(text)]
		if Document.time_text(cases[text]) != text:return "%d written as %s" % [cases[text], Document.time_text(cases[text])]
	var also := {"6:30": 23400, "06.30": 23400, "0630": 23400, "630": 23400, " 06:30 ": 23400, "24:30": 88200, "00:30+": 88200}
	for text: String in also:
		if Document.parse_time(text) != also[text]:return "%s read as %d" % [text, Document.parse_time(text)]
	for bad in ["", "6", "6:3", "25:61", "48:00", "ab:cd", "06:30:5", "-1:00", "06:30+x", "06:60"]:
		if Document.parse_time(bad) != -1:return "%s read as %d" % [bad, Document.parse_time(bad)]
	if Document.time_text(-1) != "":return "No time is not blank"
	return true

func test_save_and_load_keep_the_document():
	var doc := Document.new_document("Round trip")
	var s := Document.new_service("S1", "A to B", "memu3")
	s.calls = [Document.new_call("ERS", -1, 21600, "ERS_P1"), Document.new_call("ERN", 21900, 21960), Document.new_call("AWY", 22500, -1, "", false)]
	s.extra = {kept = true}
	doc.services.append(s)
	var path := "user://tt_builder_tests/round-trip" + Document.EXTENSION
	var saved := Document.save_file(doc, path)
	if not saved.ok:return saved.error
	var loaded := Document.load_file(path)
	if not loaded.ok:return loaded.error
	var back: Dictionary = loaded.doc
	if back.services[0].calls[1].arr != 21900 or typeof(back.services[0].calls[1].arr) != TYPE_INT:return "Times are not whole numbers: %s" % back.services[0].calls[1]
	if back.services[0].calls[0].platform != "ERS_P1" or back.services[0].calls[2]["pass"] != false:return "Calls changed: %s" % [back.services[0].calls]
	if not back.services[0].get("extra", {}).get("kept", false):return "Unknown keys were dropped"
	if FileAccess.get_file_as_string(path).find("\"format\"") > FileAccess.get_file_as_string(path).find("\"services\""):return "Keys are not in the document's order"
	if Document.load_file("user://tt_builder_tests/missing.ttb.json").ok:return "A missing file loaded"
	if Document.from_data({format = "ttb/2"}).ok or Document.from_data([]).ok:return "A foreign file loaded"
	# Times may be written as text in a hand-made file.
	var text := Document.from_data({format = "ttb/1", services = [{id = "X", calls = [{station = "ERS", dep = "06:00"}]}]})
	if not text.ok or text.doc.services[0].calls[0].dep != 21600 or text.doc.services[0].calls[0].arr != -1:return "Text times: %s" % text
	return true

func test_the_sample_is_clean():
	var loaded := Document.load_file(SAMPLE)
	if not loaded.ok:return loaded.error
	if loaded.doc.services.size() < 6:return "The sample has %d services" % loaded.doc.services.size()
	var findings := Document.validate(loaded.doc, cat())
	if not findings.is_empty():return "Sample findings: %s" % [findings]
	return true

func _kinds(doc: Dictionary) -> Array:
	return Document.validate(doc, cat()).map(func(f): return f.kind)

func _doc(calls: Array, id := "S1", stock := "memu3") -> Dictionary:
	var doc := Document.new_document("Checks")
	var s := Document.new_service(id, "A service", stock)
	s.calls = calls
	doc.services.append(s)
	return doc

func test_validate_reports_each_structural_fault():
	var good := [Document.new_call("ERS", -1, 21600), Document.new_call("AWY", 22500, 22560), Document.new_call("TCR", 24000, -1)]
	if not Document.errors(Document.validate(_doc(good), cat())).is_empty():return "A good service has errors: %s" % [Document.validate(_doc(good), cat())]
	# (Whatever is a halt on this map: Ernakulam Town was, until its loops were laid.)
	var halts: Array = cat().stations().filter(func(st): return st.get("halt", false) and st.code not in ["ERS", "TCR"])
	if halts.is_empty():return "No halt on this map"
	var cases := [
		["unknown_station", [Document.new_call("XXX", -1, 21600), Document.new_call("TCR", 24000, -1)]],
		["unknown_platform", [Document.new_call("ERS", -1, 21600, "TCR_P1"), Document.new_call("TCR", 24000, -1)]],
		["missing_time", [Document.new_call("ERS", -1, -1), Document.new_call("TCR", 24000, -1)]],
		["missing_time", [Document.new_call("ERS", -1, 21600), Document.new_call("AWY", 22500, -1), Document.new_call("TCR", 24000, -1)]],
		["time_order", [Document.new_call("ERS", -1, 21600), Document.new_call("TCR", 21000, -1)]],
		["time_order", [Document.new_call("ERS", -1, 21600), Document.new_call("AWY", 22600, 22500), Document.new_call("TCR", 24000, -1)]],
		["too_few_calls", [Document.new_call("ERS", -1, 21600)]],
		["same_station", [Document.new_call("ERS", -1, 21600), Document.new_call("ERS", 22000, -1)]],
		["pass_at_end", [Document.new_call("ERS", -1, 21600), Document.new_call("TCR", 24000, -1, "", true)]],
		["start_at_halt", [Document.new_call(halts[0].code, -1, 21600), Document.new_call("TCR", 24000, -1)]],
		["no_passengers", [Document.new_call("ERS", -1, 21600), Document.new_call("SRRB", 23000, 23060), Document.new_call("SRR", 24000, -1)]],
		["no_platform", [Document.new_call("ERS", -1, 21600, "ERS_P3"), Document.new_call("TCR", 24000, -1)]],
		["time_range", [Document.new_call("ERS", -1, 90000), Document.new_call("TCR", 94000, -1)]],
		["bad_time", [{"station": "ERS", "platform": "", "arr": -1, "dep": 21600.5, "pass": false}, Document.new_call("TCR", 24000, -1)]],
	]
	for row: Array in cases:
		var kinds := _kinds(_doc(row[1]))
		if row[0] not in kinds:return "%s not reported for %s: %s" % [row[0], row[1], kinds]
	if "unknown_stock" not in _kinds(_doc(good, "S1", "steam")):return "Unknown stock not reported"
	if "bad_id" not in _kinds(_doc(good, "1st")):return "A bad id not reported"
	var twice := _doc(good)
	twice.services.append(twice.services[0].duplicate(true))
	if "duplicate_id" not in _kinds(twice):return "A duplicate id not reported"
	var passing := [Document.new_call("ERS", -1, 21600), Document.new_call("AWY", -1, 22500, "", true), Document.new_call("TCR", 24000, -1)]
	if not Document.errors(Document.validate(_doc(passing), cat())).is_empty():return "A pass with one time is an error"
	var after_midnight := [Document.new_call("ERS", -1, 85800), Document.new_call("TCR", 88800, -1)]
	if not Document.errors(Document.validate(_doc(after_midnight), cat())).is_empty():return "A run past midnight is an error"
	return true

func test_findings_name_the_service_and_call():
	var doc := _doc([Document.new_call("ERS", -1, 21600), Document.new_call("XXX", 22000, 22100), Document.new_call("TCR", 24000, -1)], "S7")
	var findings := Document.validate(doc, cat()).filter(func(f): return f.kind == "unknown_station")
	if findings.size() != 1:return "Findings: %s" % [findings]
	var f: Dictionary = findings[0]
	if f.service != "S7" or f.service_index != 0 or f.call_index != 1 or f.severity != "error" or f.message.is_empty():return "Finding: %s" % f
	return true
