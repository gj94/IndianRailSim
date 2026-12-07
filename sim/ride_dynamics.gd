extends RefCounted
## Presentation-independent sprung-body response of one rail vehicle, metres and radians
## (docs/ride-dynamics.md). Only the 3D view uses it: nothing the simulation decides.
## Six damped modes on the secondary suspension (lateral, bounce, fore-aft, pitch, yaw,
## roll), each solved exactly over a sub-step with its forcing held at the sub-step's
## middle. The forcing is the track: irregularities met at the two bogie centres (so
## bounce/pitch and sway/yaw come from their mean and difference), curves (lateral
## acceleration the cant does not balance), traction and braking, and impulses at rail
## joints and points. Hunting (the bogies' kinematic snake) is added on top, not on the
## springs. Parameters come from a profile (game/ride_profiles.gd, per stock family);
## DEFAULT is the generic restrained tuning of R9.
## Track excitation is spatial: the same defect is encountered by each car.

## Generic profile (R9): modes in the order lateral, vertical, longitudinal, pitch, yaw, roll.
const DEFAULT := {hz = [1.15, 1.65, 1.7, 1.25, 1.0, .95], zeta = [.38, .38, .38, .42, .42, .42],
	rough_v = .0028, rough_l = .0030, rough_roll = .0005, sway_roll = .18,
	contact = [1.0, 1.0, 1.0], kick = .3, kick_roll = .6,
	shift = .014, roll_coeff = .078, surge = .012, pitch_acc = .006,
	hunt = [0.0, 0.0, 0.0, 999.0, 30.0], travel = .045}

var displacement := Vector3.ZERO
var velocity := Vector3.ZERO
var angles := Vector3.ZERO
var angular_velocity := Vector3.ZERO
var distance := 0.0
## Hunting, added to the pose (not on the springs): lateral (m), yaw (rad), roll (rad).
var hunt := Vector3.ZERO
var profile: Dictionary = DEFAULT:
	set(value): profile=value; _coef=coefficients(value)
## The profile's numbers in a flat array (read every sub-step; see coefficients()).
var _coef := coefficients(DEFAULT)
## Half the distance between bogie centres (m).
var half := 7.4

## rough_v, rough_l, rough_roll, sway_roll, shift, roll_coeff/g, surge, pitch_acc, travel,
## contact vertical/lateral/roll, kick, kick_roll, hunt lateral/yaw/roll, onset, wavelength.
static func coefficients(p: Dictionary) -> PackedFloat64Array:
	var hunt: Array=p.hunt
	var gains: Array=p.contact
	return PackedFloat64Array([p.rough_v,p.rough_l,p.rough_roll,p.sway_roll,p.shift,float(p.roll_coeff)/9.81,p.surge,p.pitch_acc,p.travel,
		gains[0],gains[1],gains[2],p.kick,p.kick_roll,hunt[0],hunt[1],hunt[2],hunt[3],hunt[4]])

func reset(at: float=0.0) -> void:
	displacement=Vector3.ZERO; velocity=Vector3.ZERO
	angles=Vector3.ZERO; angular_velocity=Vector3.ZERO; distance=at
	hunt=Vector3.ZERO

## An impulse at a wheel contact. along: +1 at the leading bogie, -1 at the trailing
## bogie; side: the rail (+1 right, -1 left, 0 both). kick: a point's lateral turn
## (radians, signed to the side the body is thrown): the switch entry angle, the
## crossing and the check rail. lead: seconds since the wheel struck (the body has
## moved on with the impulse's velocity for that long).
func contact(speed: float,strength: float,along: float,side: float,kick: float=0.0,lead: float=0.0) -> void:
	var c:=_coef
	var impulse := clampf(speed/16.667,0,2.2)*clampf(strength,0,2.5)
	var vertical: float=c[9]
	var dv := Vector3(.008*impulse*clampf(side,-1,1)*c[10],.026*impulse*vertical,0)
	var dw := Vector3(.006*impulse*clampf(along,-1,1)*vertical,0,-.009*impulse*clampf(side,-1,1)*c[11])
	if kick!=0.0:
		# The bogie is turned through `kick` at speed; the body takes part of that sideways
		# velocity at its centre and turns about it (front bogie one way, rear the other).
		var push: float=clampf(speed,0,45)*clampf(kick,-.03,.03)*c[12]
		dv.x+=push*.5
		dw.y-=push*.5/maxf(half,2.0)*clampf(along,-1,1)
		dw.z-=push*c[13]
	velocity+=dv; angular_velocity+=dw
	if lead>0.0:
		# (A fast-forward frame is long: beyond a twentieth of a second the spring would
		# have turned the body round, so it is carried no further.)
		var carried:=minf(lead,.05)
		displacement+=dv*carried; angles+=dw*carried

## Spring terms for a profile and sub-step length: per mode decay, frequency, sine,
## cosine, envelope (30 values). Shared by every body with that profile in one update.
static func terms(p: Dictionary,dt: float) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(30)
	var hz: Array=p.hz
	var zeta: Array=p.zeta
	for k in 6:
		var omega: float=TAU*float(hz[k])
		var damping: float=zeta[k]
		var decay := damping*omega
		var frequency := omega*sqrt(1-damping*damping)
		result[k*5]=decay;result[k*5+1]=frequency
		result[k*5+2]=sin(frequency*dt);result[k*5+3]=cos(frequency*dt);result[k*5+4]=exp(-decay*dt)
	return result

## Sub-steps for a frame: about one per 1/55 s (a 60 Hz frame takes one).
static func steps(delta: float) -> int:
	return clampi(ceili(delta*55),1,64)

func advance(delta: float,to_distance: float,speed: float,acceleration: float,lateral: float,quality: float=1.0) -> void:
	if delta<=0: return
	var count := steps(delta)
	step(terms(profile,delta/count),count,to_distance,speed,acceleration,lateral,quality)

## `count` sub-steps to `to_distance` with the spring terms of terms(profile, delta/count).
## lateral: uncompensated lateral acceleration (m/s², + throws the body to -x);
## quality: how rough the track is (1 on main lines).
func step(t: PackedFloat64Array,count: int,to_distance: float,speed: float,acceleration: float,lateral: float,quality: float) -> void:
	var c:=_coef
	if _tables.is_empty(): irregularities()
	var tv: PackedFloat32Array=_tables[0]
	var tl: PackedFloat32Array=_tables[1]
	var tc: PackedFloat32Array=_tables[2]
	var rough: float=clampf(speed/22.222,0,1.6)*quality
	var rv: float=rough*c[0]
	var rl: float=rough*c[1]
	var rc: float=rough*c[2]
	var h: float=maxf(half,1.0)
	var lateral_force := clampf(lateral,-1.8,1.8)
	var accel := clampf(acceleration,-1.5,1.5)
	var shift: float=-lateral_force*c[4]
	var lean: float=lateral_force*c[5]
	var surge: float=accel*c[6]
	var nod: float=accel*c[7]
	var sway_roll: float=c[3]
	var x0:=displacement.x;var x1:=displacement.y;var x2:=displacement.z
	var v0:=velocity.x;var v1:=velocity.y;var v2:=velocity.z
	var a0:=angles.x;var a1:=angles.y;var a2:=angles.z
	var w0:=angular_velocity.x;var w1:=angular_velocity.y;var w2:=angular_velocity.z
	var start:=distance
	for i in count:
		var mid:=lerpf(start,to_distance,(i+.5)/count)
		# The track's irregularities under the front and rear bogie centres (0.5 m table).
		var q:=(mid+h)*2.0;var k:=floori(q);var f:=q-k;k=k&4095
		var vf:=tv[k]+(tv[(k+1)&4095]-tv[k])*f;var lf:=tl[k]+(tl[(k+1)&4095]-tl[k])*f
		q=(mid-h)*2.0;k=floori(q);f=q-k;k=k&4095
		var vr:=tv[k]+(tv[(k+1)&4095]-tv[k])*f;var lr:=tl[k]+(tl[(k+1)&4095]-tl[k])*f
		q=mid*2.0;k=floori(q);f=q-k;k=k&4095
		var cl:=tc[k]+(tc[(k+1)&4095]-tc[k])*f
		var sway:=rl*(lf+lr)*.5
		var aim0:=sway+shift
		var aim1:=rv*(vf+vr)*.5
		var aim2:=surge
		var tilt0:=rv*(vf-vr)/(2*h)*.6+nod
		var tilt1:=rl*(lf-lr)/(2*h)*.5
		var tilt2:=lean+rc*cl+sway*sway_roll
		# Exact underdamped solution about each aim, held over the sub-step.
		var o:=x0-aim0;var b:=(v0+t[0]*o)/t[1]
		x0=aim0+t[4]*(o*t[3]+b*t[2]);v0=t[4]*(v0*t[3]-(t[0]*b+t[1]*o)*t[2])
		o=x1-aim1;b=(v1+t[5]*o)/t[6]
		x1=aim1+t[9]*(o*t[8]+b*t[7]);v1=t[9]*(v1*t[8]-(t[5]*b+t[6]*o)*t[7])
		o=x2-aim2;b=(v2+t[10]*o)/t[11]
		x2=aim2+t[14]*(o*t[13]+b*t[12]);v2=t[14]*(v2*t[13]-(t[10]*b+t[11]*o)*t[12])
		o=a0-tilt0;b=(w0+t[15]*o)/t[16]
		a0=tilt0+t[19]*(o*t[18]+b*t[17]);w0=t[19]*(w0*t[18]-(t[15]*b+t[16]*o)*t[17])
		o=a1-tilt1;b=(w1+t[20]*o)/t[21]
		a1=tilt1+t[24]*(o*t[23]+b*t[22]);w1=t[24]*(w1*t[23]-(t[20]*b+t[21]*o)*t[22])
		o=a2-tilt2;b=(w2+t[25]*o)/t[26]
		a2=tilt2+t[29]*(o*t[28]+b*t[27]);w2=t[29]*(w2*t[28]-(t[25]*b+t[26]*o)*t[27])
	distance=to_distance
	# Travel stops: the lateral bump stops, and limits that only protect pathological
	# contact clusters / imported track.
	var travel: float=c[8]
	if absf(x0)>travel: x0=clampf(x0,-travel,travel);v0=0
	if absf(x1)>.045: x1=clampf(x1,-.045,.045);v1=0
	if absf(x2)>.045: x2=clampf(x2,-.045,.045);v2=0
	if absf(a0)>.024: a0=clampf(a0,-.024,.024);w0=0
	if absf(a1)>.024: a1=clampf(a1,-.024,.024);w1=0
	if absf(a2)>.024: a2=clampf(a2,-.024,.024);w2=0
	displacement=Vector3(x0,x1,x2);velocity=Vector3(v0,v1,v2)
	angles=Vector3(a0,a1,a2);angular_velocity=Vector3(w0,w1,w2)
	_hunt(speed)

## The bogies' kinematic snake above the family's onset speed: a sine of the bogie's
## wavelength in distance, its strength coming and going with the track (triggered by
## irregularities), front and rear bogies in their own phase.
func _hunt(speed: float) -> void:
	var c:=_coef
	var kmh:=speed*3.6
	var onset: float=c[17]
	if c[14]<=0.0 or kmh<onset-8.0:
		if hunt!=Vector3.ZERO: hunt=Vector3.ZERO
		return
	var grow:=smoothstep(onset-8.0,onset+22.0,kmh)
	var tv: PackedFloat32Array=_tables[0]
	var q:=distance/20.0;var k:=floori(q);var f:=q-k;k=k&4095
	var swell:=tv[k]+(tv[(k+1)&4095]-tv[k])*f
	var strength:=grow*(.3+.7*smoothstep(-.6,1.1,swell))
	var wave:=TAU/c[18]
	var front:=sin((distance+half)*wave)
	var rear:=sin((distance-half)*wave)
	hunt=Vector3(c[14]*strength*(front+rear)*.5,c[15]*strength*(front-rear)*.5,c[16]*strength*(front+rear)*.5)

## Track irregularity, RMS 1, every 0.5 m over 2048 m (repeating): vertical
## (longitudinal level), lateral (alignment) and cross-level. Band-limited noise, made
## once from a fixed seed: wavelengths of about 6-120 m, the band that moves a body
## on its springs at line speeds.
static var _tables: Array = []
static func irregularities() -> Array:
	if not _tables.is_empty(): return _tables
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071994
	# Made whole, then put in place: two threads making them at once each make the same.
	var built := []
	for spec in [[6.0, 110.0], [10.0, 160.0], [5.0, 70.0]]:
		built.append(_band(rng, spec[0], spec[1]))
	_tables = built
	return built

static func _band(rng: RandomNumberGenerator, short: float, long: float) -> PackedFloat32Array:
	var n := 4096
	var white := PackedFloat64Array(); white.resize(n)
	for i in n: white[i] = rng.randf_range(-1.0, 1.0)
	var fine := _smooth(white, short * 2.0 / TAU)
	var coarse := _smooth(white, long * 2.0 / TAU)
	var out := PackedFloat32Array(); out.resize(n)
	var power := 0.0
	for i in n:
		var value := fine[i] - coarse[i]
		out[i] = value; power += value * value
	var rms := sqrt(power / n)
	for i in n: out[i] /= rms
	return out

## Zero-phase one-pole smoothing (forward and back, twice round the loop so the
## table joins up), time constant `samples`.
static func _smooth(values: PackedFloat64Array, samples: float) -> PackedFloat64Array:
	var n := values.size()
	var a := exp(-1.0 / maxf(samples, .01))
	var forward := PackedFloat64Array(); forward.resize(n)
	var y := 0.0
	for lap in 2:
		for i in n:
			y = a * y + (1.0 - a) * values[i]
			if lap == 1: forward[i] = y
	var result := PackedFloat64Array(); result.resize(n)
	y = 0.0
	for lap in 2:
		for i in range(n - 1, -1, -1):
			y = a * y + (1.0 - a) * forward[i]
			if lap == 1: result[i] = y
	return result

static func spring(x: float,v: float,target: float,hz: float,damping: float,dt: float) -> Vector2:
	# Exact underdamped solution for a constant forcing interval. Stable at 32x.
	var omega := TAU*hz
	var decay := damping*omega
	var frequency := omega*sqrt(1-damping*damping)
	var offset := x-target
	var b := (v+decay*offset)/frequency
	var sine := sin(frequency*dt)
	var cosine := cos(frequency*dt)
	var envelope := exp(-decay*dt)
	return Vector2(target+envelope*(offset*cosine+b*sine),envelope*(v*cosine-(decay*b+frequency*offset)*sine))
