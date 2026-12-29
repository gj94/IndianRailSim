extends RefCounted
## Takes the place of the mesh builder (geographic_mesh.gd) and of the prop library when a part
## of a station is worked out for walking (station_walk.gd): the same function that draws the
## steps, the wall or the kiosk is called with this instead, and what it would have drawn is kept
## as floors (what faces up) and walls (what stands). So the walker's surface cannot differ from
## the picture.
const FLOOR_UP := .75        # a face whose normal rises more than this is stood on
const WALL_UP := .9          # one that falls or rises less than this is walked into
const RECORDS := true
const LONG := 1.5            # a sloping rail or stringer is kept in pieces no longer than this
## Half sizes (across, along) of the things the prop library places, as they stand.
const PROPS := {
	"auto_rickshaw": Vector2(.7, 1.35), "hatchback": Vector2(.85, 1.95), "motorcycle": Vector2(.35, 1.0),
	"coconut_palm": Vector2(.22, .22), "shrub": Vector2(.4, .4), "tea_kiosk": Vector2(1.3, 1.9),
}
const PERSON := Vector2(.22, .22)

var floors: Array = []       # [a, b, c] in the frame drawn in
var walls: Array = []        # [a, b (Vector2 in plan), low, high]
var sound := "stone"
var sounds: PackedStringArray = []   # of each floor
## Only what lies in here is kept (a station's own part of a long fence), if it has an area.
var only := Rect2()

var _open: SurfaceTool
func surface(_kind: String) -> SurfaceTool:
	# For a caller that sets a second UV on the open surface: it goes nowhere.
	if _open == null: _open = SurfaceTool.new(); _open.begin(Mesh.PRIMITIVE_TRIANGLES)
	return _open

func triangle(_kind: String, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, _color: Color = Color.WHITE, _uv: Array = [], _uv2: Array = []) -> void:
	var up := normal.normalized().y
	if up > FLOOR_UP:
		floors.append([a, b, c]); sounds.append(sound)
	elif absf(up) < WALL_UP:
		_wall([a, b, c])

func quad(_kind: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, _color: Color = Color.WHITE, _uv: Array = []) -> void:
	var up := normal.normalized().y
	if up > FLOOR_UP:
		floors.append([a, b, c]); floors.append([a, c, d])
		sounds.append(sound); sounds.append(sound)
	elif absf(up) < WALL_UP:
		_wall([a, b, c, d])

func quad_normals(kind: String, points: PackedVector3Array, normals: PackedVector3Array, color: Color, uv: Array) -> void:
	quad(kind, points[0], points[1], points[2], points[3], normals[0], color, uv)

func quad_colours(kind: String, points: PackedVector3Array, normals: PackedVector3Array, _colours: PackedColorArray, uv: Array) -> void:
	quad(kind, points[0], points[1], points[2], points[3], normals[0], Color.WHITE, uv)

func box(_kind: String, p: Vector3, size: Vector3, _color: Color = Color.WHITE, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * .5
	var x := basis.x * h.x; var y := basis.y * h.y; var z := basis.z * h.z
	if absf(basis.y.normalized().y) > .999:
		# Upright: its top, and its four sides in plan.
		var top := p + Vector3.UP * absf(y.y)
		floors.append([top - x - z, top + x - z, top + x + z]); floors.append([top - x - z, top + x + z, top - x + z])
		sounds.append(sound); sounds.append(sound)
		var low := p.y - absf(y.y); var high := top.y
		var corners := [p - x - z, p + x - z, p + x + z, p - x + z]
		for i in 4:
			var a: Vector3 = corners[i]; var b: Vector3 = corners[(i + 1) % 4]
			walls.append([Vector2(a.x, a.z), Vector2(b.x, b.z), low, high])
		return
	for face: Array in [[y, x, z], [-y, x, z], [x, y, z], [-x, y, z], [z, x, y], [-z, x, y]]:
		var o: Vector3 = p + face[0]
		quad("", o - face[1] - face[2], o + face[1] - face[2], o + face[1] + face[2], o - face[1] + face[2], face[0])

func beam(kind: String, a: Vector3, b: Vector3, width: float, color: Color = Color.WHITE, depth: float = -1) -> void:
	if a.distance_squared_to(b) < .000001: return
	var along := (b - a).normalized()
	var up := Vector3.UP if absf(along.dot(Vector3.UP)) < .95 else Vector3.RIGHT
	box(kind, (a + b) * .5, Vector3(width, depth if depth > 0 else width, a.distance_to(b)), color, Basis.looking_at(along, up))

func finish(_parent: Node3D, _materials: Dictionary, _label: String) -> void:
	pass

## The prop library's own call.
func place(kind: String, at: Vector3, yaw: float = 0.0, scale: Vector3 = Vector3.ONE, _tint: Variant = null) -> void:
	var half: Vector2 = PROPS.get(kind, PERSON) * scale.x
	var basis := Basis(Vector3.UP, yaw)
	var x := basis.x * half.x; var z := basis.z * half.y
	var corners := [at - x - z, at + x - z, at + x + z, at - x + z]
	for i in 4:
		var a: Vector3 = corners[i]; var b: Vector3 = corners[(i + 1) % 4]
		walls.append([Vector2(a.x, a.z), Vector2(b.x, b.z), at.y - .2, at.y + 1.6])

## A standing (or sloping) face as a line in plan with its lowest and highest point. A sloping
## one is cut up, so that the foot of a stair's stringer does not reach as high as its head.
func _wall(points: Array) -> void:
	var a: Vector3 = points[0]; var b: Vector3 = points[1]
	var far := -1.0
	for i in points.size():
		for j in range(i + 1, points.size()):
			var p: Vector3 = points[i]; var q: Vector3 = points[j]
			var d := Vector2(p.x - q.x, p.z - q.z).length_squared()
			if d > far: far = d; a = p; b = q
	var from := Vector2(a.x, a.z); var to := Vector2(b.x, b.z)
	var length := sqrt(maxf(far, 0.0))
	var pieces := 1
	if length > LONG and points.size() == 4: pieces = ceili(length / LONG)
	if pieces == 1:
		var low := INF; var high := -INF
		for p: Vector3 in points: low = minf(low, p.y); high = maxf(high, p.y)
		walls.append([from, to, low, high]); return
	var along := (to - from) / length
	for k in pieces:
		var t0 := length * k / pieces; var t1 := length * (k + 1) / pieces
		var low := INF; var high := -INF
		# The heights of the outline where it crosses the two ends of the piece.
		for i in points.size():
			var p: Vector3 = points[i]; var q: Vector3 = points[(i + 1) % points.size()]
			var u := (Vector2(p.x, p.z) - from).dot(along); var v := (Vector2(q.x, q.z) - from).dot(along)
			if u >= t0 - .001 and u <= t1 + .001: low = minf(low, p.y); high = maxf(high, p.y)
			for t: float in [t0, t1]:
				if (u - t) * (v - t) < 0.0:
					var y := lerpf(p.y, q.y, (t - u) / (v - u)); low = minf(low, y); high = maxf(high, y)
		if low <= high: walls.append([from + along * t0, from + along * t1, low, high])
