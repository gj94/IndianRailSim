extends RefCounted
## Slack running in and out along a hauled rake (docs/ride-dynamics.md). Presentation
## only: the simulation moves the train as one rigid body; this works out how its
## vehicles move against that, a chain of masses joined by couplings with play, so each
## vehicle's jolt as the play is taken up reaches its body (game/vehicle_ride.gd).
##
## In the train's frame (accelerating with it), vehicle k feels: the locomotive's
## traction (on the locomotives only), its own brakes (applied from the front: the brake
## pipe empties at about 250 m/s and each brake cylinder fills over a fraction of a
## second), less its share of the whole train's acceleration; plus the couplings either
## side once their play is taken up (a spring with damping). Uniform forces (gradient,
## running resistance, a fully applied brake) cancel out. The rigid motion is removed
## every step: on average the chain stays where the simulation puts the train.
const BRAKE_PIPE := 250.0 # m/s
const BRAKE_FILL := .25   # s
## Rolling friction of a vehicle against its neighbours' motion (s): settles the chain.
const FRICTION := 1.5
const KICK_MIN := .02     # m/s: slower closings are not heard
const STEP := 1.0 / 120.0

var masses := PackedFloat64Array()   # formation order
var play := .03
var travel := .045
var stiffness := 2.5e6
var solid := 6.0e7
var damping := 1.6e5
var brake_share := .3
## The locomotive's tractive effort builds over this long (s).
const TRACTION_RISE := .8
var order := PackedInt32Array()      # chain position (head first) -> formation index
var cab := 0
var _m := PackedFloat64Array()
var _loco := PackedByteArray()
var _delay := PackedFloat64Array()
var _u := PackedFloat64Array()
var _w := PackedFloat64Array()
var _brake := PackedFloat64Array()
var _pull := 0.0
var _state := PackedInt32Array()     # per coupling: -1 buffing, 0 in its play, 1 drawn
var _free := PackedFloat64Array()    # seconds each coupling has been in its play
var _jolt := PackedFloat64Array()
## Impacts since the reader cleared it: {ahead = chain position of the vehicle ahead of
## the coupling, strength 0..1, kind "run_in" or "run_out"}.
var hits := []
## After a reset (a train appearing, a jump, a change of ends) or fast forward, the chain is
## put straight into the steady state of what the train is doing (drawn out under power,
## buffed up under the brakes, in its play when coasting or standing) for this long, while
## the train's acceleration reading settles: no slack is taken up, no knock is heard.
const SETTLE_TIME := 1.5
var _settling := SETTLE_TIME

func _init(formation_masses: PackedFloat64Array, coupling: Dictionary) -> void:
	masses = formation_masses
	play = float(coupling.play); travel = float(coupling.travel); stiffness = float(coupling.stiffness)
	solid = float(coupling.solid); damping = float(coupling.damping); brake_share = float(coupling.brake_share)

## The vehicles in train order (head first) and how far each is behind the head (m).
func arrange(chain: PackedInt32Array, driven_from: int, backs: PackedFloat64Array = PackedFloat64Array()) -> void:
	order = chain; cab = driven_from
	var n := chain.size()
	_m.resize(n); _loco.resize(n); _delay.resize(n)
	for k in n:
		_m[k] = masses[chain[k]]
		_loco[k] = 1 if masses[chain[k]] > 70000.0 else 0
		var back: float = backs[k] if k < backs.size() else k * 22.0
		_delay[k] = BRAKE_FILL + back / BRAKE_PIPE
	reset()

func reset() -> void:
	var n := order.size()
	_u.resize(n); _u.fill(0.0); _w.resize(n); _w.fill(0.0)
	_brake.resize(n); _brake.fill(0.0); _jolt.resize(n); _jolt.fill(0.0)
	_pull = 0.0
	_state.resize(maxi(n - 1, 0)); _state.fill(0)
	_free.resize(maxi(n - 1, 0)); _free.fill(1.0)
	hits.clear()
	_settling = SETTLE_TIME

## Puts the chain at rest in the steady state of `traction` and `braking`: each coupling
## carries the sum of the net forces on the vehicles ahead of it, and stands drawn or buffed
## by what its gear gives under that force (in the middle of its play with none).
func settle(traction: float, braking: float) -> void:
	var n := order.size()
	if n < 2: return
	var total := 0.0
	var locos := 0.0
	for k in n:
		total += _m[k]
		if _loco[k] == 1: locos += _m[k]
	var share := brake_share if locos > 0.0 else 0.0
	_pull = traction
	var half := play * .5
	var carried := 0.0
	_u[0] = 0.0
	for k in n:
		_brake[k] = braking
		_w[k] = 0.0
		if k == n - 1: break
		carried += _m[k] * (_own(k, traction, braking, total, locos, share) - traction - braking)
		var e := 0.0
		var state := 0
		if absf(carried) > 1.0:
			var f := absf(carried)
			var over := f / stiffness if f <= stiffness * travel else travel + (f - stiffness * travel) / solid
			state = 1 if carried > 0.0 else -1
			e = state * (half + over)
		_state[k] = state
		_free[k] = 0.0 if state != 0 else 1.0
		_u[k + 1] = _u[k] - e
	var centre := 0.0
	for k in n: centre += _m[k] * _u[k]
	centre /= total
	for k in n: _u[k] -= centre
	_jolt.fill(0.0)
	hits.clear()

## Vehicle k's own force per kilogram of the train's weight share (as advance() works it out).
func _own(k: int, pull: float, brake: float, total: float, locos: float, share: float) -> float:
	if _loco[k] == 1: return (pull + share * brake) * total / locos
	return (1.0 - share) * brake * total / (total - locos)

## One frame: `acceleration` the train's (m/s²), `traction` the part the locomotive pulls
## for (>= 0), `braking` the part the brakes give (<= 0). Returns each vehicle's change of
## velocity against the train over the frame (m/s, + towards the head), in chain order.
func advance(delta: float, acceleration: float, traction: float, braking: float, speed: float) -> PackedFloat64Array:
	var n := order.size()
	_jolt.fill(0.0)
	if n < 2 or delta <= 0.0: return _jolt
	if delta > .15:
		# Fast forward: nothing to see. Settled again on the way back to normal speed.
		_settling = SETTLE_TIME
	if _settling > 0.0:
		_settling -= delta
		settle(traction, braking)
		# Standing with nothing pulling or braking, the steady state is the play itself and
		# a start from it is a real one (the ride is not worked out at all while it stands).
		if speed <= 0.0 and traction == 0.0 and braking == 0.0: _settling = 0.0
		return _jolt
	if traction == 0.0 and braking == 0.0 and _pull < 1e-4 and at_rest():
		# Coasting or standing with the chain settled and the brakes off: nothing moves it.
		var off := true
		for k in n:
			if _brake[k] < -1e-4: off = false; break
		if off: return _jolt
	var total := 0.0
	var locos := 0.0
	for k in n:
		total += _m[k]
		if _loco[k] == 1: locos += _m[k]
	var share := brake_share if locos > 0.0 else 0.0
	var count := clampi(ceili(delta / STEP), 1, 18)
	var h := delta / count
	var half := play * .5
	var settle := exp(-h / FRICTION)
	var rise := 1.0 - exp(-h / TRACTION_RISE)
	var force := PackedFloat64Array(); force.resize(n)
	for step in count:
		_pull += (traction - _pull) * rise
		for k in n:
			# Brakes apply and release from the front, each vehicle a little later; the
			# locomotive's own brake at once. Its traction builds up over a moment.
			var own := 0.0
			if _loco[k] == 1:
				_brake[k] += (braking - _brake[k]) * (1.0 - exp(-h / .2))
				own = (_pull + share * _brake[k]) * total / locos
			else:
				_brake[k] += (braking - _brake[k]) * (1.0 - exp(-h / _delay[k]))
				own = (1.0 - share) * _brake[k] * total / (total - locos)
			force[k] = _m[k] * (own - traction - braking)
		for k in n - 1:
			var e := _u[k] - _u[k + 1]
			var rate := _w[k] - _w[k + 1]
			var f := 0.0
			var state := 0
			var over := absf(e) - half
			if over > 0.0:
				state = 1 if e > 0.0 else -1
				# The gear's spring over its travel, then solid.
				var spring := stiffness * minf(over, travel) + solid * maxf(over - travel, 0.0)
				f = maxf(spring + damping * rate, 0.0) if state > 0 else minf(-spring + damping * rate, 0.0)
			if state != 0 and _state[k] == 0 and _free[k] > .1 and absf(rate) > KICK_MIN:
				hits.append({ahead = k, strength = clampf(absf(rate) / .35, 0.0, 1.0), kind = "run_out" if state > 0 else "run_in"})
			if state == 0: _free[k] += h
			else: _free[k] = 0.0
			_state[k] = state
			# Drawn (f > 0) pulls the vehicle ahead back and the one behind on.
			force[k] -= f; force[k + 1] += f
		var mean := 0.0
		for k in n:
			var before := _w[k]
			_w[k] = (_w[k] + h * force[k] / _m[k]) * settle
			_jolt[k] += _w[k] - before
			mean += _m[k] * _w[k]
		mean /= total
		var centre := 0.0
		for k in n:
			_w[k] -= mean; _jolt[k] -= mean
			_u[k] += h * _w[k]
			centre += _m[k] * _u[k]
		centre /= total
		for k in n: _u[k] -= centre
	return _jolt

## Settled: every vehicle within a tenth of a millimetre a second of the train.
func at_rest() -> bool:
	for k in _w.size():
		if absf(_w[k]) > 1e-4: return false
	return true

## How far each vehicle stands from where the rigid train has it (m, + towards the head).
func shift(position: int) -> float:
	return _u[position] if position < _u.size() else 0.0
