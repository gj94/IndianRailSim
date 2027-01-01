extends RefCounted
## The drawn houses and shops (docs/houses.md): each family stays on its footprint, looks the
## same at every visit, keeps a storey at 3 m, and costs what it may.
const Styles:=preload("res://game/house_styles.gd")
const Shops:=preload("res://game/shop_styles.gd")
const Pen:=preload("res://game/house_mesh.gd")
const Batch:=preload("res://game/geographic_mesh.gd")
const Words:=preload("res://game/tamil_sign_words.gd")
const SIZES:={0:[10,8],1:[10,9.5],2:[12,10.5],3:[12.5,11],4:[5.5,5],5:[9,9.5],6:[9,8],7:[5.6,12],8:[14,11],9:[26,18],10:[16,14]}

class Stand:
	extends RefCounted
	var origin:=Vector3(512,0,1024)
	var batch=Batch.new()

static func _draw(kind: int,k: int,rail: float,storeys: int=0) -> Batch:
	var batch:=Batch.new()
	var levels:=storeys if storeys>0 else (9 if kind==Styles.TOWER else (3 if kind in [Styles.LODGE,Styles.OFFICE] else 1+k%2))
	Styles.draw(batch,Vector2(100,100),Vector2(.8,.6),Vector2(-.6,.8),{w=float(SIZES[kind][0]),d=float(SIZES[kind][1]),storeys=levels,low=9.6,high=10.0,
		at=Vector2(1000+k*37.25,2000+k*13.5),rail=rail,town=.5,tamil=kind in [5,6,7],blank=0},kind)
	return batch

func test_the_same_house_at_every_visit():
	for kind in Styles.NAMES.size():
		for k in 3:
			var a:=_draw(kind,k,40.0);var b:=_draw(kind,k,40.0)
			for part in a.bulk:
				if a.bulk[part].v!=b.bulk[part].v or a.bulk[part].c!=b.bulk[part].c:return "%s %d differs" % [Styles.NAMES[kind],k]
	return true

func test_arrays_agree_and_are_finite():
	for kind in Styles.NAMES.size():
		for k in 6:
			var batch:=_draw(kind,k,40.0)
			for name in batch.bulk:
				var part: Pen.Part=batch.bulk[name]
				var n:=part.v.size()
				if n%4!=0 or part.n.size()!=n or part.c.size()!=n or part.u.size()!=n or part.t.size()!=n*4:return "%s: %d corners, %d %d %d %d" % [Styles.NAMES[kind],n,part.n.size(),part.c.size(),part.u.size(),part.t.size()]
				for p in part.v:
					if not p.is_finite():return "%s has a corner at %s" % [Styles.NAMES[kind],p]
				for q in part.n:
					if absf(q.length()-1.0)>.01:return "%s has a normal of %s" % [Styles.NAMES[kind],q]
	return true

func test_faces_turn_the_way_their_normals_say():
	for kind in Styles.NAMES.size():
		var batch:=_draw(kind,1,40.0)
		for name in batch.bulk:
			var part: Pen.Part=batch.bulk[name]
			for i in range(0,part.v.size(),4):
				var turn:=(part.v[i+1]-part.v[i]).cross(part.v[i+2]-part.v[i])
				if turn.length()>1e-5 and turn.dot(part.n[i])>0.0:return "%s: a face looks inwards at %s" % [Styles.NAMES[kind],part.v[i]]
	return true

func test_houses_stay_on_their_plots():
	# Walls inside the outline; eaves, steps and a kolam may pass it a little, as they do.
	for kind in Styles.NAMES.size():
		for k in 8:
			var batch:=_draw(kind,k,40.0)
			for name in batch.bulk:
				var part: Pen.Part=batch.bulk[name]
				for i in part.v.size():
					var q:=part.v[i]-Vector3(100,0,100)
					var x:=absf(q.x*.8+q.z*.6);var z:=absf(-q.x*.6+q.z*.8)
					var wall: bool=roundi(part.c[i].a*15.0) in [5,13]
					var over:=.17 if wall else (3.0 if q.y<10.6 else 1.3)
					if x>SIZES[kind][0]*.5+over or z>SIZES[kind][1]*.5+over:return "%s %d reaches %.1f, %.1f from its middle (category %d)" % [Styles.NAMES[kind],k,x,z,roundi(part.c[i].a*15.0)]
	return true

func test_far_houses_are_simple_and_near_ones_affordable():
	for kind in Styles.NAMES.size():
		var near:=0;var far:=0
		for k in 10:
			for part in _draw(kind,k,40.0).bulk.values():near+=part.v.size()/2
			for part in _draw(kind,k,220.0).bulk.values():far+=part.v.size()/2
		if near/10>(2400 if kind>=Styles.LODGE else 1100):return "%s: %d triangles near the line" % [Styles.NAMES[kind],near/10]
		if kind<Styles.LODGE and far/10>230:return "%s: %d triangles far off" % [Styles.NAMES[kind],far/10]
	return true

func test_a_storey_is_three_metres():
	for kind in [Styles.SLAB,Styles.PLAIN,Styles.LODGE,Styles.TOWER]:
		var top:=[0.0,0.0]
		for i in 2:
			for part in _draw(kind,4,220.0,6+i*4).bulk.values():
				for p in part.v:top[i]=maxf(top[i],p.y)
		if absf(top[1]-top[0]-12.0)>.05:return "%s: four storeys are %.2f m" % [Styles.NAMES[kind],top[1]-top[0]]
	return true

func test_all_families_are_used_and_a_street_varies():
	var kerala:={};var tamil:={}
	for i in 900:
		var at:=Vector2(i*41.0,i*17.0)
		var s:={w=6.0+fposmod(i*.37,8.0),d=5.5+fposmod(i*.61,7.0),storeys=1+int(i%5==0),at=at,town=fposmod(i*.13,1.0)}
		var one:=Styles.family(s);kerala[one]=int(kerala.get(one,0))+1
		s.tamil=true;s.village=i%2==0
		var two:=Styles.family(s);tamil[two]=int(tamil.get(two,0))+1
	for kind in [Styles.TILED,Styles.SLAB,Styles.SLOPED,Styles.BOX,Styles.SMALL]:
		if int(kerala.get(kind,0))<30:return "%s is %d of 900 in Kerala" % [Styles.NAMES[kind],kerala.get(kind,0)]
	for kind in [Styles.PLAIN,Styles.VILLAGE,Styles.ROW]:
		if int(tamil.get(kind,0))<45:return "%s is %d of 900 in Tamil Nadu" % [Styles.NAMES[kind],tamil.get(kind,0)]
		if kerala.has(kind):return "a Tamil house in Kerala"
	return true

func test_party_walls_have_no_windows():
	var glass:=[0,0]
	for i in 2:
		var batch:=Batch.new()
		Styles.draw(batch,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,{w=5.6,d=12.0,storeys=2,low=0.0,high=0.0,at=Vector2(9,9),rail=40.0,town=.5,tamil=true,blank=0 if i==0 else 10},Styles.ROW)
		var part: Pen.Part=batch.bulk.architecture
		for k in part.v.size():
			if roundi(part.c[k].a*15.0)==12 and absf(part.n[k].x)>.9:glass[i]+=1
	return true if (glass[0]>0 and glass[1]==0) else "side windows: %s" % [glass]

func test_shops_open_to_the_street_with_a_name_each():
	var forms:={}
	for k in 60:
		var c:=Stand.new()
		var form:=Shops.draw(c,{centre=Vector2(40,40),along=Vector2.RIGHT,out=Vector2.DOWN,width=9.0,depth=8.0,low=0.0,high=0.0,storeys=1+k%3,seed=.4,tamil=k%2==0,units=2,at=Vector2(k*31.0,k*7.0),rail=40.0,town=.6})
		forms[form]=true
		var fronts:=0
		var part: Pen.Part=c.batch.bulk.architecture
		for i in range(0,part.v.size(),4):
			if roundi(part.c[i].a*15.0)==14:
				fronts+=1
				if part.n[i].z>-.9:return "a shop opens away from its street"
				if int(part.c[i].g*16.0)>Words.VEGETABLES:return "no such trade"
		if fronts>2:return "%d fronts for two shops" % fronts
		if not c.has_meta("tn_signs"):return "no name board"
	return true if forms.size()==3 else "forms used: %s" % [forms.keys()]

func test_kerala_names_are_malayalam_or_english_and_each_has_its_cell():
	var texts:=Words.all_texts()
	for k in Words.KERALA.size():
		if texts[Words.KERALA_FROM+k]!=Words.KERALA[k][0]:return "word %d is not in its cell" % k
		var latin:=0;var malayalam:=0
		for i in str(Words.KERALA[k][0]).length():
			var ch:=str(Words.KERALA[k][0]).unicode_at(i)
			if ch>=0x0D00 and ch<=0x0D7F:malayalam+=1
			elif ch>=65 and ch<=90:latin+=1
			elif ch>=0x0B80 and ch<=0x0BFF:return "Tamil in %s" % Words.KERALA[k][0]
		if latin+malayalam==0:return "an empty board"
	for i in 200:
		var one:=Words.shop(i/200.0,false)
		if one.x<Words.KERALA_FROM or one.x>=texts.size():return "cell %d" % one.x
		if Words.shop(i/200.0,true).x>=Words.SHOPS:return "a Tamil shop took another word"
	return true

func test_a_distant_house_wears_the_colours_of_the_near_one():
	var thatched:=0;var cement:=0
	for i in 1200:
		var s:={w=4.6+fposmod(i*.37,8.0),d=5.5+fposmod(i*.61,7.0),storeys=1+int(i%5==0),low=0.0,high=0.0,at=Vector2(i*41.0,i*17.0),rail=220.0,town=fposmod(i*.13,1.0),tamil=i%3==0,village=i%6==0,blank=0}
		var it:=Styles.look(s)
		var near:=Batch.new();var kind:=Styles.draw(near,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,s.duplicate())
		if kind!=it.kind:return "%d: %s drawn, %s said" % [i,Styles.NAMES[kind],Styles.NAMES[it.kind]]
		thatched+=int(it.roof==Styles.THATCH);cement+=int(it.wall==Styles.CEMENT)
		var wall:=false;var roof: bool=not it.roofed
		for c: Color in near.bulk.architecture.c:
			if absf(c.r-it.wall.r)+absf(c.g-it.wall.g)+absf(c.b-it.wall.b)<.01:wall=true
			if c.is_equal_approx(it.roof):roof=true
		if not wall:return "%s %d: another wall colour" % [Styles.NAMES[kind],i]
		if not roof:return "%s %d: another roof colour" % [Styles.NAMES[kind],i]
		var far:=Batch.new();Styles.distant(far,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,s.duplicate())
		var tris: int=far.bulk.architecture.v.size()/2
		if tris>28:return "%s far off has %d triangles" % [Styles.NAMES[kind],tris]
	return true if (thatched>0 and cement>0) else "no thatched roof (%d) or bare cement wall (%d) among them" % [thatched,cement]

## Made-up heights through the rules a real footprint goes through.
func test_a_measured_height_decides_floors_and_kind():
	var Houses:=preload("res://game/open_trackside_houses.gd")
	var Open:=preload("res://game/open_trackside.gd")
	var rows:=[ # kind, w, d, height, use, town: storeys (from, to), kinds, families
		[Open.HOUSE,11.0,9.0,4.2,0,.2,1,1,[Open.HOUSE],[]],
		[Open.HOUSE,11.0,9.0,7.0,0,.2,2,2,[Open.HOUSE],[]],
		[Open.HOUSE,6.0,6.0,14.0,0,.2,2,2,[Open.HOUSE],[]],               # a tree over the roof
		[Open.HOUSE,18.0,14.0,31.0,5,.6,10,10,[Open.BLOCK],[Styles.TOWER]],
		[Open.BLOCK,26.0,18.0,25.5,5,.8,8,8,[Open.BLOCK],[Styles.TOWER]],
		[Open.BLOCK,26.0,18.0,61.0,0,.8,20,20,[Open.BLOCK],[Styles.TOWER,Styles.OFFICE]],
		[Open.BLOCK,26.0,18.0,38.0,6,.8,12,12,[Open.BLOCK],[Styles.OFFICE]],
		[Open.BLOCK,60.0,24.0,10.0,4,.3,3,3,[Open.HALL],[]],
		[Open.BLOCK,60.0,24.0,6.0,0,.3,2,2,[Open.HALL],[]],
		[Open.HALL,40.0,20.0,9.0,0,.1,3,3,[Open.HALL],[]],
		[Open.ANNEXE,9.0,8.0,24.0,0,.8,3,3,[Open.BLOCK],[Styles.LODGE]],
		[Open.ANNEXE,14.0,11.0,24.0,5,.8,8,8,[Open.BLOCK],[Styles.TOWER]],
		[Open.ANNEXE,4.0,3.0,3.0,0,.3,1,1,[Open.ANNEXE],[]]]
	for r in rows:
		for i in 40:
			var got: Dictionary=Houses.what({kind=r[0],w=r[1],d=r[2],height=r[3],use=r[4],storeys=1},Vector2(i*37.0,i*11.0),r[5],Open.BLOCK)
			if got.storeys<r[6] or got.storeys>r[7]:return "%s: %d storeys" % [r,got.storeys]
			if not got.kind in r[8]:return "%s: kind %d" % [r,got.kind]
			if not r[9].is_empty() and not got.family in r[9]:return "%s: family %s" % [r,Styles.NAMES[got.family]]
	# A low wide block of 8 to 12 m is mostly a hall in the country, seldom in a town's middle.
	var halls:=[0,0]
	for i in 400:
		for t in 2:halls[t]+=int(Houses.what({kind=Open.BLOCK,w=40.0,d=20.0,height=10.0,use=0,storeys=3},Vector2(i*37.0,i*11.0),[.2,.9][t],-1).kind==Open.HALL)
	return true if (halls[0]>300 and halls[1]<60) else "halls %s of 400" % [halls]

func test_high_blocks_are_as_high_as_measured_and_stay_cheap():
	for kind in [Styles.TOWER,Styles.OFFICE]:
		for levels in [5,8,12,16,20]:
			for rail in [40.0,180.0]:
				for i in 6:
					var batch:=Batch.new()
					Styles.draw(batch,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,{w=26.0,d=17.0,storeys=levels,low=0.0,high=0.0,at=Vector2(i*53.0,i*29.0),rail=rail,town=.9,road=3,tamil=false,blank=0},kind)
					var high:=0.0;var tris:=0
					for part in batch.bulk:
						tris+=batch.bulk[part].v.size()/2
						for v: Vector3 in batch.bulk[part].v:high=maxf(high,v.y)
					if high<levels*3.0+.8 or high>levels*3.0+9.0:return "%s of %d floors is %.1f m high" % [Styles.NAMES[kind],levels,high]
					if tris>(3600 if rail<100.0 else 2600):return "%s of %d floors at %.0f m: %d triangles" % [Styles.NAMES[kind],levels,rail,tris]
	return true

func test_a_hall_takes_its_measured_height():
	for tall in [6.0,9.0,12.0]:
		for i in 8:
			var batch:=Batch.new()
			Styles.hall(batch,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,{w=50.0,d=20.0,storeys=1,low=0.0,high=0.0,at=Vector2(i*53.0,i*29.0),rail=60.0,town=.3,tall=tall})
			var high:=0.0
			for part in batch.bulk:
				for v: Vector3 in batch.bulk[part].v:high=maxf(high,v.y)
			if absf(high-tall)>2.4:return "%.0f m measured, %.1f m drawn" % [tall,high]
	return true
