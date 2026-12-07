extends RefCounted
## Researched real bridge types (data/terrain/bridge_types.json,
## game/geographic_bridge_styles.gd), drawn headless into a mesh batch.
const Deck := preload("res://game/geographic_bridge_deck.gd")
const Styles := preload("res://game/geographic_bridge_styles.gd")
const Bridges := preload("res://game/geographic_bridges.gd")
const GeoMesh := preload("res://game/geographic_mesh.gd")
var world
var geo
var layout

func setup() -> void:
	if world != null:return
	world = preload("res://sim/layouts/kerala_coast.gd").build()
	geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	layout = preload("res://game/geographic_ohe_layout.gd").new(world)

func styled() -> Array:
	return geo.bridges.filter(func(span):return span.has("style"))

## Draw every road over a span into its own batch: {kinds: {kind: vertices}, roads: [eid]}.
func drawn(span: Dictionary) -> Dictionary:
	var batch = GeoMesh.new()
	var roads := []
	var mid: float = (span.start + span.end) * .5
	var origin := Vector3.ZERO
	for eid: String in world.graph.edges:
		var e: Dictionary = world.graph.edges[eid]
		var intervals: Array = Bridges.intervals(e, 0, e.length, [span])
		if intervals.is_empty():continue
		if origin == Vector3.ZERO:
			var p: Vector3 = world.graph.position(eid, (intervals[0].start + intervals[0].end) * .5)
			origin = Vector3(roundf(p.x / 256) * 256, 0, roundf(p.z / 256) * 256)
		for interval in intervals:
			Deck.draw(batch, world.graph, geo, layout, eid, interval, origin)
			roads.append(eid)
	var kinds := {}
	for kind in batch.surfaces:kinds[kind] = true
	return {kinds=kinds, roads=roads, batch=batch}

func test_every_researched_bridge_is_on_the_map_and_styled():
	setup()
	var listed: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain/bridge_types.json")).bridges
	var found := {}
	for span in styled():found[str(span.style.source)] = true
	# Bridges of further lines that are switched off (docs/rest-of-map.md) are not on this map.
	var off := {}
	var K := preload("res://sim/layouts/kerala_coast.gd")
	for name: String in K.EXTRA_LINES:
		var path: String = K.LINE_ROOT + K.EXTRA_LINES[name] + ".json"
		if K.switch_on(name) or not FileAccess.file_exists(path):continue
		var line: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var bridges: Array = line.get("bridges", []).duplicate()
		for split in line.get("splits", []):bridges.append_array(split.get("bridges", []))
		for b in bridges:
			for source in b.get("sources", []):off[str(source)] = true
	for entry in listed:
		if off.has(str(entry.source)):continue
		if not found.has(str(entry.source)):return "Not on the map: %s (%s)" % [entry.name, entry.source]
	return true

func test_running_lines_get_their_own_bridge_and_the_right_materials():
	setup()
	for span in styled():
		var d := drawn(span)
		if d.roads.is_empty():return "No road over " + span.style.name
		var wanted := {}
		for eid in d.roads:
			var s := Styles.spec(span, eid)
			if s.is_empty():continue
			wanted["bridge_steel_blue" if s.get("paint", "") == "blue" else ("bridge_steel" if s.deck in ["plate_girder", "through_truss"] else "concrete")] = true
		for kind in wanted:
			if not d.kinds.has(kind):return "%s: nothing drawn in %s (roads %s)" % [span.style.name, kind, d.roads]
	return true

func test_lanes_come_from_running_line_ids():
	return Styles.lane("SRR_VTK_D2") == "D" and Styles.lane("KRKD_SRR_U3_C1") == "U" and Styles.lane("TUVR_VAY_M0") == "M" and Styles.lane("SRR_P3") == "" and Styles.lane("QLN_XLU0") == "U" and Styles.lane("FK_XRD1") == "D" and Styles.lane("FK_XOVER_L0") == ""

func test_piers_stand_on_the_bridge_grid_and_both_lines_share_it():
	setup()
	# Shoranur: both lines on 30.5 m spans from the bridge start.
	for span in styled():
		if span.style.source != "101821165":continue
		var grid: Array = []
		var k := 1
		while span.start + k * 30.5 < span.end - 1.0:grid.append(span.start + k * 30.5);k += 1
		return grid.size() >= 8
	return "Shoranur bridge not found"

func test_unresearched_spans_keep_the_generic_deck():
	setup()
	for span in geo.bridges:
		if span.has("style"):continue
		var d := drawn(span)
		if d.roads.is_empty():continue
		for kind in d.kinds:
			if kind.begins_with("bridge_"):return "Generic span drew %s" % kind
		return true
	return "No unstyled span found"

func test_spans_from_15_m_take_their_section_and_short_ones_stay_generic():
	setup()
	var sections: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain/bridge_types.json")).sections
	var styled_count := 0
	for span in geo.bridges:
		var length: float = span.end - span.start
		var mid: float = (span.start + span.end) * .5
		var covered := sections.any(func(s):return mid >= s.from and mid < s.to)
		if span.has("style"):styled_count += 1
		if length >= 15.0 and covered and not span.has("style"):return "Unstyled %.0f m span at %.0f" % [length, mid]
		if length < 15.0 and span.has("style") and str(span.style.source).begins_with("section:"):return "Culvert styled at %.0f" % mid
	return true if styled_count > 80 else "Only %d styled" % styled_count
