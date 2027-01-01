extends RefCounted
## Station dressing (agent "stations", night of 10 Dec 2026; docs/station-dressing.md):
## the Kerala look of the platforms from the reference video. The platform's paving
## bands (a red paver or quarry-tile band behind the coping, the yellow tactile line,
## chequered or Kota floors), the painted and peeling face, the canopy's colours and
## steel, the furniture's finishes, and the small things on the columns (fire buckets,
## notice boards, clocks). Everything stays where the old furniture stood: the walker's
## obstacles (platform_navigation.gd) and the crowd plan read the same positions.
##
## Off switch for GPU comparisons: TRAIN_GAME_NO_STATION_DRESSING=1 draws the R122 look.
const Words := preload("res://game/label_words.gd")
static var ON:=OS.get_environment("TRAIN_GAME_NO_STATION_DRESSING")!="1"
## How far the station clock hangs from its column's axis, along the platform (across it, it fouled the gauge at narrow platforms).
const CLOCK_ARM:=.46
## The platforms' working life (game/platform_life.gd) draws the clock's hands and the shed fans' blades, moving.
static var LIVE:=OS.get_environment("TRAIN_GAME_NO_PLATFORM_LIFE")!="1"

# station_platform_civil.gd preloads this file: a preload back would be a cycle (its static
# lock went uninitialised). Its functions are looked up at run time; its constants copied.
const TIE:=6.30          # station_platform_civil.TIE
const NOSE_YELLOW:=Color(.86,.66,.10)   # station_platform_civil.YELLOW
static func _civil() -> Script:
	return load("res://game/station_platform_civil.gd")

static func on() -> bool:
	return ON

static func lin(c: Color) -> Color:
	return c.srgb_to_linear()

static func _pick(station: Dictionary,salt: String,n: int) -> int:
	return posmod(hash(String(station.get("code",""))+salt),n)

# --- platform surface ----------------------------------------------------------

## The paving bands behind the coping, from the coping's back (EDGE+COPING) outwards:
## [{width, style:{id, tint}}], the last band running on to the platform's rear in the
## station's own floor finish (Civil.floor_style). A major station: red quarry tiles and
## the yellow tactile line before its granite; town and crossing stations: a band of
## red-brown interlocking pavers (Kollam, Kayamkulam, Chengannur); halts: plain cement.
static func bands(station: Dictionary,usable: float) -> Array:
	var tier: String=_civil().shed_tier(station)
	var out:=[]
	match tier:
		"major":
			out=[{width=1.55,style={id=5.0,tint=Color(.72,.34,.27)}},{width=.30,style={id=7.0,tint=Color(.86,.66,.12)}}]
		"town":
			out=[{width=1.7,style={id=4.0,tint=Color(.70,.38,.30)}}]
			if _pick(station,"tactile",2)==0:out.append({width=.30,style={id=7.0,tint=Color(.84,.65,.14)}})
		"small","":
			out=[{width=1.45,style={id=4.0,tint=Color(.68,.38,.31)}}]
		"halt":
			if _pick(station,"halt band",3)==0:out=[{width=1.2,style={id=4.0,tint=Color(.70,.40,.33)}}]
	# Keep at least a metre of the main floor behind the bands.
	var room:=usable-1.0
	var kept:=[]
	for band: Dictionary in out:
		if band.width>room:break
		kept.append(band);room-=band.width
	return kept

## The floor finish behind the bands: Kayamkulam-style black-and-white chequer at one
## town station in three, grey cement slabs (not red oxide) at a crossing station.
static func main_floor(station: Dictionary) -> Dictionary:
	var tier: String=_civil().shed_tier(station)
	if tier=="town" and _pick(station,"chequer",3)==0:return {id=6.0,tint=Color(.6,.6,.6)}
	if tier=="small":return {id=1.0,tint=Color(.60,.59,.55)}
	if tier=="halt" or tier=="":return {id=1.0,tint=Color(.66,.64,.59)}
	return _civil().floor_style(station)

## Paint on the coping's nose strip: yellow at the big stations, white or orange
## (Cherthala) at halts and small stations.
static func nose_paint(station: Dictionary) -> Color:
	match _civil().shed_tier(station):
		"major","town":return NOSE_YELLOW
	match _pick(station,"nose",3):
		0:return Color(.86,.42,.10)
		1:return Color(.80,.80,.76)
	return NOSE_YELLOW

## The track-facing face of the platform: red oxide, maroon or the faded pink of the
## halts, with peel (1..2 in UV2.y of station_boundary.gdshader: more flaking).
static func face_paint(station: Dictionary) -> Color:
	var tier: String=_civil().shed_tier(station)
	if tier=="halt" and _pick(station,"face",3)!=0:return lin(Color(.66,.33,.36))
	match _pick(station,"face",3):
		0:return lin(Color(.60,.20,.16))
		1:return lin(Color(.45,.13,.12))
	return lin(Color(.64,.30,.28))

static func face_peel(station: Dictionary) -> float:
	return 1.0+float(_pick(station,"peel",5))*.08

# --- canopy --------------------------------------------------------------------

## Sheet colour: the blue colour-coated sheet of the newer sheds (Kollam, Kottayam),
## galvanised grey, or the old brick red.
## Sheets seen in photographs (docs/station-life-plan.md): blue at Shoranur, Kayamkulam, Changanassery and Nagercoil,
## pale blue at Kozhikode, red at Ottappalam.
const ROOFS:={"SRR":Color(.10,.32,.74),"KYJ":Color(.13,.26,.52),"CGY":Color(.14,.44,.72),"NCJ":Color(.16,.40,.68),"CLT":Color(.24,.62,.76),"OTP":Color(.62,.20,.14)}
static func roof_colour(station: Dictionary) -> Color:
	if ROOFS.has(String(station.get("code",""))):return ROOFS[String(station.code)]
	var tier: String=_civil().shed_tier(station)
	var pick:=_pick(station,"roof sheet",10)
	if tier=="major":return Color(.24,.42,.66) if pick<4 else Color(.60,.62,.62)
	if pick<5:return Color(.22,.42,.68)
	if pick<8:return Color(.58,.60,.59)
	return Color(.55,.22,.16)

const STEEL_WHITE:=Color(.86,.87,.85)
const TRUSS_WHITE:=Color(.78,.80,.79)
const VALANCE:=Color(.84,.85,.82)
const GUTTER:=Color(.40,.42,.42)

## A column of the shed: white steel on a concrete plinth, its foot painted in black and
## white bands with a rusty collar where water stands, centre at platform level.
static func column(batch,centre: Vector3,top: float,basis: Basis) -> void:
	batch.box("furniture",centre+Vector3.UP*((1.26+top)*.5),Vector3(.20,top-1.26,.20),lin(STEEL_WHITE),basis)
	batch.box("concrete",centre+Vector3.UP*(1.26+.14),Vector3(.38,.28,.38),Color.WHITE,basis)
	batch.box("furniture",centre+Vector3.UP*(1.26+.31),Vector3(.215,.06,.215),lin(Color(.30,.15,.08)),basis)
	for i in 3:
		var colour:=Color(.06,.06,.06) if i%2==0 else Color(.90,.90,.88)
		batch.box("furniture",centre+Vector3.UP*(1.26+.34+.25*i+.125),Vector3(.212,.25,.212),lin(colour),basis)

## A gutter along one eave and, at every third column, a downpipe down the column.
static func gutter(batch,a: Vector3,b: Vector3,out: Vector3) -> void:
	var o:=out*.08
	batch.beam(UNSHADOWED,a+o+Vector3.UP*(TIE-.05),b+o+Vector3.UP*(TIE-.05),.13,lin(GUTTER),.11)

static func downpipe(batch,centre: Vector3,f: Vector3,r: Vector3,half: float) -> void:
	var pipe:=centre+f*.17
	var grey:=lin(Color(.24,.25,.24))
	batch.beam(UNSHADOWED,centre+r*(half-.1)+Vector3.UP*(TIE-.25),pipe+Vector3.UP*(TIE-.25),.09,grey)
	batch.beam(UNSHADOWED,pipe+Vector3.UP*(1.26+.25),pipe+Vector3.UP*(TIE-.20),.09,grey)
	batch.beam(UNSHADOWED,pipe+Vector3.UP*(1.26+.25),pipe+f*.14+Vector3.UP*(1.26+.15),.09,grey)

## Things on a column, by its chainage: fire buckets on a red stand, a notice board,
## a clock under the middle of the shed. All of it within the column's own obstacle on
## the walker's map (platform_navigation.gd: the column's 16 cm plus the walker's 20 cm),
## or above head height.
static func column_fittings(batch,centre: Vector3,f: Vector3,r: Vector3,s: float,mid: float,tier: String) -> void:
	var basis:=Basis.looking_at(f)
	var k:=posmod(roundi(s),72)
	if k>=12 and k<24:
		# Fire buckets: a red board on the column's back, three red sand buckets on hooks.
		var board:=centre-f*.112+Vector3.UP*(1.26+1.35)
		batch.box(UNSHADOWED,board,Vector3(.40,.66,.024),lin(Color(.62,.08,.06)),basis)
		batch.box(UNSHADOWED,board+Vector3.UP*.38,Vector3(.40,.10,.03),lin(Color(.92,.90,.84)),basis)
		for x in [-.13,0.0,.13]:
			var at: Vector3=board+r*x-f*.075-Vector3.UP*.17
			batch.box(UNSHADOWED,at,Vector3(.12,.15,.12),lin(Color(.70,.07,.05)),basis)
			batch.box(UNSHADOWED,at+Vector3.UP*.066,Vector3(.10,.02,.10),lin(Color(.55,.45,.32)),basis)
	elif k>=36 and k<48:
		# A notice board: timber frame, faded printed sheets, above the heads.
		var board:=centre+f*.11+Vector3.UP*(1.26+2.26)
		batch.box(UNSHADOWED,board,Vector3(.90,.62,.03),lin(Color(.30,.18,.10)),basis)
		batch.box(UNSHADOWED,board+f*.017,Vector3(.80,.52,.005),lin(Color(.80,.78,.70)),basis)
		for i in 3:
			var x:=-.26+i*.26
			batch.box(UNSHADOWED,board+f*.021+r*x+Vector3.UP*.04,Vector3(.20,.30,.004),lin([Color(.93,.92,.86),Color(.86,.80,.55),Color(.78,.84,.86)][i]),basis)
	if absf(s-mid)<6.0 and tier!="halt":
		# The station clock: a white double-faced drum on a bracket, at 3.4 m.
		# (Beside the column, on an arm: on the column's own axis its faces were inside the column.)
		var at:=centre+f*CLOCK_ARM+Vector3.UP*(1.26+3.35)
		batch.box(UNSHADOWED,at+Vector3.UP*.32,Vector3(.05,.18,.05),lin(Color(.1,.1,.1)),basis)
		batch.box(UNSHADOWED,at-f*CLOCK_ARM*.5+Vector3.UP*.40,Vector3(.05,.05,CLOCK_ARM+.1),lin(Color(.1,.1,.1)),basis)
		_disc(batch,at,f,r,.24,.12,lin(Color(.10,.10,.10)))
		for z in [-1.0,1.0]:
			_disc(batch,at+f*z*.062,f*z,r,.21,.005,Color(.95,.94,.88,.7))
			# (The hands show the railway's time: game/platform_life.gd draws them. Without it, three o'clock.)
			if LIVE:continue
			batch.box(UNSHADOWED,at+f*z*.068+Vector3.UP*.07,Vector3(.016,.14,.004),lin(Color(.05,.05,.05)),basis)
			batch.box(UNSHADOWED,at+f*z*.068+r*.05,Vector3(.10,.016,.004),lin(Color(.05,.05,.05)),basis)

## A flat 12-sided disc (a drum when thick), axis along `axis`.
static func _disc(batch,c: Vector3,axis: Vector3,r: Vector3,radius: float,thick: float,colour: Color) -> void:
	var up:=Vector3.UP
	var n:=12
	var front:=c+axis*thick*.5;var back:=c-axis*thick*.5
	for i in n:
		var a0:=TAU*i/n;var a1:=TAU*(i+1)/n
		var d0:=(r*cos(a0)+up*sin(a0))*radius;var d1:=(r*cos(a1)+up*sin(a1))*radius
		batch.triangle(UNSHADOWED,front,front+d0,front+d1,axis,colour)
		if thick>.01:
			batch.triangle(UNSHADOWED,back,back+d1,back+d0,-axis,colour)
			batch.quad(UNSHADOWED,front+d0,front+d1,back+d1,back+d0,(d0+d1).normalized(),colour)

# --- furniture -----------------------------------------------------------------

## Bench finish by station: orange-topped concrete benches on pale blue pedestals
## (Kollam, Chengannur, the halts), black granite slabs at the big stations, red steel
## benches with backrests at some town stations. Footprint 1.8 x .46 m as before.
static func bench(batch,at: Dictionary,station: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	var tier: String=_civil().shed_tier(station)
	var kind:=0
	if tier=="major":kind=1
	elif tier=="town" and _pick(station,"bench",2)==0:kind=2
	match kind:
		0:
			var top:=lin(Color(.78,.38,.20))
			batch.box("furniture",p+Vector3.UP*.43,Vector3(.46,.07,1.8),top,b)
			batch.box("furniture",p+Vector3.UP*.475,Vector3(.40,.02,1.72),lin(Color(.84,.44,.25)),b)
			for z in [-.6,.6]:
				batch.box("furniture",p+b.z*z+Vector3.UP*.20,Vector3(.36,.40,.34),lin(Color(.55,.68,.74)),b)
				batch.box("furniture",p+b.z*z+Vector3.UP*.03,Vector3(.38,.06,.36),lin(Color(.32,.30,.27)),b)
		1:
			batch.box("furniture",p+Vector3.UP*.42,Vector3(.46,.08,1.8),lin(Color(.07,.07,.075)),b)
			for z in [-.65,.65]:
				batch.box("furniture",p+b.z*z+Vector3.UP*.19,Vector3(.40,.38,.30),lin(Color(.09,.09,.095)),b)
		2:
			var red:=lin(Color(.58,.10,.08))
			batch.box("furniture",p+Vector3.UP*.45,Vector3(.46,.04,1.8),red,b)
			for x in [-.15,0.0,.15]:batch.box("furniture",p+b.x*x+Vector3.UP*.475,Vector3(.10,.012,1.78),red,b)
			batch.box("furniture",p+b.x*.21+Vector3.UP*.74,Vector3(.03,.36,1.8),red,b)
			for z in [-.8,.8]:
				batch.box("furniture",p+b.z*z+Vector3.UP*.22,Vector3(.42,.44,.04),lin(Color(.12,.12,.12)),b)
				batch.box("furniture",p+b.z*z+b.x*.21+Vector3.UP*.6,Vector3(.03,.36,.04),lin(Color(.12,.12,.12)),b)

## A pair of round green litter bins on a stand (as boxes with lids: a dozen faces each).
static func bins(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	for z in [-.24,.24]:
		var c: Vector3=at.p+b.z*z
		batch.box("furniture",c+Vector3.UP*.34,Vector3(.36,.62,.36),lin(Color(.10,.40,.18)),b)
		batch.box("furniture",c+Vector3.UP*.34,Vector3(.30,.62,.40),lin(Color(.09,.37,.17)),b)
		batch.box("furniture",c+Vector3.UP*.67,Vector3(.40,.05,.40),lin(Color(.86,.80,.30)),b)
		batch.box("furniture",c+Vector3.UP*.02,Vector3(.40,.04,.40),lin(Color(.08,.08,.08)),b)

## Drinking water: two stainless funnel basins on cement pillars with a push tap over
## each (Chengannur), and a blue "drinking water" sign on a post. Within the old booth's
## footprint (.7 x 1.56 m).
static func water(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var steel:=lin(Color(.74,.76,.76))
	for z in [-.45,.45]:
		var c: Vector3=at.p+b.z*z
		batch.box("concrete",c+Vector3.UP*.40,Vector3(.24,.80,.24),Color.WHITE,b)
		batch.box("furniture",c+Vector3.UP*.04,Vector3(.40,.08,.40),lin(Color(.55,.54,.50)),b)
		# Funnel: an eight-sided bowl, wide at the top.
		var n:=8
		for i in n:
			var a0:=TAU*i/n;var a1:=TAU*(i+1)/n
			var lo0:=c+Vector3.UP*.82+(b.x*cos(a0)+b.z*sin(a0))*.10;var lo1:=c+Vector3.UP*.82+(b.x*cos(a1)+b.z*sin(a1))*.10
			var hi0:=c+Vector3.UP*1.02+(b.x*cos(a0)+b.z*sin(a0))*.30;var hi1:=c+Vector3.UP*1.02+(b.x*cos(a1)+b.z*sin(a1))*.30
			var out:=((hi0+hi1)*.5-c).normalized()
			batch.quad("furniture",lo0,lo1,hi1,hi0,(out*.4+Vector3.DOWN*.6).normalized(),steel)
			batch.quad("furniture",lo1,lo0,hi0,hi1,(Vector3.UP*.8-out*.4).normalized(),lin(Color(.62,.64,.64)))
		batch.box("furniture",c+b.x*.18+Vector3.UP*1.32,Vector3(.03,.60,.03),steel,b)
		batch.box("furniture",c+b.x*.11+Vector3.UP*1.60,Vector3(.15,.03,.03),steel,b)
		batch.box("furniture",c+b.x*.05+Vector3.UP*1.55,Vector3(.04,.08,.04),lin(Color(.30,.30,.30)),b)
	batch.box("furniture",at.p+b.z*.75+Vector3.UP*1.05,Vector3(.05,2.1,.05),lin(Color(.10,.10,.10)),b)
	batch.box("furniture",at.p+b.z*.75+Vector3.UP*1.95,Vector3(.04,.32,.62),lin(Color(.07,.21,.44)),b)

## Tea and snack stall: a timber and sheet counter with a bright signboard band (red,
## yellow and green), racks of packets and jars, and the lit interior. Same footprint.
static func tea_stall(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	batch.box("furniture",p+Vector3.UP*.55,Vector3(1.5,1.1,2.6),lin(Color(.52,.14,.09)),b)
	batch.box("furniture",p+Vector3.UP*.30,Vector3(1.52,.10,2.62),lin(Color(.85,.78,.32)),b)
	batch.box("furniture",p+Vector3.UP*1.12,Vector3(1.62,.06,2.72),lin(Color(.70,.70,.68)),b)
	for x in [-.7,.7]:
		for z in [-1.22,1.22]:batch.box("furniture",p+b.x*x+b.z*z+Vector3.UP*1.65,Vector3(.06,1.1,.06),lin(Color(.08,.08,.08)),b)
	for x in [-.69,.69]:batch.box("furniture",p+b.x*x+Vector3.UP*1.6,Vector3(.01,.85,2.3),Color(1.0,.80,.52,0.0),b)
	# Strings of packets and jars on the counter, both long sides.
	var colours:=[Color(.85,.15,.10),Color(.95,.75,.10),Color(.15,.45,.80),Color(.20,.60,.25),Color(.90,.45,.10)]
	for x in [-.62,.62]:
		for i in 9:
			var z:=-1.05+i*.26
			batch.box(UNSHADOWED,p+b.x*x+b.z*z+Vector3.UP*1.86,Vector3(.03,.16,.11),lin(colours[(i+int(x>0)*2)%5]),b)
			if i%2==0:batch.box(UNSHADOWED,p+b.x*x*.85+b.z*z+Vector3.UP*1.24,Vector3(.12,.18,.12),Color(.78,.72,.55,.8),b)
	# The signboard band, red with yellow and green panels.
	batch.box("furniture",p+Vector3.UP*2.25,Vector3(1.9,.08,3.0),lin(Color(.40,.40,.38)),b)
	batch.box("furniture",p+Vector3.UP*2.47,Vector3(1.66,.36,2.86),lin(Color(.80,.12,.08)),b)
	for x in [-.835,.835]:
		batch.box("furniture",p+b.x*x+Vector3.UP*2.47+b.z*-.7,Vector3(.01,.24,1.1),lin(Color(.96,.80,.10)),b)
		batch.box("furniture",p+b.x*x+Vector3.UP*2.47+b.z*.75,Vector3(.01,.24,.9),lin(Color(.12,.55,.22)),b)

## The hanging platform-number board as Southern Railway hangs them: a white enamel board
## with a black numeral in a rust-red steel frame on rust-red hangers.
const RUST_RED:=Color(.45,.16,.09)
static func number_board(batch,top: Vector3,b: Basis) -> Vector3:
	for x in [-.42,.42]:batch.box("furniture",top+b.x*x+Vector3.UP*.24,Vector3(.035,.48,.035),lin(RUST_RED),b)
	var centre:=top-Vector3.UP*.15
	batch.box("furniture",centre,Vector3(1.04,.66,.08),lin(RUST_RED),b)
	# The enamel only a little self-lit (alpha .96: station_furniture's glow): at .75 it shone
	# out of the dark at night far from any lamp (wetqa, 10 Dec 2026).
	for z in [-1,1]:
		batch.box("furniture",centre+b.z*z*.0425,Vector3(.94,.56,.005),Color(.93,.92,.88,.96),b)
	return centre

# --- halts: picket fence --------------------------------------------------------

## A white picket fence with orange posts along the rear edge of a halt's platform
## (Kerala's halts, frame 28 of the reference): pickets 9 cm wide every 15 cm, 1 m
## tall with pointed tops, an orange post every 2.4 m, two rails. `a`, `b` on the
## platform's rear edge at floor level; `out` away from the track.
static func picket_fence(batch,a: Vector3,b: Vector3,out: Vector3) -> void:
	var along:=b-a;along.y=0
	var length:=along.length()
	if length<.3:return
	var dir:=along/length
	var white:=lin(Color(.90,.90,.86))
	var orange:=lin(Color(.86,.42,.12))
	var kind:=UNSHADOWED
	var inset:=-out*.06
	var basis:=Basis(dir,Vector3.UP,out)
	# Rails behind the pickets.
	for h in [.30,.80]:
		batch.box(kind,(a+b)*.5+inset+out*.04+Vector3.UP*h,Vector3(length,.07,.04),white,basis)
	# Flat-topped pickets (as at the halts in the video), each a front and a back quad.
	var count:=floori(length/.15)
	for i in count:
		var t:=(i+.5)*.15
		var p:=a+dir*t+inset
		var h:=.95+.03*float(posmod(i*7,3)-1)*.3
		var l:=p-dir*.045;var r:=p+dir*.045
		for side in [-1.0,1.0]:
			var o: Vector3=out*.012*side
			batch.quad(kind,l+o,r+o,r+o+Vector3.UP*h,l+o+Vector3.UP*h,out*side,white)
	var posts:=maxi(1,ceili(length/2.4))
	for i in posts+1:
		var p:=a+dir*minf(length,i*2.4)+inset
		batch.box(kind,p+Vector3.UP*.58,Vector3(.14,1.16,.14),orange,basis)
		batch.box(kind,p+Vector3.UP*1.18,Vector3(.17,.04,.17),lin(Color(.80,.38,.10)),basis)

## Halts, and one crossing station in two, have the picket fence along a fenced rear
## instead of the cream parapet wall.
static func picket_fenced(station: Dictionary) -> bool:
	if not ON:return false
	var tier: String=_civil().shed_tier(station)
	return tier=="halt" or (tier=="small" and _pick(station,"picket",2)==0)

## A platform-number board on a rust-red arm off a lamp post at each end of the open
## platform (Chengannur, frame 31 of the reference): white enamel, black numeral, facing
## along the platform. `at` is the lamp post's foot on the platform (station_furniture
## frame()); `toward` points from the post to the track. All of it 3.9 m up and more.
static func end_number_board(batch,root: Node3D,at: Dictionary,toward: Vector3,number: int) -> void:
	var b: Basis=at.basis
	var rust:=lin(RUST_RED)
	var post_top: Vector3=at.p+Vector3.UP*4.75
	var tip: Vector3=post_top+toward*1.05
	batch.beam(UNSHADOWED,post_top,tip,.07,rust)
	batch.beam(UNSHADOWED,post_top-Vector3.UP*.55,post_top+toward*.6,.05,rust)
	batch.box(UNSHADOWED,post_top-Vector3.UP*.25,Vector3(.16,.60,.16),rust,b)
	var centre: Vector3=tip-toward*.38-Vector3.UP*.52
	for x in [-.26,.26]:batch.box(UNSHADOWED,centre+toward*x+Vector3.UP*.33,Vector3(.03,.26,.03),rust,b)
	# The board turned to face along the track: its x along `toward`.
	var face:=Basis(toward,Vector3.UP,toward.cross(Vector3.UP))
	if face.z.dot(b.z)<0:face=Basis(-toward,Vector3.UP,-toward.cross(Vector3.UP))
	batch.box(UNSHADOWED,centre,Vector3(.74,.48,.06),rust,face)
	for z in [-1,1]:
		batch.box(UNSHADOWED,centre+face.z*z*.0325,Vector3(.66,.40,.005),Color(.93,.92,.88,.96),face)
		var label:=Label3D.new()
		Words.put(label,&"text",str(number));Words.put(label,&"font_size",96);Words.put(label,&"pixel_size",.0034)
		Words.put(label,&"modulate",Color(.05,.05,.05));Words.put(label,&"outline_size",0)
		label.position=centre+face.z*z*.037
		label.basis=face*Basis(Vector3.UP,0.0 if z>0 else PI)
		label.visibility_range_end=140;label.visibility_range_end_margin=20
		Words.put(label,&"shaded",false)
		root.add_child(label)

## Small, dense dressing (the picket fence) goes into its own surface of the station batch,
## drawn in the furniture finish without shadows and only within 400 m.
const UNSHADOWED:="furniture_unshadowed"
static func finish_unshadowed(batch,root: Node3D,materials: Dictionary) -> void:
	if not batch.surfaces.has(UNSHADOWED):return
	var st: SurfaceTool=batch.surfaces[UNSHADOWED]
	batch.surfaces.erase(UNSHADOWED)
	st.index()
	var arrays:=st.commit_to_arrays()
	preload("res://game/upload_pacer.gd").acquire(preload("res://game/upload_pacer.gd").size_of(arrays))
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.name="Railway_station_dressing"
	node.mesh=mesh
	node.material_override=materials["furniture"]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=400.0
	node.visibility_range_end_margin=40.0
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(node)

## The seat round a shed column, 2.1 m along `axis` (across the platform, or along it on a
## narrow strip) through the column: the station's bench finish on two pedestals clear of
## the column. Same footprint as the old steel seat (2.1 x .48 m).
static func column_seat(batch,centre: Vector3,axis: Vector3,station: Dictionary) -> void:
	var b:=Basis(axis.cross(Vector3.UP).normalized(),Vector3.UP,axis.normalized())
	var tier: String=_civil().shed_tier(station)
	var top:=lin(Color(.78,.38,.20));var foot:=lin(Color(.55,.68,.74))
	if tier=="major":top=lin(Color(.07,.07,.075));foot=lin(Color(.09,.09,.095))
	elif tier=="town" and _pick(station,"bench",2)==0:top=lin(Color(.58,.10,.08));foot=lin(Color(.12,.12,.12))
	for z in [-1.0,1.0]:
		batch.box("furniture",centre+axis*z*.6+Vector3.UP*(1.26+.43),Vector3(.46,.07,.86),top,b)
		batch.box("furniture",centre+axis*z*.7+Vector3.UP*(1.26+.20),Vector3(.36,.40,.30),foot,b)

# --- footbridge ----------------------------------------------------------------

const FOB_STEEL:=Color(.70,.72,.72)
const FOB_BLUE:=Color(.20,.40,.66)

## Sides of the footbridge deck (station_platform_civil.bridge draws the deck, columns and
## treads): Warren lattice girders in grey paint with a kick plate, top and bottom chords,
## a steel mesh screen where the deck passes over the wires, and the "use the foot over
## bridge" boards. `start`/`end` on the deck's centre line at its top (`deck` over datum).
##
## `heads`: where a stair meets the deck on its +f side, [from, to] metres from `start`: nothing
## stands there but the top chord overhead. The deck's two ends are closed the same way.
static func footbridge_sides(batch,start: Vector3,end: Vector3,f: Vector3,deck: float,heads: Array=[]) -> void:
	var steel:=lin(FOB_STEEL)
	var length:=start.distance_to(end)
	if length<1.0:return
	var along:=(end-start)/length
	for signum in [-1.0,1.0]:
		var o: Vector3=f*signum*1.55
		batch.beam("furniture",start+o+Vector3.UP*(deck+2.65),end+o+Vector3.UP*(deck+2.65),.10,steel,.12)
		var from:=0.0
		for head: Vector2 in (heads if signum>0 else [])+[Vector2(length,length)]:
			if head.x-from>.05:_fob_side(batch,start+along*from+o,start+along*head.x+o,f*signum,deck,maxi(1,ceili((head.x-from)/1.6)))
			from=head.y
	for p: Vector3 in [start,end]:
		var out:=-along if p==start else along
		_fob_side(batch,p-f*1.55-out*.05,p+f*1.55-out*.05,out,deck,2)
		batch.beam("furniture",p-f*1.55-out*.05+Vector3.UP*(deck+2.65),p+f*1.55-out*.05+Vector3.UP*(deck+2.65),.10,steel,.12)

## One closed stretch of the footbridge's side from a to b (deck level `deck` over them).
static func _fob_side(batch,a: Vector3,b: Vector3,out: Vector3,deck: float,panels: int) -> void:
	var steel:=lin(FOB_STEEL)
	var length:=a.distance_to(b)
	var along:=(b-a)/length
	batch.beam("furniture",a+Vector3.UP*(deck+.05),b+Vector3.UP*(deck+.05),.10,steel,.12)
	batch.beam("furniture",a+Vector3.UP*(deck+1.10),b+Vector3.UP*(deck+1.10),.06,steel,.06)
	# Kick plate along the deck's edge, both faces.
	for side in [-1.0,1.0]:
		var p: Vector3=out*.03*side
		batch.quad("furniture",a+p+Vector3.UP*deck,b+p+Vector3.UP*deck,b+p+Vector3.UP*(deck+.28),a+p+Vector3.UP*(deck+.28),out*side,steel)
	for i in panels+1:
		var at: Vector3=a+along*(i*length/panels)+Vector3.UP*deck
		batch.box("furniture",at+Vector3.UP*1.35,Vector3(.10,2.6,.10),steel,Basis(along,Vector3.UP,along.cross(Vector3.UP)))
		if i<panels:
			# Lattice: an X of flats in each panel over the full depth of the girder.
			var nxt: Vector3=a+along*((i+1)*length/panels)+Vector3.UP*deck
			batch.beam("furniture",at+Vector3.UP*.1,nxt+Vector3.UP*2.55,.05,steel)
			batch.beam("furniture",at+Vector3.UP*2.55,nxt+Vector3.UP*.1,.05,steel)

## Tube lights under a stair's roof, at these parts of its run from the top (their light:
## station_lighting.gd through station_platform_civil.gd bridge_lamps()).
const STAIR_TUBES:=[.2,.7]

## The stair of one landing: worn steel nosings on the treads, plate stringers, pipe
## handrails on posts, and a blue sheet roof on posts standing on the stringers (inside the
## stair's footprint on the walker's map). `base` = landing on the crossing line at platform
## level, the stair running from base+f*1.6 for `steps` treads of .29 m.
static func footbridge_stair(batch,base: Vector3,f: Vector3,r: Vector3,deck: float,steps: int,half: float=1.06) -> void:
	var rise: float=(deck-1.26)/steps
	var steel:=lin(FOB_STEEL)
	var basis:=Basis.looking_at(f)
	for i in steps:
		var top: float=deck-(i+1)*rise
		var front: Vector3=base+f*(1.6+(i+.5)*.29)+f*.13
		batch.box("furniture",front+Vector3.UP*(top+.004),Vector3(half*2-.04,.012,.05),lin(Color(.30,.29,.27)),basis)
	var top_p: Vector3=base+f*1.6
	var bottom_p: Vector3=base+f*(1.6+steps*.29)
	for signum in [-1.0,1.0]:
		var o: Vector3=r*signum*(half+.03)
		var n: Vector3=r*signum
		# Stringer plate: from the tread line down .45 m, both faces.
		for side in [-1.0,1.0]:
			var oo: Vector3=o+n*.02*side
			batch.quad("furniture",top_p+oo+Vector3.UP*(deck+.10),bottom_p+oo+Vector3.UP*(1.26+.10),bottom_p+oo+Vector3.UP*(1.26-.35),top_p+oo+Vector3.UP*(deck-.35),n*side,steel)
		batch.beam("furniture",top_p+o+Vector3.UP*(deck+.95),bottom_p+o+Vector3.UP*(1.26+.95),.05,lin(Color(.55,.57,.57)))
		batch.beam("furniture",top_p+o+Vector3.UP*(deck+.50),bottom_p+o+Vector3.UP*(1.26+.50),.035,steel)
		for k in range(0,steps+1,4):
			var t:=float(k)/steps
			var at: Vector3=top_p.lerp(bottom_p,t)+o+Vector3.UP*lerpf(deck,1.26,t)
			batch.box("furniture",at+Vector3.UP*.48,Vector3(.05,.96,.05),steel,basis)
		# Roof posts on the stringer, every third of the run, to 2.5 m over the treads.
		for t in [0.0,.5,1.0]:
			var at: Vector3=top_p.lerp(bottom_p,t)+o*1.02+Vector3.UP*lerpf(deck,1.26,t)
			batch.box(UNSHADOWED,at+Vector3.UP*1.25,Vector3(.08,2.5,.08),steel,basis)
	# The stair's roof: one blue sheet pitch following the stair, a little wider than it.
	var h:=2.5
	var a: Vector3=top_p-r*(half+.09)+Vector3.UP*(deck+h);var b: Vector3=top_p+r*(half+.09)+Vector3.UP*(deck+h)
	var c: Vector3=bottom_p+r*(half+.09)+Vector3.UP*(1.26+h);var d: Vector3=bottom_p-r*(half+.09)+Vector3.UP*(1.26+h)
	var up:=(c-b).cross(a-b).normalized()
	if up.y<0:up=-up
	var run:=top_p.distance_to(bottom_p)
	_sheet_quad(batch,a,b,c,d,up,lin(FOB_BLUE),[Vector2(0,0),Vector2(half*2+.18,0),Vector2(half*2+.18,run),Vector2(0,run)])
	_sheet_quad(batch,a-Vector3.UP*.03,b-Vector3.UP*.03,c-Vector3.UP*.03,d-Vector3.UP*.03,-up,lin(FOB_BLUE.lerp(Color(.6,.62,.62),.5)),[Vector2(0,0),Vector2(half*2+.18,0),Vector2(half*2+.18,run),Vector2(0,run)])
	for e in [[a,d],[b,c]]:
		batch.beam("furniture",e[0]-Vector3.UP*.06,e[1]-Vector3.UP*.06,.08,steel)
	for t: float in STAIR_TUBES:
		var tube: Vector3=top_p.lerp(bottom_p,t)+Vector3.UP*(lerpf(deck,1.26,t)+h-.12)
		batch.box(UNSHADOWED,tube,Vector3(1.22,.06,.14),lin(Color(.80,.80,.78)),basis)
		batch.box(UNSHADOWED,tube-Vector3.UP*.035,Vector3(1.18,.012,.10),Color(.98,.97,.92,0.0),basis)

## A roof sheet in the shed finish (station_surface.gdshader kind 2, UV2.x = 1: vertex
## colour is the paint; UV = metres down the slope, metres along).
static func _sheet_quad(batch,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Color,uv: Array) -> void:
	var one:=Vector2(1,0)
	batch.triangle("roof",a,b,c,normal,colour,[uv[0],uv[1],uv[2]],[one,one,one])
	batch.triangle("roof",a,c,d,normal,colour,[uv[0],uv[2],uv[3]],[one,one,one])
	batch.surface("roof").set_uv2(Vector2.ZERO)

## The footbridge roof: a blue corrugated pitched roof on grey posts over the deck, tube
## lights under its ridge (emissive only), ends with barge boards.
static func footbridge_roof(batch,start: Vector3,end: Vector3,f: Vector3,r: Vector3,deck: float) -> void:
	var steel:=lin(FOB_STEEL)
	var eave:=deck+2.75;var ridge:=deck+3.35;var half:=2.15
	var span:=start.distance_to(end)
	var count:=maxi(1,ceili(span/4.5))
	for i in count+1:
		var at: Vector3=start.lerp(end,float(i)/count)
		batch.beam("furniture",at+f*1.62+Vector3.UP*(eave-.1),at-f*1.62+Vector3.UP*(eave-.1),.08,steel)
		if i<count:
			# A tube light under the ridge between each pair of trusses.
			var mid: Vector3=start.lerp(end,(i+.5)/count)
			for x in [-.7,.7]:
				batch.box(UNSHADOWED,mid+f*x+Vector3.UP*(eave-.22),Vector3(.14,.06,1.22),lin(Color(.80,.80,.78)),Basis(f,Vector3.UP,r))
				batch.box(UNSHADOWED,mid+f*x+Vector3.UP*(eave-.255),Vector3(.10,.012,1.18),Color(.98,.97,.92,0.0),Basis(f,Vector3.UP,r))
	for signum in [-1.0,1.0]:
		var a: Vector3=start+f*signum*half+Vector3.UP*eave
		var b: Vector3=end+f*signum*half+Vector3.UP*eave
		var c: Vector3=end+Vector3.UP*ridge
		var d: Vector3=start+Vector3.UP*ridge
		var n: Vector3=(f*signum*(ridge-eave)+Vector3.UP*half).normalized()
		var slope:=Vector2(half,ridge-eave).length()
		_sheet_quad(batch,a,b,c,d,n,lin(FOB_BLUE),[Vector2(slope,0),Vector2(slope,span),Vector2(0,span),Vector2(0,0)])
		_sheet_quad(batch,a-Vector3.UP*.04,b-Vector3.UP*.04,c-Vector3.UP*.04,d-Vector3.UP*.04,-n,lin(FOB_BLUE.lerp(Color(.6,.62,.62),.5)),[Vector2(slope,0),Vector2(slope,span),Vector2(0,span),Vector2(0,0)])
		batch.quad("furniture",a-Vector3.UP*.18,b-Vector3.UP*.18,b+Vector3.UP*.03,a+Vector3.UP*.03,f*signum,lin(VALANCE))
	batch.beam("furniture",start+Vector3.UP*(ridge+.03),end+Vector3.UP*(ridge+.03),.18,lin(Color(.18,.34,.56)),.06)

## A yellow "use the foot over bridge" board on the stair's stringer near its foot, facing
## out across the stair, both scripts. Label3D like the number boards (no text measuring).
static func fob_board(batch,root: Node3D,base: Vector3,f: Vector3,r: Vector3,deck: float,steps: int,half: float=1.06,station: Dictionary={}) -> void:
	var t:=.78
	var rise_t: float=lerpf(deck,1.26,t)
	for signum in [-1.0,1.0]:
		var at: Vector3=base+f*(1.6+steps*.29*t)+r*signum*(half+.07)+Vector3.UP*(rise_t+1.55)
		var b:=Basis(f,Vector3.UP,r*signum)
		batch.box(UNSHADOWED,at,Vector3(1.6,.50,.03),lin(Color(.93,.76,.12)),b)
		var label:=Label3D.new()
		Words.put(label,&"font",_font())
		Words.put(label,&"text",("மேம்பாலத்தைப்\nபயன்படுத்தவும்" if _tamil(station) else "മേൽപ്പാലം ഉപയോഗിക്കുക")+"\nUSE FOOT OVER BRIDGE")
		Words.put(label,&"font_size",40);Words.put(label,&"pixel_size",.0025);Words.put(label,&"line_spacing",-4)
		Words.put(label,&"modulate",Color(.05,.05,.05));Words.put(label,&"outline_size",0)
		label.position=at+r*signum*.03
		label.basis=b
		label.visibility_range_end=90;label.visibility_range_end_margin=10
		Words.put(label,&"shaded",false)
		root.add_child(label)

## The boards' second language: Tamil in Tamil Nadu, Malayalam elsewhere.
static func _tamil(station: Dictionary) -> bool:
	return preload("res://game/station_board_names.gd").tamil(station)

# --- the platform side of the station building ------------------------------------

const ROOM_NAMES:=[
	["സ്റ്റേഷൻ മാസ്റ്റർ","STATION MASTER"],
	["വിശ്രമമുറി","WAITING ROOM"],
	["ബുക്കിംഗ് ഓഫീസ്","BOOKING OFFICE"],
	["പാർസൽ ഓഫീസ്","PARCEL OFFICE"],
	["വിശ്രമമുറി (സ്ത്രീകൾ)","LADIES WAITING ROOM"],
]

## Under the veranda of the generated Kerala station buildings (kerala_station_building.gd
## halt and roadside types: rooms behind a 2.4 m veranda on the platform's rear edge): a
## painted name board over each platform door, the station master's bell and first-aid
## box by his door, a red letter box, timetable boards between the windows, ceiling fans
## and tube lights (emissive only). All of it on the wall or the veranda's roof, behind the
## platform's rear edge, off the walker's map.
static func building_wall(batch,root: Node3D,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	var Building:=preload("res://game/kerala_station_building.gd")
	var road: String=station.platform_tracks[0]
	var floor_y: float=world.graph.position(road,preload("res://sim/berth_clearance.gd").heart(world.graph.edges[road])).y+1.26
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(world,station):
		if not Building.replaces(plan.id):continue
		var kind: String=Building.style(station,plan.id)
		if kind!="halt" and kind!="roadside":continue
		var height:=3.5 if kind=="halt" else 4.2
		var xf:=Transform3D(plan.basis,plan.building-origin)
		var f: float=clampf(floor_y-plan.building.y,.45,2.2)
		var length: float=plan.footprint.x
		var zb: float=plan.footprint.y*.5-2.4
		var basis: Basis=plan.basis
		var out: Vector3=basis.z
		var at:=func(x: float,y: float,z: float)->Vector3:return xf*Vector3(x,y,z)
		var bays: Array=Building._bays(length,3.3)
		var doors:=[];var windows:=[]
		var i:=0
		for x: float in bays:
			if absf(x)<1.8:continue
			if i%2==0:doors.append(x)
			else:windows.append(x)
			i+=1
		# Name boards: the way in (middle) is the booking office; the doors either side from
		# the middle outwards: station master, waiting room, parcels, ladies' waiting room.
		doors.sort_custom(func(a,b):return absf(a)<absf(b))
		var names:=[ROOM_NAMES[2]]
		var xs:=[0.0]
		for k in mini(doors.size(),4):
			xs.append(doors[k]);names.append(ROOM_NAMES[[0,1,3,4][k]])
		# (Drawn with the wall's other things where they are: station_walls.gd.)
		var plates: bool=preload("res://game/station_life_kit.gd").on() and not preload("res://game/station_walls.gd").off
		for k in xs.size() if not plates else 0:
			var x: float=xs[k]
			var board: Vector3=at.call(x,f+2.95,zb+.05)
			batch.box(UNSHADOWED,board,Vector3(1.5,.42,.03),lin(Color(.93,.92,.86)),basis)
			batch.box(UNSHADOWED,board-out*.005,Vector3(1.56,.48,.02),lin(Color(.42,.11,.08)),basis)
			var label:=Label3D.new()
			Words.put(label,&"font",_font())
			# In Tamil Nadu the English alone: the game's data has no Tamil for these words, and
			# Malayalam is not read there.
			Words.put(label,&"text",names[k][1] if _tamil(station) else names[k][0]+"\n"+names[k][1])
			Words.put(label,&"font_size",32);Words.put(label,&"pixel_size",.0036);Words.put(label,&"line_spacing",-2)
			Words.put(label,&"modulate",Color(.42,.08,.05));Words.put(label,&"outline_size",0)
			label.position=board+out*.02;label.basis=basis
			label.visibility_range_end=70;label.visibility_range_end_margin=10
			Words.put(label,&"shaded",true)
			root.add_child(label)
		if xs.size()>1:
			var sm: float=xs[1]
			var side:=1.0 if sm>=0 else -1.0
			# The station master's bell: a brass bell on a bracket beside his door, with a rope.
			var bell: Vector3=at.call(sm+side*1.05,f+2.35,zb+.22)
			batch.box(UNSHADOWED,bell+Vector3.UP*.16-out*.1,Vector3(.04,.04,.24),lin(Color(.12,.12,.12)),basis)
			var brass:=lin(Color(.66,.50,.18))
			batch.box(UNSHADOWED,bell+Vector3.UP*.05,Vector3(.12,.10,.12),brass,basis)
			batch.box(UNSHADOWED,bell-Vector3.UP*.04,Vector3(.19,.09,.19),brass,basis)
			batch.box(UNSHADOWED,bell-Vector3.UP*.095,Vector3(.23,.03,.23),lin(Color(.58,.43,.14)),basis)
			batch.box(UNSHADOWED,bell-Vector3.UP*.45,Vector3(.015,.75,.015),lin(Color(.80,.74,.60)),basis)
			# First-aid box: white with a red cross, on the wall the other side of the door.
			var aid: Vector3=at.call(sm-side*1.05,f+1.55,zb+.07)
			batch.box(UNSHADOWED,aid,Vector3(.42,.36,.12),lin(Color(.92,.92,.90)),basis)
			batch.box(UNSHADOWED,aid+out*.062,Vector3(.24,.07,.005),lin(Color(.75,.08,.06)),basis)
			batch.box(UNSHADOWED,aid+out*.062,Vector3(.07,.24,.005),lin(Color(.75,.08,.06)),basis)
		# A red letter box on the wall by the way in.
		var post: Vector3=at.call(1.6,f+1.15,zb+.12)
		batch.box(UNSHADOWED,post,Vector3(.36,.50,.22),lin(Color(.70,.07,.05)),basis)
		batch.box(UNSHADOWED,post+Vector3.UP*.27,Vector3(.40,.05,.26),lin(Color(.55,.05,.04)),basis)
		batch.box(UNSHADOWED,post+Vector3.UP*.12+out*.112,Vector3(.20,.03,.005),lin(Color(.08,.08,.08)),basis)
		# Timetable boards between the windows: printed sheets under a glazed timber frame.
		for x: float in windows.slice(0,3) if not plates else []:
			var tt: Vector3=at.call(x+(1.0 if x>0 else -1.0)*1.0,f+1.75,zb+.04)
			batch.box(UNSHADOWED,tt,Vector3(.72,1.0,.04),lin(Color(.32,.20,.11)),basis)
			batch.box(UNSHADOWED,tt+out*.022,Vector3(.62,.88,.005),lin(Color(.90,.89,.84)),basis)
			for row in 9:
				batch.box(UNSHADOWED,tt+out*.026+Vector3.UP*(.36-row*.085),Vector3(.54,.012,.002),lin(Color(.25,.25,.28)),basis)
			batch.box(UNSHADOWED,tt+out*.026+Vector3.UP*.40,Vector3(.54,.05,.002),lin(Color(.10,.22,.45)),basis)
		# Ceiling fans and tube lights under the veranda roof.
		var zm: float=zb+1.1
		var y_roof: float=lerpf(f+height-.35,f+3.05,1.1/2.4)
		for x: float in Building._bays(length-.6,3.3):
			var c: Vector3=at.call(x,y_roof-.45,zm)
			batch.box(UNSHADOWED,c+Vector3.UP*.22,Vector3(.03,.4,.03),lin(Color(.85,.85,.82)),basis)
			batch.box(UNSHADOWED,c,Vector3(.16,.08,.16),lin(Color(.86,.85,.80)),basis)
			for k in 3:
				var a:=TAU*k/3.0+x
				var dir: Vector3=basis.x*cos(a)+basis.z*sin(a)
				batch.box(UNSHADOWED,c+dir*.38,Vector3(.10,.012,.62),lin(Color(.82,.80,.74)),Basis.looking_at(dir))
		# Tube lights on the wall between the openings, above them.
		for k in bays.size()-1:
			var tube: Vector3=at.call((float(bays[k])+float(bays[k+1]))*.5,f+height-.55,zb+.07)
			batch.box(UNSHADOWED,tube,Vector3(1.22,.07,.08),lin(Color(.80,.80,.78)),basis)
			batch.box(UNSHADOWED,tube+out*.045-Vector3.UP*.01,Vector3(1.18,.035,.01),Color(.98,.97,.92,0.0),basis)

## The chunk's shared lettering font (Nirmala UI: Malayalam), made under its own lock.
static func _font() -> Font:
	return load("res://game/geographic_railway_chunk.gd").label_font()

# --- platform ends -------------------------------------------------------------------

## At each end of a drawn face: a "passengers must not cross the line" board on a post at
## the rear of the platform's last metre (above head height, cantilevered over the floor,
## facing back along the platform),
## and a trolley path across the face's own track at the ramp's foot: precast concrete
## slabs between and beside the rails at rail level, flangeways open. No path where another
## track comes within 4 m, near a signal on the road (the starter stays clear), or past
## the road's end.
static func platform_end(batch,root: Node3D,world: RailWorld,station: Dictionary,face: Dictionary,origin: Vector3) -> void:
	var graph: TrackGraph=world.graph
	var road: String=face.edge
	var side: float=face.platform_side
	var width: float=face.platform_width
	var length: float=graph.edges[road].length
	var span:=preload("res://sim/berth_clearance.gd").platform_span(world,road)
	var room=preload("res://game/track_room.gd").new(graph,[road],2,graph.position(road,(span.x+span.y)*.5),(span.y-span.x)*.5+60.0)
	var signals_here:=[]
	for sig: Dictionary in world.signals.values():
		if sig.edge==road:signals_here.append(float(sig.s))
	var first: bool=not face.get("island",false) or face.get("primary",true)
	for end in [0,1]:
		var dir:=-1.0 if end==0 else 1.0
		if preload("res://game/station_walk_crossing.gd").at_end(world,station,road,dir):continue # people do cross here
		var s_end: float=span.x if end==0 else span.y
		var f:=graph.tangent(road,s_end,1)
		var r:=f.cross(Vector3.UP)*side
		var p:=graph.position_relative(road,s_end,origin)
		if first and room.nearest(graph.position(road,s_end)+r*(2.02+width),road)>2.4:
			# The board, its post in the rear .2 m (not walkable), facing out past the end.
			var post: Vector3=p+r*(2.02+width-.10)-f*dir*.6
			var b:=Basis.looking_at(-f*dir)
			batch.box(UNSHADOWED,post+Vector3.UP*(1.26+1.35),Vector3(.07,2.7,.07),lin(Color(.86,.86,.84)),b)
			var board: Vector3=post-r*.55+Vector3.UP*(1.26+2.45)
			# Facing back into the platform, at the people about to walk off its end.
			batch.box(UNSHADOWED,board,Vector3(1.25,.62,.03),lin(Color(.93,.92,.88)),Basis(r,Vector3.UP,-f*dir))
			batch.box(UNSHADOWED,board+f*dir*.01,Vector3(1.31,.68,.02),lin(Color(.62,.08,.06)),Basis(r,Vector3.UP,-f*dir))
			batch.beam(UNSHADOWED,post+Vector3.UP*(1.26+2.45),board+r*.62,.05,lin(Color(.86,.86,.84)))
			var label:=Label3D.new()
			Words.put(label,&"font",_font())
			Words.put(label,&"text",("பயணிகள் தண்டவாளத்தை\nகடக்கக் கூடாது" if _tamil(station) else "യാത്രക്കാർ പാളം\nമുറിച്ചുകടക്കരുത്")+"\nPASSENGERS MUST NOT\nCROSS THE LINES")
			Words.put(label,&"font_size",28);Words.put(label,&"pixel_size",.0028 if _tamil(station) else .0036);Words.put(label,&"line_spacing",-3)
			Words.put(label,&"modulate",Color(.55,.05,.03));Words.put(label,&"outline_size",0)
			label.position=board-f*dir*.03;label.basis=Basis(r,Vector3.UP,-f*dir)
			label.visibility_range_end=80;label.visibility_range_end_margin=10
			Words.put(label,&"shaded",true)
			root.add_child(label)
		# The trolley path, 1.5 m past the ramp's foot.
		var s_path: float=s_end+dir*(_ramp_length()+1.8)
		if s_path<3.0 or s_path>length-3.0:continue
		if signals_here.any(func(x):return absf(x-s_path)<15.0):continue
		var at:=graph.position(road,s_path)
		if room.nearest(at,road)<4.2:continue
		var fp:=graph.tangent(road,s_path,1)
		var rp:=fp.cross(Vector3.UP)
		var c:=graph.position_relative(road,s_path,origin)
		var basis:=Basis(rp,Vector3.UP,fp)
		var top:=.5-.012
		for piece: Vector2 in [Vector2(-2.0,-.905),Vector2(-.77,.77),Vector2(.905,2.0)]:
			var mid:=(piece.x+piece.y)*.5;var w:=piece.y-piece.x
			batch.box("concrete",c+rp*mid+Vector3.UP*(top-.09),Vector3(w,.18,2.4),Color.WHITE,basis)
			for k in [-1.0,0.0,1.0]:
				batch.box(UNSHADOWED,c+rp*mid+fp*k*.8+Vector3.UP*(top+.002),Vector3(w-.04,.004,.04),lin(Color(.22,.21,.19)),basis)

static func _ramp_length() -> float:
	return 10.0 # station_platform_civil.RAMP_LENGTH

## Painted stop markers on the platform's face for the drivers: a yellow panel with the
## coach count where the head of a 12, 16, 20 or 24-coach LHB train stops each way (the
## sim stops a train centred between its berth limits: sim/berth_clearance.gd marker()).
static func stop_markers(batch,root: Node3D,world: RailWorld,face: Dictionary,origin: Vector3) -> void:
	var graph: TrackGraph=world.graph
	var road: String=face.edge
	var side: float=face.platform_side
	var Berths:=preload("res://sim/berth_clearance.gd")
	var bounds: Vector2=Berths.limits(world,road,true)
	var span:=Berths.platform_span(world,road)
	var centre:=(bounds.x+bounds.y)*.5
	for coaches: int in [12,16,20,24]:
		var half: float=(20.562+24.0*coaches)*.5
		if half*2.0>bounds.y-bounds.x+.01:continue
		for dir in [-1.0,1.0]:
			var s: float=centre+dir*half
			if s<span.x+2.0 or s>span.y-2.0:continue
			var f:=graph.tangent(road,s,1)
			var r:=f.cross(Vector3.UP)*side
			var at: Vector3=graph.position_relative(road,s,origin)+r*(2.02+.15-.006)+Vector3.UP*.86
			var b:=Basis(f*side,Vector3.UP,-r)
			batch.box(UNSHADOWED,at,Vector3(.46,.38,.004),lin(Color(.92,.74,.10)),b)
			var label:=Label3D.new()
			Words.put(label,&"text",str(coaches))
			Words.put(label,&"font_size",64);Words.put(label,&"pixel_size",.0045)
			Words.put(label,&"modulate",Color(.04,.04,.04));Words.put(label,&"outline_size",0)
			label.position=at-r*.004;label.basis=b
			label.visibility_range_end=110;label.visibility_range_end_margin=10
			Words.put(label,&"shaded",true)
			root.add_child(label)

## A ceiling fan hanging .75 m from `top` (a tie beam's underside): down-rod, motor, three
## blades, in the cream of the railway's fans. Unshadowed.
static func ceiling_fan(batch,top: Vector3,phase: float) -> void:
	var c:=top-Vector3.UP*.75
	batch.box(UNSHADOWED,c+Vector3.UP*.37,Vector3(.03,.72,.03),lin(Color(.85,.84,.80)),Basis.IDENTITY)
	batch.box(UNSHADOWED,c,Vector3(.18,.09,.18),lin(Color(.86,.85,.80)),Basis.IDENTITY)
	# (The blades turn: game/platform_life.gd draws them. Without it they stand still.)
	if LIVE:return
	for k in 3:
		var a:=TAU*k/3.0+phase
		var dir:=Vector3(cos(a),0,sin(a))
		batch.box(UNSHADOWED,c+dir*.42,Vector3(.11,.012,.66),lin(Color(.82,.80,.74)),Basis.looking_at(dir))
