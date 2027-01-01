extends RefCounted
## Station lighting: instanced canopy fittings and platform lamp posts, a bounded
## pool of nearby shadow-free lights, and a far glow layer so a lit station reads
## as one from kilometres away. Absolute site datums follow platform/canopy
## geometry; no worker/scene searches.
const MAX_LIGHTS := 48
const MAX_FIXTURES := 640
const MAX_GLOWS := 1700
## Street lights: glow points only (no pole, no light), on the roads at level
## crossings and on station forecourts and access roads. Most of Kerala's street
## lights are cool-white LED now (KSEB's LED drive); about one in four is still a
## warm sodium or old tube fitting.
const STREET_LED := Color(.80,.90,1.0,.62)
const STREET_SODIUM := Color(1.0,.62,.30,.55)
const PLATFORM_LAMP := Color(1.0,.9,.72,1.0)
const STREET_HEIGHT := 6.8   # lamp head over the road
const RADIUS := 1300.0 # fittings and posts drawn
const GLOW_RADIUS := 2800.0
const LIGHT_RADIUS := 210.0
const BRIDGE_NEAR := 45.0  # the lamps of the footbridge and the way out shine for somebody this close
const POST_SPACING := 22.0
const POST_HEIGHT := 6.1 # lamp head above platform surface
const FORECOURT := 9.0    # the posts before the building stand wider apart than the platform's
const ARM := .95
var groups: Array=[]
var lights: Array[SpotLight3D]=[]
var housings: MultiMeshInstance3D
var lenses: MultiMeshInstance3D
var posts: MultiMeshInstance3D
var post_lenses: MultiMeshInstance3D
var glows: MultiMeshInstance3D
var lens_material: StandardMaterial3D
var glow_material: ShaderMaterial
var active_lights:=0
var visible_fixtures:=0
var visible_posts:=0
var visible_glows:=0
var _last_wall:=-1000000
var _origin:=Vector3(INF,0,0)
var _observer:=Vector3(INF,0,0)
var _night:=-1.0
var _parent: Node3D
## The lamps under the sheds: [energy, fall with distance, fall towards the beam's rim (the engine takes one over
## it: small is wide)]. With the first, which halts keep, the floor half way between two lamps, 12 m from each, had
## a twelfth of the light under them: pools in the dark. At towns and big stations they overlap now, a quarter
## (measured at Ernakulam, 21:00: .03 to .09 of white half way, .32 to .41 under a lamp).
const BEAMS:={"halt":[6.0,1.0,.9],"small":[2.6,.5,.33],"town":[3.6,.5,.33],"major":[3.6,.5,.33]}
static var canopy_beam:=[]          # for a comparison: this for all of them

func _init(w: RailWorld,parent: Node3D) -> void:
	_parent=parent
	for station: Dictionary in w.stations:
		if not station.get("passenger_open",true):continue
		var sites:=[]
		if w.scenery.get("geographic",false):
			var Civil:=preload("res://game/station_platform_civil.gd")
			# Drawn faces: island halves reach the midline; strips cut short by a
			# neighbouring track get no lamps.
			for face: Dictionary in preload("res://game/station_platform_bands.gd").faces(station):
				if not preload("res://game/station_platform_bands.gd").usable(face):continue
				var mid: float=preload("res://game/station_furniture.gd").middle_of(w.graph.edges[face.edge])
				var half:=48.0 if station.get("through_halt",false) else 180.0
				if station.code=="VRLR":half=0.0 # Its authored shelters have other datums.
				var span:=preload("res://sim/berth_clearance.gd").platform_span(w,face.edge)
				var bridge:=func(s: float)->bool:return Civil.near_bridge(w.graph,station,face.edge,s,-16,28)
				if half>0:
					# The second half of an island hangs its lamps under its partner's
					# canopy (station_platform_civil.shelters), wherever that runs.
					var roof_s:=[]
					if face.island and not face.primary:
						var pm: float=preload("res://game/station_furniture.gd").middle_of(w.graph.edges[face.partner])
						for ps in range(ceili(pm-half),floori(pm+half),24):
							if Civil.near_bridge(w.graph,station,face.partner,ps,-16,28):continue
							roof_s.append(preload("res://game/station_platform_bands.gd").closest_s(w.graph,face.edge,w.graph.position(face.partner,ps)))
					else:
						for s in range(ceili(mid-half),floori(mid+half),24):
							if not bridge.call(s) and not (face.has("cut") and Civil.no_column(w.graph,face,s)):roof_s.append(float(s))
					for s: float in roof_s:
						if s<span.x or s>span.y:continue
						var forward:=w.graph.tangent(face.edge,s,1)
						var right:=forward.cross(Vector3.UP)
						var at: Vector3=w.graph.position(face.edge,s)+right*face.platform_side*(2.02+face.platform_width*.5)
						# Under the existing roof, beside its column, inside the platform.
						at+=right*face.platform_side*minf(.65,face.platform_width*.2)+Vector3.UP*6.04
						_add_site(sites,at,Basis.looking_at(forward))
				# Lamp posts along the open platform beyond the shelters, as on any
				# Indian Railways platform. Clear of the nameboards near each end.
				var half_platform: float=(span.y-span.x)*.5
				# Where geographic_railway_chunk.gd stands them: about the span's middle.
				var board_mid: float=(span.x+span.y)*.5
				var boards:=[board_mid-maxf(0,half_platform-28),board_mid+maxf(0,half_platform-28)]
				for s: float in post_positions(span,mid,half):
					if bridge.call(s) or Civil.no_floor(w.graph,face,s) or boards.any(func(b):return absf(s-b)<5.0):continue
					var forward:=w.graph.tangent(face.edge,s,1)
					var right:=forward.cross(Vector3.UP)
					var at: Vector3=w.graph.position(face.edge,s)+right*face.platform_side*Civil.post_lateral(w.graph,face,s)
					at+=Vector3.UP*(1.26+POST_HEIGHT)
					_add_site(sites,at,Basis.looking_at(forward),"post")
		else:
			for rect: Rect2 in station.get("platforms",[]):
				for x in range(ceili(rect.position.x+24),floori(rect.end.x-24),24):
					_add_site(sites,Vector3(x,station.origin.y+5.6,rect.get_center().y),Basis(Vector3.UP,PI*.5))
		var beam: Array=BEAMS.get(preload("res://game/station_platform_civil.gd").shed_tier(station) if w.scenery.get("geographic",false) else "halt",BEAMS.halt)
		for site: Dictionary in sites:
			if site.kind=="canopy":site.beam=beam
		groups.append({code=station.get("code",station.name),origin=station.origin,sites=sites})
		if w.scenery.get("geographic",false):groups[-1].walks=[w,station]
	var metal:=StandardMaterial3D.new();metal.albedo_color=Color(.22,.25,.27);metal.metallic=.6;metal.roughness=.6
	var galvanised:=StandardMaterial3D.new();galvanised.albedo_color=Color(.52,.54,.53);galvanised.metallic=.75;galvanised.roughness=.48
	preload("res://game/weather_soak.gd").add(metal,.5);preload("res://game/weather_soak.gd").add(galvanised,.5)
	lens_material=StandardMaterial3D.new();lens_material.albedo_color=Color(.82,.86,.84)
	lens_material.emission_enabled=true;lens_material.emission=Color(1.0,.89,.7)
	var box:=BoxMesh.new();box.size=Vector3(.28,.12,1.15)
	housings=_instances("StationLightHousings",box,metal,MAX_FIXTURES)
	box=BoxMesh.new();box.size=Vector3(.21,.025,1.03)
	lenses=_instances("StationLightLenses",box,lens_material,MAX_FIXTURES)
	if preload("res://game/station_dressing.gd").on():
		# Station dressing: the posts painted black and white at the foot, as at Kollam
		# (docs/station-dressing.md); the colours ride on the vertices.
		galvanised.albedo_color=Color.WHITE;galvanised.vertex_color_use_as_albedo=true;galvanised.metallic=.35;galvanised.roughness=.55
		posts=_instances("StationLampPosts",_banded_post_mesh(),galvanised,MAX_FIXTURES)
	else:
		posts=_instances("StationLampPosts",_post_mesh(),galvanised,MAX_FIXTURES)
	post_lenses=_instances("StationLampPostLenses",_post_lens_mesh(),lens_material,MAX_FIXTURES)
	glow_material=ShaderMaterial.new();glow_material.shader=preload("res://game/shaders/night_point_glow.gdshader")
	var quad:=QuadMesh.new();quad.size=Vector2(1,1)
	glows=_instances("StationLampGlows",quad,glow_material,MAX_GLOWS,true)
	glows.custom_aabb=AABB(Vector3(-1e5,-1e4,-1e5),Vector3(2e5,2e4,2e5))
	for i in MAX_LIGHTS:
		# Downward spots, as the LED fittings are: an omni light hugging the
		# roof blew out the shed undersides while the platform floor stayed dim
		# (survey, 3 December 2026). The roof now only takes the bounce.
		var light:=SpotLight3D.new();light.name="StationLight%d" % i
		light.rotation=Vector3(-PI*.5,0,0)
		# Presentation-only rank in the existing nearest-first light pool.
		# Graphics options may add distance-faded shadows; selection, energy and
		# station availability remain owned by the unchanged update below.
		light.set_meta("station_shadow_rank",i)
		# Pools of light under each fitting, not one even wash along the platform.
		light.light_color=Color(1.0,.94,.84);light.spot_range=15;light.spot_attenuation=1.0
		# A near-hemisphere downward: the floor between fittings is lit too, but
		# nothing above the lamp (the roof sheet) takes direct light.
		light.spot_angle=84;light.spot_angle_attenuation=.9;light.light_specular=.35
		light.shadow_enabled=false;light.visible=false
		light.distance_fade_enabled=true;light.distance_fade_begin=LIGHT_RADIUS-60;light.distance_fade_length=55
		parent.add_child(light);lights.append(light)

## Chainages of the lamp posts on the open platform beyond the shelters. Only on the
## platform: a road on a station's mapped plan carries its platform off the middle of
## the road (sim/berth_clearance.gd platform_span), and a run measured from the middle
## reached past the platform's end, where posts stood on the ground beside the track or
## by a converging road (docs/lineside-clearance.md).
static func post_positions(span: Vector2,mid: float,half: float) -> Array:
	var result:=[]
	var runs:=[[span.x+6,mid-half-8],[mid+half+8,span.y-6]] if half>0 else [[span.x+6,span.y-6]]
	for run in runs:
		run[0]=clampf(run[0],span.x+6,span.y-6);run[1]=clampf(run[1],span.x+6,span.y-6)
		var length: float=run[1]-run[0]
		if length<4:continue
		var count:=maxi(1,ceili(length/POST_SPACING))
		for k in count+1:result.append(lerpf(run[0],run[1],float(k)/float(count)))
	return result

## The lamps of a station's ways on foot, asked for when somebody first comes near (for the whole
## map at once they took a sixth of a second of the start).
func _light_ways(group: Dictionary) -> void:
	var w: RailWorld=group.walks[0];var station: Dictionary=group.walks[1]
	group.erase("walks")
	# One at each side of a halt's foot crossing, where the platforms have lamps.
	if not group.sites.is_empty():
		for lamp: Array in preload("res://game/station_walk_crossing.gd").lamps(w,station,Vector3.ZERO):
			_add_site(group.sites,lamp[0]+Vector3.UP*POST_HEIGHT,Basis.looking_at(lamp[1]),"post")
	# Along the way out beside the building.
	var Front:=preload("res://game/station_walk_front.gd")
	for way: Dictionary in Front.ways(w,station):
		for at: Vector3 in Front.lamps(way):_add_site(group.sites,at,way.plan.basis,"way")
	# Before a building without a surveyed forecourt.
	var Plans:=preload("res://game/station_precinct_plan.gd")
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(w,station):
		for foot: Vector3 in Plans.apron_posts(plan):group.sites.append({position=foot+Vector3.UP*POST_HEIGHT,basis=plan.basis,kind="post",energy=FORECOURT})
	# The footbridge's tubes (drawn with it) light its floor and stairs to walk by.
	for at: Vector3 in preload("res://game/station_platform_civil.gd").bridge_lamps(w.graph,station):_add_site(group.sites,at,Basis.IDENTITY,"bridge")
	for at: Vector3 in preload("res://game/station_platform_civil.gd").under_lamps(w.graph,station):_add_site(group.sites,at,Basis.IDENTITY,"under")

static func _add_site(sites: Array,position: Vector3,basis: Basis,kind: String="canopy") -> void:
	# Opposite faces of an island platform must not double the fixtures.
	for site in sites:
		if site.position.distance_squared_to(position)<(16.0 if kind=="post" else 4.0):return
	sites.append({position=position,basis=basis,kind=kind})

## Galvanised tubular post with a T-bracket and two LED floodlight heads,
## origin at the lamp heads. Local X runs across the platform.
static func _post_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole:=CylinderMesh.new();pole.top_radius=.055;pole.bottom_radius=.085;pole.height=POST_HEIGHT+.1;pole.radial_segments=10;pole.rings=1
	st.append_from(pole,0,Transform3D(Basis.IDENTITY,Vector3(0,-(POST_HEIGHT+.1)*.5+.18,0)))
	var plinth:=CylinderMesh.new();plinth.top_radius=.16;plinth.bottom_radius=.19;plinth.height=.35;plinth.radial_segments=10;plinth.rings=1
	st.append_from(plinth,0,Transform3D(Basis.IDENTITY,Vector3(0,-POST_HEIGHT+.17,0)))
	var arm:=BoxMesh.new();arm.size=Vector3(ARM*2+.1,.06,.06)
	st.append_from(arm,0,Transform3D(Basis.IDENTITY,Vector3(0,.18,0)))
	for x in [-ARM,ARM]:
		var head:=BoxMesh.new();head.size=Vector3(.32,.09,.52)
		st.append_from(head,0,Transform3D(Basis(Vector3.FORWARD,x*.12),Vector3(x,.12,0)))
	return st.commit()

## The lamp post with its foot in black and white bands (station dressing): the same
## shape as _post_mesh(), each piece in its own colour.
static func _banded_post_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add:=func(mesh: PrimitiveMesh,xf: Transform3D,colour: Color)->void:
		var arrays:=mesh.get_mesh_arrays()
		var verts: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for i in index:
			st.set_color(colour.srgb_to_linear());st.set_normal((xf.basis*normals[i]).normalized());st.add_vertex(xf*verts[i])
	var grey:=Color(.55,.57,.56)
	var foot:=-POST_HEIGHT+.35
	var bands:=6;var band:=.32
	var upper:=.23-(foot+bands*band)
	var pole:=CylinderMesh.new();pole.top_radius=.055;pole.bottom_radius=.066;pole.height=upper;pole.radial_segments=10;pole.rings=1
	add.call(pole,Transform3D(Basis.IDENTITY,Vector3(0,.23-upper*.5,0)),grey)
	for i in bands:
		var piece:=CylinderMesh.new();piece.top_radius=.068;piece.bottom_radius=.072;piece.height=band;piece.radial_segments=10;piece.rings=1
		add.call(piece,Transform3D(Basis.IDENTITY,Vector3(0,foot+band*(i+.5),0)),Color(.07,.07,.07) if i%2==0 else Color(.92,.92,.90))
	var plinth:=CylinderMesh.new();plinth.top_radius=.16;plinth.bottom_radius=.19;plinth.height=.35;plinth.radial_segments=10;plinth.rings=1
	add.call(plinth,Transform3D(Basis.IDENTITY,Vector3(0,-POST_HEIGHT+.17,0)),Color(.62,.61,.58))
	var arm:=BoxMesh.new();arm.size=Vector3(ARM*2+.1,.06,.06)
	add.call(arm,Transform3D(Basis.IDENTITY,Vector3(0,.18,0)),grey)
	for x in [-ARM,ARM]:
		var head:=BoxMesh.new();head.size=Vector3(.32,.09,.52)
		add.call(head,Transform3D(Basis(Vector3.FORWARD,x*.12),Vector3(x,.12,0)),Color(.88,.88,.86))
	return st.commit()

static func _post_lens_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-ARM,ARM]:
		var lens:=BoxMesh.new();lens.size=Vector3(.26,.02,.44)
		st.append_from(lens,0,Transform3D(Basis(Vector3.FORWARD,x*.12),Vector3(x,.07,0)))
	return st.commit()

func add_forecourts(w: RailWorld,station_sites: Dictionary) -> void:
	for i in groups.size():
		var station: Dictionary={}
		for entry: Dictionary in w.stations:
			if entry.get("code",entry.name)==groups[i].code:station=entry;break
		if station.is_empty():continue
		for plan in preload("res://game/station_precinct_plan.gd").entries(station_sites,station):
			if plan.halt:continue
			for x in [-plan.half+2,plan.half-2]:
				for z in [plan.front-4,plan.outer+1]:
					var at: Vector3=plan.building+plan.basis*Vector3(x,4.91,z+.3)
					_add_site(groups[i].sites,at,plan.basis)
			# Wall floodlights wash the frontage, so the building reads at night.
			var width: float=plan.footprint.x
			var bays:=maxi(1,roundi((width-8.0)/14.0))
			for k in bays+1:
				var x: float=lerpf(-width*.5+4,width*.5-4,float(k)/float(bays)) if bays>0 else 0.0
				_add_site(groups[i].sites,plan.building+plan.basis*Vector3(x,5.6,plan.front-1.4),plan.basis,"facade")
			# Street lights along the forecourt's outer edge and down the access roads.
			var row: float=plan.outer-1.5
			var lamps:=maxi(2,ceili(plan.half*2.0/24.0))
			for k in lamps+1:
				var x: float=lerpf(-plan.half,plan.half,float(k)/float(lamps))
				_street(groups[i].sites,plan.building+plan.basis*Vector3(x,STREET_HEIGHT-.3,row))
			for connection in plan.get("access",[]):
				var a: Vector3=connection[0];var b: Vector3=connection[1]
				var run:=Vector3(b.x-a.x,0,b.z-a.z)
				if run.length()<8.0:continue
				var side:=run.normalized().cross(Vector3.UP)*4.2
				for k in range(0,int(run.length()/30.0)+1):
					var at:=a.lerp(b,minf(1.0,(k*30.0+6.0)/run.length()))
					_street(groups[i].sites,at+side*(1.0 if k%2==0 else -1.0)+Vector3.UP*STREET_HEIGHT)
	add_crossings()

## Street lights at level crossings: one by the gate lodge and a few along each
## approach road, alternating sides, as a crossing on a village road at night.
## The crossings file is read once, when the railway is built.
func add_crossings() -> void:
	for job: Dictionary in preload("res://game/level_crossing_view.gd").jobs():
		if job.item!="level_crossing":continue
		var point: Vector3=job.point
		var basis:=Basis.looking_at(job.forward,Vector3.UP)
		var sites:=[]
		var seed:=absf(sin(point.x*.0173+point.z*.0291))*43758.0
		var busy: bool=fposmod(seed,1.0)<.55
		# By the lodge (gate keeper's cabin) side of the road, past the gate.
		_street(sites,point+basis.x*4.0+basis.z*9.0+Vector3.UP*(STREET_HEIGHT-.6))
		for side in [-1.0,1.0]:
			var reach:=[16.0,48.0,80.0] if busy else [22.0]
			for k in reach.size():
				var along: float=reach[k]*side
				var across:=(4.0 if (k%2==0)==(side>0) else -4.0)
				_street(sites,point+basis.z*along+basis.x*across+Vector3.UP*(STREET_HEIGHT-.8))
		groups.append({code="",origin=point,sites=sites})

static func _street(sites: Array,position: Vector3) -> void:
	var h:=fposmod(absf(sin(position.x*12.9898+position.z*78.233))*43758.5453,1.0)
	sites.append({position=position,basis=Basis.IDENTITY,kind="street",colour=STREET_SODIUM if h<.25 else STREET_LED})

func _instances(label: String,mesh: Mesh,material: Material,count: int,colours: bool=false) -> MultiMeshInstance3D:
	if mesh is ArrayMesh:mesh.surface_set_material(0,material)
	else:mesh.set("material",material)
	var node:=MultiMeshInstance3D.new();node.name=label
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=colours;mm.mesh=mesh
	mm.instance_count=count;mm.visible_instance_count=0;node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(node)
	return node

func update(observer: Vector3,origin: Vector3,night: float,available: Callable=Callable(),force: bool=false) -> void:
	var now:=Time.get_ticks_msec()
	if not force and now-_last_wall<250 and origin==_origin and is_equal_approx(night,_night) and observer.distance_squared_to(_observer)<4.0:return
	_last_wall=now;_origin=origin;_night=night;_observer=observer
	var candidates:=[]
	var far:=[]
	var asked:=false
	for group in groups:
		if group.has("walks") and (force or not asked) and group.origin.distance_squared_to(observer)<(RADIUS+700)*(RADIUS+700):
			asked=true;_light_ways(group) # one station a time
		if group.origin.distance_squared_to(observer)>(GLOW_RADIUS+900)*(GLOW_RADIUS+900):continue
		if available.is_valid() and not str(group.code).is_empty() and not available.call(group.code):continue
		for site in group.sites:
			var distance: float=site.position.distance_squared_to(observer)
			if distance<RADIUS*RADIUS:candidates.append({site=site,distance=distance})
			elif distance<GLOW_RADIUS*GLOW_RADIUS:far.append(site)
	candidates.sort_custom(func(a,b):return a.distance<b.distance)
	var shown:=mini(MAX_FIXTURES,candidates.size())
	visible_fixtures=0;visible_posts=0;visible_glows=0;active_lights=0
	for i in shown:
		var site: Dictionary=candidates[i].site
		var pose:=Transform3D(site.basis,site.position-origin)
		if site.get("kind","")=="street":
			_glow(pose.origin,site.colour);continue
		var post: bool=site.get("kind","canopy")=="post"
		var bridge: bool=site.get("kind","")=="bridge"
		# Only for who is near the bridge: elsewhere they would take a place in the pool.
		if bridge and candidates[i].distance>BRIDGE_NEAR*BRIDGE_NEAR:continue
		var way: bool=site.get("kind","")=="way"
		var under: bool=site.get("kind","")=="under"
		if bridge or under:pass
		elif post:
			posts.multimesh.set_instance_transform(visible_posts,pose)
			post_lenses.multimesh.set_instance_transform(visible_posts,pose)
			visible_posts+=1
			for x in [-ARM,ARM]:_glow(pose.origin+site.basis.x*x+Vector3.UP*.02)
		else:
			housings.multimesh.set_instance_transform(visible_fixtures,pose)
			pose.origin.y-=.07;lenses.multimesh.set_instance_transform(visible_fixtures,pose)
			visible_fixtures+=1
			_glow(pose.origin-Vector3.UP*.05)
		if active_lights<MAX_LIGHTS and night>.001 and candidates[i].distance<(BRIDGE_NEAR*BRIDGE_NEAR if way else LIGHT_RADIUS*LIGHT_RADIUS):
			var light: SpotLight3D=lights[active_lights]
			light.position=pose.origin-Vector3.UP*(.35 if post else .18)
			# A pool on the platform floor under each fitting (about 4.8 m below a
			# canopy lamp), reaching the platform edge and the track beside it.
			# Posts throw a wider pool from their greater height; wall floodlights
			# wash the frontage below them.
			var facade: bool=site.get("kind","")=="facade"
			light.spot_range=26.0 if post else (22.0 if facade else 20.0)
			light.spot_angle=88.0 if facade else 84.0
			# The open platform beyond the shed is dimmer than under it, as on any
			# Indian Railways platform at night (posts were the brightest at 8).
			var shed: bool=site.get("kind","canopy")=="canopy"
			var beam: Array=canopy_beam if shed and not canopy_beam.is_empty() else site.get("beam",BEAMS.halt)
			light.spot_attenuation=beam[1] if shed else 1.0;light.spot_angle_attenuation=beam[2] if shed else .9
			light.light_energy=(float(site.get("energy",4.5)) if post else (7.0 if facade else float(beam[0])))*_lamp_level(night);light.visible=true
			if bridge:light.spot_range=7.0;light.light_energy=2.2*_lamp_level(night)
			elif way:light.spot_range=9.0;light.light_energy=3.0*_lamp_level(night)
			elif under:light.spot_range=20.0;light.light_energy=4.0*_lamp_level(night)
			# Those that shine only near by come in softly.
			light.distance_fade_begin=BRIDGE_NEAR-20.0 if bridge or way else LIGHT_RADIUS-60
			light.distance_fade_length=18.0 if bridge or way else 55.0
			active_lights+=1
	for site in far:
		if visible_glows>=MAX_GLOWS:break
		var kind: String=site.get("kind","canopy")
		if kind=="street":_glow(site.position-origin,site.colour)
		elif kind=="bridge":continue
		elif kind=="post":
			for x in [-ARM,ARM]:_glow(site.position-origin+site.basis.x*x)
		else:_glow(site.position-origin-Vector3.UP*.12)
	for i in range(active_lights,MAX_LIGHTS):lights[i].visible=false
	housings.multimesh.visible_instance_count=visible_fixtures;lenses.multimesh.visible_instance_count=visible_fixtures
	posts.multimesh.visible_instance_count=visible_posts;post_lenses.multimesh.visible_instance_count=visible_posts
	glows.multimesh.visible_instance_count=visible_glows if night>.02 else 0
	glows.visible=night>.02
	lens_material.emission_energy_multiplier=7.0*_lamp_level(night)
	glow_material.set_shader_parameter("energy",2.4*_lamp_level(night))

## Lamps come on fully by mid-twilight, as station lighting is switched, rather
## than at half strength through dawn and dusk (survey ALLP 06:15 / 18:30).
static func _lamp_level(night: float) -> float:
	return smoothstep(0.0,.5,night)

func _glow(at: Vector3,colour: Color=PLATFORM_LAMP) -> void:
	if visible_glows>=MAX_GLOWS:return
	glows.multimesh.set_instance_transform(visible_glows,Transform3D(Basis.IDENTITY,at))
	glows.multimesh.set_instance_color(visible_glows,colour)
	visible_glows+=1
