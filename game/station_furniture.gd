extends RefCounted
## Platform furniture for the geographic route: hanging platform-number boards
## and coach-position indicators under the shelters, tea stalls and drinking
## water booths, and benches and paired bins along the open platform between
## the lamp posts. One vertex-coloured batch ("furniture"); alpha < 1 marks
## faces that light up at night. Island platforms are furnished once.
const Words := preload("res://game/label_words.gd")
const Lighting := preload("res://game/station_lighting.gd")
const Dressing := preload("res://game/station_dressing.gd")
const Kit := preload("res://game/station_life_kit.gd")   # (its models stand in these places when they are there)
const BLUE := Color(.07,.21,.44)
const DARK := Color(.07,.075,.08)
const STEEL := Color(.55,.57,.56)
const BENCH := Color(.16,.33,.47)
const GREEN_BIN := Color(.10,.42,.20)
const BLUE_BIN := Color(.10,.27,.58)
const STALL := Color(.58,.16,.10)
const CREAM := Color(.86,.80,.64)
const AMBER_LIT := Color(1.0,.52,.08,0.0)
const WARM_LIT := Color(1.0,.80,.52,0.0)

## `face` is a drawn face (station_platform_bands.faces): its platform_width is
## the drawn width; stalls and booths still go by the data's own width. On an
## island the open-platform benches stand back to back down the middle.
static func draw(batch,root: Node3D,graph: TrackGraph,station: Dictionary,face: Dictionary,origin: Vector3,placed: Dictionary) -> void:
	var Bands:=preload("res://game/station_platform_bands.gd")
	if face.has("nominal_width") and not Bands.usable(face):return
	var road: String=face.edge
	var side: float=face.platform_side
	var width: float=face.platform_width
	var nominal: float=face.get("nominal_width",width)
	var island: bool=face.get("island",false)
	var length: float=graph.edges[road].length
	var mid:=middle_of(graph.edges[road])
	var half:=48.0 if station.get("through_halt",false) else 180.0
	if station.code=="VRLR":half=0.0
	var span:=_span_of(graph.edges[road])
	var number: int=station.platform_tracks.find(road)+1
	var major: bool=station.get("major",false)
	var bridge:=func(s: float)->bool:return preload("res://game/station_platform_civil.gd").near_bridge(graph,station,road,s,-20,32) or preload("res://game/station_platform_civil.gd").cut_short(graph,face,s)
	var frame:=func(s: float,across: float)->Dictionary:
		var f:=graph.tangent(road,s,1)
		var right:=f.cross(Vector3.UP)
		var centre: Vector3=graph.position_relative(road,s,origin)+right*side*(2.02+width*.5+across)+Vector3.UP*1.26
		return {p=centre,f=f,right=right,basis=Basis.looking_at(f)}
	var claim:=func(p: Vector3,radius: float)->bool:
		var key:=Vector3i(roundi(p.x/radius),roundi(p.y),roundi(p.z/radius))
		if placed.has(key):return false
		placed[key]=true;return true
	if half>0:
		# Hanging platform-number boards, perpendicular to the track.
		var boards:=[mid] if half<60 else [mid-half+30,mid,mid+half-30]
		for s in boards:
			if bridge.call(s):continue
			var at: Dictionary=frame.call(s,0.0)
			_number_board(batch,root,at,number,side)
		if major:
			# Coach position indicators along the platform edge, between fittings.
			var coach:=0
			for s in range(ceili(mid-half+12),floori(mid+half-12),24):
				coach+=1
				if bridge.call(s):continue
				var at: Dictionary=frame.call(s,width*.5-1.0)
				_coach_indicator(batch,at,coach)
		if nominal>=5.2:
			var at: Dictionary=frame.call(mid+half*.42,0.0)
			if claim.call(at.p,6.0) and not bridge.call(mid+half*.42):
				if Kit.on():pass
				elif Dressing.on():Dressing.tea_stall(batch,at)
				else:_tea_stall(batch,at)
		if nominal>=4.2:
			var at: Dictionary=frame.call(mid-half*.46,0.0)
			if claim.call(at.p,6.0) and not bridge.call(mid-half*.46):
				if Kit.on():pass
				elif Dressing.on():Dressing.water(batch,at)
				else:_water_booth(batch,at)
	# Benches and bins between lamp posts on the open platform.
	var posts:=Lighting.post_positions(span,mid,half)
	if Dressing.on() and posts.size()>=2 and not (island and not face.get("primary",true)):
		# A number board on an arm off the first and last lamp posts (station_lighting
		# leaves out the posts by the nameboards and the footbridge; so do these).
		var board_mid: float=(span.x+span.y)*.5
		var reach: float=maxf(0,(span.y-span.x)*.5-28)
		for s: float in [posts[0],posts[-1]]:
			if bridge.call(s) or preload("res://game/station_platform_civil.gd").no_floor(graph,face,s) or absf(s-(board_mid-reach))<5.0 or absf(s-(board_mid+reach))<5.0:continue
			var at: Dictionary=frame.call(s,preload("res://game/station_platform_civil.gd").post_lateral(graph,face,s)-2.02-width*.5)
			Dressing.end_number_board(batch,root,at,-at.right*side,number)
	var bench_across:=bench_lateral(face)-2.02-width*.5
	for k in range(posts.size()-1):
		if k%2==1:continue
		var s: float=(posts[k]+posts[k+1])*.5
		if posts[k+1]-posts[k]>40 or bridge.call(s) or no_bench(graph,face,s):continue
		var at: Dictionary=frame.call(s,bench_across)
		# Back-to-back island benches are two benches, a hand's width apart.
		if not island and not claim.call(at.p,4.0):continue
		if island:
			# Backrest towards the midline, seat facing this face's track.
			at.basis=Basis.looking_at(at.f*side)
		if Kit.on():pass
		elif Dressing.on():Dressing.bench(batch,at,station)
		else:_bench(batch,at)
		if k%4==0:
			var bins: Dictionary=frame.call(s+2.4,bench_across)
			if island:bins.basis=at.basis
			if Kit.on():pass
			elif Dressing.on():Dressing.bins(batch,bins)
			else:_bins(batch,bins)

## Footprints of this face's open-platform furniture on the walker's map (platform_navigation):
## Rect2 in (s along the road, metres out from the track centre), exactly as draw() stands
## them: benches and bin pairs between the lamp posts (`benches`: false leaves them out, as
## the island's back-to-back benches are mapped by the walker's own rule), the water stand
## and the tea stall. Not grown by the walker's radius.
static func footprints(graph: TrackGraph,station: Dictionary,face: Dictionary,benches: bool=true) -> Array[Rect2]:
	var out: Array[Rect2]=[]
	var road: String=face.edge
	var width: float=face.platform_width
	var nominal: float=face.get("nominal_width",width)
	var length: float=graph.edges[road].length
	var mid:=middle_of(graph.edges[road])
	var half:=48.0 if station.get("through_halt",false) else 180.0
	if station.code=="VRLR":half=0.0
	var span:=_span_of(graph.edges[road])
	var centre: float=2.02+width*.5
	var Civil:=preload("res://game/station_platform_civil.gd")
	var bridge:=func(s: float)->bool:return Civil.near_bridge(graph,station,road,s,-20,32) or Civil.cut_short(graph,face,s)
	if half>0:
		if nominal>=5.2 and not bridge.call(mid+half*.42):out.append(Rect2(mid+half*.42-1.36,centre-.81,2.72,1.62))
		if nominal>=4.2 and not bridge.call(mid-half*.46):out.append(Rect2(mid-half*.46-.78,centre-.35,1.56,.7))
	if not benches:return out
	var posts:=Lighting.post_positions(span,mid,half)
	var lateral:=bench_lateral(face)
	for k in range(posts.size()-1):
		if k%2==1:continue
		var s: float=(posts[k]+posts[k+1])*.5
		if posts[k+1]-posts[k]>40 or bridge.call(s) or no_bench(graph,face,s):continue
		out.append(Rect2(s-.9,lateral-.23,1.8,.46))
		if k%4==0:out.append(Rect2(s+2.4-.45,lateral-.22,.9,.44))
	return out

## No floor for the bench at s and the bins beside it: an island that runs out between two roads.
static func no_bench(graph: TrackGraph,face: Dictionary,s: float) -> bool:
	return preload("res://game/station_platform_civil.gd").off_floor(graph,face,s-.9,s+2.85,bench_lateral(face)+.23)

## Bench centre, metres out from the track centre: the middle of a face, or on
## an island just in from the midline, back to back with the other face's.
static func bench_lateral(face: Dictionary) -> float:
	var width: float=face.platform_width
	return 2.02+(width-.45 if face.get("island",false) else width*.5)

## The platform's span along its road: the same rule as sim/berth_clearance.gd
## `platform_span`, read from the edge (no world needed here). A road on a station's
## mapped plan carries its platform where it is mapped (Kayamkulam, Thrissur, Ernakulam
## and the other rebuilt stations, 6 Dec 2026); a road ending on its own turnout keeps
## its platform clear of them; otherwise the platform is centred, at most 640 m.
## tests/test_station_furniture_span.gd holds the two rules together.
static func _span_of(edge: Dictionary) -> Vector2:
	var mapped=edge.get("platform_span")
	if mapped!=null:return Vector2(mapped[0],mapped[1])
	var length: float=edge.length
	var ends=edge.get("platform_ends")
	if ends!=null:
		var centre: float=(float(ends[0])+length-float(ends[1]))*.5
		var reach:=maxf(0,minf(320,(length-float(ends[0])-float(ends[1]))*.5))
		return Vector2(centre-reach,centre+reach)
	return _span(length)

## The point of a platform that its sheds, lamps, screens, boards and people are laid out from: the
## middle of its road, as ever, unless the platform is mapped so far off it that they would stand
## past its end (Maniyachchi 3 lies at 80-527 m of a road whose middle is at 648); then as near
## to the road's middle as leaves them on the platform, or the platform's own middle if it is short.
const REACH := 190.0
static func middle_of(edge: Dictionary) -> float:
	# A station laid from its mapped turnouts says where its middle is (kerala_coast.gd _real_road).
	var middle: float=float(edge.get("station_heart",edge.length*.5))
	if edge.get("platform_span")==null:return middle
	var span:=_span_of(edge)
	if span.y-span.x<=REACH*2.0:return (span.x+span.y)*.5
	return clampf(middle,span.x+REACH,span.y-REACH)

static func _span(length: float) -> Vector2:
	var midpoint:=length*.5
	var half:=maxf(0,minf(320,midpoint-200))
	return Vector2(midpoint-half,midpoint+half)

static func _number_board(batch,root: Node3D,at: Dictionary,number: int,side: float) -> void:
	var b: Basis=at.basis
	# Hang just under the shelter roof (5.04 m above the platform).
	var top: Vector3=at.p+Vector3.UP*4.56
	var dressed:=Dressing.on()
	var centre:=top-Vector3.UP*.15
	if dressed:centre=Dressing.number_board(batch,top,b)
	else:
		for x in [-.38,.38]:batch.box("furniture",top+b.x*x+Vector3.UP*.24,Vector3(.025,.48,.025),DARK,b)
		batch.box("furniture",centre,Vector3(1.0,.62,.07),BLUE,b)
	for z in [-1,1]:
		if not dressed:batch.box("furniture",centre+b.z*z*.036,Vector3(.92,.54,.005),Color(.10,.28,.58,.55),b)
		var label:=Label3D.new()
		Words.put(label,&"text",str(number));Words.put(label,&"font_size",96);Words.put(label,&"pixel_size",.0042)
		Words.put(label,&"modulate",Color(.05,.05,.05) if dressed else Color(.97,.96,.9));Words.put(label,&"outline_size",0)
		label.position=centre+b.z*z*(.047 if dressed else .045)
		label.basis=b*Basis(Vector3.UP,0.0 if z>0 else PI)
		label.visibility_range_end=160;label.visibility_range_end_margin=20
		Words.put(label,&"shaded",false)
		root.add_child(label)

## Coach position indicator: a black LED box with the coach position in amber
## seven-segment digits on both faces (lit through the furniture shader).
static func _coach_indicator(batch,at: Dictionary,number: int=0) -> void:
	var b: Basis=at.basis
	var centre: Vector3=at.p+Vector3.UP*3.05
	for x in [-.42,.42]:batch.box("furniture",centre+b.x*x+Vector3.UP*.95,Vector3(.02,1.6,.02),DARK,b)
	batch.box("furniture",centre,Vector3(1.05,.40,.12),DARK,b)
	var text:="%02d"%clampi(number,0,99)
	for z in [-1.0,1.0]:
		for i in 2:
			# Viewed from the -z face the board's x runs right to left.
			var digit_x: float=(-.16 if i==0 else .16)*z
			_seven_segment(batch,centre+b.x*digit_x+b.z*z*.062,b,z,int(text[i]))

const SEGMENTS := ["abcdef","bc","abged","abgcd","fgbc","afgcd","afgedc","abc","abcdefg","abcdfg"]
static func _seven_segment(batch,centre: Vector3,b: Basis,face: float,digit: int) -> void:
	var w:=.075;var h:=.12;var t:=.032
	var lit: String=SEGMENTS[clampi(digit,0,9)]
	var bars:={a=[Vector2(0,h),true],d=[Vector2(0,-h),true],g=[Vector2.ZERO,true],
		b=[Vector2(w,h*.5),false],c=[Vector2(w,-h*.5),false],f=[Vector2(-w,h*.5),false],e=[Vector2(-w,-h*.5),false]}
	for key in bars:
		var spec: Array=bars[key]
		var o: Vector2=spec[0]
		var size:=Vector3(w*1.7,t,.004) if spec[1] else Vector3(t,h*.85,.004)
		var colour:=AMBER_LIT if lit.contains(key) else Color(.13,.08,.04)
		batch.box("furniture",centre+b.x*o.x*face+Vector3.UP*o.y,size,colour,b)

static func _tea_stall(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	batch.box("furniture",p+Vector3.UP*.55,Vector3(1.5,1.1,2.6),STALL,b)
	batch.box("furniture",p+Vector3.UP*1.12,Vector3(1.62,.06,2.72),Color(.42,.38,.33),b)
	for x in [-.7,.7]:
		for z in [-1.22,1.22]:batch.box("furniture",p+b.x*x+b.z*z+Vector3.UP*1.65,Vector3(.06,1.1,.06),DARK,b)
	# Lit interior behind the counter on both long sides.
	for x in [-.69,.69]:batch.box("furniture",p+b.x*x+Vector3.UP*1.6,Vector3(.01,.85,2.3),WARM_LIT,b)
	batch.box("furniture",p+Vector3.UP*2.25,Vector3(1.9,.08,3.0),Color(.82,.62,.14),b)
	batch.box("furniture",p+Vector3.UP*2.42,Vector3(1.6,.3,2.8),CREAM,b)

static func _water_booth(batch,at: Dictionary) -> void:
	# Stainless "drinking water" stand: a low trough cabinet along the platform
	# with a row of push taps each side and a small blue sign on a post.
	var b: Basis=at.basis
	var p: Vector3=at.p
	var steel:=Color(.70,.72,.71)
	batch.box("furniture",p+Vector3.UP*.42,Vector3(.62,.84,1.5),steel,b)
	batch.box("furniture",p+Vector3.UP*.86,Vector3(.7,.04,1.56),Color(.80,.82,.81),b)
	for x in [-.3,.3]:
		batch.box("furniture",p+b.x*x+Vector3.UP*.75,Vector3(.02,.08,1.4),Color(.45,.47,.47),b)
		for z in [-.5,0,.5]:
			batch.box("furniture",p+b.x*x*1.12+b.z*z+Vector3.UP*.98,Vector3(.06,.22,.05),Color(.82,.83,.82),b)
	batch.box("furniture",p+b.z*.7+Vector3.UP*1.3,Vector3(.05,.9,.05),DARK,b)
	batch.box("furniture",p+b.z*.7+Vector3.UP*1.88,Vector3(.04,.32,.62),BLUE,b)

static func _bench(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	batch.box("furniture",p+Vector3.UP*.45,Vector3(.46,.05,1.8),BENCH,b)
	batch.box("furniture",p+b.x*.21+Vector3.UP*.72,Vector3(.04,.42,1.8),BENCH,b)
	for z in [-.75,.75]:
		batch.box("furniture",p+b.z*z+Vector3.UP*.22,Vector3(.42,.44,.05),DARK,b)

static func _bins(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	for pair in [[-.24,GREEN_BIN],[.24,BLUE_BIN]]:
		batch.box("furniture",at.p+b.z*pair[0]+Vector3.UP*.36,Vector3(.4,.72,.4),pair[1],b)
		batch.box("furniture",at.p+b.z*pair[0]+Vector3.UP*.74,Vector3(.42,.04,.42),DARK,b)

## Luggage: muted suitcases (wheels, telescopic handle) and holdalls (strap),
## with a darker zip band, instead of plain coloured cubes.
static func luggage(batch,p: Vector3,size: Vector3,colour: Color,basis: Basis) -> void:
	var body: Color=colour.lerp(Color(.21,.20,.18),.3)
	var trim: Color=body.darkened(.45)
	var bottom: Vector3=p-Vector3.UP*size.y*.5
	var upright: bool=size.y>=maxf(size.x,size.z)*.9
	if upright:
		var lift:=.04
		batch.box("furniture",p+Vector3.UP*lift*.5,size-Vector3(.02,lift,.02),body,basis)
		batch.box("furniture",p+Vector3.UP*lift*.5,Vector3(size.x+.012,.03,size.z+.012),trim,basis)
		for x in [-.35,.35]:
			batch.box("furniture",bottom+basis.x*x*size.x+basis.z*size.z*.38+Vector3.UP*.025,Vector3(.04,.05,.05),DARK,basis)
			batch.box("furniture",p+basis.x*x*size.x*.8-basis.z*size.z*.38+Vector3.UP*(size.y*.5+.17),Vector3(.018,.34,.018),STEEL,basis)
		batch.box("furniture",p-basis.z*size.z*.38+Vector3.UP*(size.y*.5+.34),Vector3(size.x*.7+.02,.03,.035),DARK,basis)
	else:
		batch.box("furniture",p,size-Vector3(.01,.0,.01),body,basis)
		batch.box("furniture",p+Vector3.UP*size.y*.1,Vector3(size.x+.01,.025,size.z+.01),trim,basis)
		batch.box("furniture",p+Vector3.UP*(size.y*.5+.04),Vector3(.035,.07,size.z*.55),trim,basis)

## A pitched sheet roof on posts over the footbridge deck (station_platform_civil
## draws the deck, railings and stairs; this follows the same landings).
static func footbridge_roof(batch,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	if OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")=="1":return # GPU comparisons only
	var shape:=preload("res://game/station_platform_civil.gd").bridge_shape(world.graph,station,origin)
	if shape.is_empty():return
	var f: Vector3=shape.f
	var r: Vector3=shape.r
	var start: Vector3=shape.start;var end: Vector3=shape.end
	var deck:=8.2
	if Dressing.on():
		Dressing.footbridge_roof(batch,start,end,f,r,deck)
		return
	var eave:=deck+2.75;var ridge:=deck+3.35;var half:=2.15
	var span:=start.distance_to(end)
	var count:=maxi(1,ceili(span/4.5))
	for i in count+1:
		var at: Vector3=start.lerp(end,float(i)/count)
		for signum in [-1.0,1.0]:
			batch.box("metal",at+f*signum*1.62+Vector3.UP*(deck+1.45),Vector3(.12,2.6,.12),Color.WHITE,Basis(r,Vector3.UP,f))
	for signum in [-1.0,1.0]:
		batch.beam("metal",start+f*signum*1.62+Vector3.UP*(eave-.12),end+f*signum*1.62+Vector3.UP*(eave-.12),.12,Color.WHITE,.2)
		var a: Vector3=start+f*signum*half+Vector3.UP*eave
		var b: Vector3=end+f*signum*half+Vector3.UP*eave
		var c: Vector3=end+Vector3.UP*ridge
		var d: Vector3=start+Vector3.UP*ridge
		var n: Vector3=(f*signum*(ridge-eave)+Vector3.UP*half).normalized()
		batch.quad("roof",a,b,c,d,n)
		batch.quad("roof",a-Vector3.UP*.04,b-Vector3.UP*.04,c-Vector3.UP*.04,d-Vector3.UP*.04,-n)
	batch.beam("metal",start+Vector3.UP*(ridge+.03),end+Vector3.UP*(ridge+.03),.18,Color.WHITE,.06)
