extends RefCounted
## The permanent way's own lineside things, as a worked Indian Railways main line shows
## them (agent pway, docs/pway-scenery.md):
## - track maintainers' (gangmen's) tool huts every few kilometres: a cream plastered hut
##   with an Indian-red dado, flat RCC roof, steel door, tool rack and water drum
##   (model pway_gang_hut, tools/blender/scenery_pway.py), and its painted board facing
##   the line: "GANG NO.nn", the Malayalam, "SSE/P.WAY/<station>" (the section engineer's
##   headquarters, the nearest station);
## - beside some huts the gang's open rest shelter of old rails under a sheet roof
##   (pway_rest_shelter);
## - heaps of ballast tipped on the cess for the packing (loose mounds about 1 m high),
##   by the huts and on their own along the line;
## - rows of white S&T junction / relay cabinets standing in the grass, by the level
##   crossings and here and there along the open line;
## - railway boundary pillars (whitewashed, tarred top, "RB" towards the line) along the
##   land boundary wherever trackside_details.gd draws no wall or fence there.
## Nothing on the Walayar ghat (ghat_boards.gd has its own huts and ballast there).
## Built on the scenery builder thread, into the tile: the pillars into its merged detail
## surface, the huts through the model library (instanced, read at start-up with the rest:
## kerala_scenery.gd ASSETS), the heaps into the tile's track-bed gravel surface, the
## cabinets into its merged detail surface and the lettering
## into one surface of this module's (assets/textures/pway/pway_letters.png,
## tools/make_pway_atlas.gd). Seeded from route chainage only, so a rebuilt tile shows the
## same things, and nothing here draws from the chunk's own random sequence or adds to its
## occupancy (the planting is unchanged).
## Off: TRAIN_GAME_NO_PWAY=1 (before/after pictures and measurements).
const Details := preload("res://game/trackside_details.gd")
const GhatData := preload("res://game/ghat_data.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const SignShader := preload("res://game/shaders/ghat_sign.gdshader")
const Atlas := preload("res://assets/textures/pway/pway_letters.png")
const KIND := "architecture_detail"
const SIGN := "pway_sign"
const BALLAST := "ballast" # the chunk's own track-bed gravel surface (geographic_world.gd materials.ballast)
const HUT := "pway_gang_hut"
const SHELTER := "pway_rest_shelter"
## Models the library must read at start-up (registered in kerala_scenery.gd ASSETS).
const KINDS := [HUT,SHELTER]
const HUT_BIN := 4200.0      # about one hut in each 4.2 km (four in five bins)
const STACK_BIN := 1800.0    # stray ballast stacks
const PILLAR_STEP := 42.0    # a multiple of trackside_details.gd STEP (6 m)
## Hut model extents (manifest godot_min/max, padded): x along the line, z across (-z the front).
const HUT_X := Vector2(-2.45,2.70)
const HUT_Z := Vector2(-2.30,1.85)
const SHELTER_HALF := Vector2(2.1,1.65)
## Board on the hut's front wall, model space (tools/blender/scenery_pway.py BOARD).
const BOARD_CENTRE := Vector3(.88,2.12,-1.512)
const BOARD_SIZE := Vector2(1.24,.64)
## Atlas (1024 x 512): glyph cells, Malayalam lines, swatches (tools/make_pway_atlas.gd).
const CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./- "
const CELL := Vector2(48,80)
const PER_ROW := 21
const ML_GANG_HUT := Rect2(128,165,256,70)
const WHITE := Rect2(8,456,48,48)
const BLACK := Rect2(72,456,48,48)
const HEAP_PITCH := 9.5      # heaps in a row, centre to centre
const CABINET_BIN := 1300.0  # S&T cabinet rows along the open line

static var _sign_material: ShaderMaterial
static var _lock := Mutex.new()

static func sign_material() -> ShaderMaterial:
	_lock.lock()
	if _sign_material==null:
		var m:=ShaderMaterial.new()
		m.shader=SignShader
		m.set_shader_parameter("atlas",Atlas)
		_sign_material=m
	_lock.unlock()
	return _sign_material

## A well-mixed 0..1 draw for bin k (trackside_details.gd's hash runs in streaks over
## small consecutive bins: five 4.2 km bins in a row came out "no hut").
static func _r(k: float,salt: int) -> float:
	var h: int=(roundi(k)*0x9E3779B1+salt*0x85EBCA77)&0xFFFFFFFF
	h^=h>>16;h=(h*0x7feb352d)&0xFFFFFFFF;h^=h>>15;h=(h*0x846ca68b)&0xFFFFFFFF;h^=h>>16
	return float(h)/4294967295.0

## Called from geographic_scenery_chunk.gd build() for a detailed tile, after
## trackside_details.gd (whose culverts, stacks and crossings these keep away from).
static func add(c) -> void:
	var counts:={huts=0,shelters=0,heaps=0,pillars=0,cabinets=0}
	if OS.get_environment("TRAIN_GAME_NO_PWAY")=="1":
		c.root.set_meta("pway",counts);return
	var pieces: Array=Details._alignment(c)
	if pieces.is_empty():
		c.root.set_meta("pway",counts);return
	var w:={c=c,geo=c.geo,own=MeshBuilder.new(),counts=counts,placed=[],busy=_busy(c,pieces)}
	pieces=_reference(c,pieces)
	for piece in pieces:
		if GhatData.in_ghat(piece.s) or GhatData.in_ghat(piece.e):continue
		_huts(w,piece)
		_stray_heaps(w,piece)
		_cabinet_rows(w,piece)
	var crossings:=[]
	for crossing in Details._road_crossings(c,pieces):
		if not GhatData.in_ghat(crossing.s):crossings.append(crossing)
	_crossing_cabinets(w,crossings)
	_pillars(w,pieces)
	_finish(w)
	c.root.set_meta("pway",counts)
	c.root.set_meta("pway_placed",w.placed)
	if OS.get_environment("TRAIN_GAME_PWAY_DEBUG")=="1":
		for item in w.placed:
			if item.kind!="ballast_stack" or randf()<.2:print("PWAY %s xz:%.0f,%.0f" % [item.kind,item.position.x,item.position.z])
		print("PWAY tile %s %s" % [c.root.name,counts])

## Only the pieces of the route's reference alignment: near a bridge's ends the running
## roads themselves are indexed too (geographic_data.gd install_railway, with a "yard"
## key), with the same chainage, and gave every hut there a twin.
static func _reference(c,pieces: Array) -> Array:
	var starts:={}
	var o:=Vector2(c.origin.x,c.origin.z)
	for x in range(floori(o.x/256.0),floori((o.x+512)/256.0)+1):
		for z in range(floori(o.y/256.0),floori((o.y+512)/256.0)+1):
			for index in c.geo.rail_bins.get(Vector2i(x,z),[]):
				var seg: Dictionary=c.geo.segments[index]
				if not seg.has("yard"):starts[seg.a]=true
	return pieces.filter(func(p):return starts.has(p.a))

# --- where the other lineside details stand ----------------------------------------

## Chainages (with a reach each) taken by trackside_details.gd's culverts, sleeper stacks
## and released rails, and by the level crossings (their relay huts, lodges, gates).
static func _busy(c,pieces: Array) -> Array:
	var out:=[]
	for s in Details._stream_crossings(c,pieces):out.append(Vector2(s,30))
	for crossing in Details._road_crossings(c,pieces):out.append(Vector2(crossing.s,75))
	for piece in pieces:
		for k in range(floori(piece.s/Details.CULVERT_BIN),floori(piece.e/Details.CULVERT_BIN)+1):
			if Details._hash01(k,71)>.82:continue
			out.append(Vector2((k+.15+.7*Details._hash01(k,72))*Details.CULVERT_BIN,15))
		for k in range(floori(piece.s/Details.CESS_BIN),floori(piece.e/Details.CESS_BIN)+1):
			for item in 2:
				if Details._hash01(k,401+item)>(.55 if item==0 else .45):continue
				out.append(Vector2((k+.1+.8*Details._hash01(k,411+item))*Details.CESS_BIN,14))
	return out

static func _is_busy(w: Dictionary,s: float,margin: float) -> bool:
	for b: Vector2 in w.busy:
		if absf(b.x-s)<b.y+margin:return true
	return false

## The frame at s on a piece's straight line (s may lie a little beyond its ends).
static func _frame(piece: Dictionary,s: float) -> Dictionary:
	var f:=Details._frame(piece,s)
	f.p=piece.a+(piece.b-piece.a)*((s-piece.s)/(piece.e-piece.s))
	return f

static func _inside(local: Vector2,margin: float) -> bool:
	return local.x>=margin and local.y>=margin and local.x<=512-margin and local.y<=512-margin

## Ground under a set of absolute points: [min, max], or [] if any is off the tile.
static func _grounds(c,points: Array) -> Array:
	var low:=INF;var high:=-INF
	for q: Vector3 in points:
		var l:=Details._local(c,q)
		if not _inside(l,0.5):return []
		var g: float=Details._h(c,l.x,l.y)
		low=minf(low,g);high=maxf(high,g)
	return [low,high]

# --- gang huts, rest shelters, ballast stacks -----------------------------------------

static func _huts(w: Dictionary,piece: Dictionary) -> void:
	for k in range(floori(piece.s/HUT_BIN),floori(piece.e/HUT_BIN)+1):
		if _r(k,901)>.8:continue
		var s:=(k+.15+.7*_r(k,902))*HUT_BIN
		if s<piece.s or s>=piece.e:continue
		# The first of a few nearby places with room (a hut is no culvert's or crossing's
		# neighbour), on the preferred side first.
		var first:=-1.0 if _r(k,903)<.5 else 1.0
		var done:=false
		for shift in [0.0,30.0,-30.0,60.0]:
			for side in [first,-first]:
				if not done and _hut(w,piece,s+shift,side,k):done=true

## A hut at chainage s, `side` of the line: true if it stands.
static func _hut(w: Dictionary,piece: Dictionary,s: float,side: float,k: int) -> bool:
	var c=w.c;var geo=w.geo
	if _is_busy(w,s,12) or Details._on_bridge(geo,s,40):return false
	var f:=_frame(piece,s)
	if Details._near_station(geo,f.p,35):return false
	var d0:=Details._outer(geo,f,side,1.0,16.0)
	if d0==INF:return false
	# Its front (the bench) a metre beyond the tracks' envelope (the wall 4.6 m from the
	# track centre), its back inside the railway's boundary, where trackside_details.gd
	# may stand a compound wall (12 m from the alignment and more).
	var depth:=-HUT_Z.x+.1
	if d0+depth+HUT_Z.y>Details.WALL_FROM-.3:return false
	var centre: Vector3=f.p+f.right*side*(d0+depth)
	var toward: Vector3=-f.right*side
	var angle:=atan2(-toward.x,-toward.z)
	var turn:=Basis(Vector3.UP,angle)
	var corners:=[]
	for m in [Vector3(HUT_X.x,0,HUT_Z.x),Vector3(HUT_X.y,0,HUT_Z.x),Vector3(HUT_X.y,0,HUT_Z.y),Vector3(HUT_X.x,0,HUT_Z.y),Vector3(0,0,HUT_Z.x)]:
		corners.append(centre+turn*m)
	if not _stands(w,corners,f.p.y,1.2,.45):return false
	var ground: Array=_grounds(c,corners+[centre])
	var at:=Vector3(centre.x,ground[0]-.04,centre.z)
	_place(w,HUT,at,angle)
	w.counts.huts+=1
	_board(w,at,turn,_gang_number(s),_station_code(geo,at))
	# The gang's rest shelter beside it, now and then, and ballast stacked for its beat.
	var along: Vector3=f.along*(1.0 if _r(k,905)<.5 else -1.0)
	if _r(k,906)<.55:
		var sc: Vector3=centre+along*(HUT_X.y+SHELTER_HALF.x+1.4)
		var sq:=[]
		for m in [Vector3(-SHELTER_HALF.x,0,-SHELTER_HALF.y),Vector3(SHELTER_HALF.x,0,-SHELTER_HALF.y),Vector3(SHELTER_HALF.x,0,SHELTER_HALF.y),Vector3(-SHELTER_HALF.x,0,SHELTER_HALF.y)]:
			sq.append(sc+turn*m)
		if _stands(w,sq,f.p.y,1.2,.4):
			var g: Array=_grounds(c,sq)
			_place(w,SHELTER,Vector3(sc.x,g[0]-.03,sc.z),angle)
			w.counts.shelters+=1
	if _r(k,907)<.6:
		var n:=1+int(2*_r(k,908))
		var start: float=s-signf(along.dot(f.along))*14.0
		for i in n:_heap(w,piece,start-signf(along.dot(f.along))*i*HEAP_PITCH,side,k*7+i)
	return true

## True when every point keeps `radius` beyond the tracks' envelope, off roads and
## buildings, on dry land, near rail level and on ground flat to `flat` m.
static func _stands(w: Dictionary,points: Array,rail_y: float,radius: float,flat: float) -> bool:
	var c=w.c
	for q: Vector3 in points:
		if not Details._track_clear(w.geo,q,radius):return false
		var l:=Details._local(c,q)
		if not _inside(l,2.0):return false
		if not c.occupancy.clear(l,.8):return false
		if c._class_at(l.x,l.y) in [4,5,8]:return false
	var g: Array=_grounds(c,points)
	if g.is_empty() or g[1]-g[0]>flat:return false
	return absf(g[0]-rail_y)<1.5 and absf(g[1]-rail_y)<1.5

static func _place(w: Dictionary,kind: String,at: Vector3,angle: float) -> void:
	var c=w.c
	w.placed.append({kind=kind,position=at,angle=angle})
	if c.library!=null:c.library.place(kind,Details._lv(c,at),angle)

## The gang's number on its board: counted along the line from the chainage.
static func _gang_number(s: float) -> int:
	return posmod(floori(s/HUT_BIN),48)+1

## The nearest station's code (the section engineer's headquarters on the board).
static func _station_code(geo,p: Vector3) -> String:
	var best:="";var nearest:=INF
	var cell:=Vector2i(floori(p.x/512),floori(p.z/512))
	for r in 13:
		for x in range(cell.x-r,cell.x+r+1):
			for z in range(cell.y-r,cell.y+r+1):
				if maxi(absi(x-cell.x),absi(z-cell.y))!=r:continue
				for zone in geo.station_sites.get(Vector2i(x,z),[]):
					var d: float=Vector2(zone.centre.x-p.x,zone.centre.z-p.z).length()
					if d<nearest:nearest=d;best=str(zone.get("code",""))
		if best!="" and nearest<(r-1)*512.0:break
	return best

## The hut's board: black border, white face, lettering (atlas glyphs) facing the line.
static func _board(w: Dictionary,at: Vector3,turn: Basis,number: int,code: String) -> void:
	var c=w.c
	var normal: Vector3=turn*Vector3(0,0,-1)
	var centre:=Details._lv(c,at+turn*BOARD_CENTRE)
	_face(w,centre+normal*.005,normal,BOARD_SIZE+Vector2(.06,.06),BLACK)
	_face(w,centre+normal*.012,normal,BOARD_SIZE,WHITE)
	var front:=centre+normal*.02
	_text(w,front+Vector3.UP*.17,normal,"GANG NO.%d" % number,.15,BOARD_SIZE.x-.12)
	_face(w,front+Vector3.UP*-.02,normal,Vector2(.12*ML_GANG_HUT.size.x/ML_GANG_HUT.size.y,.12),ML_GANG_HUT)
	if code!="":_text(w,front+Vector3.UP*-.19,normal,"SSE/P.WAY/"+code.to_upper(),.10,BOARD_SIZE.x-.08)

## A line of glyphs centred at `centre` (tile-local), letters `height` tall, shrunk to `width`.
static func _text(w: Dictionary,centre: Vector3,normal: Vector3,text: String,height: float,width: float) -> void:
	var right:=Vector3.UP.cross(normal).normalized()
	var advance:=height*CELL.x/CELL.y*.82
	if advance*text.length()>width:
		var k:=width/(advance*text.length());advance*=k;height*=k
	var start:=centre-right*advance*(text.length()-1)*.5
	for i in text.length():
		var index:=CHARS.find(text[i])
		if index<0 or text[i]==" ":continue
		var cell:=Rect2(Vector2(index%PER_ROW,index/PER_ROW)*CELL,CELL)
		_face(w,start+right*advance*i,normal,Vector2(height*CELL.x/CELL.y,height),cell)

## One atlas cell as a rectangle centred at p (tile-local), facing `normal`.
static func _face(w: Dictionary,p: Vector3,normal: Vector3,size: Vector2,cell: Rect2) -> void:
	var right:=Vector3.UP.cross(normal).normalized()
	var hx:=right*size.x*.5;var hy:=Vector3.UP*size.y*.5
	var u0:=cell.position.x/1024.0;var v0:=cell.position.y/512.0
	var u1:=cell.end.x/1024.0;var v1:=cell.end.y/512.0
	w.own.quad(SIGN,p-hx-hy,p+hx-hy,p+hx+hy,p-hx+hy,normal,Color.WHITE,[Vector2(u0,v1),Vector2(u1,v1),Vector2(u1,v0),Vector2(u0,v0)])

## Ballast stacks standing on their own: one bin in three along the open line.
static func _stray_heaps(w: Dictionary,piece: Dictionary) -> void:
	for k in range(floori(piece.s/STACK_BIN),floori(piece.e/STACK_BIN)+1):
		if _r(k,921)>.33:continue
		var s:=(k+.1+.8*_r(k,922))*STACK_BIN
		if s<piece.s or s>=piece.e:continue
		var side:=-1.0 if _r(k,923)<.5 else 1.0
		var n:=1+int(2*_r(k,924))
		for i in n:_heap(w,piece,s+i*HEAP_PITCH,side,k*11+i)

## One heap of ballast tipped on the cess for the packing: a loose mound (not the
## measured flat-topped stack of the depot), 4-8 m long, 2.4-3.4 m wide, 0.7-1.1 m high,
## its toe just beyond the cess path (reference: a dome of grey ballast in the scrub
## beside the path, about 3 m wide and 1 m high). Ground-fitted at every grid point.
static func _heap(w: Dictionary,piece: Dictionary,s: float,side: float,seed: int) -> void:
	var c=w.c;var geo=w.geo
	if _is_busy(w,s,5) or Details._on_bridge(geo,s,25):return
	var f:=_frame(piece,s)
	if Details._near_station(geo,f.p,20):return
	var d0:=Details._outer(geo,f,side,.45,10.0)
	if d0==INF:return
	var length:=4.0+4.0*_r(seed,932);var width:=2.4+1.0*_r(seed,933);var height:=.7+.4*_r(seed,934)
	var centre: Vector3=f.p+f.right*side*(d0+width*.5)
	var outline:=[]
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(0,-1)]:
		outline.append(centre+f.along*corner.x*length*.5+f.right*side*corner.y*width*.5)
	if not _stands(w,outline,f.p.y,.3,.7):return
	const NA := 8
	const NC := 5
	var grid:=[]
	for i in NA+1:
		var row:=[]
		for j in NC+1:
			var u:=-1.0+2.0*i/NA;var v:=-1.0+2.0*j/NC
			var lumpy:=_r(seed*97+i*13+j,935)
			var q:=sqrt(u*u+v*v*.85)
			var rise:=height*pow(clampf(1.0-q*q,0,1),.55)*(.85+.3*lumpy)
			var p: Vector3=centre+f.along*u*length*.5*(1.0+.06*(lumpy-.5))+f.right*side*v*width*.5
			var l:=Details._local(c,p)
			row.append(Vector3(l.x,Details._h(c,l.x,l.y)+rise-.08,l.y))
		grid.append(row)
	for i in NA:
		for j in NC:
			var a: Vector3=grid[i][j];var b: Vector3=grid[i+1][j];var cc: Vector3=grid[i+1][j+1];var d: Vector3=grid[i][j+1]
			var n:=(cc-a).cross(d-b)
			if n.y<0:n=-n
			c.batch.quad(BALLAST,a,b,cc,d,n.normalized())
	w.counts.heaps+=1
	w.placed.append({kind="ballast_heap",position=centre,angle=0.0})

# --- S&T cabinets ---------------------------------------------------------------------

## A row of white S&T junction / relay cabinets standing straight in the grass beside the
## line (no fence), as the reference shows them everywhere: by the level crossings (on the
## side away from trackside_details.gd's relay hut) and here and there along the open line.
static func _cabinet_rows(w: Dictionary,piece: Dictionary) -> void:
	for k in range(floori(piece.s/CABINET_BIN),floori(piece.e/CABINET_BIN)+1):
		if _r(k,951)>.45:continue
		var s:=(k+.1+.8*_r(k,952))*CABINET_BIN
		if s<piece.s or s>=piece.e:continue
		_cabinets(w,piece,s,-1.0 if _r(k,953)<.5 else 1.0,k*5+1,1+int(4*_r(k,954)))

static func _crossing_cabinets(w: Dictionary,crossings: Array) -> void:
	for crossing in crossings:
		var s0: float=crossing.s
		if _r(s0,961)>.75:continue
		# trackside_details.gd puts its relay hut on side (hash 504) 22-34 m along.
		var hut_side:=-1.0 if Details._hash01(s0,504)<.5 else 1.0
		var along:=(1.0 if _r(s0,962)<.5 else -1.0)*(11.0+6.0*_r(s0,963))
		_cabinets(w,crossing.piece,s0+along,-hut_side,roundi(s0)*3+7,2+int(3*_r(s0,964)),true)

## n cabinets in a row from chainage s; false if there is no room.
static func _cabinets(w: Dictionary,piece: Dictionary,s: float,side: float,seed: int,n: int,at_crossing: bool=false) -> bool:
	var c=w.c;var geo=w.geo
	if (not at_crossing and _is_busy(w,s,8)) or Details._on_bridge(geo,s,20):return false
	var f:=_frame(piece,s)
	if Details._near_station(geo,f.p,15):return false
	var d0:=Details._outer(geo,f,side,.45,10.0)
	if d0==INF:return false
	var pitch:=1.0
	var spots:=[]
	for i in n:
		var p: Vector3=f.p+f.right*side*(d0+.3)+f.along*(i-(n-1)*.5)*pitch
		spots.append(p)
	var probe:=spots.duplicate()
	for p: Vector3 in spots:probe.append(p+f.right*side*.6)
	if not _stands(w,probe,f.p.y,.4,.5):return false
	var basis:=Basis(f.right*side,Vector3.UP,(f.right*side).cross(Vector3.UP))
	var white:=Details._c(.86,.87,.85,Details.PLAIN)
	var plinth:=Details._c(.52,.51,.48,Details.PLAIN)
	var seam:=Details._c(.25,.27,.27,Details.PLAIN)
	for i in n:
		var p: Vector3=spots[i]+f.right*side*.25
		var l:=Details._local(c,p)
		var g: float=Details._h(c,l.x,l.y)
		var tall:=1.0+.25*_r(seed+i,971)
		var o:=Vector3(l.x,g,l.y)
		c.batch.box(KIND,o+Vector3(0,.06,0),Vector3(.62,.2,.82),plinth,basis)
		c.batch.box(KIND,o+Vector3(0,.16+tall*.5,0),Vector3(.5,tall,.7),white,basis)
		c.batch.box(KIND,o+Vector3(0,.18+tall,0),Vector3(.56,.05,.78),white,basis)
		# Two door leaves towards the line: the seam between them, a handle.
		c.batch.box(KIND,o+basis*Vector3(-.252,.16+tall*.5,0),Vector3(.01,tall-.08,.012),seam,basis)
		c.batch.box(KIND,o+basis*Vector3(-.258,.16+tall*.55,.06),Vector3(.02,.1,.03),seam,basis)
	w.counts.cabinets+=n
	w.placed.append({kind="cabinets",position=spots[0],angle=0.0,count=n})
	return true

# --- boundary pillars -----------------------------------------------------------------

## Railway boundary pillars on the land boundary trackside_details.gd walls or fences,
## where it draws neither (its own choice repeated: same runs, same hashes).
static func _pillars(w: Dictionary,pieces: Array) -> void:
	var c=w.c
	var homes: Array=Details._homes(c)
	for piece in pieces:
		var s:=ceilf(piece.s/PILLAR_STEP)*PILLAR_STEP
		while s<piece.e:
			for side in [-1.0,1.0]:_pillar(w,piece,s,side,homes)
			s+=PILLAR_STEP

static func _pillar(w: Dictionary,piece: Dictionary,s: float,side: float,homes: Array) -> void:
	var c=w.c
	var salt:=101 if side>0 else 211
	var run:=floori(s/Details.RUN)
	var roll:=Details._hash01(run,salt)
	var f:=Details._frame(piece,s)
	var d:=Details.WALL_FROM+1.6*Details._hash01(run,salt+3)
	var point: Vector3=f.p+f.right*side*d
	var local:=Details._local(c,point)
	if not _inside(local,1.0):return
	var walled:=false
	if Details._home_near(homes,local,48.0):walled=roll<.9
	elif roll<.3:walled=true
	if walled and Details._boundary_ok(c,point,s):return
	if _r(s,941+salt)>.85 or not Details._boundary_ok(c,point,s):return
	var g: float=Details._h(c,local.x,local.y)
	var basis:=Basis(f.right*side,Vector3.UP,(f.right*side).cross(Vector3.UP))
	var foot:=Vector3(local.x,g,local.y)
	var lean:=Basis(f.along,deg_to_rad(4.0)*(_r(s,947)-.5)*2.0)*basis
	c.batch.box(KIND,foot+lean*Vector3(0,.22,0),Vector3(.2,.9,.2),Details._c(.88,.87,.82,Details.PLAIN),lean)
	c.batch.box(KIND,foot+lean*Vector3(0,.72,0),Vector3(.205,.12,.205),Details._c(.07,.07,.07,Details.PLAIN),lean)
	# "RB" on the face towards the line.
	var normal: Vector3=lean*Vector3(-1,0,0)
	var face: Vector3=foot+lean*Vector3(-.104,.44,0)
	var right:=Vector3.UP.cross(normal).normalized()
	for i in 2:
		var index:=CHARS.find("RB"[i])
		var cell:=Rect2(Vector2(index%PER_ROW,index/PER_ROW)*CELL,CELL)
		_face(w,face+right*(i-.5)*.075,normal,Vector2(.072,.12),cell)
	w.counts.pillars+=1

# --- finishing ------------------------------------------------------------------------

## This module's own surface: the lettering.
static func _finish(w: Dictionary) -> void:
	var own=w.own
	for kind in own.surfaces:
		var st: SurfaceTool=own.surfaces[kind]
		var arrays:=st.commit_to_arrays()
		preload("res://game/upload_pacer.gd").acquire(preload("res://game/upload_pacer.gd").size_of(arrays))
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node:=MeshInstance3D.new()
		node.name="Pway_"+kind
		node.mesh=mesh
		node.material_override=sign_material()
		# Small things: no shadow pass, gone by 650 m (the tile's own details' range).
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=650
		w.c.root.add_child(node)
	own.surfaces.clear()
