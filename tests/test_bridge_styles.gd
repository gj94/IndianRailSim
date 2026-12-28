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

func test_running_lines_get_their_own_bridge_in_the_bridges_material():
	setup()
	for span in styled():
		var d := drawn(span)
		if d.roads.is_empty():return "No road over " + span.style.name
		if not d.kinds.has("bridge_structure"):return "%s: nothing drawn (roads %s)" % [span.style.name, d.roads]
		for kind in d.kinds:
			if kind in ["concrete", "bridge_masonry", "bridge_steel"]:return "%s: a part in the old %s" % [span.style.name, kind]
	return true

func test_lanes_come_from_running_line_ids():
	return Styles.lane("SRR_VTK_D2") == "D" and Styles.lane("KRKD_SRR_U3_C1") == "U" and Styles.lane("TUVR_VAY_M0") == "M" and Styles.lane("SRR_P3") == "" and Styles.lane("QLN_XLU0") == "U" and Styles.lane("FK_XRD1") == "D" and Styles.lane("FK_XOVER_L0") == ""

func test_both_lines_have_their_piers_side_by_side():
	setup()
	for span in styled():
		if span.style.source != "101821165":continue   # Shoranur, two lines over the Bharathapuzha
		var seen := []
		for eid: String in world.graph.edges:
			var e: Dictionary = world.graph.edges[eid]
			for interval in Bridges.intervals(e, 0, e.length, [span]):
				var s := Styles.fitted(Styles.spec(span, eid, layout), world.graph, geo, eid, interval)
				if interval.end - interval.start < span.end - span.start - 12.0:continue
				seen.append(Styles.joints(world.graph, eid, span, s, interval.start, interval.end).map(func(j: float) -> Vector3:return world.graph.position(eid, j)))
		if seen.size() < 2 or seen[0].size() < 8:return "Only %d whole roads" % seen.size()
		# In line with the river: as far along the track as that runs askew.
		var row: Dictionary = preload("res://game/rail_bridge_works.gd").row(span); var turn := float(row.get("turn", 0.0)); var line: Array = row.bed.line
		var u := Vector2(line[-1][0] - line[0][0], line[-1][2] - line[0][2]).normalized()
		for k in seen[1].size():
			var least := INF
			for q: Vector3 in seen[0]:
				var w := Vector2(seen[1][k].x - q.x, seen[1][k].z - q.z); least = minf(least, absf(absf(w.dot(u)) - absf(w.cross(u) * tan(turn))))
			if least > 3.5:return "Pier %d of the second line stands %.1f m out of line" % [k, least]
		return true
	return "Shoranur bridge not found"

## The user, 28 December 2026: "not those skinny things".
func test_every_bridge_has_a_type_with_real_depth():
	setup()
	for span in geo.bridges:
		for eid: String in world.graph.edges:
			var e: Dictionary = world.graph.edges[eid]
			if e.chainage_start > span.end or e.chainage_end < span.start:continue
			var s := Styles.spec(span, eid, layout)
			if s.is_empty() or not s.has("deck"):return "No type at %.0f" % span.start
			if Styles.depth(s) < (.5 if s.deck in ["slab", "arch"] else .9 if s.deck == "through_truss" else 1.2):return "%s of %.1f m is %.2f m deep" % [s.deck, s.span_m, Styles.depth(s)]
			break
	return Styles.depth({deck = "plate_girder", span_m = 18.3}) > 1.55 and Styles.depth({deck = "plate_girder", span_m = 24.4}) > 2.0 and Styles.depth({deck = "psc_box", span_m = 30.5}) > 2.4

func test_spans_from_15_m_take_their_section_and_short_ones_stay_slabs():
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
