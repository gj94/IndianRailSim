extends RefCounted
## Water hyacinth adrift (game/water_drift.gd, docs/track-edges.md): on made-up canals and lakes beside a straight line.
const Drift := preload("res://game/water_drift.gd")
const Mats := preload("res://game/water_mat.gd")
const Edges := preload("res://tests/test_track_edges.gd")

func _rafts(ring: Array,tags: Dictionary,tiles:=[0,1,2,3],things:=[]) -> Array:
	Mats.prepare(NoiseTexture2D.new());var out:=[]
	for x: int in tiles:
		var land:=Edges.Land.new();land.station_sites={};var maker:=Edges.new();var c=maker._chunk(land,x)
		maker._water(c,ring,tags)
		if not things.is_empty():c.root.set_meta("water_things",things)
		Mats.record=true;Mats.add(c);Mats.record=false
		for raft: Dictionary in c.root.get_meta("water_rafts",[]):
			raft.tile=x;out.append(raft)
		if OS.has_environment("DRIFT_TIMES"):print("DRIFT tile %d: %.0f ms of %.0f ms, %s" % [x,int(c.root.get_meta("water_drift_usec",0))*.001,int(c.root.get_meta("water_mats").usec)*.001,c.root.get_meta("water_mats")])
		c.root.free()
	return out

const CANAL := [[60.0,215.0],[300.0,216.0],[420.0,240.0],[508.0,300.0],[500.0,318.0],[412.0,258.0],[298.0,234.0],[60.0,233.0],[60.0,215.0]]
const LAKE := [[30.0,215.0],[480.0,215.0],[470.0,400.0],[250.0,440.0],[40.0,380.0],[30.0,215.0]]

func _check(ring: Array,tags: Dictionary,least: int) -> Variant:
	var things:=[Vector3(200,300,12)]
	var rafts:=_rafts(ring,tags,[0,1,2,3],things)
	if rafts.size()<least:return "only %d rafts" % rafts.size()
	var shore:=PackedVector2Array();for v in ring:shore.append(Vector2(v[0],v[1]))
	for h10 in range(0,240,3):
		var now:=[]
		for raft: Dictionary in rafts:
			var p: Vector2=Drift.place(raft,h10*.1)[0]-Vector2(raft.tile*512.0,0);var r: float=raft.radius
			if not Geometry2D.is_point_in_polygon(p,shore):return "a raft on land at %s, %.1f h" % [p,h10*.1]
			for i in shore.size()-1:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,shore[i],shore[i+1]))<r:return "a raft in the bank at %s, %.1f h" % [p,h10*.1]
			if absf(p.y-Edges.RAIL_Z)-r<Drift.PIER-.2:return "a raft under the bridge at %s" % p
			if p.distance_to(Vector2(200,300))<12.0+r:return "a raft in a boat at %s" % p
			for other: Array in now:
				if other[2]==raft.tile and p.distance_to(other[0])<r+other[1]-.1:return "two rafts in one place at %s, %.1f h" % [p,h10*.1]
			now.append([p,r,raft.tile])
	return true

func test_rafts_keep_to_open_water_all_day_on_a_canal() -> Variant:return _check(CANAL,{water="canal"},8)
func test_rafts_keep_to_open_water_all_day_on_a_lake() -> Variant:return _check(LAKE,{water="lagoon"},15)

func test_rafts_drift_slowly_and_come_round_at_midnight() -> Variant:
	var rafts:=_rafts(LAKE,{water="lagoon"});var moved:=0;var ashore:=0
	for raft: Dictionary in rafts:
		if (Drift.place(raft,23.99999)[0] as Vector2).distance_to(Drift.place(raft,0.0)[0])>.05:return "a jump at midnight"
		if (Drift.place(raft,8.0)[0] as Vector2).distance_to(Drift.place(raft,9.0)[0])>1.0:moved+=1
		var last: Vector2=Drift.place(raft,0.0)[0];var still:=0
		for i in range(1,1441):
			var p: Vector2=Drift.place(raft,i/60.0)[0]
			if p.distance_to(last)>7.2:return "a raft makes %.1f m in a minute" % p.distance_to(last) # (12 cm/s)
			if p.distance_to(last)<.2:still+=1
			last=p
		if still>240:ashore+=1
	if moved*3<rafts.size():return "only %d of %d move in an hour" % [moved,rafts.size()]
	return true if ashore*3>rafts.size() else "hardly any lies still for four hours of the day"

func test_the_same_rafts_again() -> Variant:
	var a:=_rafts(CANAL,{water="canal"},[1]);var b:=_rafts(CANAL,{water="canal"},[1])
	return true if a==b and not a.is_empty() else "a tile built twice has other rafts"

func test_the_shader_has_the_same_sums() -> Variant:
	var text:=FileAccess.get_file_as_string("res://game/shaders/water_drift.gdshaderinc")
	for part in [".50 * sin(day * 2.0 * h + 1.3)",".55 * cos(day * (h - 15.0))",".30 * sin(day * floor(9.0 + fract(group * 7.3) * 6.0) * h + group * 6.2831853)","1.1 * sin(day * floor(4.0 + fract(group * 13.7) * 5.0) * drift_clock + group * 20.0)","(1.0 + m[1].y * 4.0 * u * (1.0 - u))"]:
		if not part in text:return "the shader no longer has %s" % part
	return true
