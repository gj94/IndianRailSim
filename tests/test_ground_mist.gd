extends RefCounted
## Ground mist (game/ground_mist.gd, docs/ground-mist.md): its hours and weathers, where it lies, and what it may never hide.
## The same over the whole real map: tools/check_ground_mist.gd -- --all.
const Mist := preload("res://game/ground_mist.gd")
const Sight := preload("res://game/sight_lines.gd")
const Edges := preload("res://tests/test_track_edges.gd")

class Paddy extends "res://tests/test_track_edges.gd".Land:
	func ground_at(x: float,z: float) -> float:return 1.0+3.0*smoothstep(22.0,8.0,absf(z-200.0))+(9.0*smoothstep(330.0,420.0,z)) # a bank through fields, a hill beyond
	func height_at(x: float,z: float) -> float:return ground_at(x,z)

func _lay(land) -> void:
	for x in 4:
		var c=Edges.new()._chunk(land,x);c.mask.fill(2);Mist.tile(c);c.root.free()

func test_its_hours_and_weathers() -> Variant:
	var thick:=func(h: float,rain:=0.0,wind:=.5,cloud:=0.0) -> float:return Mist.amount(h,rain,wind,cloud,.5).thick
	if thick.call(6.0)<.7:return "hardly any at six on a clear calm morning"
	for h: float in [9.0,12.0,18.0,22.0,1.0]:
		if thick.call(h)>.01:return "mist at %s" % h
	if thick.call(7.5)>=thick.call(6.2):return "the sun does not thin it"
	if thick.call(6.0,.4)>0.0:return "mist in the rain"
	if thick.call(6.0,0.0,4.5)>0.0:return "mist in a wind"
	if thick.call(6.0,0.0,.5,.95)>.4*thick.call(6.0):return "as much under cloud as under a clear sky"
	var last:=0.0
	for i in 1441:
		var now: float=thick.call(i/60.0)
		if absf(now-last)>.02:return "a jump at %.2f h" % (i/60.0)
		last=now
	return true

func test_it_lies_low_and_level() -> Variant:
	Sight.clear();_lay(Paddy.new())
	var field: Vector3=Mist.at(Vector2(700,100));var hill: Vector3=Mist.at(Vector2(700,450))
	if field.y<.7:return "paddy makes %.2f" % field.y
	if hill.y>field.y*.6 and hill.x>7.0:return "as much on the hill as in the field"
	if absf(field.x-1.0)>.8:return "its level in the field is %.1f m, the field lies at 1.0" % field.x
	return true

func test_a_signal_is_seen_through_it() -> Variant:
	var land:=Paddy.new();Sight.clear();Sight.add("signal",Vector3(1500,4,203),Vector2(1,0));_lay(land)
	var now:=Mist.amount(5.9,0.0,.5,0.0,1.0);var head:=Vector3(1500,7.6,203)
	for back in range(20,521,20):
		var seen:=Mist.through(Vector3(1500-back,8.0,200),head,now)
		if seen<Mist.SEEN:return "%.2f of a signal's light comes through from %d m" % [seen,back]
	# And yet the fields beside the line lie in it.
	var over:=Mist.through(Vector3(1300,8.0,200),Vector3(1300,1.2,90),now)
	return true if over<.6 else "the field is clear: %.2f" % over

func test_no_dive_where_something_must_be_read() -> Variant:
	var now:=Mist.amount(5.9,0.0,.5,0.0,1.0);var land:=Paddy.new();Sight.clear();_lay(land);var found:=Vector2.INF
	for i in 180:
		var p:=Vector2(60+i*10.0,200)
		if Mist.density(8.0,Mist.at(p),now)>.02:found=p;break
	if found==Vector2.INF:return "the train never dives into it"
	Sight.add("signal",Vector3(found.x+400,4,203),Vector2(1,0));_lay(land);Sight.clear()
	var still:=Mist.density(8.0,Mist.at(found),now)
	return true if still<.003 else "a hollow full of mist (%.3f) 400 m before a signal" % still
