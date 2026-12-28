extends RefCounted
## The timetable builder's catalogue (docs/tt-builder.md, "The catalogue"): built
## from the shipped railway, cached under a key of the railway's sources.
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const CACHE := "user://tt_builder_tests"

static var _cat

static func cat():
	if _cat == null:_cat = Catalogue.load(CACHE)
	return _cat

func test_catalogue_lists_the_shipped_railway():
	var c = cat()
	if not c.ok:return "Catalogue failed: " + c.error
	if c.stations().size() < 130:return "Only %d stations" % c.stations().size()
	for code in ["CLT", "SRR", "TCR", "ERS", "KTYM", "TVC", "NCJ", "CBE", "NIL", "GUV"]:
		if c.station(code).is_empty():return "No station " + code
	var ers: Dictionary = c.station("ERS")
	if ers.name != "Ernakulam Junction" or ers.kind != "station" or not ers.passenger:return "ERS is %s" % ers
	for line in ["north", "coast", "kottayam"]:
		if line not in ers.lines:return "ERS is not on the %s line: %s" % [line, ers.lines]
	if c.station("SRRA").kind != "cabin" or c.station("SRRA").passenger:return "Shoranur A cabin is not a cabin"
	if c.station("MUC").kind != "halt":return "Mullurkara is not a halt"
	if c.station("ERN").kind != "station":return "Ernakulam Town, with its loops, is not a station"
	if c.lines().size() != 6:return "Lines: %s" % [c.lines()]
	return true

func test_platforms_carry_the_railway_ids_and_the_board_numbers():
	var c = cat()
	var ers: Dictionary = c.station("ERS")
	var ids: Array = ers.platforms.map(func(p): return p.id)
	if ids.slice(0, 3) != ["ERS_P1", "ERS_P2", "ERS_P3"]:return "ERS roads: %s" % [ids]
	var p4: Dictionary = c.platform("ERS", "ERS_P4")
	if p4.label != "Platform 3" or p4.numbers != [3] or not p4.platform:return "ERS_P4 is %s" % p4
	var p3: Dictionary = c.platform("ERS", "ERS_P3")
	if p3.platform or p3.length_m != 0.0 or not p3.label.begins_with("Road 3"):return "ERS_P3 has no platform but reads %s" % p3
	var srr: Dictionary = c.platform("SRR", "SRR_P8")
	if srr.label != "Platform 1/2":return "SRR_P8 is %s" % srr.label
	# A train of 630 m fits the long platforms; every platform length is a whole train's room.
	if c.platform("TCR", "TCR_P1").length_m < 600:return "Thrissur platform 1 holds %s m" % c.platform("TCR", "TCR_P1").length_m
	if c.platform("MUC", "MUC_P1").dirs != [1]:return "Mullurkara road 1 runs %s" % [c.platform("MUC", "MUC_P1").dirs]
	return true

func test_find_matches_codes_names_and_words():
	var c = cat()
	if c.find("TCR").front() != "TCR":return "TCR: %s" % [c.find("TCR")]
	if c.find("ers").front() != "ERS":return "ers: %s" % [c.find("ers")]
	var ernak: Array = c.find("ernak")
	if not ("ERS" in ernak and "ERN" in ernak) or ernak.back() != "ERSD":return "ernak: %s (the cabin last)" % [ernak]
	if c.find("ern town") != ["ERN"]:return "ern town: %s" % [c.find("ern town")]
	if "TCR" not in c.find("thris"):return "thris: %s" % [c.find("thris")]
	if not c.find("").is_empty() or not c.find("  ").is_empty():return "Empty search found stations"
	if not c.find("zzzz").is_empty():return "zzzz found stations"
	return true

func test_path_runs_without_turning_round_and_through_vias():
	var c = cat()
	var p: Dictionary = c.path("ERS", "TCR")
	if not p.ok or p.stations.front() != "ERS" or p.stations.back() != "TCR" or "AWY" not in p.stations:return "ERS-TCR: %s" % p
	if absf(p.length_m - 73900) > 1500:return "ERS-TCR is %.0f m" % p.length_m
	if p.dirs.any(func(d): return d != p.dirs[0]) or not p.reverses.is_empty():return "ERS-TCR changes direction: %s" % [p.dirs]
	var back: Dictionary = c.path("TCR", "ERS")
	var reversed: Array = back.stations.duplicate()
	reversed.reverse()
	if reversed != p.stations:return "TCR-ERS is not ERS-TCR backwards"
	var coast: Dictionary = c.path("ERS", "TVC")
	var inland: Dictionary = c.path("ERS", "TVC", ["KTYM"])
	if "ALLP" not in coast.stations or "KTYM" in coast.stations:return "ERS-TVC does not take the coast"
	if "KTYM" not in inland.stations or "ALLP" in inland.stations:return "ERS-TVC via Kottayam: %s" % [inland.stations]
	if inland.length_m <= coast.length_m:return "Via Kottayam is not longer"
	if c.path("ERS", "NOPE").ok or c.path("SRR", "PGT", ["NIL"]).ok:return "Impossible paths found"
	# By Thrissur the train goes all the way round: Nagercoil, Madurai, Dindigul, Pollachi.
	var round: Dictionary = c.path("SRR", "PGT", ["TCR"])
	if not round.ok or not round.reverses.is_empty() or "DG" not in round.stations or "POY" not in round.stations:return "SRR-PGT via TCR: %s" % round
	var turning: Dictionary = c.path("SRR", "PGT", ["TCR!"])
	if not turning.ok or turning.reverses != ["TCR"]:return "SRR-PGT turning round at TCR: %s" % turning
	if c.path("ERS", "TCR", [], 1).ok:return "ERS-TCR leaving southwards found a way without turning round"
	if not c.path("TCR", "GUV").ok or "PNQ" not in c.path("TCR", "GUV").stations:return "TCR-GUV: %s" % c.path("TCR", "GUV")
	# The Guruvayur branch faces Thrissur: from Shoranur a train turns round there.
	if c.path("SRR", "GUV").ok or c.path("SRR", "GUV", ["TCR!"]).reverses != ["TCR"]:return "SRR-GUV: %s" % c.path("SRR", "GUV", ["TCR!"])
	return true

func test_stock_is_the_game_fleet_with_rakes_and_classes():
	var c = cat()
	var ids: Array = c.stocks().map(func(s): return s.id)
	if ids != Array(preload("res://sim/stock/ported_stock.gd").CHOICES):return "Stock: %s" % [ids]
	var icf: Dictionary = c.stock("icf")
	if icf.rakes.map(func(r): return r.id) != ["express", "passenger"] or icf.kind != "mail":return "ICF: %s" % icf
	if c.stock("memu3").kind != "memu" or c.stock("memu3")["class"] != "local":return "MEMU: %s" % c.stock("memu3")
	if "Vande Bharat" in c.stock("memu3").rakes[0].label or not "Vande Bharat" in c.stock("vb8").rakes[0].label:return "Rake labels: %s / %s" % [c.stock("memu3").rakes[0].label, c.stock("vb8").rakes[0].label]
	if not c.stock("icf").rakes[0].label.begins_with("22-coach express, "):return "ICF rake: " + c.stock("icf").rakes[0].label
	if c.stock("vb16").kind != "vande_bharat" or c.stock("vb16").length_m < 380:return "VB16: %s" % c.stock("vb16")
	if c.classes().map(func(k): return k.priority) != [30, 55, 75, 95]:return "Classes: %s" % [c.classes()]
	return true

func test_warm_load_reads_the_cache_and_a_changed_key_rebuilds():
	var first = cat()
	var warm = Catalogue.load(CACHE)
	if not warm.ok or warm.info.built:return "Warm load built the railway: %s" % warm.info
	if warm.stations().size() != first.stations().size():return "Warm load differs"
	# A cache whose key is not the sources' is built again (and rewritten).
	var stale := "user://tt_builder_tests/stale"
	DirAccess.make_dir_recursive_absolute(stale)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CACHE.path_join(Catalogue.CACHE_FILE)))
	data.key = "not the sources"
	FileAccess.open(stale.path_join(Catalogue.CACHE_FILE), FileAccess.WRITE).store_string(JSON.stringify(data))
	var rebuilt = Catalogue.load(stale)
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(stale.path_join(Catalogue.CACHE_FILE)))
	if not rebuilt.ok or not rebuilt.info.built or written.key != Catalogue.source_key():return "Stale cache kept: %s" % rebuilt.info
	return true

func test_building_puts_the_railway_switches_back():
	var Kerala = load("res://sim/layouts/kerala_coast.gd")
	# The test runner starts every test on today's (R101) railway.
	var before: Array = ["palakkad_line", "nilambur_line", "guruvayur_line", "shoranur_chord", "ernakulam_chord", "kayamkulam_junction", "mapped_loops"].map(func(n): return Kerala.get(n))
	var w = preload("res://tools/tt_builder/core/catalogue_build.gd").shipped_world()
	var after: Array = ["palakkad_line", "nilambur_line", "guruvayur_line", "shoranur_chord", "ernakulam_chord", "kayamkulam_junction", "mapped_loops"].map(func(n): return Kerala.get(n))
	if before != after:return "Switches changed: %s -> %s" % [before, after]
	if not w.stations.any(func(st): return st.code == "CBE"):return "The shipped railway was not built"
	return true
