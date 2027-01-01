extends RefCounted
## Cheap moving acoustic compartments. No render geometry ray casts or sim writes.
const Tunnels := preload("res://game/geographic_tunnels.gd")
const Gangway := preload("res://game/gangway_connection.gd")
# Per family, in the gangway: [own-track gain boost, cutoff to, wind leak].
# ICF: open bellows and loose footplates right over the bogies' neighbours.
# LHB: tighter bellows, still a steel floor bridge. VB: sealed, mostly brighter.
const GANGWAY := {"icf":[1.0,15000.0,.40],"lhb":[.65,12500.0,.18],"vb":[.30,10000.0,.04],"ab2":[.65,12500.0,.18],"ir":[.65,12500.0,.18]}

## 0..1 how far into the inter-car gangway a carriage-local position is.
static func gangway_weight(model: String, position: Vector3) -> float:
	var profile: Dictionary=Gangway.load_profiles().get(model,{})
	if profile.is_empty() or profile.gangway_ends.is_empty():return 0.0
	var join: float=profile.gangway_join
	var end:=signi(position.z)
	if end==0 or end not in profile.gangway_ends:return 0.0
	if absf(position.x)>.75:return 0.0
	return smoothstep(join-.55,join+.15,absf(position.z))

## The 1 December 2026 changes (open non-AC saloons, clacks outside). False gives
## exactly the mix before them, for a listening comparison (tools/listening_tour.gd).
static var revised := true

## Non-AC coaches: windows with bars, run open (ICF, LHB and Amrit Bharat general,
## sleeper and second sitting; Antyodaya; the unit cars).
static func open_coach(model: String) -> bool:
	if model.get_slice("_",0) in ["icf","lhb","ab2"] and model.get_slice("_",1) in ["gs","2s","sl","slrd"]:return true
	return model in ["ir_antyodaya_gs","ir_emu_dmc","ir_memu_dmc","ir_demu_dpc"] or model.begins_with("ir_chn")

## How open a non-AC saloon is away from the windows: with every window down both
## sides open, the aisle hears the wheels nearly as a window seat does.
const OPEN_SALOON := .30

static func gangway_family(model: String) -> String:
	if model in preload("res://sim/stock/ported_stock.gd").LOCOMOTIVES:return ""
	return model.get_slice("_",0) if model.get_slice("_",0) in GANGWAY else ""
static func doppler(source: Vector3, ear: Vector3, velocity: Vector3, receiver_velocity: Vector3) -> float:
	var away := (source-ear).normalized()
	return clampf((343.0+receiver_velocity.dot(away))/maxf(200,343.0+velocity.dot(away)),.65,1.5)

static func compartment(model: String, position: Vector3, pitch: float, doors: float, outside: bool=false) -> Dictionary:
	if outside:return {inside=false,exposure=1.0,room=0.0,model=model,position=position}
	var end := absf(position.z)
	var vestibule := smoothstep(pitch*.5-3.0,pitch*.5-1.0,end)
	var window := smoothstep(.35,1.35,absf(position.x))*smoothstep(1.2,1.8,position.y)*(1-smoothstep(3.1,3.5,position.y))
	# Non-AC coaches run with their windows open: open everywhere, most at a window.
	var open_stock := open_coach(model)
	var loco: bool=model in preload("res://sim/stock/ported_stock.gd").LOCOMOTIVES
	var exposure := .04 + (OPEN_SALOON+.40*window if open_stock else .03*window)
	if not revised:
		var before := ((model.begins_with("icf_") or model.begins_with("ab2_")) and model.get_slice("_",1) in ["gs","2s","sl","slrd"]) or model in ["ir_antyodaya_gs","ir_emu_dmc","ir_memu_dmc","ir_demu_dpc"]
		exposure = .04 + (.46*window if before else .03*window)
	exposure=maxf(exposure,(0.0 if loco else doors)*vestibule*.92)
	var machinery := (1-smoothstep(5,7,end)) if loco else 0.0
	var gangway:=gangway_weight(model,position) if gangway_family(model)!="" else 0.0
	return {inside=true,exposure=clampf(exposure,0,1),room=lerpf(lerpf(.055,.025,vestibule),.012,gangway),model=model,position=position,machinery=machinery,vestibule=vestibule,gangway=gangway}

static func directional_cutoff(source: Vector3, ear: Vector3, forward: Vector3) -> float:
	# Modest front/back coloration for headphones, not a measured HRTF.
	return lerpf(6500,18000,smoothstep(-.7,.3,(source-ear).normalized().dot(forward)))

static func response(space: Dictionary, own: bool, layer: String) -> Vector2:
	# A bore throws the rolling and air noise back at the train: louder, brighter.
	var bore: float=float(space.get("tunnel",0.0))
	if layer in ["track","wind"] and bore>0:
		var plain:=response(space.merged({tunnel=0.0},true),own,layer)
		return Vector2(plain.x*lerpf(1.0,1.45 if space.get("inside",false) else 1.7,bore),lerpf(plain.y,maxf(plain.y,5000),bore*.6))
	# What stands round the train throws the same sounds back (game/structure_audio.gd surround()).
	var thrown: float=float(space.get("reflect",0.0))
	if layer in ["track","wind"] and thrown>0:
		var plain:=response(space.merged({reflect=0.0},true),own,layer)
		return Vector2(plain.x*db_to_linear(thrown),lerpf(plain.y,maxf(plain.y,5000),clampf(thrown/8.0,0.0,1.0)))
	if not space.get("inside",false):return Vector2(1,18000)
	var open: float=space.exposure
	if layer=="wind":
		# Bellows gaps and footplates let the slipstream into an ICF gangway.
		open=maxf(open,float(space.get("gangway",0.0))*float(GANGWAY.get(gangway_family(str(space.model)),[0,0,0.0])[2]))
	var sealed: bool=str(space.model).begins_with("vb_")
	var vestibule: float=space.get("vestibule",0.0) if str(space.model) not in preload("res://sim/stock/ported_stock.gd").LOCOMOTIVES else 0.0
	if layer=="traction" and own:
		return Vector2(lerpf(.36,.85,float(space.get("machinery",0))),lerpf(2300,6500,float(space.get("machinery",0))))
	if own and layer=="track":
		# Thin end floors/bellows transmit the nearby pair of bogies more readily
		# than a saloon. Keep their actual source distances and contact timing;
		# a closed gangway is not an open side door or a new wind source.
		var g: float=space.get("gangway",0.0)
		var family: Array=GANGWAY.get(gangway_family(str(space.model)),[0.0,8000.0,0.0])
		return Vector2(lerpf(.72,1.0,open)*lerpf(1.0,1.5,vestibule)*(1.0+family[0]*g),lerpf(lerpf(lerpf(3300,8000,vestibule),family[1],g),16500,open))
	var response:=Vector2(lerpf(.12 if sealed else .20,1,open),lerpf(1050 if sealed else 1700,18000,open))
	if layer=="wind":
		# Airborne rush is sheltered by the occupied coach; rail impacts must
		# remain distinct. Open windows/doors gradually restore the outside mix.
		response.x*=lerpf(.35,1.0,open)
	elif layer=="track":
		response.x*=lerpf(1.0,1.25,vestibule)*(1.0-open)+open
		response.y=lerpf(response.y,maxf(response.y,4500),vestibule)
	return response

static func sample(game, delta: float=1.0/60) -> Dictionary:
	if game==null or game.cam==null or game.tv==null:return {inside=false,exposure=1.0,room=0.0}
	var outside: bool=game.cam.mode in [0,3] or game.cam.get_meta("on_platform",false)
	var car:=0
	if game.walker!=null and game.walker.active and not game.walker.platform.outside:car=game.walker.car
	elif game.cam.mode==2 or (game.cam.mode==3 and game.tv.passenger_head_out):car=game.tv.passenger_coach
	elif game.train.cab_end==2:car=game.tv.cars.size()-1
	car=clampi(car,0,game.tv.cars.size()-1)
	var local: Vector3=game.tv.cars[car].to_local(game.cam.global_position)
	var doors: float=game.train.passengers.get("door_open",0.0)
	var space:=compartment(game.tv.formation[car].model,local,game.tv.formation[car].pitch,doors,outside)
	space.car=car;space.service=game.train.id
	var loc: Dictionary=game.train_motions[game.train.id].locate(0)
	space.velocity=game.world.graph.tangent(loc.edge,loc.s,loc.dir)*game.train.speed if not outside or game.cam.mode==3 else Vector3.ZERO
	var absolute: Vector3=game.cam.global_position+(game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO)
	if outside and game.cam.mode!=3 and game.audio_previous_eye.is_finite():
		var velocity: Vector3=(absolute-game.audio_previous_eye)/maxf(.001,delta*game.time_scale)
		space.velocity=velocity if velocity.length()<100 else Vector3.ZERO
	game.audio_previous_eye=absolute
	# A short canopy response only where the pedestrian platform geometry exists.
	if outside and game.walker!=null and game.walker.active and game.walker.platform.outside:
		var surface=game.walker.platform.surface
		var midpoint: float=game.world.graph.edges[surface.edge].length*.5
		space.room=.035*(1-smoothstep(150,190,absf(game.walker.platform.position.x-midpoint)))
	space.tunnel=tunnel_weight(game)
	if space.tunnel>0:
		space.room=lerpf(float(space.room),.16 if space.inside else .32,space.tunnel)
	if is_instance_valid(game.get("structure_audio")):game.structure_audio.surround(game,space,delta,absolute)
	return space

## 0..1 enclosure of the listener's place on the followed train by a bore:
## ramps in over the first 15 m past a portal. Render-only tunnel data.
static func tunnel_weight(game) -> float:
	if not game.geographic_drive or Tunnels.all().is_empty():return 0.0
	var motion=game.train_motions.get(game.train.id)
	if motion==null:return 0.0
	var eye: Vector3=game.cam.global_position
	var best:=INF;var back:=0.0
	var step:=25.0
	for i in int(game.train.length/step)+1:
		var d: float=motion.point(i*step).distance_squared_to(eye)
		if d<best:best=d;back=i*step
	if best>900:return 0.0 # camera is not on or beside this train
	var loc: Dictionary=motion.locate(back)
	var e: Dictionary=game.world.graph.edges[loc.edge]
	if not e.has("chainage_start"):return 0.0
	var s:=lerpf(e.chainage_start,e.chainage_end,loc.s/e.length)
	var t:=Tunnels.at(s)
	if t.is_empty():return 0.0
	return smoothstep(-5.0,15.0,minf(s-float(t.start),float(t.end)-s))
