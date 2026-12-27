extends RefCounted
## The open trackside data and what is made of it (docs/open-trackside-data.md): the packed
## tiles read back whole, houses keep off each other, and the drawing rules hold.
const Open:=preload("res://game/open_trackside.gd")
const Houses:=preload("res://game/open_trackside_houses.gd")

func _sample() -> Array:
	Open.prepare()
	var full:=Open._index.keys().filter(func(k):return Open._index[k][4])
	full.sort()
	return range(0,full.size(),maxi(1,full.size()/12)).map(func(i):return full[i])

func test_data_is_not_part_of_the_sealed_day():
	if "data/routes" in Open.ROOT:return "open trackside data would seal the prepared day"
	if Open._packs().is_empty():return "no open trackside pack found"
	var filter:=FileAccess.get_file_as_string("res://export_presets.cfg")
	if not filter.contains("data/scenery/open_trackside/*.bin") or not filter.contains("data/scenery/open_trackside/*.json"):return "the export leaves the open trackside data out"
	return true

func test_tiles_read_back():
	for key in _sample():
		var data:=Open.read(key)
		if data.is_empty():return "tile %s not read" % key
		if data.share.size()!=4096 or data.tall.size()!=4096:return "cover grid of %s is %d + %d" % [key,data.share.size(),data.tall.size()]
		for b in data.buildings:
			if b.w<1.0 or b.d<1.0 or b.w>260.0 or b.d>200.0:return "house of %.1f x %.1f m in %s" % [b.w,b.d,key]
			if b.kind>Open.BLOCK or b.storeys<1 or b.storeys>8 or b.front>3:return "bad record in %s: %s" % [key,b]
			if b.x<-1.0 or b.y<-1.0 or b.x>513.0 or b.y>513.0:return "house outside its tile %s" % key
		for k in range(0,data.trees.size(),5):
			if data.trees[k+2]<2.0 or data.trees[k+2]>51.0:return "tree of %.1f m in %s" % [data.trees[k+2],key]
	return true

func test_houses_keep_off_each_other():
	for key in _sample():
		var data:=Open.read(key)
		var rings:=[]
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

func test_trees_follow_the_measured_height():
	var palms:=0;var all:=0
	for i in 600:
		var p:=Vector2(i*7.3,i*3.1);var h:=2.6+fposmod(i*.37,17.0)
		for beside in [true,false]:
			var pick:=Open.species(h,1.2+fposmod(i*.13,4.0),fposmod(i*.05,3.0),p,beside)
			if beside and pick.kind=="mango_tree":return "the heavy broadleaf stands beside the line"
			if not beside and pick.kind!="shrub" and not Open.MADE_FAR.has(pick.kind):return "%s has no billboard" % pick.kind
			var stands: float=(Open.MADE[pick.kind].x if beside or pick.kind=="shrub" else Open.MADE_FAR[pick.kind])*pick.scale.y
			if absf(stands-h)>maxf(2.4,h*.22):return "%s of %.1f m for a canopy of %.1f m" % [pick.kind,stands,h]
			if h>7.0:
				all+=1
				if "oconut" in pick.kind or "palm" in pick.kind:palms+=1
	if palms<all*.25 or palms>all*.85:return "palms are %d of %d tall trees" % [palms,all]
	return true
