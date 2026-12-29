extends RefCounted
## The open trackside data and what is made of it (docs/open-trackside-data.md): the packed
## tiles read back whole, houses keep off each other, and the drawing rules hold.
const Open:=preload("res://game/open_trackside.gd")
const Houses:=preload("res://game/open_trackside_houses.gd")

func _sample() -> Array:
	var full:=Open.full_tiles()
	return range(0,full.size(),maxi(1,full.size()/24)).map(func(i):return full[i])

func test_data_is_not_part_of_the_sealed_day():
	if "data/routes" in Open.ROOT:return "open trackside data would seal the prepared day"
	Open.prepare()
	if Open._packs.is_empty():return "no open trackside pack found"
	var filter:=FileAccess.get_file_as_string("res://export_presets.cfg")
	for folder in ["assets","data/scenery"]:
		for ending in ["bin","json"]:
			if not filter.contains("%s/open_trackside/*.%s" % [folder,ending]):return "the export leaves %s/open_trackside/*.%s out" % [folder,ending]
	return true

func test_tiles_read_back():
	for key in _sample():
		var data:=Open.read(key)
		if data.is_empty():return "tile %s not read" % key
		if data.share.size()!=4096 or data.tall.size()!=4096:return "cover grid of %s is %d + %d" % [key,data.share.size(),data.tall.size()]
		for b in data.buildings:
			if b.w<1.0 or b.d<1.0 or b.w>260.0 or b.d>200.0:return "house of %.1f x %.1f m in %s" % [b.w,b.d,key]
			if b.kind>Open.BLOCK or b.storeys<1 or b.storeys>40 or b.front>3:return "bad record in %s: %s" % [key,b]
			# (A wing stays with its main block, wherever its own middle lies.)
			if b.part==0 and (b.x<-1.0 or b.y<-1.0 or b.x>513.0 or b.y>513.0):return "house outside its tile %s" % key
			if b.part>0 and not data.buildings.any(func(m):return m.group==b.group and m.part==0):return "a wing without its main block in %s" % key
			if b.use>9 or b.region>3:return "bad record in %s: %s" % [key,b]
		if data.kinds and (data.setting.size()!=256 or data.palms.size()!=256 or data.far.size()!=data.far_count*9):return "grids or far houses of %s are cut short" % key
		for k in range(0,data.trees.size(),Open.TREE):
			if data.kinds!=(data.trees[k+5]>0):return "tree of kind %d in %s" % [data.trees[k+5],key]
			if data.kinds and not Open.KINDS.has(int(data.trees[k+5])):return "no model stands for kind %d" % data.trees[k+5]
			if data.trees[k+2]<2.0 or data.trees[k+2]>51.0:return "tree of %.1f m in %s" % [data.trees[k+2],key]
	return true

func test_houses_keep_off_each_other():
	for key in _sample():
		var data:=Open.read(key)
		var rings:=[]
		if data.buildings.size()>500 and OS.get_environment("TRAIN_GAME_TEST_ALL")!="1":continue # (a minute each)
		for b in data.buildings+data.border:
			var ring:=Open.outline(b)
			var low:=ring[0];var high:=ring[0]
			for p in ring:low=low.min(p);high=high.max(p)
			rings.append([ring,Rect2(low,high-low)])
		for i in rings.size():
			for j in range(i+1,rings.size()):
				if not rings[i][1].intersects(rings[j][1]):continue
				# Party walls touch; corners may cross by a hand's breadth.
				for shared in Geometry2D.intersect_polygons(rings[i][0],rings[j][0]):
					var area:=0.0
					for k in shared.size():area+=shared[k].cross(shared[(k+1)%shared.size()])*.5
					if absf(area)>.8:return "two houses share %.1f m2 in %s at %s" % [absf(area),key,rings[i][1].position]
	return true

func test_switch_leaves_everything_as_it_was():
	var key: Vector2i=_sample()[0]
	var before:=Open.enabled
	Open.enabled=false
	var off:=Open.read(key).is_empty() and not Open.covers(key)
	Open.enabled=true
	var on:=Open.covers(key)
	Open.enabled=before
	if not off:return "the data is used although it is switched off"
	return true if on else "the data is not used although it is switched on"

func test_unnamed_trees_get_a_kind():
	var palms:=0;var all:=0
	for i in 600:
		var kind:=Open.species(7.1+fposmod(i*.37,12.0),1.2+fposmod(i*.13,4.0),fposmod(i*.05,3.0),Vector2(i*7.3,i*3.1))
		if not Open.KINDS.has(kind):return "kind %d has no models" % kind
		all+=1
		if kind in [Open.COCONUT,Open.ARECA]:palms+=1
	return true if palms>all*.25 and palms<all*.9 else "palms are %d of %d tall trees" % [palms,all]

func test_every_kind_stands_as_tall_as_measured():
	var Trees:=preload("res://game/tree_models.gd")
	for kind in range(1,21):
		if not Open.KINDS.has(kind):return "kind %d has no models" % kind
		for h: float in [2.6,3.3,4.0,5.0,6.0,7.5,9.0,14.0,18.0,22.0]:
			for wide: float in [.2,.45]:
				var pick:=Open.model_for(kind,h,h*wide,Vector2(h*7.3,kind*3.1))
				var chosen:=Trees.choose(pick.kind,Vector3(h,0,kind),pick.scale)
				if not Trees.MODELS.has(chosen[0]):return "%s is not a model" % chosen[0]
				var scale: Vector3=chosen[1];var tall: float=Trees.MODELS[chosen[0]].height*scale.y
				if h<=18.0 and absf(tall-h)>h*(.45 if kind==Open.BANANA or h<3.0 else .22):return "kind %d: %s of %.1f m for %.1f m" % [kind,chosen[0],tall,h]
				if scale.y>1.61 or scale.x>2.1 or scale.x>scale.y*3.0:return "kind %d: %s is drawn out of its shape: %s" % [kind,chosen[0],scale]
	return true

func test_far_tiles_have_houses_and_cover():
	Open.prepare()
	var names:=Open._index.keys().filter(func(k):return int(Open._index[k][4])==0)
	if names.is_empty():return "no tile with far houses only"
	var houses:=0
	for i in range(0,names.size(),maxi(1,names.size()/40)):
		var name: String=names[i]
		var data:=Open.read(Vector2i(name.get_slice("_",0).to_int(),name.get_slice("_",1).to_int()))
		if data.is_empty() or data.full or data.trees.size()>0:return "far tile %s is not one" % name
		if data.far.size()!=data.far_count*9:return "far houses of %s are cut short" % name
		for k in data.far_count:
			var floors:=int(data.far[data.far_count*8+k])
			if floors<1 or floors>40:return "a far house of %d storeys in %s" % [floors,name]
		houses+=data.far_count
	return true if houses>0 else "no far houses anywhere"

## A house stands a metre from the edge of the road that leads up to a level crossing.
func test_houses_keep_a_metre_from_a_gates_road():
	var Gates:=preload("res://game/geographic_level_crossings.gd")
	var cells:=Gates.site_cells()
	if cells.is_empty():return "no level crossings read"
	for sites: Array in cells.values():
		for site: Dictionary in sites:
			var side: Array=site.row.approaches[1]
			if side.size()<8:continue
			var road: Vector2=site.road;var across:=Vector2(-road.y,road.x)
			var on: Vector2=site.point-road*float(side[7][1])+across*float(side[7][0])
			var near:=func(gap: float) -> bool: # a house 2 m square beside that place
				var ring:=PackedVector2Array()
				for q: Vector2 in [Vector2(0,-1),Vector2(2,-1),Vector2(2,1),Vector2(0,1)]:ring.append(on+across*(site.half+gap+q.x)+road*q.y)
				return Gates.by_gate_road(ring,Open.GATE_CLEAR)
			if not near.call(.5) or not near.call(-1.5):return "A house stays within a metre of the road of "+str(site.row.id)
			if near.call(4.0):return "A house 4 m from the road is left out at "+str(site.row.id)
			return true
	return "no gate with a road up to it"
