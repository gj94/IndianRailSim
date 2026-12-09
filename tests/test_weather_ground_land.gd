extends RefCounted
## The shape of the land for the weather (game/weather_ground_land.gd).
const Land := preload("res://game/weather_ground_land.gd")
const GeoData := preload("res://game/geographic_data.gd")

## A level of synthetic ground: a bowl 300 m across and 4 m deep in a plane tilting down to +x.
func _bowl() -> Land.Level:
	var L := Land.Level.new(128, 8.0)
	for k in 128 * 128:
		var x := (k % 128 + .5) * 8.0 - 512.0; var z := (k / 128 + .5) * 8.0 - 512.0
		var r := Vector2(x, z).length()
		L.h[k] = 20.0 - x * .02 - 4.0 * (1.0 - smoothstep(0.0, 150.0, r))
	L.ix0 = -64; L.iz0 = -64; L.ready = true
	Land.derive(L, null)
	return L

func test_water_gathers_in_a_hollow_and_runs_off_its_sides():
	var L := _bowl()
	var bottom := L.value(Vector2(0, 0))
	var side := L.value(Vector2(-90, 0))
	if bottom.x < .4: return "the bottom of the hollow gathers only %.2f" % bottom.x
	if side.x > bottom.x - .3: return "its side %.2f gathers nearly as much as the bottom %.2f" % [side.x, bottom.x]
	# Downhill on the side points back into the hollow.
	var down := Vector2(side.z, side.w)
	if down.length() < .02 or down.normalized().dot(Vector2(1, 0)) < .8: return "downhill on the side: %s" % down
	return true

func test_flow_collects_towards_the_bottom():
	var L := _bowl()
	var bottom := 0.0
	for dx in [-8, 0, 8]:
		for dz in [-8, 0, 8]: bottom = maxf(bottom, L.value(Vector2(dx, dz)).y)
	var rim := L.value(Vector2(-140, 60)).y
	if bottom <= rim: return "flow at the bottom %.2f, on the rim %.2f" % [bottom, rim]
	if bottom < .25: return "little flow at the bottom: %.2f" % bottom
	return true

func test_the_formation_sheds_and_a_cutting_drains_gather():
	# On the real terrain data: the deepest cutting on the line, its formation and its drains.
	var geo = GeoData.new()
	var best := -INF; var at := {}
	for i in range(0, geo.segments.size(), 3):
		var seg: Dictionary = geo.segments[i]
		var dir := Vector2(seg.b.x - seg.a.x, seg.b.z - seg.a.z).normalized()
		var side := Vector2(-dir.y, dir.x)
		var p := Vector2(seg.a.x, seg.a.z)
		var dep: float = minf(geo.height_at(p.x + side.x * 22, p.y + side.y * 22), geo.height_at(p.x - side.x * 22, p.y - side.y * 22)) - seg.a.y
		if dep > best and geo.bridge_at(float(seg.s)).is_empty(): best = dep; at = {p = p, side = side}
	if best < 4.0: return "no cutting found (%.1f m)" % best
	var job := Land.Job.new()
	job.geo = geo; job.roots = geo.scenery_roots; job.place = at.p
	job.run()
	var on := job.near.value(at.p)
	if on.x > -.5: return "the formation gathers %.2f" % on.x
	# Somewhere just beyond the formation's edge (14 m from the reference) the side drain gathers.
	var most := -1.0
	for d in range(10, 45):
		for sgn in [-1.0, 1.0]: most = maxf(most, job.near.value(at.p + at.side * d * sgn).x)
	if most < .3: return "the side drains gather at most %.2f (cut %.1f m)" % [most, best]
	return true

func test_moving_keeps_heights_and_works_out_only_new_ones():
	var geo = GeoData.new()
	var seg: Dictionary = geo.segments[1500]
	var job := Land.Job.new()
	job.geo = geo; job.roots = geo.scenery_roots; job.place = Vector2(seg.a.x, seg.a.z)
	job.run()
	var probe := job.place + Vector2(100, 50)
	var before := job.near.value(probe)
	job.place += Vector2(200, 0)
	job.run()
	if job.changed: return "moved a little and worked it all out again"
	job.place += Vector2(500, 0)
	job.run()
	if not job.changed: return "did not follow the camera"
	var after := job.near.value(probe)
	if absf(after.x - before.x) > .15: return "the same place changed: %s -> %s" % [before, after]
	return true
