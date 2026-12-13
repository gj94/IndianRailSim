extends RefCounted
## Original low-polygon meshes for game/sky_water_life.gd (agent skywater, 13 Dec 2026,
## docs/sky-water-life.md): birds in two poses, made in code (no model files, no textures).
##
## A bird's vertex carries what game/shaders/sky_water_bird.gdshader needs to move it:
##   VERTEX     the flying pose (model forward -Z, up +Y, origin at the body's middle)
##   CUSTOM0    xyz: the standing pose (origin at the feet); w: how much of the neck's
##              strike this vertex takes (0 body .. 1 head and bill)
##   UV         x: metres out along the wing from the shoulder (0: not a wing),
##              y: where the wing bends (the wrist), metres from the shoulder
##   COLOR      rgb the plumage
## Called on the main thread only (sky_water_life.prepare), before the tile builders start.

class Build:
	var fly := PackedVector3Array()
	var stand := PackedFloat32Array()
	var colour := PackedColorArray()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()

	func point(a: Vector3, b: Vector3, c: Color, wing := Vector2.ZERO, weight := 0.0) -> int:
		fly.append(a)
		stand.append_array([b.x, b.y, b.z, weight])
		colour.append(c)
		uv.append(wing)
		return fly.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		index.append_array([a, b, c])

	func quad(a: int, b: int, c: int, d: int) -> void:
		index.append_array([a, b, c, a, c, d])

	static func _ring(points: Array, i: int, radius: Vector2, k: int, sides: int) -> Vector3:
		var t: Vector3 = points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		if t.length() < 1e-5: t = Vector3.FORWARD
		t = t.normalized()
		var side := t.cross(Vector3.UP)
		if side.length() < .05: side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(t).normalized()
		var a := TAU * float(k) / float(sides)
		return points[i] + side * cos(a) * radius.x + up * sin(a) * radius.y

	## A lofted tube along `a` (flying) and `b` (standing): the same rings in both poses.
	## radii: Vector2 (across, up) per ring; colours and weights per ring.
	func tube(a: Array, b: Array, radii: Array, colours: Array, weights: Array = [], sides := 6) -> void:
		var first := fly.size()
		for i in a.size():
			for k in sides:
				point(_ring(a, i, radii[i], k, sides), _ring(b, i, radii[i], k, sides), colours[mini(i, colours.size() - 1)],
					Vector2.ZERO, 0.0 if weights.is_empty() else float(weights[i]))
		for i in a.size() - 1:
			for k in sides:
				var k2 := (k + 1) % sides
				quad(first + i * sides + k, first + i * sides + k2, first + (i + 1) * sides + k2, first + (i + 1) * sides + k)

	## A flat panel through corners given in both poses (drawn two-sided by the shader).
	func panel(a: Array, b: Array, colours: Array, wing: Array = []) -> void:
		var first := fly.size()
		for i in a.size():
			point(a[i], b[i], colours[mini(i, colours.size() - 1)], Vector2.ZERO if wing.is_empty() else wing[i])
		# Corners come in pairs (leading, trailing) along the panel.
		for i in range(0, a.size() - 2, 2):
			quad(first + i, first + i + 2, first + i + 3, first + i + 1)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = fly
		arrays[Mesh.ARRAY_NORMAL] = _normals()
		arrays[Mesh.ARRAY_COLOR] = colour
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_CUSTOM0] = stand
		arrays[Mesh.ARRAY_INDEX] = index
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return m

	func _normals() -> PackedVector3Array:
		var n := PackedVector3Array()
		n.resize(fly.size())
		for i in range(0, index.size(), 3):
			var a := fly[index[i]]; var b := fly[index[i + 1]]; var c := fly[index[i + 2]]
			var f := (c - a).cross(b - a)
			n[index[i]] += f; n[index[i + 1]] += f; n[index[i + 2]] += f
		for i in n.size():
			n[i] = n[i].normalized() if n[i].length() > 1e-9 else Vector3.UP
		return n

## The birds. Lengths in metres. `pitch`: how upright the body stands (radians);
## `spread`: 1 keeps the wings open when standing (a cormorant drying them).
const BIRDS := {
	"egret": {body = .30, girth = .062, neck_stand = .30, neck_fly = .10, head = .028, bill = .085, leg = .30,
		wing = .50, chord = .19, tail = .07, pitch = .95, spread = 0.0,
		c_body = Color(.93, .93, .90), c_wing = Color(.95, .95, .92), c_tip = Color(.90, .90, .87),
		c_head = Color(.94, .94, .91), c_bill = Color(.78, .60, .12), c_leg = Color(.07, .07, .06)},
	"crow": {body = .24, girth = .06, neck_stand = .06, neck_fly = .05, head = .034, bill = .05, leg = .07,
		wing = .37, chord = .17, tail = .13, pitch = .45, spread = 0.0,
		c_body = Color(.035, .035, .04), c_wing = Color(.03, .03, .035), c_tip = Color(.025, .025, .03),
		c_head = Color(.20, .19, .18), c_bill = Color(.03, .03, .03), c_leg = Color(.04, .04, .04)},
	"kite": {body = .26, girth = .065, neck_stand = .05, neck_fly = .05, head = .034, bill = .035, leg = .05,
		wing = .60, chord = .22, tail = .17, pitch = .5, spread = 0.0,
		c_body = Color(.24, .075, .03), c_wing = Color(.22, .07, .028), c_tip = Color(.05, .035, .03),
		c_head = Color(.90, .88, .84), c_bill = Color(.75, .72, .55), c_leg = Color(.6, .5, .2)},
	"cormorant": {body = .30, girth = .06, neck_stand = .17, neck_fly = .16, head = .026, bill = .05, leg = .05,
		wing = .42, chord = .17, tail = .13, pitch = 1.15, spread = 1.0,
		c_body = Color(.03, .035, .035), c_wing = Color(.045, .045, .04), c_tip = Color(.03, .03, .03),
		c_head = Color(.04, .04, .04), c_bill = Color(.16, .14, .10), c_leg = Color(.03, .03, .03)},
	# A flying fox (the big fruit bat of Kerala's roost trees): broad dark wings, slow deep beats.
	"bat": {body = .24, girth = .055, neck_stand = .04, neck_fly = .04, head = .034, bill = .03, leg = .05,
		wing = .58, chord = .30, tail = .02, pitch = .5, spread = 0.0,
		c_body = Color(.10, .06, .035), c_wing = Color(.035, .03, .028), c_tip = Color(.03, .026, .025),
		c_head = Color(.14, .08, .04), c_bill = Color(.05, .04, .035), c_leg = Color(.03, .03, .03)},
	# A whiskered tern, the white bird working low over the backwaters.
	"tern": {body = .19, girth = .045, neck_stand = .03, neck_fly = .03, head = .026, bill = .035, leg = .03,
		wing = .37, chord = .10, tail = .09, pitch = .3, spread = 0.0,
		c_body = Color(.86, .87, .88), c_wing = Color(.62, .65, .69), c_tip = Color(.30, .32, .35),
		c_head = Color(.08, .08, .09), c_bill = Color(.5, .1, .08), c_leg = Color(.5, .1, .08)},
	# A black drongo, the bird of the wires: upright, glossy black, a long forked tail.
	"drongo": {body = .15, girth = .036, neck_stand = .03, neck_fly = .03, head = .026, bill = .022, leg = .028,
		wing = .21, chord = .10, tail = .16, pitch = 1.05, spread = 0.0,
		c_body = Color(.025, .028, .04), c_wing = Color(.02, .022, .03), c_tip = Color(.018, .02, .028),
		c_head = Color(.025, .028, .04), c_bill = Color(.02, .02, .02), c_leg = Color(.03, .03, .03)},
	# A white-throated kingfisher: chestnut head and belly, turquoise back and wings, a big red bill.
	"kingfisher": {body = .17, girth = .045, neck_stand = .025, neck_fly = .025, head = .034, bill = .06, leg = .025,
		wing = .19, chord = .11, tail = .07, pitch = 1.0, spread = 0.0,
		c_body = Color(.26, .10, .04), c_wing = Color(.03, .36, .55), c_tip = Color(.02, .10, .22),
		c_head = Color(.28, .11, .045), c_bill = Color(.62, .08, .05), c_leg = Color(.5, .1, .08)},
	"pigeon": {body = .20, girth = .058, neck_stand = .05, neck_fly = .045, head = .028, bill = .02, leg = .045,
		wing = .31, chord = .15, tail = .10, pitch = .5, spread = 0.0,
		c_body = Color(.30, .33, .37), c_wing = Color(.46, .48, .52), c_tip = Color(.10, .10, .12),
		c_head = Color(.16, .20, .24), c_bill = Color(.2, .18, .18), c_leg = Color(.55, .2, .2)},
}

## Where a standing bird's neck starts (model space, standing pose): the strike's pivot.
static func neck_pivot(kind: String) -> Vector3:
	var s: Dictionary = BIRDS[kind]
	return _stand(s) * Vector3(0, s.girth * .3, -s.body * .42)

## Flying pose -> standing pose for the body: pitched up about the hips, feet on the ground.
static func _stand(s: Dictionary) -> Transform3D:
	var hip := Vector3(0, -s.girth * .5, s.body * .12)
	var up := Transform3D(Basis(Vector3.RIGHT, float(s.pitch)), Vector3.ZERO)
	return Transform3D(Basis(), Vector3(0, float(s.leg) + s.girth * .5, 0)) * Transform3D(Basis(), hip) * up * Transform3D(Basis(), -hip)

static func bird(kind: String) -> ArrayMesh:
	var s: Dictionary = BIRDS[kind]
	var b := Build.new()
	var st := _stand(s)
	var len: float = s.body; var r: float = s.girth
	# Body: a spindle from the tail's root to the shoulders.
	var spine := [Vector3(0, 0, len * .5), Vector3(0, 0, len * .32), Vector3(0, .004, len * .05), Vector3(0, .008, -len * .25), Vector3(0, .012, -len * .45)]
	var girths := [Vector2(r * .25, r * .2), Vector2(r * .75, r * .62), Vector2(r, r * .9), Vector2(r * .88, r * .82), Vector2(r * .45, r * .45)]
	var spine_stand := []
	for p: Vector3 in spine: spine_stand.append(st * p)
	b.tube(spine, spine_stand, girths, [s.c_body, s.c_body, s.c_body, s.c_body, s.c_head.lerp(s.c_body, .5)])
	# Neck and head, then the bill. Flying: drawn back (an egret's folded neck); standing: up.
	var base := Vector3(0, .012, -len * .45)
	var nf: float = s.neck_fly; var ns: float = s.neck_stand; var h: float = s.head
	var neck_fly := [base, base + Vector3(0, nf * .25, -nf * .55), base + Vector3(0, nf * .32, -nf), base + Vector3(0, nf * .32, -nf - h * 1.2), base + Vector3(0, nf * .30, -nf - h * 2.1)]
	var sb: Vector3 = st * base
	var lean := -.12 * ns
	var neck_stand := [sb, sb + Vector3(0, ns * .5, -ns * .22), sb + Vector3(0, ns, lean), sb + Vector3(0, ns + h * .5, lean - h * 1.1), sb + Vector3(0, ns + h * .4, lean - h * 2.0)]
	var nr := maxf(r * .22, h * .45)
	b.tube(neck_fly, neck_stand, [Vector2(r * .45, r * .45), Vector2(nr, nr), Vector2(nr, nr), Vector2(h, h), Vector2(h * .45, h * .4)],
		[s.c_head.lerp(s.c_body, .5), s.c_head, s.c_head, s.c_head, s.c_bill], [0.0, .45, .9, 1.0, 1.0], 5)
	var bill_fly := [neck_fly[4], neck_fly[4] + Vector3(0, -.004, -float(s.bill))]
	var bill_stand := [neck_stand[4], neck_stand[4] + Vector3(0, -.012, -float(s.bill))]
	b.tube(bill_fly, bill_stand, [Vector2(h * .42, h * .36), Vector2(.003, .003)], [s.c_bill], [1.0, 1.0], 4)
	# Legs: trailing behind in flight, down to the ground standing.
	for side in [-1.0, 1.0]:
		var hip := Vector3(side * r * .4, -r * .45, len * .12)
		var foot_fly := hip + Vector3(0, -.01, len * .42 + float(s.leg) * .85)
		var hs: Vector3 = st * hip
		var foot_stand := Vector3(hs.x, 0, hs.z + .01)
		var lr := maxf(.006, r * .09)
		b.tube([hip, foot_fly], [hs, foot_stand], [Vector2(lr, lr), Vector2(lr, lr)], [s.c_leg], [], 3)
	# Tail: a flat fan.
	var tw := r * 1.3
	var t0 := Vector3(0, .004, len * .42)
	var tail := [t0 + Vector3(-r * .4, 0, 0), t0 + Vector3(r * .4, 0, 0), t0 + Vector3(-tw, 0, float(s.tail) + len * .1), t0 + Vector3(tw, 0, float(s.tail) + len * .1)]
	var tail_stand := []
	for p: Vector3 in tail: tail_stand.append(st * p)
	b.panel(tail, tail_stand, [s.c_body, s.c_body, s.c_tip.lerp(s.c_body, .4), s.c_tip.lerp(s.c_body, .4)])
	# Wings: four stations out from the shoulder, leading and trailing edge at each.
	var span: float = s.wing; var chord: float = s.chord
	var wrist := span * .46
	for side in [-1.0, 1.0]:
		var shoulder := Vector3(side * r * .55, r * .35, -len * .22)
		var a := []; var st_pose := []; var colours := []; var wing := []
		var stations := [[0.0, 1.0, 0.0], [wrist, .95, -.02], [span * .8, .7, .02], [span, .22, .09]]
		for k in stations.size():
			var d: float = stations[k][0]; var c: float = chord * float(stations[k][1]); var sweep: float = span * float(stations[k][2])
			for edge in [-.32, .68]:
				var z: float = c * edge + sweep
				a.append(shoulder + Vector3(side * d, 0, z))
				if float(s.spread) > .5:
					# Held out to dry: half open, drooping a little, in the plane of the back.
					st_pose.append(st * (shoulder + Vector3(side * d * .78, -d * .22, z * .9 + d * .12)))
				else:
					# Folded along the flank: the span runs back along the body, the chord down it.
					var along := d / span
					st_pose.append(st * (shoulder + Vector3(side * (r * .5 + .004 - r * .25 * along), -r * .3 + (edge + .32) * -chord * .32 * (1.0 - along * .6), len * .1 + along * (len * .62 + float(s.tail) * .5))))
				colours.append((s.c_wing as Color).lerp(s.c_tip, smoothstep(.55, 1.0, d / span) if k > 1 else 0.0))
				wing.append(Vector2(maxf(d, .001), wrist))
		b.panel(a, st_pose, colours, wing)
	return b.mesh()

# --- boats ------------------------------------------------------------------------------------
# Boats use the same two poses for what moves on them (a pole, a paddle, the man working it):
# VERTEX pose A, CUSTOM0.xyz pose B, and game/shaders/sky_water_boat.gdshader swings between
# them. Model forward is -Z, y = 0 is the water. COLOR.a under .5 marks a lamp (lit at night).

const TAR := Color(.045, .038, .032)
const PLANK := Color(.105, .072, .046)
const RIM := Color(.16, .11, .065)
const MAT := Color(.27, .20, .10)       # woven palm-leaf and bamboo roofing
const SKIN := Color(.20, .11, .065)

## An open hull lofted from stem to stern: tarred outside, planked inside. `blunt` 0 a
## pointed country boat .. 1 a square-ended punt. Rises `sheer` at the ends.
static func _hull(b: Build, length: float, beam: float, depth: float, freeboard: float, sheer: float, blunt := 0.0, outside := TAR, inside := PLANK, rim := RIM) -> void:
	var first := b.fly.size()
	var n := 10
	for i in n + 1:
		var t := float(i) / n
		var z := (t - .5) * length
		var k := maxf(pow(sin(PI * t), .55), blunt)
		if i == 0 or i == n: k = maxf(blunt, .03)
		var w := beam * .5 * k
		var d := depth * (.4 + .6 * k)
		var g := freeboard + sheer * pow(absf(2.0 * t - 1.0), 2.2)
		var ring := [Vector3(-w, g, z), Vector3(-w * .74, g - d * .78, z), Vector3(0, g - d, z), Vector3(w * .74, g - d * .78, z), Vector3(w, g, z),
			Vector3(w * .86, g - .015, z), Vector3(0, g - d * .72, z), Vector3(-w * .86, g - .015, z)]
		var colours := [rim, outside, outside, outside, rim, inside, inside, inside]
		for j in 8: b.point(ring[j], ring[j], colours[j])
	for i in n:
		for j in 8:
			var j2 := (j + 1) % 8
			b.quad(first + i * 8 + j, first + (i + 1) * 8 + j, first + (i + 1) * 8 + j2, first + i * 8 + j2)

static func _box(b: Build, centre: Vector3, size: Vector3, colour: Color, top := Color(-1, 0, 0)) -> void:
	var h := size * .5
	var first := b.fly.size()
	for y in [-1.0, 1.0]:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := centre + Vector3(corner.x * h.x, y * h.y, corner.y * h.z)
			b.point(p, p, top if (y > 0 and top.r >= 0.0) else colour)
	for j in 4:
		var j2 := (j + 1) % 4
		b.quad(first + j, first + 4 + j, first + 4 + j2, first + j2)
	b.quad(first + 4, first + 7, first + 6, first + 5)

## A curved roof of matting over hoops, from z0 to z1.
static func _arch(b: Build, z0: float, z1: float, width: float, base: float, height: float, colour: Color, dark: Color) -> void:
	var first := b.fly.size()
	var steps := 6
	for end in [z0, z1]:
		for i in steps + 1:
			var a := PI * float(i) / steps
			var p := Vector3(-cos(a) * width * .5, base + sin(a) * height, end)
			b.point(p, p, colour.lerp(dark, .35 * absf(cos(a))))
	for i in steps:
		b.quad(first + i, first + i + 1, first + steps + 1 + i + 1, first + steps + 1 + i)
	# The ends: dark openings.
	for e in 2:
		var o := first + e * (steps + 1)
		var c := b.point(Vector3(0, base, z0 if e == 0 else z1), Vector3(0, base, z0 if e == 0 else z1), dark)
		for i in steps: b.tri(c, o + i, o + i + 1)

## A man working: `seat` the height of his hips (.9 standing on the bottom boards, .35
## sitting), the hands' places in both poses, and what he holds between them and `tip_a/b`.
static func _man(b: Build, feet: Vector3, seat: float, lean_a: Vector3, lean_b: Vector3, hand_a: Vector3, hand_b: Vector3, tip_a: Vector3, tip_b: Vector3, top: Color, cloth: Color, blade := 0.0) -> void:
	var hip := feet + Vector3(0, seat, 0)
	if seat > .6:
		b.tube([feet, hip], [feet, hip], [Vector2(.15, .12), Vector2(.18, .14)], [cloth], [], 5)
	else:
		# Sitting: the thighs forward along the thwart.
		b.tube([hip + Vector3(0, -.02, -.42), hip], [hip + Vector3(0, -.02, -.42), hip], [Vector2(.13, .08), Vector2(.15, .11)], [cloth], [], 5)
	var sa := hip + Vector3(0, .5, 0) + lean_a; var sb := hip + Vector3(0, .5, 0) + lean_b
	b.tube([hip, sa], [hip, sb], [Vector2(.17, .12), Vector2(.20, .11)], [top], [], 5)
	var ha := sa + (sa - hip).normalized() * .2; var hb := sb + (sb - hip).normalized() * .2
	b.tube([sa, sa.lerp(ha, .45), ha, ha + (ha - sa) * .45], [sb, sb.lerp(hb, .45), hb, hb + (hb - sb) * .45],
		[Vector2(.055, .055), Vector2(.10, .11), Vector2(.10, .11), Vector2(.035, .035)], [SKIN, SKIN, Color(.03, .03, .03), Color(.03, .03, .03)], [], 5)
	for side in [-1.0, 1.0]:
		var off := Vector3(side * .20, -.03, 0)
		b.tube([sa + off, hand_a + Vector3(side * .05, 0, 0)], [sb + off, hand_b + Vector3(side * .05, 0, 0)], [Vector2(.055, .055), Vector2(.04, .04)], [SKIN], [], 4)
	# The pole or paddle through the hands.
	var up_a := hand_a + (hand_a - tip_a).normalized() * .55; var up_b := hand_b + (hand_b - tip_b).normalized() * .55
	b.tube([up_a, tip_a], [up_b, tip_b], [Vector2(.022, .022), Vector2(.02, .02)], [Color(.33, .26, .14)], [], 4)
	if blade > 0.0:
		var da := (tip_a - hand_a).normalized(); var db := (tip_b - hand_b).normalized()
		b.tube([tip_a - da * blade, tip_a], [tip_b - db * blade, tip_b], [Vector2(.07, .012), Vector2(.09, .012)], [Color(.30, .22, .12)], [], 4)

static func _lamp(b: Build, at: Vector3) -> void:
	var first := b.fly.size()
	for p in [at + Vector3(-.06, 0, 0), at + Vector3(.06, 0, 0), at + Vector3(0, .12, 0), at + Vector3(0, 0, -.06), at + Vector3(0, 0, .06)]:
		b.point(p, p, Color(1.0, .72, .32, 0.0))
	b.tri(first, first + 1, first + 2); b.tri(first + 3, first + 4, first + 2)
	# Its light seen from far: a small disc the shader turns to the eye and keeps a few
	# pixels wide at night (every corner sits at the lamp; UV is the way out from it).
	var glow := Color(1.0, .72, .32, .25)
	var centre := b.point(at + Vector3(0, .06, 0), at + Vector3(0, .06, 0), glow)
	var rim := b.fly.size()
	for k in 6:
		var a := TAU * k / 6.0
		b.point(at + Vector3(0, .06, 0), at + Vector3(0, .06, 0), glow, Vector2(cos(a), sin(a)))
	for k in 6: b.tri(centre, rim + k, rim + (k + 1) % 6)

## The boats. `turn`: the radius they come about on; `speed` m/s; `stroke` seconds a stroke.
const BOATS := {
	"vallam": {length = 8.5, turn = 5.0, speed = .9, stroke = 4.2, surge = .5, range = 600.0},
	"canoe": {length = 4.6, turn = 3.0, speed = 1.3, stroke = 1.9, surge = .25, range = 450.0},
	"houseboat": {length = 21.0, turn = 16.0, speed = 1.7, stroke = 0.0, surge = 0.0, range = 1100.0},
	"ferry": {length = 17.0, turn = 14.0, speed = 3.4, stroke = 0.0, surge = 0.0, range = 1100.0},
	# A canoe lying to with a man on his feet casting a round net (veesu vala): never under way.
	"caster": {length = 4.6, turn = 3.0, speed = 0.0, stroke = 1.9, surge = 0.0, range = 450.0, wake = false},
	# A canoe made fast to a pole at the bank, nobody aboard: it only rocks.
	"moored": {length = 4.6, turn = 3.0, speed = 0.0, stroke = 0.0, surge = 0.0, range = 380.0, wake = false},
	# Not a boat, but it keeps a beat like one: a raft of ducks paddling across the water.
	"ducks": {length = 7.0, turn = 5.0, speed = .42, stroke = 2.6, surge = .15, range = 300.0, wake = false},
}

static func boat(kind: String) -> ArrayMesh:
	var b := Build.new()
	match kind:
		"vallam":
			# A country boat poled along the shallows: the man stands aft, a load of coir or sand amidships.
			_hull(b, 8.5, 1.25, .55, .34, .42)
			_box(b, Vector3(0, .26, -.6), Vector3(.8, .3, 2.6), Color(.20, .17, .12), Color(.27, .24, .17))
			_man(b, Vector3(0, .12, 2.6), .9, Vector3(0, 0, -.06), Vector3(0, -.05, .30),
				Vector3(.32, 1.35, 2.45), Vector3(.32, 1.02, 3.05), Vector3(.75, -1.1, 3.3), Vector3(.75, -1.1, 5.2),
				SKIN, Color(.62, .60, .55))
			_lamp(b, Vector3(0, .62, -3.6))
		"canoe":
			# A dugout with one man paddling from the stern, his net heaped forward.
			_hull(b, 4.6, .78, .36, .22, .16)
			_box(b, Vector3(0, .17, -.9), Vector3(.5, .14, .9), Color(.13, .16, .19), Color(.19, .23, .26))
			_man(b, Vector3(0, .06, 1.25), .32, Vector3(0, 0, -.10), Vector3(0, -.03, .10),
				Vector3(.38, .62, .95), Vector3(.40, .55, 1.5), Vector3(.55, -.35, .55), Vector3(.55, -.3, 1.95),
				SKIN, Color(.16, .25, .42), .45)
			_lamp(b, Vector3(0, .42, -1.9))
		"houseboat":
			# A kettuvallam fitted out for visitors: matting roof on hoops, an open deck forward
			# under an awning, windows along the sides, the wheel at the bow.
			_hull(b, 21.0, 4.1, 1.2, .62, .9, .12, TAR, PLANK, Color(.30, .20, .11))
			_box(b, Vector3(0, .58, .8), Vector3(3.5, .1, 15.5), PLANK)
			_box(b, Vector3(0, 1.45, 2.4), Vector3(3.45, 1.7, 11.5), Color(.30, .22, .12), MAT)
			_arch(b, -3.5, 8.3, 3.7, 2.25, 1.05, MAT, Color(.20, .15, .08))
			_arch(b, -8.2, -3.5, 3.4, 2.05, .7, MAT.lightened(.08), Color(.08, .06, .04))
			for side in [-1.0, 1.0]:
				for i in 5:
					_box(b, Vector3(side * 1.735, 1.55, -2.2 + i * 2.2), Vector3(.03, .62, 1.25), Color(.05, .06, .07))
				for z in [-8.0, -3.6]:
					_box(b, Vector3(side * 1.55, 1.3, z), Vector3(.09, 1.5, .09), PLANK)
			_lamp(b, Vector3(0, 2.0, -7.6)); _lamp(b, Vector3(0, 2.3, 8.4))
		"ferry":
			# A water-transport boat: a long white hull with a blue band, an open-sided
			# cabin under a flat roof, the wheelhouse forward.
			_hull(b, 17.0, 3.5, 1.1, .75, .25, .2, Color(.80, .80, .76), Color(.45, .45, .42), Color(.10, .22, .45))
			_box(b, Vector3(0, .72, .3), Vector3(3.1, .1, 14.0), Color(.40, .40, .38))
			_box(b, Vector3(0, 1.05, .9), Vector3(3.2, .62, 11.0), Color(.82, .82, .78))
			_box(b, Vector3(0, 2.38, .9), Vector3(3.5, .1, 11.8), Color(.78, .78, .74), Color(.70, .70, .66))
			for side in [-1.0, 1.0]:
				for i in 6:
					_box(b, Vector3(side * 1.55, 1.85, -4.3 + i * 2.1), Vector3(.08, 1.0, .08), Color(.75, .75, .72))
				_box(b, Vector3(side * 1.56, 1.9, .9), Vector3(.02, .7, 10.4), Color(.06, .07, .08))
			_box(b, Vector3(0, 1.75, -5.9), Vector3(2.5, 1.9, 2.0), Color(.82, .82, .78), Color(.10, .22, .45))
			_box(b, Vector3(0, 2.1, -6.92), Vector3(2.1, .7, .03), Color(.05, .07, .09))
			_lamp(b, Vector3(0, 2.9, -5.9)); _lamp(b, Vector3(0, 1.3, 7.9))
		"caster":
			# The second pose is the throw: the man swung forward, the net (a bundle at his
			# hands in the first) opened to a ring and down on the water ahead of the bow.
			_hull(b, 4.6, .78, .36, .22, .16)
			var hands_a := Vector3(-.22, 1.0, .55); var hands_b := Vector3(.05, 1.25, -.35)
			_man(b, Vector3(0, .06, .5), .9, Vector3(-.06, 0, .10), Vector3(.04, -.03, -.22),
				hands_a, hands_b, hands_a + Vector3(0, -.3, .1), hands_b + Vector3(0, .05, -.5),
				SKIN, Color(.30, .11, .08))
			# The net: a hub and two rings of twelve, the outer weighted rim darker.
			var net := Color(.36, .39, .36); var rim := Color(.17, .18, .17)
			var throw := Vector3(.1, .12, -4.4)
			# Drawn as its cords, not as a cloth: twelve spokes from the hub and two rings.
			var hub_a := hands_a + Vector3(0, -.25, .05); var hub_b := throw + Vector3(0, .16, 0)
			var ring_a := []; var ring_b := []
			for ring in 2:
				for k in 12:
					var a := TAU * k / 12.0
					var r := 0.75 if ring == 0 else 1.45
					ring_a.append(hands_a + Vector3(cos(a) * .05, -.3 - ring * .25, sin(a) * .05 + .05))
					ring_b.append(throw + Vector3(cos(a) * r, .0 - ring * .08, sin(a) * r))
			for k in 12:
				var k2 := (k + 1) % 12
				var a := TAU * k / 12.0
				var w := Vector3(-sin(a), 0, cos(a)) * .035
				# A spoke: hub, inner ring, rim.
				b.panel([hub_a - w, hub_a + w, ring_a[k] - w, ring_a[k] + w, ring_a[12 + k] - w, ring_a[12 + k] + w],
					[hub_b - w, hub_b + w, ring_b[k] - w, ring_b[k] + w, ring_b[12 + k] - w, ring_b[12 + k] + w], [net])
				# The rings' cords between this spoke and the next.
				for ring in 2:
					var up := Vector3(0, .05 if ring == 0 else .09, 0)
					b.panel([ring_a[ring * 12 + k], ring_a[ring * 12 + k] + up, ring_a[ring * 12 + k2], ring_a[ring * 12 + k2] + up],
						[ring_b[ring * 12 + k], ring_b[ring * 12 + k] + up, ring_b[ring * 12 + k2], ring_b[ring * 12 + k2] + up], [net if ring == 0 else rim])
			_lamp(b, Vector3(0, .42, -1.9))
		"moored":
			_hull(b, 4.6, .78, .36, .22, .16)
			_box(b, Vector3(0, .17, .5), Vector3(.5, .14, 1.1), Color(.13, .16, .19), Color(.19, .23, .26))
			# The paddle laid along the thwarts, the pole it is tied to at the bow, the rope.
			b.tube([Vector3(.12, .24, -1.2), Vector3(.14, .24, .9)], [Vector3(.12, .24, -1.2), Vector3(.14, .24, .9)], [Vector2(.02, .02), Vector2(.05, .012)], [Color(.30, .22, .12)], [], 4)
			b.tube([Vector3(.25, -.6, -2.75), Vector3(.22, 1.5, -2.7)], [Vector3(.25, -.6, -2.75), Vector3(.22, 1.5, -2.7)], [Vector2(.035, .035), Vector2(.028, .028)], [Color(.16, .13, .10)], [], 4)
			b.tube([Vector3(0, .36, -2.2), Vector3(.22, .5, -2.7)], [Vector3(0, .36, -2.2), Vector3(.22, .5, -2.7)], [Vector2(.012, .012), Vector2(.012, .012)], [Color(.45, .40, .30)], [], 3)
		"ducks":
			# Thirty-odd ducks swimming in a loose raft, mostly brown, a few white. The second
			# pose shifts each a little and dips some heads, so the raft works as it goes.
			for i in 34:
				var hx := fposmod(sin(i * 12.9898) * 43758.5453, 1.0); var hz := fposmod(sin(i * 78.233) * 43758.5453, 1.0)
				var hk := fposmod(sin(i * 39.425) * 43758.5453, 1.0)
				var at := Vector3((hx - .5) * 3.2 * (1.0 - hz * .5), 0, (hz - .5) * 7.0)
				var to := at + Vector3((hk - .5) * .3, 0, (hx - .5) * .5)
				var body := Color(.86, .85, .80) if hk > .8 else Color(.20, .14, .09).lerp(Color(.34, .25, .15), hx)
				var head := body if hk > .8 else Color(.10, .09, .07)
				var s := lerpf(.85, 1.1, hz)
				b.tube([at + Vector3(0, .05, .17) * s, at + Vector3(0, .06, 0) * s, at + Vector3(0, .07, -.15) * s],
					[to + Vector3(0, .05, .17) * s, to + Vector3(0, .06, 0) * s, to + Vector3(0, .07, -.15) * s],
					[Vector2(.03, .04), Vector2(.085, .07), Vector2(.05, .05)], [body], [], 5)
				var dip := Vector3(0, -.12, -.06) if hk < .3 else Vector3.ZERO
				b.tube([at + Vector3(0, .09, -.14) * s, at + Vector3(0, .22, -.17) * s, at + Vector3(0, .235, -.25) * s],
					[to + Vector3(0, .09, -.14) * s, to + (Vector3(0, .22, -.17) + dip) * s, to + (Vector3(0, .235, -.25) + dip * 1.3) * s],
					[Vector2(.03, .03), Vector2(.036, .036), Vector2(.012, .01)], [head, head, Color(.45, .36, .12)], [], 4)
	return b.mesh()

## The water a boat turns over: two lines of foam trailing from the bow in a V and the
## churned strip astern, flat on the water. COLOR.a fades it out; UV.x runs along it.
static func wake(length: float, beam: float) -> ArrayMesh:
	var b := Build.new()
	var bow := -length * .42
	for side in [-1.0, 1.0]:
		var a := []; var colours := []
		for i in 7:
			var t := float(i) / 6.0
			var z := bow + t * length * 2.6
			var x: float = side * (beam * .5 * minf(1.0, t * 3.0) + t * length * .62)
			var w := .10 + t * .45
			a.append(Vector3(x - side * w * .2, .03, z)); a.append(Vector3(x + side * w, .03, z + w * .6))
			var fade := (1.0 - t) * minf(1.0, t * 6.0)
			colours.append(Color(1, 1, 1, fade)); colours.append(Color(1, 1, 1, 0.0))
		b.panel(a, a, colours)
	var a := []; var colours := []
	for i in 6:
		var t := float(i) / 5.0
		var z := length * .45 + t * length * 2.2
		var w := beam * (.22 + .3 * t)
		a.append(Vector3(-w, .03, z)); a.append(Vector3(w, .03, z))
		colours.append(Color(1, 1, 1, (1.0 - t) * .5)); colours.append(Color(1, 1, 1, (1.0 - t) * .5))
	b.panel(a, a, colours)
	return b.mesh()

# --- the far aircraft ------------------------------------------------------------------------

## An airliner 38 m long with its contrail and lamps, for game/shaders/sky_water_aircraft.gdshader.
## Drawn from 9.5 km and more, so a few panels: seen from below it is a cross.
static func aircraft() -> ArrayMesh:
	var v := PackedVector3Array(); var c := PackedColorArray(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var idx := PackedInt32Array()
	var quad := func(a: Vector3, b: Vector3, d: Vector3, e: Vector3, colour: Color, u0: Vector2, u1: Vector2) -> void:
		var first := v.size()
		v.append_array([a, b, d, e])
		for i in 4: c.append(colour)
		uv.append_array([Vector2(u0.x, u0.y), Vector2(u0.x, u1.y), Vector2(u1.x, u1.y), Vector2(u1.x, u0.y)])
		uv2.append_array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)])
		idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var body := Color(1, 1, 1, 1.0)
	# Fuselage (seen from below and from the side), swept wings, tailplane.
	quad.call(Vector3(-2.2, 0, -19), Vector3(2.2, 0, -19), Vector3(2.2, 0, 19), Vector3(-2.2, 0, 19), body, Vector2.ZERO, Vector2.ONE)
	quad.call(Vector3(0, -2.2, -19), Vector3(0, 2.2, -19), Vector3(0, 2.2, 19), Vector3(0, -2.2, 19), body, Vector2.ZERO, Vector2.ONE)
	for side in [-1.0, 1.0]:
		quad.call(Vector3(side * 2, 0, -4), Vector3(side * 18, 0, 6), Vector3(side * 18, 0, 9), Vector3(side * 2, 0, 5), body, Vector2.ZERO, Vector2.ONE)
		quad.call(Vector3(side * 1, 0, 14), Vector3(side * 7, 0, 18), Vector3(side * 7, 0, 20), Vector3(side * 1, 0, 19), body, Vector2.ZERO, Vector2.ONE)
		# The contrail from each side's engines, 14 km long, the two soon one.
		var trail := Color(1, 1, 1, .75)
		var n := 8
		for i in n:
			var t0 := float(i) / n; var t1 := float(i + 1) / n
			var z0 := 30.0 + pow(t0, 1.6) * 14000.0; var z1 := 30.0 + pow(t1, 1.6) * 14000.0
			var w0 := 9.0 + t0 * 60.0; var w1 := 9.0 + t1 * 60.0
			var x0: float = side * maxf(0.0, 8.0 - t0 * 40.0); var x1: float = side * maxf(0.0, 8.0 - t1 * 40.0)
			quad.call(Vector3(x0 - w0, 0, z0), Vector3(x0 + w0, 0, z0), Vector3(x1 + w1, 0, z1), Vector3(x1 - w1, 0, z1), trail, Vector2(t0, 0), Vector2(t1, 1))
	# Lamps, each a cross of two panels 60 m wide (a pixel or two from the ground): red
	# to port, green to starboard, the red beacon under the belly, the white strobes.
	for lamp in [[Vector3(-18, 0, 8), Color(1, .12, .08, 0), 0.0], [Vector3(18, 0, 8), Color(.1, 1, .25, 0), 0.0],
			[Vector3(0, -2, 0), Color(1, .1, .06, 0), .5], [Vector3(-18, 0, 9), Color(1, 1, 1, 0), 1.0], [Vector3(18, 0, 9), Color(1, 1, 1, 0), 1.0], [Vector3(0, 0, 19), Color(1, 1, 1, 0), 1.0]]:
		var at: Vector3 = lamp[0]; var colour: Color = lamp[1]; var beat := Vector2(0, float(lamp[2]))
		var r := 48.0
		quad.call(at + Vector3(-r, 0, -r), at + Vector3(r, 0, -r), at + Vector3(r, 0, r), at + Vector3(-r, 0, r), colour, beat, beat)
		quad.call(at + Vector3(-r, -r, 0), at + Vector3(r, -r, 0), at + Vector3(r, r, 0), at + Vector3(-r, r, 0), colour, beat, beat)
		quad.call(at + Vector3(0, -r, -r), at + Vector3(0, r, -r), at + Vector3(0, r, r), at + Vector3(0, -r, r), colour, beat, beat)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

# --- water lilies ----------------------------------------------------------------------------

## A patch of water lilies about 4 m by 3 m: round pads flat on the water, each with its
## notch, and a few pink and white flowers standing a hand over them. Plain vertex colours.
static func lily_patch() -> ArrayMesh:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var idx := PackedInt32Array()
	for i in 24:
		var hx := fposmod(sin(i * 12.9898) * 43758.5453, 1.0); var hz := fposmod(sin(i * 78.233) * 43758.5453, 1.0)
		var hk := fposmod(sin(i * 39.425) * 43758.5453, 1.0)
		var at := Vector3((hx - .5) * 4.0, .012 + hk * .01, (hz - .5) * 3.0)
		var r := lerpf(.20, .42, hk)
		var green := Color(.07, .20, .06).lerp(Color(.13, .27, .07), hx)
		var first := v.size()
		v.append(at); n.append(Vector3.UP); c.append(green.darkened(.15))
		# Seven of eight wedges: the eighth is the pad's notch.
		for k in 8:
			var a := TAU * (k + hz) / 8.0
			v.append(at + Vector3(cos(a), 0, sin(a)) * r); n.append(Vector3.UP); c.append(green)
		for k in 7: idx.append_array([first, first + 2 + k, first + 1 + k])
		if i % 5 == 0:
			# A flower: a cup of six petals on a short stalk.
			var petal := Color(.86, .45, .58) if hk > .4 else Color(.90, .88, .84)
			var base := at + Vector3(r * .5, .10, r * .3)
			var f := v.size()
			v.append(base); n.append(Vector3.UP); c.append(Color(.80, .70, .25))
			for k in 6:
				var a := TAU * k / 6.0
				v.append(base + Vector3(cos(a) * .075, .07, sin(a) * .075)); n.append(Vector3(cos(a), .6, sin(a)).normalized()); c.append(petal)
			for k in 6:
				idx.append_array([f, f + 1 + (k + 1) % 6, f + 1 + k])
				idx.append_array([f, f + 1 + k, f + 1 + (k + 1) % 6])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

# --- butterflies and dragonflies ---------------------------------------------------------------

## A pair of wings and a body, a unit across, for game/shaders/sky_water_flutter.gdshader:
## each wing two lobes out along +-X (UV.x 1), the body a sliver along Z (UV.x 0).
static func flutterer() -> ArrayMesh:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array()
	for side in [-1.0, 1.0]:
		var first := v.size()
		# Fore wing and hind wing as one fan from the root.
		for p in [Vector3(0, 0, 0), Vector3(side * .55, 0, -.75), Vector3(side * 1.0, 0, -.45), Vector3(side * .9, 0, .1), Vector3(side * .6, 0, .6), Vector3(side * .15, 0, .45)]:
			v.append(p); n.append(Vector3.UP); uv.append(Vector2(1, 0))
		for k in 4: idx.append_array([first, first + 1 + k, first + 2 + k])
	var body := v.size()
	for p in [Vector3(-.05, .01, -.55), Vector3(.05, .01, -.55), Vector3(.04, .01, .75), Vector3(-.04, .01, .75)]:
		v.append(p); n.append(Vector3.UP); uv.append(Vector2(0, 0))
	idx.append_array([body, body + 1, body + 2, body, body + 2, body + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
