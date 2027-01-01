extends RefCounted
## Structures over and under the line, as the driver meets them (crossings agent, round 2,
## 10 Dec 2026, docs/crossings-and-bridges.md):
## - road overbridges (ROBs): over the electrified tracks a solid parapet with the OHE
##   protection screen (a steel frame with mesh) on top, "danger 25000 volts" plates and the
##   ROB's number on the face towards the trains, soot and rain streaks down the girders and a
##   dark soffit, pigeons' whitewash under the coping, painted advertisements on the parapets
##   of the approaches. Drawn into the scenery chunk's batch from
##   geographic_road_surface.gd _bridge() (one hook), segment by segment of the deck.
## - road underpasses (RUBs) under the railway's bridges: a height-gauge portal on the road
##   each side of the bridge, red and white bar at the clear height, a "height" board in
##   Malayalam and English. Drawn with the railway bridge (geographic_bridges.gd).
## Deterministic (way ids, positions); render only; TRAIN_GAME_NO_CROSSING_DRESSING=1 off.
const Words := preload("res://game/label_words.gd")
const Dressing := preload("res://game/crossing_dressing.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")
const Clearance := preload("res://game/geographic_bridge_clearance.gd")
const PARAPET := 1.1         # solid parapet over the deck surface, over the tracks
const SCREEN := 2.2          # top of the protection screen over the deck surface
const ROB_MIN_AIR := 4.8     # a deck this far over the ground under it can be over the railway
const ADVERTS := [["വിവാഹ വസ്ത്രങ്ങൾ","WEDDING SILKS",Color(.62,.08,.12)],["ടൈൽസ് & സാനിറ്ററി","TILES & SANITARY",Color(.10,.30,.60)],
	["ഡ്രൈവിംഗ് സ്കൂൾ","DRIVING SCHOOL",Color(.85,.55,.05)],["ട്യൂഷൻ സെന്റർ","TUITION CENTRE",Color(.12,.45,.20)],["ഫർണിച്ചർ","FURNITURE",Color(.45,.22,.10)]]

static func enabled() -> bool:
	return Dressing.enabled()

## Whether an absolute plan point is within about 3.2 m (`r` = 0) of a track centre (or a
## platform or signal): the scenery's railway footprint (vegetation_clearance.gd).
static func _railway(c, p: Vector3, r: float) -> bool:
	var occupancy=c.geo.vegetation_clearance
	if occupancy==null:return false
	return not occupancy.clear(Vector2(p.x+c.origin.x,p.z+c.origin.z),r)

## One deck segment p-q of a raised road (local): from its middle to the deck's edge on the left at p and q (`left_p`,
## `left_q`), on the right likewise (both point left), `old`: its barrier is posts and rails, `phase` how far along the road p is.
## Dresses it if it is over or beside the railway.
static func rob(c, feature: Dictionary, p: Vector3, q: Vector3, left_p: Vector3, left_q: Vector3, right_p: Vector3, right_q: Vector3, old: bool, phase: float) -> void:
	if not enabled():return
	var mid:=p.lerp(q,.5)
	if mid.y-float(c._ground(mid.x,mid.z))<ROB_MIN_AIR:return
	var over:=-1.0     # along p-q (0..1), the first sample over a track
	var near:=false
	for i in 5:
		var t:=i/4.0
		var at:=p.lerp(q,t)
		if _railway(c,at,0.0):
			if over<0.0:over=t
		elif _railway(c,at,4.0):near=true
	if over<0.0 and not near:return
	var id:=str(feature.get("id",""))
	var along:=q-p;along.y=0
	if along.length_squared()<.0001:return
	var length:=along.length()
	along=along/length
	for side: float in [-1.0,1.0]:
		var a: Vector3=p+left_p if side>0 else p-right_p
		var b: Vector3=q+left_q if side>0 else q-right_q
		var out:=(left_p*side).normalized();out.y=0;out=out.normalized()
		var face:=Basis.looking_at(-out,Vector3.UP)   # +Z outwards, towards the trains
		if over>=0.0:
			# Solid parapet and the protection screen over the wires.
			if old:c.batch.beam("bridge_concrete",a+Vector3.UP*PARAPET*.5-out*.05,b+Vector3.UP*PARAPET*.5-out*.05,.24,Color(.95,.94,.9),PARAPET)
			var posts:=maxi(1,ceili(length/2.0))
			for k in posts+1:
				var post:=a.lerp(b,float(k)/posts)-out*.05
				c.batch.beam("span_paint",post+Vector3.UP*PARAPET,post+Vector3.UP*SCREEN,.07,Color(.36,.40,.38))
			c.batch.beam("span_paint",a+Vector3.UP*SCREEN-out*.05,b+Vector3.UP*SCREEN-out*.05,.07,Color(.36,.40,.38))
			c.batch.beam("span_paint",a+Vector3.UP*(PARAPET+.04)-out*.05,b+Vector3.UP*(PARAPET+.04)-out*.05,.06,Color(.36,.40,.38))
			var m0:=a+Vector3.UP*(PARAPET+.06)-out*.05;var m1:=b+Vector3.UP*(PARAPET+.06)-out*.05
			c.batch.quad("span_mesh",m0,m1,m1+Vector3.UP*(SCREEN-PARAPET-.1),m0+Vector3.UP*(SCREEN-PARAPET-.1),out)
			# The mesh's heavier wires, so the screen reads as steel mesh and not glass.
			for h in [.35,.7]:c.batch.beam("span_paint",m0+Vector3.UP*h,m1+Vector3.UP*h,.018,Color(.3,.33,.32))
			var wires:=maxi(1,ceili(length/.5))
			for k in wires:
				var w0:=m0.lerp(m1,(k+.5)/wires)
				c.batch.beam("span_paint",w0,w0+Vector3.UP*(SCREEN-PARAPET-.1),.018,Color(.3,.33,.32))
			# Plates on the face over the track, every 12 m or so: danger, and the bridge's number.
			var plates:=floori(phase/12.0)!=floori((phase+length)/12.0)
			var plate_at:=a.lerp(b,over)+out*.03
			if plates:_plate(c,plate_at+Vector3.UP*.45,face,Color(.94,.93,.9),Color(.75,.08,.06),[["അപകടം  DANGER
25000 VOLTS",0.0,40,Color("b0150f")]],Vector2(1.1,.5))
			if side>0 and plates and posmod(floori((phase+length)/12.0),2)==0:
				var number:=1+absi(hash(id))%160
				_plate(c,a.lerp(b,fposmod(over+.4,1.0))+out*.03+Vector3.UP*.42,face,Color(.95,.78,.12),Color(.05,.05,.05),[["ROB No. %d" % number,0.0,48,Color("111111")]],Vector2(1.2,.4))
			# The soffit over the wires blackened by the engines' exhaust and the arcing.
			var u0:=p-right_p*.9+Vector3.DOWN*.315;var u1:=q-right_q*.9+Vector3.DOWN*.315
			var u2:=q+left_q*.9+Vector3.DOWN*.315;var u3:=p+left_p*.9+Vector3.DOWN*.315
			c.batch.quad("span_grime",u0,u1,u2,u3,Vector3.DOWN,Color(.3,.3,.3))
		elif Dressing.roll(id+str(roundi(mid.x))+str(roundi(mid.z)),91+int(side))<.35:
			_advert(c,a.lerp(b,.5)+out*.02,face,id,side,length)
		# Rain streaks down the barrier and the edge beam, whitewash under the coping here and there.
		var x:=.4
		var n:=0
		while x<length-.3:
			n+=1
			var r:=Dressing.roll(id,n*7+int(side*3)+roundi(p.x))
			var at:=a.lerp(b,x/length)+out*.012
			if r<.5:
				# A streak from under the coping, darkest at the top.
				var run:=1.35*(.5+r)
				var w:=.06+.1*fposmod(r*5.3,1.0)
				c.batch.box("span_grime",at+Vector3.UP*(.98-run*.3),Vector3(w,run*.6,.008),Color(.62,.62,.6),face)
				c.batch.box("span_grime",at+Vector3.UP*(.98-run*.8),Vector3(w*.7,run*.4,.008),Color(.8,.8,.78),face)
			elif r>.9:
				# Pigeons' whitewash run down from the coping.
				var drop:=.2+.3*fposmod(r*9.1,1.0)
				c.batch.box("span_paint",at+Vector3.UP*(1.0-drop*.5),Vector3(.05+.06*fposmod(r*4.7,1.0),drop,.012),Color(.84,.83,.78),face)
			x+=.6+.9*r

## A plate on a face: a border box, a face box and its lines [text, y, size, colour].
static func _plate(c, centre: Vector3, face: Basis, colour: Color, border: Color, lines: Array, size: Vector2) -> void:
	c.batch.box("span_paint",centre,Vector3(size.x+.06,size.y+.06,.03),border,face)
	c.batch.box("span_paint",centre+face.z*.018,Vector3(size.x,size.y,.01),colour,face)
	for line in lines:_label(c,line[0],centre+face.z*.03+Vector3.UP*float(line[1]),face,int(line[2]),line[3])

static func _label(c, text: String, position: Vector3, face: Basis, size: int, colour: Color) -> void:
	var label:=Label3D.new()
	Words.put(label,&"font",preload("res://game/geographic_railway_chunk.gd").label_font())
	Words.put(label,&"text",text);Words.put(label,&"font_size",size);Words.put(label,&"pixel_size",.0032)
	Words.put(label,&"modulate",colour);Words.put(label,&"outline_size",0);Words.put(label,&"shaded",true);Words.put(label,&"double_sided",false)
	label.position=position;label.basis=face
	label.visibility_range_end=180
	c.root.add_child(label)

## A painted advertisement on the parapet's outer face (generic trades; no names).
static func _advert(c, centre: Vector3, face: Basis, id: String, side: float, length: float) -> void:
	var pick: Array=ADVERTS[absi(hash(id+str(side)))%ADVERTS.size()]
	var width:=minf(3.2,length-.4)
	if width<1.6:return
	var at:=centre+Vector3.UP*.55
	c.batch.box("span_paint",at,Vector3(width,.62,.012),Color(.93,.92,.86),face)
	c.batch.box("span_paint",at+Vector3.UP*.22+face.z*.003,Vector3(width,.16,.012),pick[2],face)
	_label(c,"%s
%s" % [pick[0],pick[1]],at+face.z*.012-Vector3.UP*.06,face,34,pick[2])

# --- road underpasses -------------------------------------------------------------------

## Height-gauge portals on the roads that pass under a railway bridge span (its deck's
## footprint `ring`, absolute plan; `soffit` the deck's underside, absolute), a few metres out
## from it each side, the bar 0.3 m under the clear height (at most 4.5 m). Words go to the
## batch's "labels" (crossing_dressing_bridges.gd attach_labels()).
static func rub(batch, geo, layout, ring: PackedVector2Array, soffit: float, origin: Vector3, water = null, only := "") -> void:
	if not enabled():return
	var bounds:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p)
	var done:={}
	for x in range(floori(bounds.position.x/512),floori(bounds.end.x/512)+1):
		for z in range(floori(bounds.position.y/512),floori(bounds.end.y/512)+1):
			for f in geo.tile(Vector2i(x,z)).get("features",[]):
				if f.kind!="road" or f.tags.get("tunnel","no")!="no" or f.tags.get("highway") in ["proposed","construction","footway","path","steps","cycleway","track"]:continue
				if done.has(f.id) or only!="" and str(f.id)!=only:continue
				var lines: Array=[f.geometry.coordinates] if f.geometry.type=="LineString" else f.geometry.coordinates
				var half: float=Clearance.WIDTHS.get(f.tags.get("highway"),4.0)*.5
				for line in lines:
					if done.has(f.id):break
					for i in range(1,line.size()):
						var a:=Vector2(line[i-1][0]+x*512,line[i-1][1]+z*512);var b:=Vector2(line[i][0]+x*512,line[i][1]+z*512)
						if a.distance_squared_to(b)<.01:continue
						var inside:=Geometry2D.clip_polyline_with_polygon(PackedVector2Array([a,b]),ring)
						if inside.is_empty():continue
						var cross: PackedVector2Array=inside[0]
						var centre:=(cross[0]+cross[-1])*.5
						var dir:=(b-a).normalized()
						var road_y:=_road_height(geo,f.id,centre)
						# A track along a river or canal bank under the bridge is no subway.
						if water!=null and road_y<float(water)+1.0:continue
						var air:=soffit-road_y
						if air<2.2 or air>6.5:continue
						done[f.id]=true
						# Out of the footprint along the road itself, each way.
						var reach:=0.0
						for q in ring:reach=maxf(reach,absf((q-centre).dot(dir)))
						var points:=[]
						for v in line:points.append(Vector2(v[0]+x*512,v[1]+z*512))
						for sign_value: int in [-1,1]:
							# Farther out where a mast or a track is in its way; just outside the footprint where the way ends there.
							var edge:=_way_out(points,i,centre,sign_value,ring,reach)
							for out: float in [reach+4.0,reach+7.0,reach+10.0,edge+2.5,edge+1.5]:
								var spot:=_walk(points,i,centre,sign_value,out)
								if spot.is_empty():continue
								if _gauge(batch,geo,layout,f.id,spot.at,spot.dir,half,minf(air-.3,4.5),origin):break
						break

const SHORE_WALL := 0.6       # m a wall stands over a road that runs just over the water
const SHORE_REACH := 40.0     # m of it each way from the railway

## A low wall between a road under a railway bridge and the water beside it, 0.6 m from its edge.
static func shore_wall(batch, geo, way: String, crossing: Vector2, origin: Vector3) -> void:
	if not enabled():return
	var key:=Vector2i((crossing/512).floor())
	var water: Array=Earthworks.waters(geo,crossing,SHORE_REACH+15.0)
	for f in geo.tile(key).get("features",[]):
		if str(f.id)!=way or f.kind!="road":continue
		var half: float=Clearance.WIDTHS.get(f.tags.get("highway"),4.0)*.5+.6
		for line in [f.geometry.coordinates] if f.geometry.type=="LineString" else f.geometry.coordinates:
			var last:={-1:Vector3.INF,1:Vector3.INF}     # per side of the road
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1])+Vector2(key*512);var b:=Vector2(line[i][0],line[i][1])+Vector2(key*512)
				var count:=maxi(1,ceili(a.distance_to(b)/3.0))
				for k in count:
					var at:=a.lerp(b,(k+.5)/count)
					var across:=(b-a).normalized().orthogonal()*half
					var wet:=_wet_sides(water,at,across) if at.distance_to(crossing)<=SHORE_REACH else []
					for side: int in [-1,1]:
						var here:=Vector3.INF
						var spot:=at+across*side
						if side in wet:here=Vector3(spot.x,_road_height(geo,way,at),spot.y)-origin
						if here!=Vector3.INF and last[side]!=Vector3.INF and here.distance_to(last[side])<6.0:
							batch.beam("bridge_concrete",last[side]+Vector3.UP*(SHORE_WALL-1.0)*.5,here+Vector3.UP*(SHORE_WALL-1.0)*.5,.25,Color(.82,.80,.74),SHORE_WALL+1.0)
						last[side]=here

## The sides of a road (-1, 1; `across` from its middle to the wall on side 1) on which the water lies: the nearer one, both where both are as near.
static func _wet_sides(water: Array, at: Vector2, across: Vector2) -> Array:
	for reach: float in [1.0,3.0,6.0,9.0]:
		var found:=[-1,1].filter(func(side: int) -> bool: return Earthworks.level_near(water,at+across*side,reach)>-INF)
		if not found.is_empty():return found
	return []

## The point `distance` along a polyline from `start` (on segment i-1..i), walking towards
## higher indices (`sign_value` 1) or lower: {at, dir (the walking direction)}, {} past its end.
static func _walk(points: Array, i: int, start: Vector2, sign_value: int, distance: float) -> Dictionary:
	var left:=distance
	var here:=start
	var k:=i if sign_value>0 else i-1
	while k>=0 and k<points.size():
		var next: Vector2=points[k]
		var step:=here.distance_to(next)
		if step>=left and step>.001:
			var d:=(next-here)/step
			return {at=here+d*left,dir=d}
		left-=step;here=next;k+=sign_value
	return {}

## How far along a road from `start` its footprint `ring` ends (at most `reach`).
static func _way_out(points: Array, i: int, start: Vector2, sign_value: int, ring: PackedVector2Array, reach: float) -> float:
	var d:=0.0
	while d<reach:
		var spot:=_walk(points,i,start,sign_value,d)
		if spot.is_empty() or not Geometry2D.is_point_in_polygon(spot.at,ring):break
		d+=.5
	return minf(d,reach)

static func _road_height(geo, way: String, p: Vector2) -> float:
	var sample: Dictionary=geo.road_profiles.sample(way,p) if geo.road_profiles!=null else {}
	return float(sample.height) if sample.has("height") else float(geo.ground_at(p.x,p.y))+.07

static func _gauge(batch, geo, layout, way: String, at: Vector2, dir: Vector2, half: float, clear: float, origin: Vector3) -> bool:
	if clear<1.9:return true
	var across:=Vector2(-dir.y,dir.x)
	var y:=_road_height(geo,way,at)
	var basis:=Basis(Vector3(across.x,0,across.y),Vector3.UP,Vector3(dir.x,0,dir.y))
	for s: float in [-1.0,1.0]:
		var foot:=at+across*s*(half+.6)
		if not layout.clearance.clear_point(Vector3(foot.x,y,foot.y),3.2):return false
	for s: float in [-1.0,1.0]:
		var post2:=at+across*s*(half+.6)
		var post:=Vector3(post2.x,y,post2.y)-origin
		var top:=clear+.45
		var k:=0;var h:=0.0
		while h<top:
			batch.box("span_paint",post+Vector3.UP*(h+.25),Vector3(.18,.5,.18),Color(.93,.74,.08) if k%2==0 else Color(.05,.05,.05),basis)
			h+=.5;k+=1
	var c:=Vector3(at.x,y+clear+.16,at.y)-origin
	var span:=(half+.6)*2.0
	var bands:=maxi(6,roundi(span/.6))
	for i in bands:
		var x0:=-span*.5+span*i/bands;var x1:=-span*.5+span*(i+1)/bands
		batch.box("span_paint",c+basis.x*((x0+x1)*.5),Vector3(x1-x0,.3,.14),Color(.75,.08,.06) if i%2==0 else Color(.93,.93,.9),basis)
	# The clear-height board over the bar, read from both ways.
	var board:=c+Vector3.UP*.55
	batch.box("span_paint",board,Vector3(1.3,.5,.04),Color(.93,.93,.9),basis)
	var labels: Array=batch.get_meta("labels",[])
	for facing: float in [-1.0,1.0]:
		var face:=Basis.looking_at(-basis.z*facing,Vector3.UP)
		labels.append({text="ഉയരം %.1f മീ.  HEIGHT %.1f m" % [clear,clear],position=board+basis.z*facing*.03,basis=face,size=40,pixel=.0018})
	batch.set_meta("labels",labels)
	return true
