extends "res://tools/check_track_edges.gd"
## How often the same plant, and the same group of plants, comes again within 100 m of the line (docs/track-edges.md):
##   <godot> --headless --path . --script res://tools/check_edge_repeats.gd -- --all [--every=9] [--where]
## Every ninth tile of the map that has a line in it, only the planting of track_edges.gd worked out. For the wet and the dry
## country apart. "The same": the same model in the same dress, as tall within an eighth; "from the same side" also turned the
## same way within an eighth of a turn. A group is three neighbours in the order the train passes them, on one side.
class Notes extends "res://tools/check_track_edges.gd".Shelf:
	var stood:=[]
	func place(kind,at,turn=0.0,scale=Vector3.ONE) -> void:stood.append([str(kind),at,turn,scale])
	func _put(kind,at,turn,scale) -> void:place(kind,at,turn,scale)

func _all(_walker) -> void:
	var geo=wv.geo;var tiles:={}
	for seg: Dictionary in geo.segments:
		if not seg.get("depot",false):tiles[Vector2i(floori((seg.a.x+seg.b.x)/1024.0),floori((seg.a.z+seg.b.z)/1024.0))]=true
	var keys:=tiles.keys();keys.sort();var all:={wet=_sum(),dry=_sum()}
	var tris:={}
	for k in range(0,keys.size(),int(args.get("every","9"))):
		var key: Vector2i=keys[k];var c=Chunk.new(geo,wv.materials,wv.assets)
		c.origin=Vector3(key.x*512,0,key.y*512);c.root=Node3D.new();c.library=Notes.new()
		var tile: Dictionary=geo.tile(key)
		c.tile_features=tile.get("features",[]);c.mask=Marshalls.base64_to_raw(tile.get("mask",""));c.flora=Chunk.Flora.field(c.origin)
		for feature in c.tile_features:
			if feature.kind=="water":c.water_levels.append({geometry=feature.geometry,height=feature.get("water_height",0.0)})
		c._index_shores();Edges.add(c)
		var rows:=[]
		for s: Array in c.library.stood:
			var kind: String=s[0];var p: Vector3=s[1];var scale: Vector3=s[3]
			if not Trees.MODELS.has(kind):continue
			var a:=Vector2(p.x+c.origin.x,p.z+c.origin.z);var rail: Dictionary=geo.nearest_rail(a.x,a.y)
			var dress:=roundi((scale.z/scale.x-.8)/.05) if kind.begins_with("tree_Weed") else 0
			if not tris.has(kind):
				var n:=0;var mesh: ArrayMesh=Trees.mesh(kind,"0")
				for i in mesh.get_surface_count():n+=mesh.surface_get_array_index_len(i)/3
				tris[kind]=n
			rows.append({kind=kind,look=kind+"/"+str(dress),p=a,s=float(rail.s),side=_side(geo,a,rail),turn=fposmod(float(s[2]),TAU),tall=float(Trees.MODELS[kind].height)*scale.y,tris=tris[kind]})
		var country: Dictionary=all.dry if preload("res://game/verge_growth.gd").dryness_at(c.origin.x+256,c.origin.z+256)>.45 else all.wet
		_count(rows,country);c.root.free()
		if "--where" in OS.get_cmdline_user_args() and rows.size()>0:
			rows.sort_custom(func(p,q):return p.s<q.s);var mid: Dictionary=rows[rows.size()/2]
			print("WHERE %s plants %d litter %d xz:%.0f,%.0f" % ["dry" if is_same(country,all.dry) else "wet",rows.size(),rows.filter(func(r):return r.kind=="tree_Weed_Cut").size(),mid.p.x,mid.p.y])
	for name: String in all:
		var n: Dictionary=all[name];if n.plants==0:continue
		print("REPEATS %s: %d tiles, %d plants (%.0f a tile), %d different; within 100 m of a plant: %.1f others, %.2f of them the same, %.3f the same from the same side; nearest same one %.0f m off (middle); %.1f different plants; %.1f %% of groups of three come again within 100 m; %.0f triangles a tile (nearest level), %.2f models a 64 m cell" % [name,n.tiles,n.plants,n.plants/float(n.tiles),n.looks.size(),n.near/float(n.plants),n.same/float(n.plants),n.exact/float(n.plants),_middle(n.nearest),n.kinds/float(n.plants),100.0*n.again/maxf(n.groups,1),n.tris/float(n.tiles),n.batches/maxf(n.cells,1)])
		var share:=[];for look: String in n.looks:share.append([n.looks[look],look])
		share.sort();share.reverse();print("REPEATS %s kinds: %s" % [name,", ".join(share.slice(0,60).map(func(v):return "%s %.1f%%" % [str(v[1]).trim_prefix("tree_"),100.0*v[0]/n.plants]))])
	quit()

func _sum() -> Dictionary:return {tiles=0,plants=0,near=0,same=0,exact=0,kinds=0,groups=0,again=0,tris=0,cells=0,batches=0,nearest=[],looks={}}
func _middle(a: Array) -> float:a.sort();return a[a.size()/2] if a.size()>0 else 0.0
func _side(geo,a: Vector2,rail: Dictionary) -> int:
	if not rail.has("segment"):
		for d: Vector2 in [Vector2(1,0),Vector2(0,1)]:
			var q: Dictionary=geo.nearest_rail(a.x+d.x,a.y+d.y)
			if absf(float(q.distance)-float(rail.distance))>.3:return 1 if float(q.distance)>float(rail.distance) else -1
	return 1

func _count(rows: Array,n: Dictionary) -> void:
	n.tiles+=1;n.plants+=rows.size();var cells:={}
	for a: Dictionary in rows:
		n.looks[a.look]=int(n.looks.get(a.look,0))+1;n.tris+=a.tris
		var cell:=Vector2i(floori(a.p.x/64),floori(a.p.y/64))
		if not cells.has(cell):cells[cell]={}
		cells[cell][a.kind]=true
		var kinds:={};var best:=INF
		for b: Dictionary in rows:
			if is_same(a,b):continue
			var d: float=a.p.distance_to(b.p);if d>100.0:continue
			n.near+=1;kinds[b.look]=true
			if a.look!=b.look or absf(log(a.tall/b.tall))>.118:continue
			n.same+=1;best=minf(best,d)
			if absf(angle_difference(a.turn,b.turn))<TAU/16:n.exact+=1
		n.kinds+=kinds.size()
		if best<INF:n.nearest.append(best)
	n.cells+=cells.size();for cell in cells:n.batches+=cells[cell].size()
	for side in [-1,1]:
		var line:=rows.filter(func(r):return r.side==side);line.sort_custom(func(p,q):return p.s<q.s)
		var groups:=[]
		for i in range(0,line.size()-2):
			if line[i+2].s-line[i].s<14.0:groups.append([line[i].look+line[i+1].look+line[i+2].look,line[i].s])
		for i in groups.size():
			n.groups+=1
			for j in groups.size():
				if absi(i-j)>2 and groups[i][0]==groups[j][0] and absf(groups[i][1]-groups[j][1])<100.0:n.again+=1;break
