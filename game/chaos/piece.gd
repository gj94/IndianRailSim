extends RefCounted
## Small things made in code for chaos mode (docs/chaos-view.md): the gear men wear and hold, laid
## out as game/shaders/chaos_figure.gdshader reads it, and plain things on the ground. Plain
## arrays, so nothing is read back from the graphics card (docs/smooth-steps.md).
## The palette is one small texture; a thing's colour is its column in it.
const INK := {black = 0, green = 1, red = 2, wood = 3, steel = 4, white = 5, jute = 6, warm = 7, blue = 8, yellow = 9, cloth = 10, grey = 11, stone = 12, orange = 13, lime = 14, rust = 15}
const INKS := ["131416", "16a048", "c4170f", "7a5a38", "45474a", "dedcd2", "a58a5c", "fff0c0", "24407c", "e2b019", "b9ad98", "8b8d8b", "77736c", "e8590c", "b7cf1e", "6a4530"]
## What carries a part of a figure's gear, and when it is there (chaos_figure.gdshader).
enum {HEAD, TRUNK, TOOL, LEFT}
enum {ALWAYS, IN_RAIN, AT_NIGHT, BY_DAY, LOAD, HAT, WRAP, HAT_LAMP, SHOWS_RED, SHOWS_GREEN, HOOD}

static var _palette: ImageTexture
var points := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colours := PackedColorArray()
var indices := PackedInt32Array()
var carrier := TOOL
var when := ALWAYS
## Reflecting cloth, as the bands of a vest.
var band := false
## Not gear: a thing on the ground, on a material of the world's (which reads vertex colours as a tint).
var plain := false

static func palette() -> ImageTexture:
	if _palette == null:
		var image := Image.create(16, 4, false, Image.FORMAT_RGBA8)
		for x in 16:
			for y in 4: image.set_pixel(x, y, Color(INKS[x]))
		_palette = ImageTexture.create_from_image(image)
	return _palette

func by(who: int, shown: int = ALWAYS):
	carrier = who; when = shown
	return self

func _put(p: Vector3, n: Vector3, ink: int, loose: float = 0.0) -> void:
	points.append(p); normals.append(n)
	uvs.append(Vector2((ink + .5) / 16.0, .375 if band else .125))
	colours.append(Color.WHITE if plain else Color(carrier / 15.0, when / 15.0, loose, 1))

func box(centre: Vector3, size: Vector3, ink: int, basis: Basis = Basis.IDENTITY) -> void:
	for face in 6:
		var axis := face >> 1
		var way := 1.0 if face & 1 else -1.0
		var n := Vector3.ZERO; n[axis] = way
		var u := Vector3.ZERO; u[(axis + 1) % 3] = 1.0
		var w := Vector3.ZERO; w[(axis + 2) % 3] = 1.0
		var base := points.size()
		for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			_put(centre + basis * ((n + u * corner[0] + w * corner[1]) * size * .5), (basis * n).normalized(), ink)
		for k in ([0, 2, 1, 0, 3, 2] if way > 0 else [0, 1, 2, 0, 2, 3]): indices.append(base + k)

func rod(a: Vector3, b: Vector3, radius: float, ink: int, sides: int = 6, radius_b: float = -1.0) -> void:
	if radius_b < 0: radius_b = radius
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
	var other := axis.cross(side)
	var base := points.size()
	for i in sides + 1:
		var out := side * cos(TAU * i / sides) + other * sin(TAU * i / sides)
		_put(a + out * radius, out, ink); _put(b + out * radius_b, out, ink)
	for i in sides:
		var k := base + i * 2
		indices.append_array([k, k + 3, k + 1, k, k + 2, k + 3])
	for end in 2:
		var middle := points.size()
		_put(b if end else a, axis if end else -axis, ink)
		for i in sides + 1:
			var out := side * cos(TAU * i / sides) + other * sin(TAU * i / sides)
			_put((b + out * radius_b) if end else (a + out * radius), axis if end else -axis, ink)
		for i in sides:
			indices.append_array([middle, middle + 1 + i, middle + 2 + i] if end else [middle, middle + 2 + i, middle + 1 + i])

## Rings about the Y axis: `profile` [[radius, height(, moved along Z)], ...], `across` how much narrower along Z.
func turned(foot: Vector3, profile: Array, ink: int, sides: int = 10, across: float = 1.0, basis: Basis = Basis.IDENTITY, loose: float = 0.0) -> void:
	var base := points.size()
	for ring in profile.size():
		var here := Vector2(profile[ring][0], profile[ring][1])
		var before := Vector2(profile[maxi(0, ring - 1)][0], profile[maxi(0, ring - 1)][1])
		var after := Vector2(profile[mini(profile.size() - 1, ring + 1)][0], profile[mini(profile.size() - 1, ring + 1)][1])
		var slope := (after - before).normalized()
		for i in sides + 1:
			var out := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
			var moved := Vector3(0, 0, profile[ring][2]) if (profile[ring] as Array).size() > 2 else Vector3.ZERO
			_put(foot + basis * (Vector3(out.x * here.x, here.y, out.z * here.x * across) + moved), (basis * (out * slope.y - Vector3.UP * slope.x)).normalized(), ink, loose)
	for ring in profile.size() - 1:
		for i in sides:
			var k := base + ring * (sides + 1) + i
			indices.append_array([k, k + sides + 2, k + sides + 1, k, k + 1, k + sides + 2])

## Cloth that hangs about the Y axis in folds, deeper the lower: as turned(). `open`: how far round to each
## side of the front (-Z) it is left open for a face, radians (a hood). `bands`: the strips that are reflecting.
func cloak(foot: Vector3, profile: Array, ink: int, sides: int, across: float, folds: float, open: float = 0.0, bands: Array = []) -> void:
	var last := profile.size() - 1
	for strip in last:
		band = strip in bands
		var base := points.size()
		for ring in [strip, strip + 1]:
			var down := float(ring) / last
			for i in sides + 1:
				var gap := open * sin(PI * clampf((down - .12) / .72, 0.0, 1.0))
				var turn := -PI * .5 + gap + (TAU - gap * 2.0) * i / sides
				var wave := sin(turn * 5.0 + 1.3) + .6 * sin(turn * 8.0 + .4)
				var r: float = profile[ring][0] + folds * wave * down
				var out := Vector3(cos(turn), 0, sin(turn))
				var slope := cos(turn * 5.0 + 1.3) * 5.0 + 4.8 * cos(turn * 8.0 + .4)
				var side := Vector3(-out.z, 0, out.x)
				var n := out + Vector3.UP * (.15 if open == 0.0 else lerpf(-.1, 1.0, down)) - side * clampf(folds * slope * down / maxf(r, .05), -1.2, 1.2)
				_put(foot + Vector3(out.x * r, profile[ring][1], out.z * r * across), n.normalized(), ink, down if open == 0.0 else 0.0)
		for i in sides:
			var k := base + i
			indices.append_array([k, k + sides + 2, k + sides + 1, k, k + 1, k + sides + 2])
	band = false

## A cloth from a staff on the Y axis: `size` across and down from `top`; more loose the further out.
func flag(top: float, size: Vector2, ink: int) -> void:
	var base := points.size()
	for ix in 7:
		for iy in 4:
			_put(Vector3(size.x * ix / 6.0, top - size.y * iy / 3.0, 0), Vector3(0, 0, -1), ink, .03 + .97 * ix / 6.0)
	for ix in 6:
		for iy in 3:
			var k := base + ix * 4 + iy
			indices.append_array([k, k + 1, k + 5, k, k + 5, k + 4])

## Broken stones heaped about a point: flat-shaded lumps.
func stones(centre: Vector3, half: Vector3, count: int, size: float, ink: int, seed: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	for i in count:
		var at := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
		if at.length() > 1: at = at.normalized() * rng.randf()
		at.y = (1.0 - at.length_squared()) * rng.randf_range(.5, 1.0)
		var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		box(centre + at * half, Vector3(rng.randf_range(.7, 1.3), rng.randf_range(.6, 1.0), rng.randf_range(.7, 1.3)) * size, ink, basis)

func mesh() -> ArrayMesh:
	# (Every triangle turned the way its normals look: clockwise from outside.)
	for i in range(0, indices.size(), 3):
		var a := indices[i]; var b := indices[i + 1]; var c := indices[i + 2]
		if (points[c] - points[a]).cross(points[b] - points[a]).dot(normals[a] + normals[b] + normals[c]) < 0.0: indices[i + 1] = c; indices[i + 2] = b
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	if plain:
		# (A normal map laid by world place wants tangents to be there.)
		var tangents := PackedFloat32Array(); tangents.resize(points.size() * 4)
		for i in points.size():
			var t := normals[i].cross(Vector3.UP if absf(normals[i].y) < .9 else Vector3.RIGHT).normalized()
			tangents[i * 4] = t.x; tangents[i * 4 + 1] = t.y; tangents[i * 4 + 2] = t.z; tangents[i * 4 + 3] = 1.0
		arrays[Mesh.ARRAY_TANGENT] = tangents
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

## Normals for a surface whose points were put from `base` on, by its triangles.
func smooth(base: int) -> void:
	for k in range(base, points.size()): normals[k] = Vector3.ZERO
	for i in range(0, indices.size(), 3):
		if indices[i] < base: continue
		var n := (points[indices[i + 2]] - points[indices[i]]).cross(points[indices[i + 1]] - points[indices[i]])
		for k in 3: normals[indices[i + k]] += n
	for k in range(base, points.size()): normals[k] = normals[k].normalized() if normals[k].length_squared() > 1e-12 else Vector3.UP
