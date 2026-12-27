extends RefCounted
## The lamps the water on the windscreen catches at night (game/shaders/glass_water.gdshader):
## signals, station and street lamps, lamps on houses and other trains' headlights, strongest first.
## Looked up five times a second from what the game already keeps; nothing is made or changed.
const SignalAsset := preload("res://game/signal_asset.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const MOST := 12
const REACH := 500.0
const EVERY := 0.2
## Absolute places (the world's coordinates, not the drawn ones, whose origin moves).
var _found := []
var _wait := 0.0
## A lighting group's lamps as packed arrays, made once: [places, colours (a: strength), reach round its origin].
var _packed := {}

## [{at (as drawn), colour, power}] as seen from `eye` (as drawn) looking along `ahead`.
func update(delta: float, game, eye: Vector3, ahead: Vector3, night: float, own_car: Node) -> Array:
	var wv = game.get("wv")
	if wv == null: return []
	var origin: Vector3 = wv.coordinate_origin if "coordinate_origin" in wv else Vector3.ZERO
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		_found = _look(wv, eye + origin, origin, ahead, night, own_car)
	var out := []
	for l: Dictionary in _found: out.append({at = l.at - origin, colour = l.colour, power = l.power})
	return out

func _look(wv, eye: Vector3, origin: Vector3, ahead: Vector3, night: float, own_car: Node) -> Array:
	var found := []
	# Signals, day and night, from the side they show to.
	var signals = wv.get("signal_lamps")
	if signals is Dictionary:
		for sid in signals:
			var lamps: Array = signals[sid]
			if lamps.is_empty() or not is_instance_valid(lamps[0]): continue
			var head := lamps[0] as Node3D
			if not head.is_inside_tree(): continue
			var far := (head.global_position + origin).distance_squared_to(eye)
			if far > REACH * REACH: continue
			var aspect: int = head.get_meta("aspect", -1)
			if aspect < 0: continue
			var lit: int = 2 - clampi(aspect, 0, 2)
			var lens := lamps[lit] as Node3D
			_add(found, eye, ahead, lens.global_position + origin, SignalAsset.COLOURS[lit], 1.5, lens.global_basis.z)
	if night > 0.05:
		var stations = wv.get("night_lights")
		if stations != null:
			var on: float = stations._lamp_level(night)
			for g in stations.groups.size():
				var group: Dictionary = stations.groups[g]
				if group.origin.distance_squared_to(eye) > (REACH + 2500.0) * (REACH + 2500.0): continue
				var lamps: Array = _group(g, group, stations.PLATFORM_LAMP)
				if group.origin.distance_to(eye) > REACH + float(lamps[2]): continue
				var places: PackedVector3Array = lamps[0]
				var colours: PackedColorArray = lamps[1]
				for i in places.size():
					if places[i].distance_squared_to(eye) < REACH * REACH: _add(found, eye, ahead, places[i], colours[i], on * colours[i].a)
		var houses = wv.get("residential_lights")
		if houses != null:
			for slot in houses.slots:
				var light := slot.light as OmniLight3D
				if light.visible: _add(found, eye, ahead, light.global_position + origin, light.light_color, 0.25 * light.light_energy)
	# Another train's headlight, towards you.
	for beam in NightLights.beams:
		if not is_instance_valid(beam) or not beam.is_visible_in_tree() or beam.light_energy <= 0.0: continue
		if own_car != null and own_car.is_ancestor_of(beam): continue
		_add(found, eye, ahead, beam.global_position + origin, beam.light_color, 5.0 * maxf(night, 0.15), -beam.global_basis.z)
	return strongest(found)

func _group(g: int, group: Dictionary, platform: Color) -> Array:
	if _packed.has(g): return _packed[g]
	var places := PackedVector3Array(); var colours := PackedColorArray()
	var reach := 0.0
	for site: Dictionary in group.sites:
		var kind := str(site.get("kind", "canopy"))
		var c: Color = site.get("colour", platform)
		c.a = 1.0 if kind in ["street", "post"] else 0.6
		places.append(site.position); colours.append(c)
		reach = maxf(reach, (site.position as Vector3).distance_to(group.origin))
	_packed[g] = [places, colours, reach]
	return _packed[g]

static func strongest(found: Array) -> Array:
	found.sort_custom(func(a, b): return a.power > b.power)
	return found.slice(0, MOST)

## Keeps a lamp that is ahead of the glass and strong enough there to be seen in it. `towards`: the way
## it shines, for one that shines one way.
static func _add(found: Array, eye: Vector3, ahead: Vector3, at: Vector3, colour: Color, strength: float, towards := Vector3.ZERO) -> void:
	var way := at - eye
	var far := way.length()
	if far > REACH or way.dot(ahead) < 2.0: return
	var power := strength * pow(45.0 / (45.0 + far), 1.4)
	if towards != Vector3.ZERO: power *= smoothstep(0.1, 0.6, -way.dot(towards) / far)
	if power > 0.01: found.append({at = at, colour = colour, power = power})
