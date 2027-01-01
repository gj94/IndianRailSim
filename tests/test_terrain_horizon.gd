extends RefCounted
## Distant hills (game/geographic_horizon.gd): render-only coarse terrain.
const Horizon := preload("res://game/geographic_horizon.gd")
const Budget := preload("res://game/railway_render_budget.gd")

func test_horizon_data_covers_the_western_ghats():
	if not Horizon.available(): return "data/terrain/horizon/index.json missing"
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Horizon.ROOT + "index.json"))
	if index.tiles.size() < 300: return "Only %d horizon tiles" % index.tiles.size()
	var h := Horizon.new()
	h.setup(NoiseTexture2D.new(), Vector3.ZERO)
	var highest := 0
	for t in index.tiles:
		var raw := h._heights(Vector2i(int(t[0]), int(t[1])))
		if raw.size() != 65 * 65: h.free(); return "Bad tile " + str(t)
		for v in raw: if v != Horizon.SEA: highest = maxi(highest, v)
	h.free()
	# Agasthyamalai rises to about 1,868 m; minimum filtering lowers peaks a little.
	return true if highest > 15000 else "Highest horizon point only %.0f m" % (highest * .1)

func test_mesh_lods_sink_below_detail_and_flag_sea():
	var n := 65
	var raw := PackedInt32Array(); raw.resize(n * n)
	for i in n * n: raw[i] = Horizon.SEA if i % n < 8 else 1000
	var fine := Horizon.mesh(raw, n, 128.0, 1)
	var coarse := Horizon.mesh(raw, n, 128.0, 4)
	var fa := fine.surface_get_arrays(0); var ca := coarse.surface_get_arrays(0)
	if fa[Mesh.ARRAY_VERTEX].size() != 65 * 65 or ca[Mesh.ARRAY_VERTEX].size() != 17 * 17: return "Unexpected LOD sizes"
	var v: Vector3 = fa[Mesh.ARRAY_VERTEX][n * 30 + 40]
	# Flat land is sunk and stays open (paddy flats); groves standing above the
	# local floor are lifted by the canopy height (the skyline is crowns).
	if not is_equal_approx(v.y, 100.0 - Horizon.SINK): return "Land not sunk: " + str(v.y)
	if Horizon.canopy_lift(.5, 8.0) != 0.0 or Horizon.canopy_lift(50.0, 0.5) != 0.0: return "Canopy lift should spare wet and flat land"
	if Horizon.canopy_lift(12.0, 6.0) < 10.0: return "Groves above the paddy floor should be lifted"
	var sea: Color = fa[Mesh.ARRAY_COLOR][n * 30]
	var land: Color = fa[Mesh.ARRAY_COLOR][n * 30 + 40]
	return true if (sea.a == 1.0 and land.a == 0.0) else "Sea flag missing"

func test_haze_keeps_hills_visible_but_classic_haze_unchanged():
	var classic := Budget.haze(2200.0, false)
	if classic.far != 2200.0 or classic.begin != 1000.0 or classic.end != 2050.0: return "Classic haze changed: " + str(classic)
	var hills := Budget.haze(2200.0, true)
	if hills.far < 40000.0: return "Far clip too short for the horizon"
	var at := func(d: float) -> float: return pow(clampf((d - hills.begin) / (hills.end - hills.begin), 0, 1), hills.curve) * hills.density
	# Edge of the detailed world stays clear; ridges at 20 km show through haze.
	if at.call(2200.0) > .3: return "Too much haze at 2.2 km"
	return true if at.call(20000.0) < .75 else "Ridges at 20 km would vanish"

func test_in_play_a_tile_is_made_off_the_main_thread_and_attached_when_ready():
	if not Horizon.available(): return "data/terrain/horizon/index.json missing"
	var h := Horizon.new()
	h.setup(NoiseTexture2D.new(), Vector3.ZERO)
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Horizon.ROOT + "index.json"))
	var first: Array = index.tiles[0]
	var focus := Vector3((int(first[0]) + .5) * h.tile_size, 0, (int(first[1]) + .5) * h.tile_size)
	var began := Time.get_ticks_usec()
	h.update(focus)
	var call_ms := (Time.get_ticks_usec() - began) * .001
	# The call hands the nearest tile to a worker and returns: nothing is built in it.
	if h._job < 0 or not h.built.is_empty(): h.free(); return "The tile was built in the update itself"
	var waited := 0
	while h.built.is_empty() and waited < 400:
		OS.delay_msec(10); waited += 1
		h.update(focus)
	var ok: bool = h.built.size() >= 1 and h.built.values()[0].get_child_count() == 2
	# The loading screen's larger budget still builds at once, and takes a job in flight.
	var before: int = h.built.size()
	h.update(focus, 6)
	ok = ok and h.built.size() > before and h._job < 0
	h.free()
	return true if ok else "Tiles not attached (first call %.1f ms)" % call_ms
