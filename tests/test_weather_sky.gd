extends RefCounted
## The sky over the weather map (game/weather_sky_cells.gd, game/weather_lightning.gd,
## docs/weather.md "Sky, light and lightning").
const Cells := preload("res://game/weather_sky_cells.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Audio := preload("res://game/weather_audio.gd")
const Lightning := preload("res://game/weather_lightning.gd")

static func _cell(id: int, centre: Vector2, radius: float, storm: float=0.0, top: float=9000.0) -> Dictionary:
	return {id=id,centre=centre,radius=radius,core=radius*.4,rain=.8,storm=storm,top=top,velocity=Vector2(8.0,-4.0),cloud=1.0}

func test_bearing_follows_the_fields_convention():
	var p:=Vector2(1000,2000)
	var east:=Cells.bearing(p,p+Vector2(5000,0))
	var south:=Cells.bearing(p,p+Vector2(0,5000))
	var north:=Cells.bearing(p,p+Vector2(0,-5000))
	if absf(east-PI/2)>1e-5 or absf(south)>1e-5 or absf(absf(north)-PI)>1e-5:return "bearings %f %f %f" % [east,south,north]
	return true

func test_cloud_elevation_from_distance_top_and_the_curve_of_the_earth():
	# A 12 km top 40 km off stands about 16.6 degrees up; flat earth would say 16.7.
	var top:=rad_to_deg(Cells.elevation(40000.0,12000.0))
	if absf(top-16.6)>.15:return "12 km top at 40 km: %.2f deg" % top
	# The base (750 m) of a cell 40 km off is under a degree up, and one 120 km off is below
	# the horizon: the curve hides it.
	var base40:=rad_to_deg(Cells.elevation(40000.0,Cells.CLOUD_BASE))
	if base40<.8 or base40>1.0:return "base at 40 km: %.2f deg" % base40
	if Cells.elevation(120000.0,Cells.CLOUD_BASE)>=0.0:return "a base 120 km off should be below the horizon"
	# Nearer and taller is higher in the sky.
	if Cells.elevation(10000.0,12000.0)<=Cells.elevation(30000.0,12000.0):return "nearer should be higher"
	if Cells.elevation(30000.0,14000.0)<=Cells.elevation(30000.0,6000.0):return "taller should be higher"
	return true

func test_project_a_cell_far_near_and_overhead():
	var place:=Vector2.ZERO
	var far:=Cells.project(_cell(1,Vector2(45000,0),5000.0,0.0,12000.0),place)
	if far.inside or absf(far.distance-40000.0)>1.0:return "far cell distance %s" % far.distance
	if absf(far.bearing-PI/2)>1e-4:return "far cell bearing"
	if absf(rad_to_deg(far.half_width)-asin(5.0/45.0)*180.0/PI)>.01:return "half width"
	var near:=Cells.project(_cell(2,Vector2(0,-8000),5000.0,0.0,12000.0),place)
	if near.top<=far.top or near.base<=far.base or near.half_width<=far.half_width:return "nearer should be bigger and higher"
	var over:=Cells.project(_cell(3,Vector2(1000,0),5000.0),place)
	if not over.inside or absf(over.base-PI/2)>1e-6 or over.distance!=0.0:return "inside: base overhead"
	return true

func test_nothing_changes_with_no_field():
	var keep_field=WeatherState.field;var keep_cells:=WeatherState.cells
	WeatherState.field=null;WeatherState.cells=[_cell(1,Vector2(3000,0),5000.0,1.0)] # stale cells must not show
	var cells:=Cells.new()
	for i in 5:
		if cells.tick(43200.0):return "the texture changed with no field"
	var started: bool=cells._task>=0
	cells.finish()
	WeatherState.field=keep_field;WeatherState.cells=keep_cells
	if started or cells.count!=0 or cells.strike_rate!=0.0 or not cells.storms.is_empty():return "with no field nothing is worked out"
	for v in cells._floats:if v!=0.0:return "the texture should be empty"
	# The sky: no cells, the deck keeps the weather's whole darkening, the shader's loop is off.
	var view:=preload("res://game/world_view.gd").new()
	view.world=RailWorld.new();view.root=Node3D.new();view._build_environment()
	var dn=view.day_night
	dn.weather=preload("res://game/weather.gd").preset("stormy")
	dn.update(15*3600.0,true)
	var ok: bool=dn._cell_count_shown==0 and dn.sky_cells.count==0 and is_equal_approx(dn.deck_dark,.70)
	ok=ok and is_equal_approx(dn.environment.fog_aerial_perspective,lerpf(.2,.4,float(dn.state.daylight)))
	view.root.free()
	return ok if ok else "a fixed level's sky changed"

func test_cells_are_packed_camera_relative_far_to_near_and_fade():
	var cells:=Cells.new()
	var place:=Vector2(100000,50000)
	var list:=[_cell(7,place+Vector2(3000,0),4000.0,.9),_cell(8,place+Vector2(0,-30000),6000.0,0.0),_cell(9,place+Vector2(-15000,0),5000.0,.4)]
	cells._work(list,1000.0,place,1000.0,0.0)
	var f: PackedFloat32Array=cells._floats
	# Far to near: 30 km, 15 km, 3 km (edge 24, 10, 0 km).
	if not (is_equal_approx(f[1],-30000.0) and is_equal_approx(f[4],-15000.0) and is_equal_approx(f[8],3000.0)):return "order/rel %s" % [f.slice(0,12)]
	if f[Cells.WIDTH*4+3]!=1.0:return "a journey's first cells show at once"
	# The shared texel: the noise anchor starts at the camera's place and moves with the air.
	var shared_at:=Cells.SLOTS*4
	if not (is_equal_approx(f[shared_at],place.x) and is_equal_approx(f[shared_at+1],place.y)):return "anchor"
	if cells._count_next!=Cells.SLOTS:return "count"
	# Lightning: only the storms, by their strength.
	if cells._storms_next.size()!=2:return "storms %d" % cells._storms_next.size()
	if absf(cells._rate_next-(Cells.strikes_a_minute(.9)+Cells.strikes_a_minute(.4)))>1e-5:return "rate"
	# Moved on by their drift since they were published, relative to where the camera is now.
	cells._work(list,1000.0,place+Vector2(500,0),1010.0,1.0)
	if not is_equal_approx(cells._floats[8],3000.0+80.0-500.0):return "drift %f" % cells._floats[8]
	# The air moved 10 s at the cells' drift (8, -4): the anchor is the place less that.
	if not cells._floats[Cells.SLOTS*4]==place.x+500.0-80.0:return "anchor drift %f" % cells._floats[Cells.SLOTS*4]
	# A cell gone from the list fades over FADE_SECONDS, then goes.
	cells._work(list.slice(0,2),1000.0,place,1010.0,2.0)
	var faded:=-1.0
	for i in Cells.SLOTS:
		if is_equal_approx(cells._floats[i*4],-15000.0+88.0):faded=cells._floats[Cells.WIDTH*4+i*4+3]
	if absf(faded-(1.0-1.0/Cells.FADE_SECONDS))>.01:return "fade %f" % faded
	for i in 6:cells._work([],1000.0,place,1010.0,3.0+i)
	if not cells._live.is_empty() or cells._count_next!=0:return "everything should have faded away"
	return true

func test_lightning_strikes_inside_storm_cells_at_a_rare_rate():
	if Cells.strikes_a_minute(0.0)!=0.0 or Cells.strikes_a_minute(.04)!=0.0:return "no storm, no lightning"
	# The field's deep cells without lightning (storm .1-.3) hardly ever strike; its electric
	# storms (.6-1) do.
	if Cells.strikes_a_minute(.3)>.001 or Cells.strikes_a_minute(.6)<.2:return "only electric storms strike"
	if absf(Cells.strikes_a_minute(1.0)-Cells.STORM_STRIKES)>1e-6 or Cells.STORM_STRIKES>2.0:return "a full storm: a strike or so a minute"
	if Cells.strikes_a_minute(.5)>=Cells.strikes_a_minute(.9):return "rate follows the storm"
	var rng:=RandomNumberGenerator.new();rng.seed=5
	var cell:=_cell(4,Vector2(20000,-7000),6000.0,1.0)
	for i in 500:
		var p:=Cells.strike_point(cell,rng)
		if p.distance_to(cell.centre)>cell.radius*.9:return "strike outside the cell's middle"
	# The flash's way out through the cell's rain.
	if absf(Cells.chord_inside(Vector2(20000,-7000),Vector2.ZERO,cell.centre,6000.0)-6000.0)>1.0:return "chord from the centre"
	if Cells.chord_inside(Vector2(0,30000),Vector2.ZERO,cell.centre,6000.0)!=0.0:return "a line beside the cell"
	# The dome's cell vectors put the cloud where the strike is.
	var v: Array=Lightning._cell_vectors(cell,Vector2(5000,0))
	if not ((v[0] as Vector4).is_equal_approx(Vector4(15000,-7000,6000,6000)) and is_equal_approx((v[2] as Vector4).w,2400.0) and (v[3] as Vector4).w>1.0):return "dome cell %s" % [v]
	# An elongated cell keeps its half-axes and long axis.
	var long:=_cell(5,Vector2(0,20000),9000.0,1.0);long.length=9000.0;long.width=4000.0;long.heading=.5
	var lv: Array=Lightning._cell_vectors(long,Vector2.ZERO)
	if not ((lv[0] as Vector4).z==9000.0 and (lv[0] as Vector4).w==4000.0 and (lv[3] as Vector4).x==.5):return "elongated dome cell %s" % [lv]
	# A sheet of steady rain is marked by a negative seed (the sky draws it as a flat deck).
	long.sheet=true
	if (Lightning._cell_vectors(long,Vector2.ZERO)[2] as Vector4).x>=0.0:return "sheet mark (dome)"
	var sheets:=Cells.new()
	var sh:=_cell(6,Vector2(0,30000),30000.0);sh.sheet=true
	sheets._work([sh,_cell(7,Vector2(5000,0),3000.0)],0.0,Vector2.ZERO,0.0,0.0)
	var a0: float=sheets._floats[Cells.WIDTH*2*4];var a1: float=sheets._floats[Cells.WIDTH*2*4+4]
	if not ((a0<0.0)!=(a1<0.0)):return "sheet mark (sky) %f %f" % [a0,a1]
	return true

func test_thunder_delay_direction_and_silence_far_off():
	if not is_equal_approx(Cells.thunder_delay(3430.0),10.0):return "343 m/s"
	# Within 10 km (every fixed level's strikes) thunder is as before.
	var near:=Audio.thunder_voice(8000.0,1.0)
	var far_bank:=Audio.LEVEL.thunder_far-8.0*log(8000.0/5000.0)/log(10.0)
	if not is_equal_approx(float(near.gain_db),minf(far_bank,0.0)):return "8 km thunder changed: %f" % near.gain_db
	# Beyond, it fades and dulls into a low roll, and past THUNDER_HEARD it is not played.
	var a:=Audio.thunder_voice(15000.0,1.0);var b:=Audio.thunder_voice(20000.0,1.0)
	if not (float(b.gain_db)<float(a.gain_db) and float(a.gain_db)<float(near.gain_db)):return "far thunder should fade"
	if not (float(b.cutoff)<float(a.cutoff) and float(b.cutoff)<5000.0):return "far thunder should be low"
	if Audio.THUNDER_HEARD>25000.0 or Audio.THUNDER_HEARD<15000.0:return "audible range"
	return true
