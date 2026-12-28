extends RefCounted
## Instanced porch fixtures and eight persistent, shadow-free local light slots.
## Remote homes use emissive windows, with no thousands-of-lights overhead.
const MAX_LIGHTS:=8
const MAX_FIXTURES:=224
const HELD:=62.0  # m: a real light stays with its lamp this far, and has faded out there
const TAKEN:=55.0 # m: it goes to a lamp this near
const Windows:=preload("res://game/night_windows.gd")
var fixtures: MultiMeshInstance3D
var housings: MultiMeshInstance3D
var glows: MultiMeshInstance3D
var slots:=[]
var active_lights:=0
var visible_fixtures:=0
var _last_wall:=-1000000
var _last_fade:=0
var _round:=0
var _lenses:=PackedFloat32Array()
var _bodies:=PackedFloat32Array()
var _origin:=Vector3(INF,0,0)
var _eye:=Vector3(INF,0,0)
var _night:=-1.0

func _init(parent: Node3D) -> void:
	var bulb:=SphereMesh.new();bulb.radius=.065;bulb.height=.10;bulb.radial_segments=8;bulb.rings=4
	# A lamp far off is a point of light, not less than about two pixels, as the eye sees it.
	var material:=ShaderMaterial.new();var shader:=Shader.new()
	shader.code="shader_type spatial; render_mode unshaded; void vertex(){ VERTEX*=max(1.0,length((MODELVIEW_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz)*.016); } void fragment(){ALBEDO=COLOR.rgb*.18;EMISSION=COLOR.rgb*COLOR.a*3.0;}"
	material.shader=shader;bulb.material=material
	fixtures=_batch(parent,"PorchLightLenses",bulb)
	var body:=BoxMesh.new();body.size=Vector3(.18,.08,.20)
	var metal:=StandardMaterial3D.new();metal.albedo_color=Color(.18,.20,.19);metal.roughness=.65;metal.metallic=.45;body.material=metal
	housings=_batch(parent,"PorchLightHousings",body)
	# The patch of wall and air a lamp lights up, as one sees it from the train: a soft card towards the eye.
	var glow:=QuadMesh.new();glow.size=Vector2(4.4,4.4)
	var soft:=ShaderMaterial.new();var soft_shader:=Shader.new()
	soft_shader.code="shader_type spatial; render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled; varying float far; void vertex(){ vec3 at=(MODELVIEW_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz; MODELVIEW_MATRIX=mat4(vec4(1.0,0.0,0.0,0.0),vec4(0.0,1.0,0.0,0.0),vec4(0.0,0.0,1.0,0.0),vec4(at-normalize(at)*.7,1.0)); far=mix(.35,1.0,smoothstep(8.0,32.0,length(at))); } void fragment(){ vec2 p=UV*2.0-1.0; p.y+=.12; float d=1.0-min(length(p*vec2(1.0,1.12)),1.0); ALBEDO=COLOR.rgb*COLOR.a*far*(d*d*.10+pow(d,6.0)*.30); }"
	soft.shader=soft_shader;glow.material=soft
	glows=_batch(parent,"PorchLightGlow",glow)
	for i in MAX_LIGHTS:
		var light:=OmniLight3D.new();light.name="ResidentialLight%d" % i
		light.omni_range=9;light.omni_attenuation=1.4;light.shadow_enabled=false;light.visible=false
		light.distance_fade_enabled=true;light.distance_fade_begin=HELD*.55;light.distance_fade_length=HELD*.45
		parent.add_child(light);slots.append({light=light,id="",level=0.0,energy=0.0})
	# One row a lamp: the transform's three rows of four, then the colour.
	for i in MAX_FIXTURES:
		for value in [1,0,0,0, 0,1,0,0, 0,0,1,0, 1,1,1,1]:_lenses.append(value)
	_bodies=_lenses.duplicate()

func _batch(parent: Node3D,label: String,mesh: Mesh) -> MultiMeshInstance3D:
	var node:=MultiMeshInstance3D.new();node.name=label
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
	mm.mesh=mesh;mm.instance_count=MAX_FIXTURES;mm.visible_instance_count=0;node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node);return node

static func amount(seed: float,night: float,hour: float) -> float:
	# agent motion (docs/world-motion.md): each porch light comes on at its own moment of the dusk, as the windows do.
	return preload("res://game/world_motion.gd").window_on(night,fposmod(seed*7.77,1.0))*smoothstep(seed-.055,seed+.055,Windows.occupied_fraction(hour))

static func warmth(seed: float) -> Color:
	# About half of Kerala's porch and veranda lamps are cool-white tubes or LEDs.
	return Color(.72,.85,1) if fposmod(seed*5.71,1)>.5 else Color(1,.64,.30)

## A lamp that takes a light over comes up within 1.2 s, so no veranda beside the train jumps to
## full light. After a jump of the camera or the clock (force) it is there at once.
func _fade(seconds: float) -> void:
	for slot in slots:
		if slot.level>=1.0 or slot.id.is_empty():continue
		slot.level=minf(1.0,slot.level+seconds/1.2)
		slot.light.light_energy=slot.energy*smoothstep(0.0,1.0,slot.level)

func update(chunks: Dictionary,eye: Vector3,origin: Vector3,night: float,hour: float,force: bool=false) -> void:
	var now:=Time.get_ticks_msec()
	_fade((now-_last_fade)*.001 if not force and _last_fade>0 else 9.0);_last_fade=now
	if not force and now-_last_wall<300 and origin==_origin and absf(night-_night)<.01:return
	# The lights are looked after three times a second, the glowing lamps once.
	_round+=1
	var all: bool=force or _round%4==0 or origin!=_origin or absf(night-_night)>=.01
	_last_wall=now;_origin=origin;_eye=eye;_night=night
	# [square of the distance, id, place, seed]: arrays sort by their first value without a script call.
	# A town's tile has hundreds of lamps, so tiles out of reach are passed over whole.
	var candidates:=[];var by_id:={}
	for id: String in chunks:
		var chunk: Dictionary=chunks[id]
		if not chunk.has("night_sites") or chunk.night_sites.is_empty() or not chunk.node.visible:continue
		var sites: Array=chunk.night_sites
		var shift: Vector3=eye-chunk.origin
		if not chunk.has("night_box"):
			var box:=AABB(sites[0].position,Vector3.ZERO)
			for site in sites:box=box.expand(site.position)
			chunk.night_box=box.grow(200)
		if not chunk.night_box.has_point(shift):continue
		for i in sites.size():
			var site: Dictionary=sites[i]
			var distance: float=shift.distance_squared_to(site.position)
			if distance>200*200:continue
			if not site.has("id"):site.id=id+"#"+str(i)
			candidates.append([distance,site.id,chunk.origin+site.position,site.seed,site.get("power",1.0)])
	candidates.sort()
	if candidates.size()>MAX_FIXTURES:candidates.resize(MAX_FIXTURES) # the lights reach 100 m, the nearest 224 are nearer in a town
	if all:
		visible_fixtures=candidates.size()
		for i in visible_fixtures:
			var c: Array=candidates[i]
			var at: Vector3=c[2]-origin
			var color:=warmth(c[3])
			var k:=i*16
			_lenses[k+3]=at.x;_lenses[k+7]=at.y;_lenses[k+11]=at.z
			_lenses[k+12]=color.r;_lenses[k+13]=color.g;_lenses[k+14]=color.b;_lenses[k+15]=amount(c[3],night,hour)*c[4]
			_bodies[k+3]=at.x;_bodies[k+7]=at.y+.065;_bodies[k+11]=at.z
		fixtures.multimesh.buffer=_lenses;glows.multimesh.buffer=_lenses;glows.multimesh.visible_instance_count=visible_fixtures
		housings.multimesh.buffer=_bodies
		fixtures.multimesh.visible_instance_count=visible_fixtures;housings.multimesh.visible_instance_count=visible_fixtures
	# The real lights: only the lamps near by count.
	var near:=[]
	for c: Array in candidates:
		if c[0]>=HELD*HELD:break
		var entry:={id=c[1],position=c[2],distance=c[0],seed=c[3],energy=amount(c[3],night,hour)*c[4]}
		near.append(entry);by_id[c[1]]=entry
	var claimed:={}
	# Keep a slot until it has faded out by distance, instead of resorting and
	# teleporting every light whenever two houses exchange nearest rank.
	for slot in slots:
		if by_id.has(slot.id) and by_id[slot.id].distance<HELD*HELD and by_id[slot.id].energy>.001:claimed[slot.id]=true
		else:slot.id=""
	for slot in slots:
		if not slot.id.is_empty():continue
		for entry in near:
			if entry.distance<TAKEN*TAKEN and entry.energy>.001 and not claimed.has(entry.id):
				slot.id=entry.id;slot.level=1.0 if force else 0.0;claimed[entry.id]=true;break
	active_lights=0
	for slot in slots:
		var light: OmniLight3D=slot.light
		light.visible=not slot.id.is_empty()
		if not light.visible:continue
		var entry: Dictionary=by_id[slot.id]
		light.position=entry.position-origin-Vector3.UP*.1
		light.light_color=warmth(entry.seed);slot.energy=1.4*entry.energy;light.light_energy=slot.energy*smoothstep(0.0,1.0,slot.level)
		active_lights+=1
