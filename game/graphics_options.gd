extends RefCounted
## Local presentation preferences. Never alter timetables, passengers or physics.
const EpicVisuals := preload("res://game/extreme_visuals.gd")
const GROUPS := {"display":"DISPLAY & IMAGE", "lighting":"LIGHT & SHADOW", "scenery":"SCENERY", "trains":"TRAINS & PASSENGERS"}
const OPTIONS := {
	"scale": {group="display",label="3D render scale",values=[0.5,0.67,0.75,0.85,1.0],labels=["50%","67%","75%","85%","100% / native"],default=1.0,help="Lower resolution reduces GPU pixel work. FSR spatial upscaling is used below native; menus stay sharp at full resolution."},
	"upscaler": {group="display",label="Upscaler / temporal AA",values=["standard","fsr2"],labels=["Standard (TAA, FSR 1 below 100%)","FSR 2 (temporal)"],default="standard",help="FSR 2 rebuilds each frame from several jittered frames and renders below native resolution with little blur, so it is the fastest way to a sharp image at a lower 3D render scale. It replaces TAA, MSAA and FXAA while selected. In our measurements it shimmers more on foliage and wires than the standard TAA."},
	"msaa": {group="display",label="Edge anti-aliasing",values=[0,1,2,3],labels=["Off","2× MSAA","4× MSAA","8× MSAA"],default=1,help="Smooths rails, wires and silhouettes, together with temporal anti-aliasing. With TAA on, 2× is as steady as 8× and costs far less; 8× is very expensive at high resolution."},
	"fxaa": {group="display",label="FXAA",values=[false,true],labels=["Off","On"],default=true,help="A lightweight smoothing pass. Can soften small details; works alongside MSAA."},
	"taa": {group="display",label="Temporal anti-aliasing",values=[false,true],labels=["Off","On"],default=true,help="Steadies shimmering foliage, fences and distant detail, and turns distance-based detail hand-overs into smooth blends instead of a sparkling dither. Slight softening in motion."},
	"vsync": {group="display",label="V-sync",values=[false,true],labels=["Off","On"],default=true,help="Prevents screen tearing. Disable to measure uncapped performance."},
	"render_thread": {group="display",label="Rendering thread",values=["separate","main"],labels=["Separate (smoother)","Main thread (fallback)"],default="separate",help="Separate: the renderer runs on its own thread, so uploading newly built scenery no longer holds up the game (4 Dec 2026: frames over 33 ms 25 -> 9 on the benchmark drive). Godot still calls this mode experimental: if you see crashes or flickering, choose Main thread. Applies when the game next starts."},
	"fps": {group="display",label="Frame limit",values=[0,30,48,60,72,90,120,144],labels=["Unlimited","30 FPS","48 FPS","60 FPS","72 FPS","90 FPS","120 FPS","144 FPS"],default=0,help="Caps rendered frames to reduce heat and power use. Simulation speed is unchanged. V-sync may impose a lower limit. Frames are most even at a limit the graphics card can always hold; on a 144 Hz screen without variable refresh, 48 and 72 divide the refresh rate."},
	"shadows": {group="lighting",label="Shadow resolution",values=[0,2048,4096,8192],labels=["Off","2048 / Low","4096 / Medium","8192 / High"],default=8192,help="Higher resolution sharpens shadows but consumes more GPU time and memory. Off removes sun shadows."},
	"shadow_distance": {group="lighting",label="Shadow distance",values=[100.0,200.0,300.0],labels=["100 m","200 m","300 m"],default=300.0,help="Shorter distances reduce the amount of scenery and rolling stock drawn into the sun shadow map."},
	"shadow_filter": {group="lighting",label="Shadow filtering",values=[0,1,3],labels=["Hard / fastest","Soft / Low","Soft / High"],default=3,help="Smoother soft shadow edges cost additional samples. Has no effect when shadows are off."},
	"ssao": {group="lighting",label="Contact shading (SSAO)",values=[false,true],labels=["Off","On"],default=true,help="Adds contact shading around sleepers, cab fittings and nearby surfaces."},
	"ssil": {group="lighting",label="Indirect lighting (SSIL)",values=[false,true],labels=["Off","On"],default=true,help="Adds screen-space bounced light. Switching it off is a useful GPU saving."},
	"gi": {group="lighting",label="Global illumination",values=[false,true],labels=["Off","On"],default=true,help="Real-time bounced light and sky shadowing under roofs, canopies and trees (SDFGI). The biggest single lighting improvement; costs about 1-2 ms of GPU time."},
	"volumetric_fog": {group="lighting",label="Volumetric haze",values=[false,true],labels=["Off","On"],default=true,help="Humid near-field haze that catches sunlight, headlight beams and lamp halos. Distant haze stays on either way."},
	"station_shadows": {group="lighting",label="Nearby station lamp shadows",values=[false,true],labels=["Standard","Epic / distance-faded"],default=false,help="Adds real nearby station-lamp shadows, fading from 20 to 60 metres. Uses the existing bounded light pool without adding lamps or changing brightness. Can be expensive at dense stations."},
	"sky_detail": {group="lighting",label="Sky reflection detail",values=[false,true],labels=["Standard","Epic / sharper sky"],default=false,help="Uses a sharper 512-pixel sky reflection map on reflective surfaces. Uses more GPU memory. Independent of screen-space reflections and anti-aliasing."},
	"reflections": {group="lighting",label="Screen-space reflections (advanced)",values=[false,true],labels=["Off","On / experimental"],default=false,help="Optional Forward+ reflections for water and polished surfaces. Godot 4.7.2 MSAA may prevent a visible response; this option does not change anti-aliasing. Expensive at high resolution and cannot reflect off-screen objects. Not enabled by Epic."},
	"weather": {group="lighting",label="Weather",values=preload("res://game/weather.gd").NAMES,labels=preload("res://game/weather.gd").LABELS,default="clear",help="Presentation only. Presets over the whole map (showers that form, drift and die away, storms over the ghats, rain on the coast) or one weather everywhere (Clear .. Stormy). Opens a screen with a map of what each does. Rain costs GPU time: most in heavy rain and storms, at night most of all. Never changes the railway or timetable."},
	"glow": {group="lighting",label="Light bloom",values=[false,true],labels=["Off","On"],default=true,help="Adds a subtle halo around bright lights."},
	"view_distance": {group="scenery",label="Maximum view distance",values=[1500.0,1800.0,2200.0],labels=["1.5 km","1.8 km","2.2 km"],default=2200.0,help="Moves the far clip and matching haze together. Terrain remains continuous and the 60 m free-camera ceiling stays in place."},
	"distant_hills": {group="scenery",label="Distant hills",values=[false,true],labels=["Off","On / 40 km"],default=true,help="Draws coarse real terrain (SRTM) beyond the detailed world, so the Western Ghats and nearby ridges show on the horizon through a long humid haze. Render only."},
	"surface_detail": {group="scenery",label="Surface microdetail",values=[false,true],labels=["Standard","Epic"],default=false,help="Adds filtered close-range detail to ground, roads, station finishes, permanent way and water. Changes shading only: no geometry, collision, railway or weather changes. Uses additional GPU work."},
	"vegetation_density": {group="scenery",label="Vegetation density",values=[0.5,0.75,1.0],labels=["50%","75%","100%"],default=1.0,help="Reduces visible tree, shrub, crop and grass instances. Matching detail levels retain the same plants. Does not change collision or the railway."},
	"vegetation_distance": {group="scenery",label="Vegetation detail distance",values=[0.5,0.75,1.0,1.5],labels=["Short","Medium","Full","Epic / 150%"],default=1.0,help="Controls tree, grass and distant silhouette detail reach. Epic keeps full meshes visible 50% farther than High and costs more GPU time."},
	"building_distance": {group="scenery",label="Building detail distance",values=[0.5,0.75,1.0,1.5],labels=["Short","Medium","Full","Epic / 150%"],default=1.0,help="Controls supported house silhouettes and scenery detail reach. Epic keeps full meshes visible 50% farther than High. Station platforms stay present."},
	"mesh_detail": {group="scenery",label="Automatic mesh detail",values=[4.0,2.0,1.0,0.5],labels=["Performance","Balanced","High","Epic"],default=1.0,help="Allows progressively more screen-space simplification on meshes with imported LODs, including trains. Full source assets remain available nearby."},
	"road_traffic": {group="scenery",label="Road traffic",values=["off","light","busy"],labels=["Off","Light","Busy"],default="busy",help="Cars, autos, two-wheelers, buses and lorries on the mapped roads near you, by the hour (thin at night), queueing at level crossings while the barriers are down. Light halves their number. Presentation only: never changes the railway."},
	"train_detail": {group="trains",label="Other train detail distance",values=[0.5,0.75,1.0,1.5],labels=["Short","Medium","Full","Epic / 150%"],default=1.0,help="Controls other-train shadow and external interior detail reach. Epic extends it 50% beyond High. Your occupied cab or coach keeps its interior; seated passengers remain hidden in pilot view."},
	"passengers": {group="trains",label="Visible passenger budget",values=[0.25,0.5,1.0],labels=["Low / 35 seated + 20 moving","Medium / 70 seated + 40 moving","High / 140 seated + 80 moving"],default=1.0,help="Limits nearby rendered people across all trains and platforms. Every passenger journey, load, boarding event and dwell still runs normally."},
	"ride_motion": {group="trains",label="Ride motion",values=["off","gentle","realistic"],labels=["Off","Gentle","Realistic"],default="realistic",help="How coaches and locomotives move on their springs, and your view with them in a cab, at a window or a door: sway and bounce by stock (ICF most, LHB less, Vande Bharat and MEMU least), the knocks and lurches over points, hunting at speed and slack running along a hauled train. Gentle halves it; Off keeps every body on the track. Presentation only: never changes the railway or timetable."},
	"night_effects": {group="trains",label="Brake sparks & pantograph arcs",values=["off","low","full"],labels=["Off","Low","Full"],default="full",help="Sparks from cast-iron brake blocks on ICF coaches and older locomotives when they brake hard, and blue-white arcs at pantographs over points and wire overlaps. Best seen at night, faint by day. Low throws half the sparks and lights no lamp for an arc. Presentation only: never changes the railway."}
}
const PRESETS := {
	"High": {},
	"Epic": {msaa=3,sky_detail=true,reflections=false,surface_detail=true,station_shadows=true,vegetation_distance=1.5,building_distance=1.5,mesh_detail=0.5,train_detail=1.5},
	"Balanced": {shadows=4096,shadow_filter=1,mesh_detail=2.0},
	"Performance": {scale=0.85,shadows=2048,shadow_distance=100.0,shadow_filter=1,ssil=false,view_distance=1800.0,vegetation_density=0.75,vegetation_distance=0.5,building_distance=0.5,mesh_detail=4.0,train_detail=0.5,passengers=0.5,road_traffic="light",night_effects="low"}
}
var settings_path := "user://graphics.cfg"
var values: Dictionary = {}
var game
var notice := ""

func _init() -> void:
	preset("High")

func preset(label: String) -> void:
	if not PRESETS.has(label):return
	for key in OPTIONS:values[key]=PRESETS[label].get(key,OPTIONS[key].default)

func preset_name() -> String:
	for label in PRESETS:
		var matches:=true
		for key in OPTIONS:
			if values[key]!=PRESETS[label].get(key,OPTIONS[key].default):matches=false;break
		if matches:return label
	return "Custom"

func set_option(key: String,value: Variant) -> bool:
	# The weather may also be a preset over the whole map (game/weather_field.gd presets()).
	if key=="weather" and value is String and weather_preset(value).size()>0:values[key]=value;return true
	if not OPTIONS.has(key) or not OPTIONS[key].values.has(value):return false
	# Reject numeric/bool coercion in hand-edited config files.
	if typeof(value)!=typeof(OPTIONS[key].default):return false
	values[key]=value
	return true

## Saved preferences older than this are moved on once (see restore()).
const REVISION := 2

## `persist` false (benchmarks): the one-time update below applies but is not written.
func restore(persist: bool=true) -> void:
	preset("High")
	var config:=ConfigFile.new()
	if config.load(settings_path)!=OK:return
	for key in OPTIONS:set_option(key,config.get_value("graphics",key,OPTIONS[key].default))
	# "monsoon" (one heavy downpour, until 8 Dec 2026) is Heavy rain now (game/weather.gd).
	if str(config.get_value("graphics","weather","")).to_lower()=="monsoon":values.weather="heavy"
	# Revision 2 (R90, 2 December 2026): 8× MSAA was the old default (4× in Balanced).
	# Under TAA, 2× with the GI changes measured steadier and 6 ms a frame cheaper at 4K,
	# so a saved 4× or 8× from before moves to 2× once; choosing it again is kept.
	if int(config.get_value("graphics","revision",1))<REVISION:
		if values.msaa>1:
			notice="Edge anti-aliasing moved from %s to 2× MSAA: as steady under TAA and much faster. 4× and 8× are still available." % OPTIONS.msaa.labels[values.msaa]
			values.msaa=1
		if persist:save()

func save() -> Error:
	var config:=ConfigFile.new()
	for key in OPTIONS:config.set_value("graphics",key,values[key])
	config.set_value("graphics","revision",REVISION)
	_save_engine_overrides()
	return config.save(settings_path)

## Engine settings read at start-up, before any of the game runs, come from this file
## (project.godot names it in application/config/project_settings_override). Only the
## rendering thread is written there; the separate thread is the project's own default.
const ENGINE_OVERRIDES := "user://engine-overrides.cfg"
func _save_engine_overrides() -> void:
	if values.get("render_thread","separate")=="separate":
		if FileAccess.file_exists(ENGINE_OVERRIDES):DirAccess.remove_absolute(ProjectSettings.globalize_path(ENGINE_OVERRIDES))
		return
	var overrides:=ConfigFile.new()
	overrides.set_value("rendering","driver/threads/thread_model",1)
	overrides.set_value("rendering","driver/threads/thread_model.template",1)
	overrides.save(ENGINE_OVERRIDES)

func label_for(key: String) -> String:
	if key=="weather" and not OPTIONS.weather.values.has(values.weather):return str(weather_preset(values.weather).get("name",values.weather))
	return OPTIONS[key].labels[OPTIONS[key].values.find(values[key])]

## The weather field's preset id ({id, name, summary}), or {} when it is not one.
static func weather_preset(id: String) -> Dictionary:
	var script: Script=preload("res://game/weather_overview.gd").field_script()
	if script==null:return {}
	for preset: Dictionary in script.presets():
		if str(preset.get("id",""))==id:return preset
	return {}

func apply() -> void:
	EpicVisuals.set_surface_detail(values.surface_detail)
	preload("res://game/scenery_lod.gd").set_distance(values.vegetation_distance,values.building_distance)
	preload("res://game/geographic_road_traffic.gd").level=values.road_traffic
	preload("res://game/train_effects.gd").level=values.night_effects
	preload("res://game/vehicle_ride.gd").motion_scale={"off":0.0,"gentle":0.5,"realistic":1.0}[values.ride_motion]
	if game==null:return
	var vp: Viewport=game.get_viewport()
	_apply_viewport(vp)
	Engine.max_fps=values.fps
	# Development: `--frame-cap=55` tries a limit the menu does not offer (pacing experiments).
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--frame-cap="):Engine.max_fps=int(argument.trim_prefix("--frame-cap="))
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
		RenderingServer.directional_shadow_atlas_set_size(maxi(2048,values.shadows),true)
		set_shadow_filter(values.shadow_filter)
		# Interior ceiling lights and headlights cast omni/spot shadows. The default
		# atlas gave each a small slice: jagged, shimmering coach shadows. Give the
		# nearest light a whole quadrant of a larger atlas and filter it well.
		vp.positional_shadow_atlas_size=maxi(4096,values.shadows)
		# 32-bit depth: the headlight's beam reaches 620 m, and with 16 bits the depth steps a few
		# hundred metres out were metres long, so each mast flickered between lit and its own
		# shadow as the train ran (its lit length "contracting and lengthening", the user,
		# 7 December 2026). About 32 MB more of GPU memory at the 4096 atlas.
		vp.positional_shadow_atlas_16_bits=false
		vp.positional_shadow_atlas_quad_0=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
		vp.positional_shadow_atlas_quad_1=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
		vp.positional_shadow_atlas_quad_2=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
		vp.positional_shadow_atlas_quad_3=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64
	var haze:=_haze()
	if game.cam!=null:game.cam.far=haze.far
	preload("res://game/weather.gd").apply(game,values.weather,haze)
	if game.wv!=null and game.wv.get("horizon")!=null:game.wv.horizon.visible=values.distant_hills
	if game.wv!=null and game.wv.root!=null:apply_tree(game.wv.root)
	# Train visibility re-evaluates camera distance on each presentation update.
	if game.passenger_crowd!=null:game.passenger_crowd.render_budget=values.passengers

## The renderer throws away every graphics program it has made when it is told a shadow filter,
## also when it is told the one it already has (docs/load-time.md): each surface is then asked
## for again, and the picture stands still. So it is told only when the filter changes.
static var _shadow_filter:=-1
static func set_shadow_filter(filter: int) -> void:
	if filter==_shadow_filter or DisplayServer.get_name()=="headless":return
	_shadow_filter=filter
	RenderingServer.directional_soft_shadow_filter_set_quality(filter)
	RenderingServer.positional_soft_shadow_filter_set_quality(filter)

const PROJECT_MSAA:="rendering/anti_aliasing/quality/msaa_3d"
func _apply_viewport(vp: Viewport) -> void:
	var fsr2: bool=values.upscaler=="fsr2"
	vp.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2 if fsr2 else (Viewport.SCALING_3D_MODE_FSR if values.scale<1.0 else Viewport.SCALING_3D_MODE_BILINEAR)
	vp.scaling_3d_scale=values.scale
	# FSR 2 is its own temporal anti-aliasing; MSAA and TAA underneath it only cost time.
	vp.msaa_3d=Viewport.MSAA_DISABLED if fsr2 else values.msaa
	# The renderer makes the pipelines of a new model ahead for the project's anti-aliasing,
	# not for this view's. With another value there every one of them was made for nothing,
	# and made again, with the picture standing still, when the model was first drawn
	# (24 December 2026, docs/first-start.md).
	if ProjectSettings.get_setting(PROJECT_MSAA)!=int(vp.msaa_3d):ProjectSettings.set_setting(PROJECT_MSAA,int(vp.msaa_3d))
	vp.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if values.fxaa and not fsr2 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa=values.taa and not fsr2
	vp.mesh_lod_threshold=values.mesh_detail
	# Development: `--viewport-override=fsr_sharpness=1.0` (GPU experiments only).
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--viewport-override="):
			for pair in argument.trim_prefix("--viewport-override=").split(",",false):
				var kv:=pair.split("=")
				if kv.size()==2 and kv[0] in vp:vp.set(kv[0],str_to_var(kv[1]))

## What decides which pipelines the renderer builds (anti-aliasing, the screen effects), set
## before the first model is read: a later change has every one of them built again. The
## rest of apply() follows once there is a journey (docs/first-start.md).
func apply_early(vp: Viewport,world_root: Node) -> void:
	_apply_viewport(vp)
	if world_root!=null:apply_tree(world_root)

func _haze() -> Dictionary:
	var hills: bool=values.distant_hills and game!=null and game.wv!=null and game.wv.get("horizon")!=null
	return preload("res://game/railway_render_budget.gd").haze(values.view_distance,hills)

func apply_tree(node: Node) -> void:
	EpicVisuals.set_surface_detail(values.surface_detail)
	_apply_tree(node)

func _apply_tree(node: Node) -> void:
	if node is WorldEnvironment:
		var env: Environment=node.environment
		env.ssao_enabled=values.ssao;env.ssil_enabled=values.ssil;env.glow_enabled=values.glow
		env.sdfgi_enabled=values.gi;env.volumetric_fog_enabled=values.volumetric_fog
		var haze:=_haze()
		var weather_range:=preload("res://game/weather.gd").haze_range(haze,values.weather)
		env.fog_depth_begin=weather_range.x;env.fog_depth_end=weather_range.y
		env.fog_depth_curve=haze.curve;env.fog_density=haze.density
		EpicVisuals.apply_environment(env,values.reflections,values.sky_detail)
		# Development: `--env-override=sdfgi_min_cell_size=0.5,ssao_radius=1.0` sets
		# Environment properties for this run only (GPU experiments).
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--env-override="):
				for pair in argument.trim_prefix("--env-override=").split(",",false):
					var kv:=pair.split("=")
					if kv.size()==2 and kv[0] in env:env.set(kv[0],str_to_var(kv[1]))
	elif node is DirectionalLight3D:
		node.shadow_enabled=values.shadows>0 and not node.get_meta("no_night_shadow",false)
		node.directional_shadow_max_distance=values.shadow_distance
	elif (node is OmniLight3D or node is SpotLight3D) and node.has_meta("station_shadow_rank"):
		EpicVisuals.apply_station_shadow(node,values.station_shadows and values.shadows>0)
	elif node is GeometryInstance3D:
		apply_geometry(node)
	for child in node.get_children():_apply_tree(child)

func apply_geometry(node: GeometryInstance3D) -> void:
	var kind:=str(node.get_meta("scenery_kind","")).to_lower()
	# Legacy tree silhouettes predate scenery_kind; they must match their mesh LOD.
	if kind.is_empty() and str(node.name).begins_with("Canopy_"):kind=str(node.name).trim_prefix("Canopy_").to_lower()
	if kind.is_empty():return
	var vegetation:=false
	for token in ["grass","verge","palm","tree","shrub","reeds","banana","rice","coconut","jackfruit"]:
		if token in kind:vegetation=true;break
	var building: bool=node.has_meta("house_lod_role") or "bld_" in kind or kind in ["kerala_veranda","laterite_cottage","coastal_shop","workshop"]
	if not vegetation and not building:return
	if not node.has_meta("graphics_original"):
		node.set_meta("graphics_original",{
			begin=node.visibility_range_begin,end=node.visibility_range_end,
			begin_margin=node.visibility_range_begin_margin,end_margin=node.visibility_range_end_margin,
			count=node.multimesh.visible_instance_count if node is MultiMeshInstance3D else -1})
	var base: Dictionary=node.get_meta("graphics_original")
	var factor: float=values.vegetation_distance if vegetation else values.building_distance
	node.visibility_range_begin=base.begin*factor
	# Preserve distant image silhouettes: only the mesh-to-image transition moves.
	var silhouette: bool=node.get_meta("impostor",false) or str(node.name).begins_with("Canopy_")
	node.visibility_range_end=base.end if silhouette else base.end*factor
	node.visibility_range_begin_margin=base.begin_margin*factor
	node.visibility_range_end_margin=base.end_margin if silhouette else base.end_margin*factor
	# The billboard follows the model batch it takes over from (scenery_lod.gd).
	if node.has_meta("hand_over"):preload("res://game/scenery_lod.gd").hand_over(node,factor)
	if node.get_meta("scenery_shadow",false):
		# Tree shadows have their own cheap geometry and follow the shadow
		# budget, not the changing distance of the visible foliage mesh.
		node.visibility_range_begin=0
		node.visibility_range_end=values.shadow_distance
		node.visibility_range_end_margin=minf(40.0,values.shadow_distance*.2)
		if node.has_meta("shadow_band"):
			# One of two casters for the same trees: near and far from the eye (trackside_assets.gd).
			var band: Vector2=node.get_meta("shadow_band")
			node.visibility_range_begin=band.x
			if band.y<values.shadow_distance:node.visibility_range_end=band.y;node.visibility_range_end_margin=0.0
		node.visible=values.shadows>0
	if vegetation and node is MultiMeshInstance3D:
		var total: int=node.multimesh.instance_count if base.count<0 else base.count
		if node.has_meta("density_counts"): # billboards of many batches at once (scenery_lod.gd billboards)
			node.multimesh.visible_instance_count=int(node.get_meta("density_counts").get(values.vegetation_density,total))
			return
		node.multimesh.visible_instance_count=base.count if values.vegetation_density==1.0 else maxi(1,floori(total*values.vegetation_density)) if total>0 else 0

func action(command: String) -> void:
	var parts:=command.split(":")
	if parts.size()<2:return
	game._set_paused(true)
	if parts[1]=="preset" and parts.size()==3 and PRESETS.has(parts[2]):
		preset(parts[2]);_commit()
		_show("graphics")
	elif parts[1]=="set" and parts.size()==4 and OPTIONS.has(parts[2]):
		var key: String=parts[2]
		var index:=parts[3].to_int()
		if index<0 or index>=OPTIONS[key].values.size():return
		set_option(key,OPTIONS[key].values[index]);_commit()
		_show("graphics:"+OPTIONS[key].group,"graphics:option:"+key)
	elif command=="graphics:option:weather" or command=="graphics:weather":
		open_weather()
	elif parts[1]=="weather_use" and parts.size()==3:
		if set_option("weather",parts[2]):_commit()
	elif parts[1]=="back":
		back()
	elif parts[1]=="resume":
		game._set_paused(false);game.hud.show_modal("")
	else:
		_show(command)

## The weather screen over the paused journey (game/weather_screen.gd): the choices beside
## the whole railway with the highlighted one's rain over it, at the railway's own clock and
## the run's own field.
func open_weather() -> void:
	_show("graphics:weather")
	if _open_journey_weather():return
	var screen=game.hud.weather_screen
	if screen==null:return
	if not screen.applied.is_connected(_weather_chosen):screen.applied.connect(_weather_chosen)
	var State:=preload("res://game/weather_state.gd")
	var field=State.field
	var place: Vector2=State.place if field!=null else Vector2(INF,INF)
	var clock: float=game.world.clock_seconds() if game.get("world")!=null else 14.0*3600.0
	# The run's own seed (every journey has one from its start), so a preset chosen now meets
	# the showers previewed.
	var run_seed: int=preload("res://game/weather_driver.gd").run_seed()
	screen.open(str(values.weather),clock,run_seed if run_seed>=0 else (int(field.seed) if field!=null else 1),place)

## On a service: the weather for the rest of it (game/weather_prompt.gd), from now on by its
## booked times shifted by its lateness, with the run's own preset, seed and sliders.
func _open_journey_weather() -> bool:
	var prompt=game.hud.get("weather_prompt")
	var train=game.get("train")
	if prompt==null or train==null or train.get("timetable")==null:return false
	var Forecast:=preload("res://game/weather_forecast.gd")
	var calls:=Forecast.calls_of(train)
	var now: float=game.world.clock_seconds()
	var lateness:=_lateness(train,now)
	if calls.filter(func(c):return float(c.departure)+lateness>=now).size()<1:return false
	game.hud.weather_screen.hide();prompt.show()
	if not prompt.start_requested.is_connected(_journey_weather_chosen):prompt.start_requested.connect(_journey_weather_chosen)
	if not prompt.back_requested.is_connected(back):prompt.back_requested.connect(back)
	var Driver:=preload("res://game/weather_driver.gd")
	var State:=preload("res://game/weather_state.gd")
	var seed_now: int=Driver.run_seed() if Driver.run_seed()>=0 else (int(State.field.seed) if State.field!=null else 1)
	prompt.open({id=train.id,name=str(train.get("service_name")),calls=calls},false,str(values.weather),now,lateness,{choice=str(State.field.preset) if State.field!=null else str(values.weather),seed=seed_now,tuning=Driver.run_tuning()})
	prompt.grab_focus.call_deferred()
	return true

## How late the train is now: its last actual departure against the booked one.
static func _lateness(train,now: float) -> float:
	var tt=train.timetable
	var late:=0.0
	var i: int=int(tt.index)-1
	if i>=0 and i<tt.actual_departures.size() and float(tt.actual_departures[i])>=0:
		late=float(tt.actual_departures[i])-(float(tt.departure)+(float(tt.stops[i].minutes_from_origin)+float(tt.stops[i].dwell_minutes))*60.0)
	# Not yet at the next call although its booked time is past: at least that late.
	var j: int=int(tt.index)
	if j>=0 and j<tt.stops.size():
		late=maxf(late,now-(float(tt.departure)+float(tt.stops[j].minutes_from_origin)*60.0))
	return maxf(0.0,late)

## A on the journey's forecast: this preset now (as the settings' weather) and, where the
## writer can take them mid-journey, this seed and these sliders.
func _journey_weather_chosen(choice: String,seed_value: int,tuning: Dictionary) -> void:
	var Driver:=preload("res://game/weather_driver.gd")
	var driver: Script=Driver
	var took:=false
	for method: Dictionary in driver.get_script_method_list():
		if method.name=="set_run_weather":driver.call("set_run_weather",choice,seed_value,tuning);took=true
	if not took:Driver.hand_seed(seed_value)
	if set_option("weather",choice):_commit()
	back()

func _weather_chosen(choice: String) -> void:
	if set_option("weather",choice):_commit()

func _commit() -> void:
	apply()
	var error:=save()
	notice="Applied and saved." if error==OK else "Applied for this run. Could not save preferences (error %d)." % error

func _show(kind: String,focus_action: String="") -> void:
	game.hud.show_modal(kind)
	if not focus_action.is_empty():game.hud.call_deferred("focus_action",focus_action)

func back() -> void:
	var parts: PackedStringArray=game.hud.modal.split(":")
	if parts.size()==2 and parts[1]=="weather":
		if game.hud.get("weather_prompt")!=null and game.hud.weather_prompt.visible and game.hud.weather_prompt.cancel_search():return
		_show("graphics:lighting","graphics:option:weather")
	elif parts.size()>2 and parts[1]=="option":_show("graphics:"+OPTIONS[parts[2]].group,"graphics:option:"+parts[2])
	elif parts.size()>1:_show("graphics","graphics:"+parts[1])
	else:game.hud.show_modal("pause",game.labels_enabled)
