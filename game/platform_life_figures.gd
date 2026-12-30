extends RefCounted
## The working people of a platform as figures (docs/platform-life.md): the station master in
## whites, licensed porters in red, sellers. They are the railway's MPFB people
## (game/passenger_figures.gd) under a material of their own: other colours, a left arm that
## hangs still because it carries something, and another way of holding the right arm up
## (the shader's hold_pose: the master holds his flag out, a porter steadies the load on his head).
##
## Where there are new people (game/passenger_people.gd) for them they are those, the same pieces the passengers are drawn
## with, under materials of their own (WORKERS); the figures above only stand in for whoever has no clothes yet.
const Figures := preload("res://game/passenger_figures.gd")
const People := preload("res://game/passenger_people.gd")
const Motion := preload("res://game/passenger_motion.gd")

## The same as new people. role: of passenger_people.gd ROLES ("": what the plan calls them). upper, lower, wrap: the colours of
## the shirt, the trousers or the mundu, as an outfit's "sets" have them (not given: the outfit's own); hold: the clip of the right
## arm that shows or steadies something (tools/blender/people/poses.py); carry: that of the arms `free` has at 0, whose hands are full;
## fit: the outfit, whatever the role has; bareheaded: of that age and with nothing on the head; stand: the pose set they stand in, for whoever has something in the hand; wears: shares, as an outfit's.
const WORKERS := {
	staff = {role = "man_office", fit = "fit_shirt_office01", upper = [["shirt_plain", "eeeeea"], ["shirt_plain", "f2f2ee"]], lower = [["twill", "e6e4da"], ["twill", "ecebe4"]], hold = "arm_flag", bareheaded = "middle", wears = {bag = 0.0, watch = 1.0, towel = 0.0}},
	points = {role = "worker", fit = "fit_shirt_office01", upper = [["shirt_plain", "a8986a"], ["shirt_plain", "9d8d61"], ["shirt_plain", "b0a077"]], lower = [["twill", "7f7049"], ["twill", "87784f"], ["twill", "746644"]], hold = "arm_flag", wears = {bag = 0.0, towel = 0.0}},
	porter = {role = "porter", upper = [["shirt_plain", "8e211c"], ["shirt_plain", "7f1d19"], ["shirt_plain", "99281f"]], lower = [["twill", "2d3f6b"], ["twill", "4a3a30"], ["twill", "33415a"]],
		wrap = [["lungi_check", "4a5a78"], ["mundu_line", "e9e1cc"], ["lungi_check", "6e4a3a"]], hold = "arm_load", wears = {bag = 0.0, towel = .5, watch = .3}},
	sweeper = {role = "worker", upper = [["shirt_plain", "2f6b57"], ["shirt_plain", "35735c"]], lower = [["twill", "2c3a4a"], ["twill", "28343f"]], carry = "arm_sweep", free = Vector2.ZERO, stand = "stand_loose", wears = {bag = 0.0, watch = .2}},
	waver = {role = "", hold = "arm_wave"},
	vendor = {role = "", hold = "arm_load", free = Vector2(0, 1), stand = "stand_loose", wears = {bag = 0.0}},
}
## Whoever of a plan's roles carries his wares on the head has both arms for them.
const BASKET := "basket"

static func _worker(variant: String) -> Dictionary: return WORKERS["vendor"].merged({free = Vector2.ONE, stand = ""}, true) if variant == BASKET else WORKERS[variant]

## The names of what `id` is drawn with, [head, outfit, loose hair] of the new people; empty: the figure above.
static func pieces(person: String, variant: String, id: int) -> Array:
	var role: String = _worker(variant).role if variant != "" else ""
	if variant == "sweeper" and person.begins_with("woman"): role = person
	if role == "": role = person
	var found: Array = People.cast(role, id, false)
	if variant != "" and _worker(variant).has("bareheaded"):
		# (The station master is of the age for it, and wears no cap of his own.)
		for k in 60:
			var head: Dictionary = People.info(found[0]) if not found.is_empty() else {}
			if found.is_empty() or (head.get("age", "") == _worker(variant).bareheaded and head.get("hair", "") != "cap"): break
			found = People.cast(role, id + k * 7 + 1, false)
	if variant != "" and not found.is_empty() and People.exists(_worker(variant).get("fit", "")): found = [found[0], _worker(variant).fit]
	return People.with_cut(found)

## One of those pieces as `variant` wears it, as passenger_people.gd piece() gives it.
static func piece(name: String, variant: String) -> Dictionary:
	if variant == "": return People.piece(name)
	return People.variant(name, variant, func(material: ShaderMaterial, about: Dictionary): _dress(material, about, _worker(variant), name.begins_with("fit_")))

static func _dress(material: ShaderMaterial, about: Dictionary, as_: Dictionary, clothes: bool) -> void:
	var sex: String = about.get("sex", "m")
	Motion.busy(material, sex, as_.get("hold", ""), as_.get("carry", ""), as_.get("free", Vector2.ONE), as_.get("stand", ""))
	if not clothes: return
	if as_.has("wears"): People._wears(material, about.merged({wears = (about.get("wears", {}) as Dictionary).merged(as_.wears, true)}, true))
	if not as_.has("upper"): return
	var own: Array = about.get("sets", [{}]); var sets := []
	var below: Array = as_.get("wrap", []) if about.get("skirted", false) else (as_.lower if sex == "m" else [])
	for i in as_.upper.size():
		var set_: Dictionary = own[i % own.size()].duplicate()
		set_.a = as_.upper[i]
		if not below.is_empty(): set_.b = below[i % below.size()]
		sets.append(set_)
	People._cloth(material, {sets = sets})

## Before the journey (passenger_crowd.gd setup(), all pieces are read): every material a station may ask for, so that none is made on the way.
static func prepare() -> void:
	if not People.any(): return
	for variant: String in WORKERS.keys() + [BASKET]:
		var roles: Array = {staff = ["man_office"], points = ["worker"], porter = ["porter"], sweeper = ["worker", "woman_churidar"], waver = ["woman_churidar", "man_mundu", "man_trousers"], vendor = ["man_mundu", "man_trousers"], basket = ["man_mundu", "man_trousers"]}[variant]
		for role: String in roles:
			for name: String in People.of_role(role): piece(name, variant)
		if People.exists(_worker(variant).get("fit", "")): piece(_worker(variant).fit, variant)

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
