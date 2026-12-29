extends "res://tools/check_track_edges.gd"
## Whether a raft of water hyacinth ever leaves the water (docs/track-edges.md "Rafts adrift"):
##   <godot> --headless --path . --script res://tools/check_water_drift.gd -- --all [--part=0/2]     every tile with a line in it,
##       without houses, roads and boats;   -- "--at=<places>"   whole tiles, with boats, nets and roads
## Every raft is followed through the day, a place every ten minutes: not in a bank or an island, not under the deck of the line, not in a
## boat's beat, a net or another raft, and never faster than 12 cm/s. Exit code 1 if one is.
const Mats := preload("res://game/water_mat.gd")
const Drift := preload("res://game/water_drift.gd")
var rafts_seen:=0;var beats:=0;var piers:=0;var tiles_with:=0;var slowest:=0;var fastest:=0.0

func run() -> void:
	Mats.record=true
	await super.run()

func _follow(c) -> void:
	var rafts: Array=c.root.get_meta("water_rafts",[]) if c.root.has_meta("water_rafts") else []
	slowest=maxi(slowest,int(c.root.get_meta("water_drift_usec",0)))
	if rafts.is_empty():return
	tiles_with+=1;var o:=Vector2(c.origin.x,c.origin.z);var rings:=[];var groups:={}
	for feature: Dictionary in c.tile_features:
		if feature.kind!="water":continue
		for poly: Array in (feature.geometry.coordinates if feature.geometry.type=="MultiPolygon" else [feature.geometry.coordinates]):
			for ring: Array in poly:
				var points:=PackedVector2Array();for v in ring:points.append(Vector2(v[0],v[1]))
				rings.append(points)
	var others: Array=c.root.get_meta("water_beats",[]).duplicate() if c.root.has_meta("water_beats") else []
	if c.root.has_meta("water_things"):
		for t: Vector3 in c.root.get_meta("water_things"):others.append([Vector2(t.x,t.y),Vector2(t.x,t.y),t.z])
	for raft: Dictionary in rafts:groups[raft.from]=raft.pier
	if tiles_with%12==1: # some places to look at (tools/look.gd --at=xz:...)
		var close: Dictionary=rafts[0]
		for raft: Dictionary in rafts:
			if c.geo.rail_distance(raft.from.x,raft.from.y)<c.geo.rail_distance(close.from.x,close.from.y):close=raft
		print("DRIFT %d rafts, the nearest to a train at xz:%.0f,%.0f, %.0f m off%s" % [rafts.size(),close.from.x,close.from.y,c.geo.rail_distance(close.from.x,close.from.y)," (to a pier)" if close.pier else ""])
	beats+=groups.size();rafts_seen+=rafts.size();for g in groups:piers+=int(groups[g])
	var last:=[]
	for step in 145:
		var h:=step/6.0;var now:=[]
		for i in rafts.size():
			var p: Vector2=Drift.place(rafts[i],h)[0]-o;var r: float=rafts[i].radius;var what:=""
			var inside:=false;var shore:=INF
			for ring: PackedVector2Array in rings:
				if Geometry2D.is_point_in_polygon(p,ring):inside=not inside
				for k in range(1,ring.size()):
					var a:=ring[k-1];var b:=ring[k]
					if (absf(a.x-b.x)<.01 and (a.x<.5 or a.x>511.5)) or (absf(a.y-b.y)<.01 and (a.y<.5 or a.y>511.5)):continue
					if minf(a.x,b.x)-p.x>r or p.x-maxf(a.x,b.x)>r or minf(a.y,b.y)-p.y>r or p.y-maxf(a.y,b.y)>r:continue
					shore=minf(shore,p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)))
			if not inside and rings.size()==1:what="on land"
			elif shore<r:what="in a bank"
			elif c.geo.rail_distance(p.x+o.x,p.y+o.y)-r<Drift.PIER-.3:what="under a track's deck"
			for t: Array in others:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,t[0],t[1]))<r+float(t[2]):what="in a boat's way or a net"
			for j in i:
				if p.distance_to(now[j])<r+float(rafts[j].radius)-.12:what="in another raft"
			now.append(p)
			if step>0:fastest=maxf(fastest,p.distance_to(last[i])/600.0)
			if what!="":bad+=1;print("DRIFT %s at xz:%.0f,%.0f, %.1f h" % [what,p.x+o.x,p.y+o.y,h])
		last=now

func _all(_walker) -> void:
	var part: PackedStringArray=str(args.get("part","0/1")).split("/");var tiles:={};var geo=wv.geo
	for seg: Dictionary in geo.segments:
		if seg.get("depot",false):continue
		for dx in [-240.0,0.0,240.0]:
			for dz in [-240.0,0.0,240.0]:tiles[Vector2i(floori((seg.a.x+dx)/512),floori((seg.a.z+dz)/512))]=true
	var keys:=tiles.keys();keys.sort()
	for k in range(int(part[0])*keys.size()/int(part[1]),(int(part[0])+1)*keys.size()/int(part[1])):
		var key: Vector2i=keys[k];var c=Chunk.new(geo,wv.materials,wv.assets)
		c.origin=Vector3(key.x*512,0,key.y*512);c.root=Node3D.new();c.library=Shelf.new()
		var tile: Dictionary=geo.tile(key);c.tile_features=tile.get("features",[]);c.mask=Marshalls.base64_to_raw(tile.get("mask",""));c.flora=Chunk.Flora.field(c.origin)
		for feature in c.tile_features:
			if feature.kind=="water":c.water_levels.append({geometry=feature.geometry,height=feature.get("water_height",0.0)})
		if not c.water_levels.is_empty():c._index_shores();Mats.add(c);_follow(c)
		c.root.free()
	_done("%d tiles" % keys.size())

func _done(what: String) -> void:
	print("DRIFT %s: %d of them with rafts, %d rafts on %d beats, %d of these to a pier; slowest tile %.1f ms, fastest raft %.1f cm/s" % [what,tiles_with,rafts_seen,beats,piers,slowest*.001,fastest*100.0])
	print("DRIFT %d faults" % bad);quit(1 if bad>0 else 0)

## Whole tiles round the places (tools/check_track_edges.gd run() has built them).
func _check(place: Dictionary,_placed: Array,_walker) -> void:
	for node in _tiles(stage,[]):
		var c=Chunk.new(wv.geo,wv.materials,wv.assets);c.root=node;c.origin=node.position+wv.coordinate_origin
		var tile: Dictionary=wv.geo.tile(Vector2i(roundi(c.origin.x/512),roundi(c.origin.z/512)));c.tile_features=tile.get("features",[])
		_follow(c)
	print("DRIFT %s: %d tiles with rafts, %d rafts on %d beats, %d to a pier, fastest %.1f cm/s, %d faults" % [place.tag,tiles_with,rafts_seen,beats,piers,fastest*100.0,bad])
