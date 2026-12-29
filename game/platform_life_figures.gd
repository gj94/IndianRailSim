extends RefCounted
## The working people of a platform as figures (docs/platform-life.md): the station master in
## whites, licensed porters in red, sellers. They are the railway's MPFB people
## (game/passenger_figures.gd) under a material of their own: other colours, a left arm that
## hangs still because it carries something, and another way of holding the right arm up
## (the shader's hold_pose: the master holds his flag out, a porter steadies the load on his head).
const Figures := preload("res://game/passenger_figures.gd")

## hold: shoulder flexion, abduction, twist, elbow flexion (radians), as the shader's hold_pose.
const VARIANTS := {
	staff = {upper = ["f2f2ee"], lower = ["ecebe4", "ecebe4", "ecebe4", "e6e4da"], hold = Vector4(1.22, .30, 0.0, .22), wears = Vector4(.5, 1.0, 0.0, 0.0)},
	points = {upper = ["b7a678", "ac9c70", "bfae82"], lower = ["8c7d55", "857650", "93845c"], hold = Vector4(1.22, .30, 0.0, .22), wears = Vector4(.1, .6, 0.0, 0.0)},
	porter = {upper = ["b3221c", "a81e1a", "bf2a20", "9c1c18"], lower = ["2d3f6b", "3a4a5e", "6e6248", "27365c", "4a3a30", "2d3f6b", "55402c", "33415a"],
		arm_free = Vector2(0, 1), hold = Vector4(2.5, .2, 0.0, .8), wears = Vector4(0.0, .3, 0.0, .6)},
	sweeper = {upper = ["2f6b57", "2a5f4f", "35735c"], lower = ["2c3a4a", "33414f", "28343f"], arm_free = Vector2(0, 1), hold = Vector4(2.5, .2, 0.0, .8), wears = Vector4(.1, .2, 0.0, 0.0)},
	waver = {hold = Vector4(2.5, .2, 0.0, .8)},
	vendor = {arm_free = Vector2(0, 1), hold = Vector4(2.5, .2, 0.0, .8), wears = Vector4(.1, .4, 0.0, .35)},
}
const DEFAULT_HOLD := Vector4(.3, 0.0, 0.0, 1.95)
## The trunk's forward lean standing (the shader's `lean`): the hands and the head go with it.
const LEAN := .085

## {meshes, material, pose, info} for `person` ("man_mundu") as `variant` ("" = as everybody). Main thread.
static func figure(person: String, variant: String) -> Dictionary:
	var kind := Figures.kind(person, false)
	if variant == "": return Figures.figure(kind)
	return Figures.variant(kind, variant, VARIANTS[variant])

static func hold_of(variant: String) -> Vector4:
	return VARIANTS[variant].hold if variant != "" else DEFAULT_HOLD

## Where a hand is, in the person's own space (feet at the origin, facing -Z, +X their right),
## with the arm turned by `arm` (flexion, abduction, twist, elbow) as the shader turns it;
## `right` picks the hand. Vector4.ZERO is the arm hanging as modelled.
static func hand(fig: Dictionary, person_seed: float, arm: Vector4, right: bool) -> Vector3:
	var pivots: Dictionary = fig.info.get("pivots", {})
	var side := "R" if right else "L"
	var sign := 1.0 if right else -1.0
	var to_mesh: Transform3D = (fig.pose as Transform3D).affine_inverse()
	var joint := func(key: String, fallback: Vector3) -> Vector3:
		var v: Array = pivots.get(key, [fallback.x, fallback.y, fallback.z])
		return to_mesh * Vector3(v[0], v[1], v[2])
	var shoulder: Vector3 = joint.call("shoulder_" + side, Vector3(.18 * sign, 1.4, 0))
	var elbow: Vector3 = joint.call("elbow_" + side, Vector3(.22 * sign, 1.1, 0))
	var wrist: Vector3 = joint.call("wrist_" + side, Vector3(.23 * sign, .86, -.05))
	var hip: Vector3 = (joint.call("hip_L", Vector3(-.1, .9, 0)) + joint.call("hip_R", Vector3(.1, .9, 0))) * .5
	var p: Vector3 = wrist + (wrist - elbow).normalized() * .075
	p = Figures._turn_x(p, elbow, arm.w)
	p = Figures._turn_x(p, shoulder, arm.x)
	var a := sign * arm.y
	var x := p.x - shoulder.x; var y := p.y - shoulder.y
	p = Vector3(shoulder.x + cos(a) * x - sin(a) * y, shoulder.y + sin(a) * x + cos(a) * y, p.z)
	p = Figures._turn_x(p, hip, -LEAN)
	return (fig.pose as Transform3D) * (p * _grow(person_seed))

## The top of the head, leaning as the trunk leans.
static func crown(fig: Dictionary, person_seed: float) -> Vector3:
	var top: float = fig.info.get("godot_max", [0, 1.72, 0])[1]
	return Vector3(0, top * _grow(person_seed).y - .05, -.075)

static func _grow(person_seed: float) -> Vector3:
	var build := .97 + .07 * fposmod(person_seed * 29.9 + .3, 1.0)
	var tall := .965 + .065 * fposmod(person_seed * 71.13 + .37, 1.0)
	return Vector3(build, tall, build)
