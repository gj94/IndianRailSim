extends RefCounted
## Windows that mirror the inside (docs/window-mirrors.md): how much glass throws back, which panes and people are asked for,
## and that every coach has its light copy.
const Mirror := preload("res://game/night_mirror.gd")

## The shader's own sum (night_mirror.gdshader, pane_mirror).
func _mirror(slant: float) -> float:
	var c := clampf(slant, .02, 1.0); var t := sqrt(1.0 - (1.0 - c * c) / (1.52 * 1.52))
	var s := (c - 1.52 * t) / (c + 1.52 * t); var p := (t - 1.52 * c) / (t + 1.52 * c)
	var r := .5 * (s * s + p * p)
	return 2.0 * r / (1.0 + r)

func test_the_shader_and_this_test_use_the_same_sum():
	var code := FileAccess.get_file_as_string("res://game/shaders/night_mirror.gdshader")
	for line in ["float t = sqrt(1.0 - (1.0 - c * c) / (1.52 * 1.52));", "return 2.0 * r / (1.0 + r);"]:
		if not line in code: return "the shader's sum has changed: %s" % line
	return true

func test_glass_throws_back_more_at_a_flat_angle():
	if absf(_mirror(1.0) - .082) > .003: return "square on a pane throws back 8.2 %%, not %.3f" % _mirror(1.0)
	var last := 0.0
	for degrees in [0, 20, 40, 60, 70, 80]:
		var now := _mirror(cos(deg_to_rad(degrees)))
		if now < last - .001: return "less at %d degrees" % degrees
		last = now
	if last < .4: return "at 80 degrees it should be near half, is %.2f" % last
	return true

## What the eye tells apart is the image's light against the land's: nothing by day, much at night.
func test_the_image_shows_against_the_dark_only():
	var inside := .12 * _mirror(1.0)   # the mean light of a lit coach
	if inside / 1.0 > .02: return "seen by day"
	if inside / .004 < 1.0: return "not seen against a dark land"
	return true

func test_nothing_is_drawn_by_full_day_and_all_of_it_in_a_tunnel():
	const Lights := preload("res://game/train_night_lights.gd"); const Weather := preload("res://game/weather_state.gd")
	var night: float = Lights._night; var shelter: float = Weather.shelter
	Lights._night = 0.0; Weather.shelter = 0.0; var day := Mirror.dark()
	Weather.shelter = 1.0; var tunnel := Mirror.dark()
	Weather.shelter = 0.0; Lights._night = .1; var dusk := Mirror.dark()
	Lights._night = night; Weather.shelter = shelter
	if day: return "drawn by day"
	if not tunnel: return "not drawn in a tunnel"
	return dusk

func test_a_thing_and_its_image_stand_alike_before_and_behind_the_pane():
	var n := Vector3(0, .6, -.8); var t := Mirror.turned_over(n, 2.0); var p := Vector3(.3, 1.1, -.4); var q := t * p
	if absf((p + q).dot(n) * .5 - 2.0) > .0001: return "the pane is not half way"
	if (q - p).cross(n).length() > .0001: return "the image is not straight behind the pane"
	return absf(t.basis.determinant() + 1.0) < .0001

func test_the_picture_is_kept_while_the_head_is_still():
	var a := Transform3D(Basis(Vector3.UP, .4), Vector3(1.2, 2.4, 7.0))
	if not Mirror.still(a, a.translated(Vector3(.0004, 0, 0))): return "drawn anew for less than a millimetre"
	if Mirror.still(a, a.translated(Vector3(.01, 0, 0))): return "kept though the head moved a centimetre"
	return not Mirror.still(a, Transform3D(Basis(Vector3.UP, .401), a.origin))

func test_rain_takes_from_the_image_and_more_from_the_second():
	if Mirror.wet_share(0.0, false) != 1.0 or Mirror.wet_share(0.0, true) != 1.0: return "dry glass takes nothing"
	if not (Mirror.wet_share(1.0, true) < Mirror.wet_share(1.0, false)): return "the wet outer pane should lose more"
	return Mirror.wet_share(1.0, false) > .5

func test_only_what_a_pane_shows_is_drawn():
	var windows := [Rect2(-.6, 2.1, 1.2, .7)]           # z, y; the pane stands at x 1.6
	var eye := Vector3(1.0, 2.4, 0.0)
	if not Mirror.through(eye, Vector3(2.6, 2.4, 0.3), .5, 1.6, windows): return "the neighbour's image is behind the pane"
	if Mirror.through(eye, Vector3(2.6, 2.4, 7.0), .5, 1.6, windows): return "that one is hidden by the wall"
	if Mirror.through(eye, Vector3(-.4, 2.4, 0.3), .5, 1.6, windows): return "behind the eye"
	if not Mirror.box_through(eye, AABB(Vector3(1.6, 0, -1), Vector3(3, 3, 2)), 1.6, windows): return "the length opposite shows"
	if Mirror.box_through(eye, AABB(Vector3(1.6, 0, 9), Vector3(3, 3, 3)), 1.6, windows): return "a far length is behind the wall"
	return true

func test_every_coach_has_its_light_copy():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in catalog:
		if (catalog[key].get("passengers", []) as Array).is_empty(): continue
		if not Mirror.known(key): return "%s: run tools/bake_window_mirrors.gd --only=%s" % [key, key]
		var copy: Resource = load(Mirror.FOLDER + key + ".res")
		var sides: Array = copy.get_meta("sides")
		if sides.size() != 2: return "%s has %d sides with panes" % [key, sides.size()]
		if copy.get_meta("copy").size() != copy.get_meta("far").size(): return "%s: the fine and the coarse copy have other lengths" % key
		for side: Dictionary in sides:
			if side.windows.is_empty() or side.plane < 1.3 or side.plane > 1.9: return "%s: a pane at %.2f m" % [key, side.plane]
			if ("_3a" in key or "_2a" in key or "_1a" in key or "_cc" in key) and not key.begins_with("cab_") and side.gap <= 0.0: return "%s is air-conditioned: two panes" % key
			if ("_sl" in key or "_gs" in key or "_2s" in key) and side.gap > 0.0: return "%s has single shutters" % key
	return true

## The side of the light copy that faces the inside of the coach is the side its shader shows. (With the sides swapped only what
## is seen from both sides was mirrored: seats and curtains, but no wall and no ceiling.)
func test_the_walls_of_a_copy_show_from_inside():
	var shows_backs := "render_mode unshaded, cull_front" in preload("res://game/shaders/night_mirror_copy.gdshader").code
	if ("render_mode unshaded, cull_front" in preload("res://game/shaders/night_mirror_cab.gdshader").code) != shows_backs: return "coach and cab copies show different sides"
	for key: String in ["ir_memu_dmc", "lhb_3a", "icf_cc"]:
		var kept: Resource = load("res://assets/models/ported/mirror/%s.res" % key); var solids := []
		for m: Mesh in kept.get_meta("copy"):
			# (A run without a window keeps the triangles only packed: a place is three 16-bit parts of the box.)
			var s: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), 0); var box: AABB = s.aabb
			var v: PackedByteArray = s.vertex_data; var index: PackedByteArray = s.index_data; var wide: bool = index.size() == int(s.index_count) * 4
			var corners := PackedVector3Array(); corners.resize(int(s.index_count))
			for i in corners.size():
				var k: int = (index.decode_u32(i * 4) if wide else index.decode_u16(i * 2)) * 8
				corners[i] = box.position + box.size * Vector3(v.decode_u16(k), v.decode_u16(k + 2), v.decode_u16(k + 4)) / 65535.0
			var solid := TriangleMesh.new(); solid.create_from_faces(corners); solids.append([solid, corners])
		var shown := 0; var met := 0
		for i in 60:
			# From the middle of the coach, at the height of a head, to the walls and the ceiling.
			var from := Vector3(0, 2.3, -5.0 + (i % 12) * .8); var way := Vector3(1, [-.1, .1, .3, .8, 2.0][i / 12], .15) * Vector3(1 if i % 2 else -1, 1, 1)
			var best := INF; var ok := false
			for one: Array in solids:
				var hit: Dictionary = one[0].intersect_ray(from, way.normalized())
				if hit.is_empty() or from.distance_to(hit.position) >= best: continue
				best = from.distance_to(hit.position); var f: PackedVector3Array = one[1]; var k: int = int(hit.face_index) * 3
				ok = ((f[k + 1] - f[k]).cross(f[k + 2] - f[k]).dot(way) < 0.0) == shows_backs
				# (A thin thing seen from both sides, a slat of a rack, has two sheets in one place: either may be the one met.)
				if not ok: ok = _sheet_there(f, hit.position, way.normalized(), shows_backs)
			if best < INF: met += 1; shown += int(ok)
		if met < 30 or shown < met * .7: return "%s: %d of %d rays from inside meet a side that shows" % [key, shown, met]
	return true

func _sheet_there(f: PackedVector3Array, at: Vector3, way: Vector3, shows_backs: bool) -> bool:
	for k in range(0, f.size(), 3):
		if minf(f[k].y, minf(f[k + 1].y, f[k + 2].y)) > at.y + .01 or absf(f[k].z - at.z) > 1.7: continue
		if ((f[k + 1] - f[k]).cross(f[k + 2] - f[k]).dot(way) < 0.0) != shows_backs: continue
		var p = Geometry3D.ray_intersects_triangle(at - way * .01, way, f[k], f[k + 1], f[k + 2])
		if p != null and p.distance_to(at) < .005: return true
	return false

## Who sits under a berth has less of the lamps' light in the mirror as well; whoever stands has all of it.
func test_a_mirrored_passenger_has_the_light_of_the_seat():
	var People := preload("res://game/night_mirror_people.gd")
	var shade := [PackedVector3Array([Vector3(1, 1.3, 0), Vector3(1, 1.3, 1)]), PackedFloat32Array([.3, .9])]
	if absf(People.share_at(shade, Vector3(1, 1.32, .1), true) - .3) > .001: return "not the light of the nearest seat"
	if People.share_at(shade, Vector3(0, 1.3, 0), false) != 1.0 or People.share_at([], Vector3.ZERO, true) != 1.0: return "all of the light without a seat"
	if People.step_of(1.0) != People.STEPS or People.step_of(0.0) != 1: return "steps of light"
	for key: String in ["lhb_3a", "icf_3a"]:
		var kept: Array = load("res://assets/models/ported/mirror/%s.res" % key).get_meta("shade", [])
		if kept.size() != 2: return "%s: its seats have no share of the light (bake it again)" % key
		var least := 1.0
		for s: float in kept[1]: least = minf(least, s)
		if least > .9 or least < .1: return "%s: the darkest seat has %.2f of the light" % [key, least]
	return true

func test_the_image_is_faint_by_day_and_whole_at_night_and_in_a_tunnel() -> Variant:
	if Mirror.day_share(0.0, 0.0) > .4: return "too strong by day"
	if not is_equal_approx(Mirror.day_share(.3, 0.0), 1.0) or not is_equal_approx(Mirror.day_share(0.0, 1.0), 1.0): return "not whole in the dark"
	return true

## The seated are placed once and carried with their car (game/passenger_crowd.gd): the glass takes them by their place in
## the car, the list anew when they are seated anew. (And the crowd's script must load at all: a merge took a name away, 29 Dec 2026.)
func test_the_people_in_the_glass_ride_along_with_the_train():
	var crowd = load("res://game/passenger_crowd.gd").new()
	var seat := Transform3D(Basis.IDENTITY, Vector3(1, .5, -3)); var there := Transform3D(Basis.IDENTITY, Vector3(700, 0, 20))
	var sitting := {pose = seat, at = seat, car = 0, id = 1, seated = true}; var walking := {pose = there, id = 2, seated = false}
	var ours := Node3D.new(); var next := Node3D.new(); var view := {models = [ours, next]}; var beside := {pose = seat, at = seat, car = 1, id = 3, seated = true}
	crowd._near_cars = [[null, view, 0, there, false, false], [null, view, 1, there, false, false]]; crowd._sitting = [sitting, beside]; crowd._afoot = [walking]
	var said = true
	if crowd.aboard(ours) != [sitting] or crowd.aboard(next) != [beside] or crowd.afoot() != [walking]: said = "%d people" % crowd.aboard(ours).size()
	elif not is_same(crowd.aboard(next), crowd.aboard(next)): said = "a new list for the same seating"
	else:
		crowd._sitting = [beside]
		if crowd.aboard(ours) != []: said = "who got up is still there"
	ours.free(); next.free()
	if crowd is Node: crowd.free()
	return said

## The picture is wider than the view: a turn `covers` allows must keep every corner of the view inside it.
func test_a_turned_head_never_sees_the_pictures_edge():
	for fov: float in [20.0, 45.0, 70.0, 90.0]:
		var picture := Mirror.wider(fov); var up := tan(deg_to_rad(fov) * .5); var reach := tan(deg_to_rad(picture) * .5); var allowed := 0
		for axis: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3(1, 1, 0).normalized(), Vector3(1, -1, 0).normalized(), Vector3.BACK]:
			for i in 60:
				var now := Basis(axis, i * .001)
				if not Mirror.covers(Basis(), now, picture): continue
				allowed += 1
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					var ray := now * Vector3(corner.x * up * 16.0 / 9.0, corner.y * up, -1.0); ray /= -ray.z
					if absf(ray.y) > reach or absf(ray.x) > reach * 16.0 / 9.0: return "at %d degrees, turned by %.3f: the edge shows" % [fov, i * .001]
		if allowed < 50: return "at %d degrees almost no turn is allowed" % fov
	return true
