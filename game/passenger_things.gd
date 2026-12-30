extends RefCounted
## What people hold while they sit or stand: a phone, a newspaper, a bag on the lap, a bag in the hand. Each is one
## small mesh on one bone of the holder (prop_R or prop_lap of tools/blender/people/skeleton.py), drawn with the
## holder's own instance data and the same shader, so it stays in the hand whatever the hand does.
## Vertex colour: red channel 160 (a hard thing) or 120 (cloth) / 255 as in passenger_figure.gdshader is set by `paint`.
const Motion := preload("res://game/passenger_motion.gd")
const PHONE := 1; const PAPER := 2; const LAP_BAG := 3; const HAND_BAG := 4
const NAMES := ["", "phone", "newspaper", "lap bag", "carrier bag"]
static var _meshes := {}
static var _held := {}
static var _lock := Mutex.new()

## What everybody in this pose set holds all the time (0 nothing).
static func held(set_name: String) -> int:
	_lock.lock()
	if _held.is_empty():
		var all := Motion.info(); var by_clip := {}
		if all.has("none"): _lock.unlock(); return 0
		for c: Dictionary in all.bodies.m.clips: by_clip[c.name] = int(c.prop)
		for s: Dictionary in all.sets: _held[s.name] = by_clip[s.clips[0]]
	_lock.unlock()
	return _held.get(set_name, 0)

## Built once for each kind and body ("m", "w", "c"), before the journey starts.
static func mesh(kind: int, sex: String) -> ArrayMesh:
	var key := "%d%s" % [kind, sex]
	_lock.lock(); var found: ArrayMesh = _meshes.get(key); _lock.unlock()
	if found: return found
	var all := Motion.info(); var body: Dictionary = all.bodies[sex]; var bone: int = all.bones.find("prop_lap" if kind in [PAPER, LAP_BAG] else "prop_R")
	var j: Array = body.joints[bone]; var at := Vector3(j[0], j[1], j[2]); var frame := Basis.IDENTITY
	if kind in [PHONE, HAND_BAG]:      # along the fingers, across the hand, out of the palm
		var p: Array = body.point.R; var q: Array = body.palm.R; var along := Vector3(p[0], p[1], p[2]).normalized(); var out := Vector3(q[0], q[1], q[2]); out = (out - along * out.dot(along)).normalized()
		frame = Basis(along.cross(out).normalized(), along, out)
	var b := Builder.new(Transform3D(frame, at), bone)
	match kind:
		PHONE:
			b.block(Vector3(0, .012, .030), Vector3(.074, .156, .009), .004, Color(.12, .12, .13)); b.block(Vector3(0, .012, .0350), Vector3(.067, .146, .0012), .0004, Color(.30, .36, .42))
		PAPER:
			for side in [-1, 1]: b.page([Vector3(0, -.17, 0), Vector3(side * .205, -.17, -.028), Vector3(side * .205, .19, -.020), Vector3(0, .19, .004)], .003, Color(.86, .85, .80))
		LAP_BAG:
			b.block(Vector3(0, .075, 0), Vector3(.30, .150, .11), .026, Color(.42, .24, .16)); b.block(Vector3(0, .100, -.0555), Vector3(.302, .092, .010), .005, Color(.36, .20, .13)); b.block(Vector3(0, .058, -.062), Vector3(.03, .018, .006), .002, Color(.80, .68, .40))
			# (its strap laid down over the front)
			b.strap([Vector3(-.13, .150, -.02), Vector3(-.136, .105, -.063), Vector3(-.075, .035, -.064), Vector3(.0, .022, -.064), Vector3(.075, .035, -.064), Vector3(.136, .105, -.063), Vector3(.13, .150, -.02)], .006, Color(.30, .17, .11))
		HAND_BAG:
			b.block(Vector3(0, .335, .0), Vector3(.30, .32, .085), .03, Color(.72, .70, .62))
			for z in [-.022, .022]: b.strap([Vector3(-.075, .19, z), Vector3(-.045, .08, z * .7), Vector3(0, .012, z * .3), Vector3(.045, .08, z * .7), Vector3(.075, .19, z)], .005, Color(.62, .60, .52))
	found = b.commit()
	_lock.lock(); _meshes[key] = found; _lock.unlock()
	return found

class Builder:
	var st := SurfaceTool.new(); var place: Transform3D; var bone: int
	func _init(where: Transform3D, on_bone: int) -> void: place = where; bone = on_bone; st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func quad(p: Array, n: Array, c: Color) -> void:
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(c); st.set_uv(Vector2(p[i].x + p[i].z, p[i].y) * 4.0); st.set_normal((place.basis * (n[i] as Vector3)).normalized()); st.set_tangent(Plane((place.basis * Vector3.RIGHT).normalized(), 1.0))
			st.set_bones(PackedInt32Array([bone, 0, 0, 0])); st.set_weights(PackedFloat32Array([1, 0, 0, 0])); st.add_vertex(place * (p[i] as Vector3))
	## A box with its edges cut and the light running round them.
	func block(middle: Vector3, size: Vector3, cut: float, c: Color) -> void:
		var h := size * .5
		var corner := func(sx: float, sy: float, sz: float, axis: int) -> Vector3:
			var v := Vector3(sx * h.x, sy * h.y, sz * h.z)
			for a in 3: if a != axis: v[a] -= signf(v[a]) * cut
			return middle + v
		for axis in 3:
			var u := (axis + 1) % 3; var w := (axis + 2) % 3
			for s: float in [-1.0, 1.0]:
				var pts := []; for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var g := Vector3.ZERO; g[axis] = s; g[u] = k.x; g[w] = k.y; pts.append(corner.call(g.x, g.y, g.z, axis))
				var n := Vector3.ZERO; n[axis] = s
				if s > 0: pts.reverse()
				quad(pts, [n, n, n, n], c)
			for s: float in [-1.0, 1.0]:      # the cut edges along the third axis
				for q: float in [-1.0, 1.0]:
					var a := Vector3.ZERO; a[axis] = s; a[u] = q; var n1 := Vector3.ZERO; n1[axis] = s; var n2 := Vector3.ZERO; n2[u] = q; var pts := []; var ns := []
					for e in [[axis, -1.0], [axis, 1.0], [u, 1.0], [u, -1.0]]: a[w] = e[1]; pts.append(corner.call(a.x, a.y, a.z, e[0])); ns.append(n1 if e[0] == axis else n2)
					if s * q < 0: pts.reverse(); ns.reverse()
					quad(pts, ns, c)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var pts := [corner.call(sx, sy, sz, 0), corner.call(sx, sy, sz, 1), corner.call(sx, sy, sz, 2)]; var ns := [Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz)]
					if sx * sy * sz > 0: pts.reverse(); ns.reverse()
					quad([pts[0], pts[1], pts[2], pts[2]], [ns[0], ns[1], ns[2], ns[2]], c)
	func sheet(p: Array, thick: float, c: Color) -> void:
		var n: Vector3 = (p[3] - p[0]).cross(p[1] - p[0]).normalized(); quad(p, [n, n, n, n], c)      # (seen from where its corners run clockwise)
		var back := [p[3] - n * thick, p[2] - n * thick, p[1] - n * thick, p[0] - n * thick]; quad(back, [-n, -n, -n, -n], c)
	## A sheet of newspaper, printed on both sides: a headline, a picture and columns.
	func page(p: Array, thick: float, c: Color) -> void:
		sheet(p, thick, c)
		var n: Vector3 = (p[3] - p[0]).cross(p[1] - p[0]).normalized()
		for face in 2:
			var m := n if face == 0 else -n; var lift := m * (.0012 if face == 0 else thick + .0012); var ink := Color(.60, .59, .56)
			for r: Array in [[.08, .86, .92, .94, Color(.22, .22, .23)], [.08, .79, .62, .83, Color(.40, .40, .40)], [.38, .50, .92, .75, Color(.44, .45, .46)], [.08, .06, .34, .75, ink], [.38, .06, .63, .46, ink], [.67, .06, .92, .46, ink]]:
				var at := func(u: float, v: float) -> Vector3: return (p[0] as Vector3).lerp(p[1], u).lerp((p[3] as Vector3).lerp(p[2], u), v) + lift
				var q := [at.call(r[0], r[1]), at.call(r[2], r[1]), at.call(r[2], r[3]), at.call(r[0], r[3])]
				if face == 1: q.reverse()
				quad(q, [m, m, m, m], r[4])
	func strap(points: Array, r: float, c: Color) -> void:
		for i in points.size() - 1:
			var a: Vector3 = points[i]; var b_: Vector3 = points[i + 1]; var d := (b_ - a).normalized(); var side := d.cross(Vector3(0, 0, 1)).normalized() if absf(d.z) < .9 else Vector3.RIGHT; var other := d.cross(side)
			for k in 5:
				var n1 := side * cos(TAU * k / 5) + other * sin(TAU * k / 5); var n2 := side * cos(TAU * (k + 1) / 5) + other * sin(TAU * (k + 1) / 5)
				quad([a + n1 * r, b_ + n1 * r, b_ + n2 * r, a + n2 * r], [n1, n1, n2, n2], c)
	func commit() -> ArrayMesh: return st.commit()
