extends RefCounted
## Towns on the night sky (game/town_glow.gd).
const Glow := preload("res://game/town_glow.gd")
const Weather := preload("res://game/weather.gd")

func _of(weight: float,far: float,level: String) -> Vector2:
	return Glow.strength(weight,far,21.0,Weather.PRESETS[level])

func test_only_bigger_towns_and_bigger_is_stronger():
	if _of(.3,5000,"clear")!=Vector2.ZERO:return "a halt glows"
	return _of(1.0,5000,"clear").x>_of(.67,5000,"clear").x and _of(.67,5000,"clear").x>0.0

func test_low_cloud_and_haze_make_it_stronger():
	var clear:=_of(1,5000,"clear");var hazy:=_of(1,5000,"hazy");var closed:=_of(1,5000,"overcast")
	if clear.y>.001:return "no cloud to light in a clear sky"
	if hazy.x<=clear.x:return "haze should carry more light"
	return closed.x+closed.y>clear.x*1.3 and _of(1,15000,"stormy").y<closed.y*.5

func test_far_towns_fade_without_an_edge_and_the_strongest_come_first():
	var last:=_of(1,0,"clear").x
	for d in range(0,34001,200):
		var s:=_of(1,d,"clear").x
		if absf(s-last)>.05:return "a step at %d m" % d
		last=s
	if last!=0.0:return "seen beyond the end"
	var towns:=PackedVector3Array()
	for i in 20:towns.append(Vector3(1000.0*i,2000.0,.4+.03*i))
	var near:=Glow.nearest(Vector3.ZERO,towns,21.0,Weather.PRESETS.clear)
	if near.size()!=Glow.MOST:return "%d" % near.size()
	for i in range(1,near.size()):if Glow._felt(near[i])>Glow._felt(near[i-1]):return "not in order"
	return true

func test_nothing_by_day_and_the_material_is_never_touched():
	var view:=preload("res://game/world_view.gd").new()
	view.world=RailWorld.new();view.root=Node3D.new();view._build_environment()
	var dn=view.day_night
	dn.towns=PackedVector3Array([Vector3(4000,0,1)]);dn.eye=Vector3.ZERO
	dn.update(79200.0,true)
	var before=dn.sky_material.get_shader_parameter("town_sky")
	var lit: float=dn.town_glow._image.get_pixel(0,0).b
	dn.eye=Vector3(2000,0,0);dn.town_glow._told=-100000;dn.update(79201.0)
	var nearer: float=dn.town_glow._image.get_pixel(0,0).r
	var same: bool=before==dn.sky_material.get_shader_parameter("town_sky")
	dn.update(43200.0,true)
	var noon: float=dn.town_glow._image.get_pixel(0,0).b
	view.root.free()
	return lit>.1 and absf(nearer-2.0)<.01 and same and noon==0.0

func test_later_at_night_it_is_fainter():
	for m in 1440:if absf(Glow.by_hour(m/60.0)-Glow.by_hour((m+1)/60.0))>.02:return "jump at %d" % m
	return Glow.by_hour(20.0)==1.0 and Glow.by_hour(3.0)<.6
