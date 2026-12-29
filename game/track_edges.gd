extends RefCounted
## What grows wild between the ballast and the trees (docs/track-edges.md). In Kerala bushes smothered in creepers,
## communist green, lantana, tall grass and young pioneer trees, in thick stretches with cleared ones between; in the dry
## country Prosopis, avaram, calotropis and dead grass, far apart. Which of them, by how wet, shady and dry a place is and
## by who came first: a stand is mostly one or two kinds and gives way to others in 50 to 200 m. The low carpet under them is
## verge_growth.gd's. Creepers up some masts' feet.
## Never in the trains' room, on the ballast or the path beside it, on roads, yards, stations and bridges, by gates and
## huts, nor where a driver could no longer see a signal, a board or a gate (sight_lines.gd).
## Called by the tile builders (threads): nothing here outlives the tile.
const Verge := preload("res://game/verge_growth.gd")
const Carpet := preload("res://game/verge_carpet.gd")
const Sites := preload("res://game/coastal_station_sites.gd")
const Planting := preload("res://game/geographic_planting_site.gd")
const Flora := preload("res://game/regional_flora.gd")
const Sight := preload("res://game/sight_lines.gd")
const Trees := preload("res://game/tree_models.gd")
const Crossings := preload("res://game/geographic_level_crossings.gd")
const GhatData := preload("res://game/ghat_data.gd")
const MAST := "tree_Weed_Climb"
const LITTER := "tree_Weed_Cut"     # what a clearing gang has left
const THORN := "tree_Thorn_A"       # a Prosopis tree, in the dry country's stands
## Who grows here: [model, its dress in weeds.json (-1: it has none), from and to what height in metres, how often,
## how much it is for the wet and how much for the shade (-1..1), from and to what distance from the track].
const WET := [
	["tree_Weed_Heap",0,1.5,2.8,1.45,0,.2,7.4,99],["tree_Weed_Heap",1,1.4,2.7,1.45,.4,0,7.4,99],["tree_Weed_Heap",2,1.4,2.6,1.01,.2,-.4,7.4,99],
	["tree_Weed_Heap",3,1.3,2.3,0.72,-.1,.7,8.5,99],["tree_Weed_Heap",4,1.4,2.6,0.87,.2,-.3,8.5,99],["tree_Weed_Heap",5,1.4,2.7,0.43,-.4,0,7.4,99],
	["tree_Weed_Heap",6,1.4,2.6,0.36,-.2,0,7.4,99],["tree_Weed_Heap",7,.9,1.6,0.58,.5,-.3,7.4,99],
	["tree_Weed_Hump",0,2.3,3.9,0.65,0,.3,10.5,99],["tree_Weed_Hump",1,2.2,3.9,0.65,.4,0,10.5,99],["tree_Weed_Hump",2,2.2,3.6,0.43,.2,-.3,10.5,99],
	["tree_Weed_Hump",3,2.0,3.2,0.43,-.5,-.2,10.5,99],["tree_Weed_Hump",4,2.3,3.9,0.17,-.4,0,10.5,99],["tree_Weed_Hump",6,2.0,3.4,0.36,.2,-.3,10.5,99],["tree_Weed_Hump",7,2.4,4.0,0.43,.1,.9,10.5,99],
	["tree_Weed_Mat",0,.6,1.2,1.0,.5,-.3,5.4,13],["tree_Weed_Mat",1,.6,1.2,.6,-.1,-.5,5.4,13],["tree_Weed_Mat",2,.7,1.3,.55,.6,.8,5.4,99],
	["tree_Weed_Mat",3,.7,1.4,.6,.2,-.3,5.4,15],["tree_Weed_Mat",4,.7,1.4,.9,.4,0,5.4,15],["tree_Weed_Mat",5,.7,1.4,.7,0,.2,5.4,15],["tree_Weed_Mat",6,.8,1.5,.4,-.4,-.2,5.4,15],["tree_Weed_Mat",7,.6,1.2,.15,-.5,0,5.4,13],
	["tree_Weed_Shrub",0,1.3,2.4,2.2,-.2,-.1,6.0,99],["tree_Weed_Shrub",1,1.2,2.1,.30,-.6,0,6.0,99],["tree_Weed_Shrub",2,1.1,2.0,1.4,-.5,-.3,6.0,99],
	["tree_Weed_Shrub",3,1.0,1.8,1.1,0,.8,6.5,99],["tree_Weed_Shrub",4,1.6,2.5,.6,-.1,-.7,7.0,99],["tree_Weed_Shrub",5,1.1,1.9,.12,-.9,-.9,6.5,99],
	["tree_Weed_Broad",0,2.2,4.3,.45,.2,.2,10.0,99],["tree_Weed_Broad",1,2.2,4.4,.25,-.3,-.1,10.5,99],["tree_Weed_Broad",2,2.0,3.5,.25,-.1,-.7,9.0,99],["tree_Weed_Broad",3,1.6,2.8,.2,0,.8,9.0,99],
	["tree_Weed_Broad",5,1.8,3.4,.3,.2,0,9.5,99],["tree_Weed_Broad",6,1.9,3.2,.15,-.2,-.6,9.0,99],["tree_Weed_Broad",7,2.4,4.4,.25,.2,.6,10.0,99],
	["tree_Weed_Cane",0,1.4,2.8,1.1,.2,-.6,6.0,99],["tree_Weed_Cane",1,1.8,3.1,.9,.9,-.6,7.4,99],["tree_Weed_Cane",2,1.3,2.5,.45,-.3,-.4,6.0,99],["tree_Weed_Cane",3,1.4,2.6,.08,.5,-.8,6.5,99],["tree_Weed_Cane",4,1.0,2.0,.12,-.6,-.2,6.0,99],["tree_Weed_Cane",6,1.6,2.9,.5,1.0,-.2,7.4,99],
	["tree_Weed_Cane",0,.7,1.3,.9,0,-.5,5.4,12],["tree_Weed_Cane",2,.7,1.3,.4,-.4,-.4,5.4,12],["tree_Weed_Cane",3,.8,1.4,.06,.2,-.8,5.4,12],["tree_Weed_Cane",6,.7,1.3,.45,1.0,0,5.4,14],["tree_Weed_Cane",4,.6,1.1,.12,-.7,-.3,5.4,12],
	["tree_Taro_A",-1,.9,1.4,1.0,1.0,.7,6.0,99],
	["tree_Banana_A",-1,2.4,3.9,.05,.5,.2,11.5,99],["tf3_KL_LS_Coconut_Juvenile_C",-1,2.2,3.8,.06,0,-.3,12.5,99]]
const DRY := [
	["tree_Weed_Thorn",0,1.2,2.8,1.6,0,0,7.4,99],["tree_Weed_Thorn",1,1.0,2.4,.45,-.6,0,7.4,99],["tree_Weed_Thorn",2,1.0,2.0,.8,-.2,-.3,6.5,99],["tree_Weed_Thorn",4,1.0,1.9,.35,.4,0,7.4,99],
	["tree_Weed_Thorn",5,1.2,2.7,.7,0,0,7.4,99],["tree_Weed_Thorn",6,.9,1.8,.25,-.6,0,6.5,99],["tree_Weed_Thorn",7,1.0,2.4,.8,-.5,0,7.4,99],
	["tree_Weed_Shrub",5,.9,1.9,1.2,-.1,-.4,6.0,99],["tree_Weed_Shrub",6,.8,1.6,.8,-.2,-.2,6.0,99],["tree_Weed_Shrub",7,.8,1.6,.4,.2,0,6.5,99],["tree_Weed_Shrub",4,1.2,2.1,.25,.6,-.2,7.0,99],
	["tree_Weed_Pear",0,.6,1.2,.4,-.4,-.2,7.0,99],["tree_Weed_Pear",1,.5,1.1,.3,-.6,-.3,7.0,99],["tree_Weed_Pear",2,.7,1.3,.3,-.8,-.3,7.0,99],
	["tree_Weed_Palmyra",0,.9,1.7,.5,.1,0,7.4,99],["tree_Weed_Palmyra",1,.8,1.5,.3,-.4,0,7.4,99],
	["tree_Weed_Tuft",4,.9,1.8,.35,0,0,6.5,99],["tree_Weed_Tuft",5,1.0,1.9,.35,.3,0,6.5,99],["tree_Weed_Tuft",7,.8,1.7,.35,-.4,0,6.5,99],["tree_Weed_Tuft",2,1.0,1.9,.25,.9,0,6.5,99],
	["tree_Weed_Tuft",1,.6,1.1,.9,.3,0,5.4,99],["tree_Weed_Tuft",4,.5,1.1,1.0,0,0,5.4,99],["tree_Weed_Tuft",5,.6,1.2,1.0,.1,0,5.4,99],["tree_Weed_Tuft",7,.5,1.1,1.0,-.5,0,5.4,99],["tree_Weed_Tuft",2,.6,1.1,.3,.9,0,5.4,99],
	["tree_Thorn_A",-1,3.0,4.6,.30,0,0,14.0,99]]
const PLUME := ["tree_Weed_Cane",3]  # kans in flower: one clump by itself here and there in wet open ground
const NODE := 16.0                  # m between the places where it is worked out who grows there
const NEAREST := 4.75               # m from a track's centre to a plant's edge: past the path beside the ballast
const FARTHEST := 27.0              # of a plant's middle
const GATE := 34.0                  # kept bare round a level crossing
const STATION := 55.0               # and round a station's site; thin to twice that
## TRAIN_GAME_NO_EDGES=1 leaves all of it out, for comparing.
static var OFF := OS.get_environment("TRAIN_GAME_NO_EDGES")=="1"
static var record := false          # tests: what stands where, in the tile's meta "track_edges_placed"

const TRUNKS := ["tree_Mango_A","tree_Mango_B","tree_Jackfruit_A","tree_Cashew_A","tree_Rain_A","tree_Teak_A","tree_Forest_A","tf3_KL_LS_Coconut_Tall_A","tree_Coconut_Old_D","tree_Coconut_Garden_E","utility_pole"]
static func _h(p: Vector2,salt: int) -> float:return Verge.hash01(roundi(p.x*4.0),roundi(p.y*4.0),salt)

## How thickly the edge is grown at a place, 0..1: stretches of some 100 m, uneven within.
## `noise`: verge_growth.gd noise, or a tile's own, which keeps its lattices.
static func thickness(x: float,z: float,noise: Callable=Verge.noise) -> float:
	var stretch: float=noise.call(x,z,118.0,601)*.7+noise.call(x,z,41.0,602)*.3
	var open:=smoothstep(.37,.50,stretch)
	return 0.0 if open<=0.0 else open*smoothstep(.22,.44,noise.call(x,z,17.0,603)*.6+noise.call(x,z,7.0,604)*.4)

## The tallest thing that may stand `r` metres from a track's centre: low beside the path, a bush farther out.
static func tallest(r: float) -> float:return lerpf(1.1,4.0,smoothstep(5.6,12.0,r))

## Stretches the clearing gang has been through, 0..1: some 60 to 150 m long, stubs and litter where the bushes were.
static func cleared(x: float,z: float,noise: Callable=Verge.noise) -> float:
	return smoothstep(.655,.69,noise.call(x,z,127.0,671)*.78+noise.call(x,z,29.0,672)*.22)

## The dry country: bare for hundreds of metres, then a stand of thorn and dead grass.
static func stand(x: float,z: float,noise: Callable=Verge.noise) -> float:
	return .035+.85*smoothstep(.56,.66,noise.call(x,z,105.0,621)*.72+noise.call(x,z,31.0,622)*.28)*smoothstep(.30,.50,noise.call(x,z,9.0,623))

## Who grows round a place, as running sums over WET or DRY: how well each likes it there, and which of them came first
## (a slow noise of each one's own, 60 to 170 m: that is what makes stands).
static func company(x: float,z: float,wet: float,shade: float,dry: bool,noise: Callable=Verge.noise) -> PackedFloat32Array:
	var out:=PackedFloat32Array();var sum:=0.0;var k:=0;var shapes:={} # (each shape's own noise too: fewer of them in one place, fewer batches)
	for one: Array in (DRY if dry else WET):
		k+=1
		if not shapes.has(one[0]):shapes[one[0]]=noise.call(x,z,95.0,850+shapes.size())
		sum+=float(one[4])*exp(float(one[5])*(wet-.5)*4.5+float(one[6])*(shade-.45)*2.6+(noise.call(x,z,60.0+(k*37)%110,700+k+(100 if dry else 0))-.5)*7.0+(shapes[one[0]]-.5)*5.0)
		out.append(sum)
	return out

## One of them that may stand `r` metres from the track: [model, its dress, height], or [].
static func pick(r: float,dry: bool,who: PackedFloat32Array,roll: float,size: float) -> Array:
	var list:=DRY if dry else WET
	for again in 5: # (one that wants more room than there is: another)
		var at:=who.bsearch(fposmod(roll+again*.381966,1.0)*who[-1])
		var one: Array=list[mini(at,list.size()-1)]
		if r>=float(one[7]) and r<=float(one[8]):return [one[0],one[1],lerpf(one[2],one[3],size)]
	return []

static func add(c) -> Dictionary:
	var counts:={planted=0,sight=0,taken=0,track=0}
	c.root.set_meta("track_edges",counts)
	if OFF or c.library==null:return counts
	var began:=Time.get_ticks_usec()
	var o:=Vector2(c.origin.x,c.origin.z);var carpet=null;var nodes:={};var plumes:={};var sight:={};var gates:=[];var busy:=[];var placed:=[]
	for bx in 32:
		for bz in 32:
			var middle:=Vector2(bx*16+8,bz*16+8)+o
			var off: float=c.geo.rail_distance(middle.x,middle.y)
			if off>FARTHEST+12.0:continue
			if carpet==null: # the first block near a line
				carpet=Carpet.new(c,[],Verge,false);busy=Verge._busy(c)
				var t:=Time.get_ticks_usec();sight=Sight.lines(c.geo,Rect2(o,Vector2.ONE*512.0));counts.sight_usec=Time.get_ticks_usec()-t
				for x in range(floori((o.x-40.0)/Crossings.SITE_CELL),floori((o.x+552.0)/Crossings.SITE_CELL)+1):
					for z in range(floori((o.y-40.0)/Crossings.SITE_CELL),floori((o.y+552.0)/Crossings.SITE_CELL)+1):
						for site: Dictionary in Crossings.site_cells().get(Vector2i(x,z),[]):gates.append(site.point)
			if Sites.contains(c.geo.station_sites,middle.x,middle.y,STATION-11.0):continue
			var thin:=.35 if Sites.contains(c.geo.station_sites,middle.x,middle.y,STATION*2.0) else 1.0
			for i in 25+(49 if off<21.0 else 0): # a place about every 3.2 m; beside the path every 2.3 m
				var beside:=i>=25;var p: Vector2
				if beside:p=Vector2(bx*16+((i-25)%7)*2.2857+1.14,bz*16+((i-25)/7)*2.2857+1.14)
				else:p=Vector2(bx*16+(i%5)*3.2+1.6,bz*16+(i/5)*3.2+1.6)
				p+=Vector2(_h(p+o,611)-.5,_h(p+o,612)-.5)*(1.9 if beside else 2.6)
				var a:=p+o
				if p.x<1 or p.y<1 or p.x>511 or p.y>511:continue
				var r: float=c.geo.rail_distance(a.x,a.y)
				if r>(9.5 if beside else FARTHEST) or r<(5.4 if beside else 7.4):continue
				var roll:=_h(a,613)
				var dry:=0.0
				if not c.flora.is_empty():
					var w: Dictionary=Flora.at(c.flora,p.x,p.y);dry=clampf(float(w.dry)*.5+float(w.tn)*.45,0,1)
				var bare:=dry>.45;var fresh:=0.0 if bare else cleared(a.x,a.y,carpet._noise)*(1.0-smoothstep(12.0,19.0,r))
				var grown: float=(stand(a.x,a.y,carpet._noise) if bare else thickness(a.x,a.y,carpet._noise))*thin
				if fresh>.5:grown=.42*thin
				if roll>grown:continue
				var f: Vector4=carpet.fields(a.x,a.y)
				grown*=1.0-smoothstep(.60,.74,f.z)      # cut or grazed by houses and lanes
				grown*=lerpf(1.0,.55,smoothstep(18.0,FARTHEST,r)) # opener towards the gardens
				if not bare:grown*=lerpf(1.0,.45,smoothstep(.2,.45,dry))
				if roll>grown:continue
				# Between the places where it is known who grows there, now the one's and now the other's.
				var node:=Vector2i(roundi(a.x/NODE+_h(a,614)-.5),roundi(a.y/NODE+_h(a,615)-.5));var who=nodes.get(node)
				if who==null:
					var q:=Vector2(node)*NODE;var wood:=0.0
					if not c.flora.is_empty():wood=float(Flora.at(c.flora,q.x-o.x,q.y-o.y).forest)
					var shade: float=clampf((.5 if c._class_at(q.x-o.x,q.y-o.y)==1 else .1)+wood*.4+carpet._noise(q.x,q.y,43.0,661)*.4-.1,0,1)
					var wet: float=carpet.fields(q.x,q.y).x
					who=company(q.x,q.y,wet,shade,bare,carpet._noise);nodes[node]=[bare,who]
					if not bare and wet>.48 and shade<.42 and _h(q,691)<.16 and _h(q+Vector2(NODE,0),691)>=.16 and _h(q+Vector2(0,NODE),691)>=.16:plumes[node]=true
				else:bare=who[0];who=who[1]
				var what:=pick(minf(r,9.5) if beside else r,bare,who,_h(a,616),_h(a,620))
				if fresh>.5: # stubs and what was on them, of one age in a stretch; a little has come up again
					if _h(a,673)<.80:what=[LITTER,clampi(floori(carpet._noise(a.x,a.y,310.0,674)*3.6-.3+_h(a,675)*.5),0,2),lerpf(.35,.7,_h(a,620))]
					elif not what.is_empty():what[2]=lerpf(.5,.95,_h(a,620))
				elif not what.is_empty() and beside:what[2]=minf(what[2],lerpf(.6,1.7,_h(a,622)))
				if plumes.has(node) and r>7.6 and fresh<=.5:what=[PLUME[0],PLUME[1],lerpf(1.9,2.8,_h(a,620))]
				if what.is_empty():continue
				var stood:=_place(c,carpet,sight,gates,busy,p,r,what,counts)
				if plumes.has(node) and r>7.6 and not stood.is_empty():plumes.erase(node)
				if record and not stood.is_empty():placed.append(stood)
	if carpet!=null:_trunks(c,sight,counts,placed)
	if record:c.root.set_meta("track_edges_placed",placed)
	counts.usec=Time.get_ticks_usec()-began
	return counts

## One plant, if nothing is in its way: [kind, middle, metres from a track, half its width, its top, its dress], or [].
static func _place(c,carpet,sight: Dictionary,gates: Array,busy: Array,p: Vector2,r: float,what: Array,counts: Dictionary) -> Array:
	var model: Dictionary=Trees.MODELS[what[0]];var a:=p+Vector2(c.origin.x,c.origin.z)
	var tall:=minf(float(what[2]),tallest(r)*lerpf(.8,1.1,_h(a,617)))
	var up:=clampf(tall/float(model.height),.34,1.25)
	var wide:=clampf(up*lerpf(1.0,1.25,_h(a,618)),.42,1.2)
	var dress:=1.0 if int(what[1])<0 else sqrt(Trees.DRESS+Trees.DRESS_STEP*int(what[1])) # (which plant it is rides in z over x)
	var broad: float=float(model.width if model.has("width") else float(model.reach)*2.0)*.5*maxf(dress,1.0/dress)
	var half: float=broad*wide
	# Room to the track: smaller before it is left out.
	if r-half<NEAREST:
		var less:=(r-NEAREST)/half
		if less<.45:counts.track+=1;return []
		wide*=less;half*=less;up=minf(up,wide*1.2)
	if c._class_at(p.x,p.y) in [4,5] or carpet.behind_wall(p):counts.taken+=1;return []
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(a,minf(half*.8,6.0)):counts.track+=1;return []
	if not c.occupancy.clear(p,half*.5+.3) or not c.mapped_road_clearance.clear(p,half+.8) or c._near_mapped_rail(p,4.0+half):counts.taken+=1;return []
	if Sites.contains(c.geo.station_sites,a.x,a.y,STATION):return []
	for gate: Vector2 in gates:
		if gate.distance_squared_to(a)<GATE*GATE:return []
	for b: Vector3 in busy:
		if Vector2(b.x,b.y).distance_to(p)<b.z+half:return []
	var rail: Dictionary=c.geo.nearest_rail(a.x,a.y)
	if GhatData.in_ghat(float(rail.s)) or preload("res://game/trackside_details.gd")._on_bridge(c.geo,float(rail.s),9.0):return []
	var y:=Planting.height(c,p,.6)
	if not is_finite(y) or maxf(absf(c._ground(p.x+1.5,p.y)-c._ground(p.x-1.5,p.y)),absf(c._ground(p.x,p.y+1.5)-c._ground(p.x,p.y-1.5)))>2.3:counts.taken+=1;return []
	var top:=y+float(model.height)*up
	if Sight.blocks(sight,a,half,top):
		counts.sight+=1
		return []
	c.library.place(what[0],Vector3(p.x,y-.10,p.y),_h(a,619)*TAU,Vector3(wide/dress,up,wide*dress))
	counts.planted+=1
	return [what[0],a,r,half,top,what[1]]

## Which creeper is up a trunk or a mast there, as the root of its level scales' ratio (never over 1: no wider for it).
static func climber(a: Vector2) -> float:
	return sqrt(Trees.DRESS+Trees.DRESS_STEP*clampi(floori(Verge.noise(a.x,a.y,90.0,651)*4.6-.8+_h(a,653)),0,3))

## Creepers up the trunks of some of the trees, and up some lamp and power poles, that stand by the line (planted before this, in the tile's library).
static func _trunks(c,sight: Dictionary,counts: Dictionary,placed: Array) -> void:
	var at:=[]
	for kind: String in TRUNKS:
		for t: Transform3D in c.library.placements.get(kind,[]):
			var p:=Vector2(t.origin.x,t.origin.z);var a:=p+Vector2(c.origin.x,c.origin.z)
			var r: float=c.geo.rail_distance(a.x,a.y)
			if r<7.0 or r>32.0 or _h(a,631)>.15+.55*thickness(a.x,a.y) or Verge.dryness_at(a.x,a.y)>.3 or not c.mapped_road_clearance.clear(p,1.0 if kind!="utility_pole" else .7):continue
			at.append([t.origin,a,r])
	for item: Array in at:
		var a: Vector2=item[1];var wide:=lerpf(.6,.95,_h(a,633));var q:=climber(a);var tall:=lerpf(.7,1.35,_h(a,635));var p: Vector3=item[0]
		var half: float=float(Trees.MODELS[MAST].width)*.5*wide/q;var top: float=p.y+float(Trees.MODELS[MAST].height)*tall
		if Sight.blocks(sight,a,half,top):continue
		c.library._put(MAST,p-Vector3(0,.06,0),_h(a,637)*TAU,Vector3(wide/q,tall,wide*q))
		counts.trunks=int(counts.get("trunks",0))+1
		if record:placed.append([MAST,a,item[2],half,top,0])

## Creepers up the feet of some masts of the overhead line in the wet country (geographic_railway_chunk.gd's masts, by
## sky_water_life.gd mast): below the number plate, thin on the track's side, in the stretches where the edge is thick.
static func mast(chunk,plan: Dictionary) -> void:
	if chunk.geo==null or chunk.assets==null:return
	for foot: Array in mast_feet(chunk.geo,plan,chunk.origin):
		var context:=preload("res://game/world_view.gd").new();context.root=chunk.root
		var library:=preload("res://game/scenery_library.gd").new(context)
		library.meshes=chunk.assets.meshes;library.finishes=chunk.assets.finishes;library.impostors=chunk.assets.impostors;library.catalog=chunk.assets.catalog
		library._put(MAST,foot[0],foot[1],Vector3(foot[2],foot[3],foot[2]*foot[4]*foot[4]))
		library.flush()

## What climbs the masts of one support of the overhead line: [[where, turn, how wide, how tall, its dress as in climber()], ...], places from `origin`.
static func mast_feet(geo,plan: Dictionary,origin: Vector3) -> Array:
	var out:=[]
	if OFF or plan.get("on_bridge",false) or plan.get("portal",false) or plan.get("soffit",false):return out
	for base: Vector3 in plan.get("posts",[]):
		var a:=Vector2(base.x+origin.x,base.z+origin.z)
		if _h(a,641)>.25+.5*thickness(a.x,a.y) or Verge.dryness_at(a.x,a.y)>.3 or GhatData.in_ghat(float(plan.get("chainage",0.0))):continue
		if Sites.contains(geo.station_sites,a.x,a.y,STATION) or Sight.near(a,30.0):continue
		var wide:=minf(lerpf(.5,.8,_h(a,643)),(geo.rail_distance(a.x,a.y)-MAST_ROOM)/(float(Trees.MODELS[MAST].width)*.5))
		if wide<.36:continue
		var y: float=geo.ground_at(a.x,a.y)-origin.y
		if absf(y-base.y)>1.4:continue # (a mast on a wall or a high foot)
		var tall:=lerpf(.45,.85,_h(a,649));var half:=float(Trees.MODELS[MAST].width)*.5*wide
		if Sight.blocks(Sight.lines(geo,Rect2(a-Vector2.ONE,Vector2.ONE*2.0)),a,half,geo.ground_at(a.x,a.y)+float(Trees.MODELS[MAST].height)*tall):continue
		out.append([Vector3(base.x,y-.08,base.z),_h(a,647)*TAU,wide,tall,climber(a)])
	return out
const MAST_ROOM := 2.25             # m from the track's centre that stay free beside a mast: the cars are 1.65 m to a side
