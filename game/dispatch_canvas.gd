extends Control
## Interactive schematic; simulation coordinates stay independent of screen transforms.
signal signal_selected(id: String)
signal destination_selected(id: String)
signal train_selected(id: String)
signal station_selected(index: int)
signal view_changed
const Footprint := preload("res://sim/train_footprint.gd")
const PAPER := Color("#0b141e")
const YOUR := Color("a5d2ff")
const RAIL := Color("#577084")
const MINT := Color("#4be3bc")
const AMBER := Color("#ffbe69")
const RED := Color("#ff746e")
const TEXT := Color("#deebf3")
## The stations named at the scale of the whole railway, on the map, the diagram and the
## weather screens (a code whose line is not built is simply not there).
const KEY_STATIONS := ["CLT", "SRR", "TCR", "ERS", "ALLP", "QLN", "TVC", "NCJ", "KTYM", "PGT", "CBE", "NIL", "GUV",
	"TEN", "VPT", "MDU", "DG", "POY", "PLNI"]

var world: RailWorld
var selected := ""
var destination := ""
var inspected_train := ""
var player_train := ""
var focus_index := -1
var center_s := 0.0
var span := 8000.0
var vertical_pan := 0.0
var full_start := 0.0
var full_end := 1.0
var follow_train := false
var _dragging := false
var _moved := false
var _press := Vector2.ZERO
var _hits: Array = []
var _focus_key := ""
var _timer := 0.0
var _edges := {}
var _mini := Rect2()
var last_footprints := {}
var show_blocks := true
var last_labels: Array = []
var hidden_labels := 0

## A platform road is `<station>_P<number>`. The open line to a station whose code starts with P has "_P" in
## its name too (AAM_PKQ_M0) and is none.
static func platform_road(id: String) -> bool:
	var at := id.rfind("_P")
	return at > 0 and id.substr(at + 2).is_valid_int()

func _ready() -> void:
	focus_mode=Control.FOCUS_ALL
	mouse_filter=Control.MOUSE_FILTER_STOP
	clip_contents=true
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	custom_minimum_size=Vector2(300,280)
	_index()
	if world.trains.has(inspected_train): focus_train(inspected_train)
	else: focus_station(0)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _index() -> void:
	if world==null:return
	full_start=INF;full_end=-INF
	_frames=world.scenery.get("frames",[])
	_coast_end=0.0
	if not _frames.is_empty():
		for e: Dictionary in world.graph.edges.values():
			var far: float=maxf(e.get("chainage_start",0.0),e.get("chainage_end",0.0))
			if far<float(_frames[0].base)-20000.0:_coast_end=maxf(_coast_end,far)
	for id in world.graph.edges:
		var e: Dictionary=world.graph.edges[id]
		var a: Vector3=world.graph.position(id,0)
		var b: Vector3=world.graph.position(id,e.length)
		var start: float=_d(e.get("chainage_start",a.x))
		var end: float=_d(e.get("chainage_end",b.x))
		var lateral: float=e.get("lateral",(a.z+b.z)*.5)
		var la: float=world.graph.nodes[e.a].get("lateral",a.z)
		var lb: float=world.graph.nodes[e.b].get("lateral",b.z)
		var raw_a: float=e.get("chainage_start",a.x);var raw_b: float=e.get("chainage_end",b.x)
		if not _frames.is_empty() and LineFrames.slot(raw_a)!=LineFrames.slot(raw_b):
			# Ends on two lines' axes (Ernakulam's yard line to D cabin, ERS_DEPOT_LY_LEAD0,
			# runs from the coast onto the Kottayam line's): drawn from one strip to the
			# other it was a line 289 km long across the diagram, and a rake on it stood
			# nowhere near Ernakulam. Measured on the lower slot's strip from its node there,
			# its length along it, at the node's offset.
			var on_start: bool=LineFrames.slot(raw_a)<LineFrames.slot(raw_b)
			var kept: float=start if on_start else end
			var away: float=kept+_sense(id,e.a if on_start else e.b)*e.length
			if on_start:end=away
			else:start=away
			lateral=la if on_start else lb
			if on_start:lb=la
			else:la=lb
		_edges[id]={start=start,end=end,lateral=lateral,la=la,lb=lb}
		full_start=minf(full_start,minf(start,end));full_end=maxf(full_end,maxf(start,end))

const LineFrames:=preload("res://sim/line_frames.gd")

## Which way along its node's line an edge leaves that node (+1 towards greater
## chainage): by the edges of the same line that meet there.
func _sense(edge: String,node: String) -> float:
	var g: TrackGraph=world.graph
	var leaving: Vector3=_from_node(edge,node)
	var at: float=float(g.nodes[node].get("chainage",g.nodes[node].pos.x))
	for other: String in g.nodes[node].edges:
		if other==edge:continue
		var o: Dictionary=g.edges[other]
		var far: float=float(o.get("chainage_end" if o.a==node else "chainage_start",at))
		if LineFrames.slot(far)!=LineFrames.slot(at) or absf(far-at)<1.0:continue
		var along: Vector3=_from_node(other,node)*signf(far-at)
		return 1.0 if leaving.dot(along)>=0.0 else -1.0
	return 1.0

func _from_node(edge: String,node: String) -> Vector3:
	var e: Dictionary=world.graph.edges[edge]
	var near: Vector3=world.graph.position(edge,0.0 if e.a==node else e.length)
	var on: Vector3=world.graph.position(edge,minf(30.0,e.length) if e.a==node else maxf(0.0,e.length-30.0))
	return Vector3(on.x-near.x,0.0,on.z-near.z).normalized()

## Second line: drawn as its own strip after the coast line (line_frames.strip).
var _frames: Array=[]
var _coast_end:=0.0
func _d(x: float) -> float:
	return preload("res://sim/line_frames.gd").strip(_frames,_coast_end,x)

func _strip_start() -> float:
	return _coast_end+preload("res://sim/line_frames.gd").STRIP_GAP

## The strip a schematic position lies on: {start, km_offset}, or {} on the coast.
## Each line's strip runs on from where its own starts (the last strip runs on).
func _strip_at(x: float) -> Dictionary:
	if _frames.is_empty():return {}
	const Frames:=preload("res://sim/line_frames.gd")
	var found:={}
	for f: Dictionary in _frames:
		if f.has("split"):continue # line B is drawn on its host line's strip
		var k:=Frames.slot(float(f.base))
		var start:=Frames.strip_start(_frames,_coast_end,k)
		if x<start-1.0:break
		var offset:=0.0
		for line: Dictionary in world.scenery.get("lines",[]):
			if Frames.slot(float(line.base))==k:offset=float(line.get("km_offset",0.0))
		found={start=start,km_offset=offset}
	return found

## Captions at the two ends of a line's strip.
func _strip_ends(line: Dictionary) -> Array:
	if not line.has("slot"):return ["From Ernakulam Jn (north end)","To Kayamkulam Jn"]
	var ends:=["Line start","Line end"]
	for j: Dictionary in line.get("junctions",[]):
		var st:=preload("res://sim/line_frames.gd").by_code(world,str(j.station))
		var name: String=str(st.get("name",j.station)).replace(" Junction"," Jn")
		if str(j.end)=="start":ends[0]="From %s (%s end)" % [name,"north" if str(j.throat)=="L" else "south"]
		else:ends[1]="To "+name
	return ends

func _s(edge: String,position_m: float) -> float:
	return lerpf(_edges[edge].start,_edges[edge].end,position_m/world.graph.edges[edge].length)

func _lateral_scale() -> float:
	return clampf(6.8*pow(6000.0/span,.13),1.5,10)

func _p(s: float,lateral: float=0) -> Vector2:
	# At corridor scale, metres between station roads are not legible. Use a
	# chainage overview; zooming into a station restores its full track layout.
	if span>18000:lateral=0
	return Vector2(size.x*.5+(s-center_s)*size.x/span,size.y*.48+lateral*_lateral_scale()+(0.0 if span>18000 else vertical_pan))

func _edge_p(edge: String,f: float) -> Vector2:
	var e: Dictionary=_edges[edge]
	var lateral: float=e.lateral
	if f<.2:lateral=lerpf(e.la,e.lateral,f/.2)
	elif f>.8:lateral=lerpf(e.lateral,e.lb,(f-.8)/.2)
	return _p(lerpf(e.start,e.end,f),lateral)

func _visible_edge(id: String) -> bool:
	var e: Dictionary=_edges[id]
	return maxf(e.start,e.end)>=center_s-span*.57 and minf(e.start,e.end)<=center_s+span*.57

func zoom_at(factor: float,anchor: Vector2=Vector2(-1,-1)) -> void:
	if anchor.x<0:anchor=size*.5
	var before: float=center_s+(anchor.x-size.x*.5)*span/maxf(1,size.x)
	span=clampf(span/factor,250,maxf(300,full_end-full_start)*1.08)
	center_s=before-(anchor.x-size.x*.5)*span/maxf(1,size.x)
	_clamp_view()
	follow_train=false
	queue_redraw();view_changed.emit()

func pan_pixels(offset: Vector2) -> void:
	center_s-=offset.x*span/maxf(1,size.x)
	vertical_pan+=offset.y
	var lo:=0.0;var hi:=0.0
	for id in _edges:
		if _visible_edge(id):lo=minf(lo,_edges[id].lateral);hi=maxf(hi,_edges[id].lateral)
	vertical_pan=clampf(vertical_pan,-size.y*.25-hi*_lateral_scale(),size.y*.25-lo*_lateral_scale())
	follow_train=false
	_clamp_view();queue_redraw();view_changed.emit()

func _clamp_view() -> void:
	center_s=clampf(center_s,full_start-span*.2,full_end+span*.2)

func focus_station(index: int) -> void:
	focus_index=index;vertical_pan=0;follow_train=false
	if index<0:
		center_s=(full_start+full_end)*.5;span=(full_end-full_start)*1.06
	elif index<world.stations.size():
		var st: Dictionary=world.stations[index]
		center_s=_d(st.get("s",st.origin.x));span=3000
	queue_redraw();view_changed.emit()

func focus_train(id: String) -> void:
	if not world.trains.has(id):return
	inspected_train=id
	var t: Train=world.trains[id]
	center_s=_s(t.path[0].edge,t.head_s)-t.path[0].dir*t.length*.25
	span=maxf(2200,t.length*4);vertical_pan=-_edges[t.path[0].edge].lateral*_lateral_scale()
	_focus_key="train:"+id
	queue_redraw();view_changed.emit()

func focus_signal(id: String) -> void:
	if not world.signals.has(id):return
	var sig: Dictionary=world.signals[id]
	center_s=_s(sig.edge,sig.s);span=minf(span,3000);vertical_pan=-_edges[sig.edge].lateral*_lateral_scale()
	_focus_key="signal:"+id
	queue_redraw();view_changed.emit()

func _text(at: Vector2,value: String,color: Color=TEXT,font_size: int=13) -> void:
	draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _caption_width(value: String) -> float:
	return ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+12

## Wider than this every track of a station lies on the one line, so the tracks are marked
## pixel column by pixel column and drawn as a few runs. Drawn one by one, the 5,000 tracks
## of the whole railway took 330 ms a redraw (140 ms for the 3,400 of the older lines).
const OVERVIEW := 60000.0
func _draw_overview(occupancy: Dictionary,reserved: Dictionary,preview: Dictionary) -> void:
	var columns:=ceili(size.x)+1
	var left: float=center_s-span*.5
	var scale_x: float=size.x/span
	var layers: Array=[PackedByteArray(),PackedByteArray(),PackedByteArray(),PackedByteArray()]   # preview, occupied, reserved, track
	for layer in 4:layers[layer].resize(columns)
	for id in _edges:
		var e: Dictionary=_edges[id]
		var a: int=floori((minf(e.start,e.end)-left)*scale_x);var b: int=floori((maxf(e.start,e.end)-left)*scale_x)
		if b<0 or a>=columns:continue
		a=maxi(a,0);b=mini(b,columns-1)
		var marks:=[3]
		if preview.has(id):marks.append(0)
		if show_blocks and occupancy.has(id):marks.append(1)
		if reserved.has(id):marks.append(2)
		for layer: int in marks:
			for x in range(a,b+1):layers[layer][x]=1
	var y: float=_p(center_s).y
	for style: Array in [[0,13.0,Color("#445568")],[1,8.0,Color("#683b3e")],[3,2.5,RAIL],[2,5.0,MINT.darkened(.22)]]:
		var marked: PackedByteArray=layers[style[0]]
		var from:=-1
		for x in columns+1:
			var on: bool=x<columns and marked[x]==1
			if on and from<0:from=x
			elif not on and from>=0:
				draw_line(Vector2(from,y),Vector2(x,y),style[2],style[1],true)
				from=-1

func _line_segment(id: String,from_s: float,to_s: float,width: float,color: Color) -> PackedVector2Array:
	var length: float=world.graph.edges[id].length
	var lo:=minf(from_s,to_s)/length;var hi:=maxf(from_s,to_s)/length
	var points:=PackedVector2Array([_edge_p(id,lo)])
	for f in [.2,.8]:
		if f>lo and f<hi:points.append(_edge_p(id,f))
	points.append(_edge_p(id,hi))
	if points[0].distance_to(points[-1])>.01:draw_polyline(points,color,width,true)
	return points

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),PAPER)
	if world==null or _edges.is_empty() or size.x<64 or size.y<160:return
	_hits.clear();last_footprints.clear()
	var tick: float=pow(10,floor(log(span/6)/log(10)))
	if span/tick>12:tick*=2
	for s in range(floori((center_s-span*.5)/tick),ceili((center_s+span*.5)/tick)+1):
		var p:=_p(s*tick)
		draw_line(Vector2(p.x,0),Vector2(p.x,size.y-56),Color("#152635"))
		var km: float=(s*tick-full_start)/1000
		# On the second line's strip, kilometres count from Ernakulam along it.
		var strip:=_strip_at(s*tick)
		if not strip.is_empty():km=(s*tick-float(strip.start)+float(strip.km_offset))/1000
		elif not _frames.is_empty() and s*tick>_coast_end+500.0:continue
		_text(Vector2(p.x+5,size.y-67),"%.1f km" % km,RAIL,11)
	for line: Dictionary in (world.scenery.get("lines",[]) if not _frames.is_empty() else []):
		# The strip's ends are junctions with other lines, drawn elsewhere.
		var at: float=preload("res://sim/line_frames.gd").strip_start(_frames,_coast_end,preload("res://sim/line_frames.gd").slot(float(line.base)))
		var from:=_p(at);var to:=_p(at+float(line.length))
		var name: String=str(line.get("name","Second line"))
		var ends:=_strip_ends(line)
		# Several lines' strips side by side: a caption only where it fits its own strip.
		var room: float=to.x-from.x
		if from.x>-260 and from.x<size.x and room>_caption_width(ends[0]+"  ·  "+name):_text(Vector2(maxf(8,from.x-4),size.y*.48-92),ends[0]+"  ·  "+name,RAIL,12)
		elif from.x>-260 and from.x<size.x and room>_caption_width(name):_text(Vector2(maxf(8,from.x-4),size.y*.48-92),name,RAIL,12)
		if to.x>0 and to.x<size.x+200 and room>_caption_width(ends[0]+ends[1])*.75:_text(Vector2(minf(size.x-170,to.x-150),size.y*.48+104),ends[1],RAIL,12)
	var reserved:={}
	var preview:={}
	var held_points:={}
	for sig in world.signals.values():
		for r in sig.route:
			reserved[r.edge]=sig
			if str(r.get("switch",""))!="":held_points[r.switch]=true
	if world.signals.has(selected):
		for option in world.route_options(selected):
			if option.destination==destination:
				for r in option.edges:preview[r.edge]=true
	var occupancy:=world.occupancy()
	if span>OVERVIEW:_draw_overview(occupancy,reserved,preview)
	for id in _edges:
		if span>OVERVIEW:break
		if not _visible_edge(id):continue
		var length: float=world.graph.edges[id].length
		if preview.has(id):_line_segment(id,0,length,13,Color("#445568"))
		if occupancy.has(id) and show_blocks:_line_segment(id,0,length,8,Color("#683b3e"))
		if reserved.has(id):_line_segment(id,0,length,5,MINT.darkened(.22))
		else:_line_segment(id,0,length,2.5,RAIL)
		if span<8500:
			var midpoint:=_edge_p(id,.5)
			if world.depots.has(id):_text(midpoint+Vector2(-30,-14),world.depots[id].name,RAIL,11)
			if "_P" in id:
				var name: String=id
				var st:=_station_for_edge(id)
				if not st.is_empty():
					var detail: Dictionary=st.get("platform_details",{}).get(id,{})
					if detail.get("platform_width",1)>0:
						var ends:=preload("res://sim/berth_clearance.gd").platform_span(world,id)
						var a:=_edge_p(id,ends.x/length);var b:=_edge_p(id,ends.y/length)
						for side in detail.get("platform_sides",[detail.get("platform_side",-1)]):
							var rect:=Rect2(Vector2(minf(a.x,b.x),midpoint.y+float(side)*11-4),Vector2(absf(b.x-a.x),8))
							draw_rect(rect,Color("#233a4a"))
					name+=" · "+("Platform" if detail.get("platform_width",0)>0 else ("Storage" if detail.get("storage",false) else "Through"))
				_text(midpoint+Vector2(-30,-14),name,RAIL,11)
	var captioned: Array=[]   # the captions' places along the top, at the scales with many
	for index in world.stations.size():
		var st: Dictionary=world.stations[index]
		var p:=_p(_d(st.get("s",st.origin.x)))
		if p.x<0 or p.x>size.x:continue
		if span>18000 and not st.get("major",true):continue
		if span>100000 and not st.code in KEY_STATIONS:continue
		var caption: String=st.get("display_code",st.code) if span>18000 else st.name
		var width: float=ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		var x:=clampf(p.x-width*.5,8,maxf(8,size.x-width-8))
		# At the scales with many, a second row under the first for those with no room in it, then a little to a side.
		var row:=0
		if span>18000:
			var free:=func(at: float,r: int)->bool:return not captioned.any(func(o):return o.z==r and at<o.y+4.0 and at+width>o.x-4.0)
			var found:=false
			for aside: float in [0.0,-10.0,10.0,-20.0,20.0,-30.0,30.0]:
				var at: float=clampf(x+aside,8,maxf(8,size.x-width-8))
				for r in 2:
					if not free.call(at,r):continue
					x=at;row=r;found=true
					break
				if found:break
			if not found and index!=focus_index:continue
		captioned.append(Vector3(x,x+width,row))
		draw_line(Vector2(p.x,56),Vector2(p.x,size.y*.30),Color("#243949"))
		_text(Vector2(x,30+row*18),caption,AMBER if index==focus_index else TEXT,16)
		if span<18000:
			var faces:=preload("res://sim/platform_faces.gd").entries(st).size()
			var inventory: String="%s · %d platform%s · %d tracks" % [st.get("display_code",st.code),faces,"" if faces==1 else "s",st.get("platform_tracks",[]).size()]
			if not st.get("passenger_open",true):inventory+=" · closed"
			_text(Vector2(x,48),inventory,RAIL,11)
		_hits.append({key="station:"+str(index),kind="station",id=str(index),rect=Rect2(Vector2(x,7+row*24),Vector2(maxf(width,40),46 if span<18000 else 22)),p=Vector2(p.x,29+row*18)})
	if span<10000:
		for id in world.graph.switches:
			var node: Dictionary=world.graph.nodes[id]
			var p:=_p(_d(node.get("chainage",node.pos.x)),node.get("lateral",node.pos.z))
			if not Rect2(Vector2.ZERO,size).has_point(p):continue
			# Held by a route, or with a train on one of its legs. Asking the railway about
			# each set of points walks every route each time (20 ms a redraw at a junction).
			var locked: bool=held_points.has(id)
			if not locked:
				for leg in node.edges:
					if occupancy.has(leg):locked=true;break
			var diamond:=PackedVector2Array([p+Vector2(-4,0),p+Vector2(0,-4),p+Vector2(4,0),p+Vector2(0,4)])
			draw_colored_polygon(diamond,AMBER if locked else RAIL)
			if span<1600:_text(p+Vector2(6,18),id,RAIL,10)
	for sid in world.signals:
		var sig: Dictionary=world.signals[sid]
		if not _visible_edge(sig.edge):continue
		if span>18000 and sid!=selected and sid!=destination:continue
		if span>7000 and sid in world.automatic_signals and sid!=selected:continue
		var p:=_edge_p(sig.edge,sig.s/world.graph.edges[sig.edge].length)
		var lamp:=p+Vector2(0,-22 if sig.dir>0 else 22)
		if not Rect2(Vector2(8,60),size-Vector2(16,128)).has_point(lamp):continue
		var color: Color=[RED,AMBER,MINT][world.aspect(sid)]
		draw_line(p,lamp,RAIL,1)
		draw_circle(lamp,5,color)
		draw_line(lamp+Vector2(sig.dir*8,-4),lamp+Vector2(sig.dir*12,0),color,2)
		draw_line(lamp+Vector2(sig.dir*8,4),lamp+Vector2(sig.dir*12,0),color,2)
		if sid==selected or sid==destination:draw_arc(lamp,10,0,TAU,24,TEXT,2,true)
		if span<4000 or sid==selected:
			var caption: String=sid.get_slice("-",1) if platform_road(sig.edge) else sid
			_text(lamp+Vector2(17 if sig.dir>0 else -62,4),caption,color,11)
		_hits.append({key="signal:"+sid,kind="signal",id=sid,rect=Rect2(lamp-Vector2(12,12),Vector2(24,24)),p=lamp})
	for id in world.graph.nodes:
		if span>18000:break
		var node: Dictionary=world.graph.nodes[id]
		if node.edges.size()!=1:continue
		var p:=_p(_d(node.get("chainage",node.pos.x)),node.get("lateral",node.pos.z))
		if not Rect2(Vector2(8,60),size-Vector2(16,128)).has_point(p):continue
		draw_line(p-Vector2(0,8),p+Vector2(0,8),TEXT,3)
		var target: String="BUFFER:"+id
		_hits.append({key=target,kind="destination",id=target,rect=Rect2(p-Vector2(12,12),Vector2(24,24)),p=p})
	var label_requests: Array=[]
	for t: Train in world.active_trains():
		var intervals:=Footprint.intervals(world.graph,t)
		last_footprints[t.id]=intervals
		var highlighted: bool=t.id==inspected_train
		var own: bool=t.id==player_train
		var train_color: Color=YOUR if own else AMBER
		for interval in intervals:
			if not _visible_edge(interval.edge):continue
			_line_segment(interval.edge,interval.from_s,interval.to_s,15 if highlighted else 11,TEXT if highlighted else train_color.darkened(.3))
			var points:=_line_segment(interval.edge,interval.from_s,interval.to_s,9,train_color)
			var box:=Rect2(points[0],Vector2.ZERO)
			for p in points:box=box.expand(p)
			_hits.append({key="train:"+t.id,kind="train",id=t.id,rect=box.grow(8),p=box.get_center()})
			if span<3500:
				var lo:=minf(interval.from_s,interval.to_s);var hi:=maxf(interval.from_s,interval.to_s)
				for s in range(ceili(lo/24)*24,int(hi),24):
					var p:=_edge_p(interval.edge,float(s)/world.graph.edges[interval.edge].length)
					draw_line(p+Vector2(0,-4),p+Vector2(0,4),PAPER,1.5)
		var head:=_edge_p(t.path[0].edge,t.head_s/world.graph.edges[t.path[0].edge].length)
		if head.x<0 or head.x>size.x:continue
		var caption: String=("YOU · " if own else "")+t.id+("  ›" if t.path[0].dir>0 else "  ‹")
		var detail: String="%d m · %d km/h" % [roundi(t.length),roundi(t.speed*3.6)] if span<3000 else ""
		var width:=maxf(ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x,ThemeDB.fallback_font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x)+18
		label_requests.append({id=t.id,head=head,dir=t.path[0].dir,priority=2 if own else (1 if highlighted else 0),size=Vector2(width,49 if not detail.is_empty() else 27),caption=caption,detail=detail,color=train_color,highlighted=highlighted})
	last_labels=preload("res://game/dispatch_labels.gd").arrange(label_requests,Rect2(Vector2(8,62),size-Vector2(16,142)))
	hidden_labels=label_requests.size()-last_labels.size()
	for entry in last_labels:
		var rect: Rect2=entry.rect
		var connection: Vector2=entry.head.clamp(rect.position,rect.end)
		draw_line(entry.head,connection,entry.color.darkened(.40),1,true)
		draw_circle(entry.head,3,entry.color)
	# Put every label above every leader line, including lines for later trains.
	for entry in last_labels:
		var rect: Rect2=entry.rect
		var tag:=_tag_style(entry.highlighted);tag.border_color=entry.color
		draw_style_box(tag,rect)
		_text(rect.position+Vector2(9,18),entry.caption,entry.color,14)
		if not entry.detail.is_empty():_text(rect.position+Vector2(9,38),entry.detail,entry.color,11)
		_hits.append({key="train:"+entry.id,kind="train",role="label",id=entry.id,rect=rect,p=rect.get_center()})
	_draw_minimap()
	if has_focus():
		draw_rect(Rect2(Vector2(1,1),size-Vector2(2,2)),MINT,false,2)
		for hit in _hits:
			if hit.key==_focus_key:draw_rect(hit.rect.grow(3),MINT,false,2)
	var legend:="Route overview · zoom in for station tracks" if span>18000 else "You: blue   Trains: amber   Routes: mint"
	_text(Vector2(12,size.y-7),"%.2f km  ·  " % (span/1000)+legend+("  ·  +%d tags: zoom in" % hidden_labels if hidden_labels>0 else ""),RAIL,11)

func _tag_style(active: bool) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#345164") if active else Color("#182e40")
	style.border_color=AMBER
	style.set_border_width_all(1);style.set_corner_radius_all(4)
	return style

func _station_for_edge(id: String) -> Dictionary:
	for st in world.stations:
		if id in st.get("platform_tracks",[]):return st
	return {}

func _draw_minimap() -> void:
	_mini=Rect2(Vector2(16,size.y-48),Vector2(size.x-32,23))
	draw_rect(_mini,Color("#132636"))
	var total:=maxf(1,full_end-full_start)
	var view:=Rect2(Vector2(_mini.position.x+(center_s-span*.5-full_start)/total*_mini.size.x,_mini.position.y),Vector2(span/total*_mini.size.x,_mini.size.y))
	draw_rect(view.intersection(_mini),Color("#294a60"))
	draw_rect(view.intersection(_mini),MINT,false,1)
	for t: Train in world.active_trains():
		var x:=_mini.position.x+(_s(t.path[0].edge,t.head_s)-full_start)/total*_mini.size.x
		draw_line(Vector2(x,_mini.position.y+5),Vector2(x,_mini.end.y-5),YOUR if t.id==player_train else AMBER,4 if t.id==player_train else 2)

func _hit_at(pos: Vector2) -> Dictionary:
	# Tags are drawn last. Their clickable area must win over another body's
	# footprint or signal underneath; inspection still never takes control.
	for hit in _hits:
		if hit.get("role","")=="label" and hit.rect.has_point(pos):return hit
	for hit in _hits:
		if hit.kind=="train" and hit.rect.has_point(pos):return hit
	for hit in _hits:
		if hit.rect.has_point(pos):return hit
	return {}

func select_at(pos: Vector2) -> void:
	var hit:=_hit_at(pos)
	if not hit.is_empty():_focus_key=hit.key;_activate(hit)

func _navigation_targets() -> Array:
	var targets:={}
	var bounds:=Rect2(Vector2.ZERO,size-Vector2(0,56))
	for hit in _hits:
		if not bounds.has_point(hit.p):continue
		if not targets.has(hit.key) or hit.get("role","")=="label":targets[hit.key]=hit
	return targets.values()

func _activate(hit: Dictionary) -> void:
	match hit.kind:
		"train": train_selected.emit(hit.id)
		"signal": signal_selected.emit(hit.id)
		"station": station_selected.emit(int(hit.id))
		"destination": destination_selected.emit(hit.id)
	queue_redraw()

func activate_focus() -> void:
	for hit in _hits:
		if hit.key==_focus_key:_activate(hit);return
	if not _hits.is_empty():_focus_key=_hits[0].key;_activate(_hits[0])

func navigate_target(direction: Vector2) -> void:
	var targets:=_navigation_targets()
	var origin:=size*.5
	for hit in targets:
		if hit.key==_focus_key:origin=hit.p;break
	var best:={};var score:=INF
	for hit in targets:
		if hit.key==_focus_key:continue
		var delta: Vector2=hit.p-origin
		var forward:=delta.dot(direction)
		if forward<1:continue
		var value:=delta.length()+absf(delta.cross(direction))*2
		if value<score:best=hit;score=value
	if not best.is_empty():_focus_key=best.key
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3,event.position);accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
			grab_focus()
			if event.pressed:
				_dragging=true;_moved=false;_press=event.position
				if _mini.has_point(event.position):
					follow_train=false
					center_s=lerpf(full_start,full_end,(event.position.x-_mini.position.x)/_mini.size.x);queue_redraw();_moved=true
			else:
				if _dragging and not _moved and event.button_index==MOUSE_BUTTON_LEFT:select_at(event.position)
				_dragging=false
			accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			if event.position.distance_to(_press)>4:_moved=true
			if _moved:pan_pixels(event.relative)
			accept_event()
		else:
			var hit:=_hit_at(event.position)
			tooltip_text=(hit.id+" · inspect / actions" if hit.kind=="train" else hit.id) if not hit.is_empty() else ""
	elif event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_LEFT:pan_pixels(Vector2(100,0));accept_event()
			KEY_RIGHT:pan_pixels(Vector2(-100,0));accept_event()
			KEY_UP:pan_pixels(Vector2(0,50));accept_event()
			KEY_DOWN:pan_pixels(Vector2(0,-50));accept_event()
			KEY_EQUAL,KEY_KP_ADD:zoom_at(1.3);accept_event()
			KEY_MINUS,KEY_KP_SUBTRACT:zoom_at(1.0/1.3);accept_event()
			KEY_HOME:focus_station(-1);accept_event()
			KEY_ENTER:activate_focus();accept_event()
	elif event.is_action_pressed("ui_accept"):activate_focus();accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	_timer+=delta
	if _timer<.1:return
	_timer=0
	if follow_train and world.trains.has(inspected_train):
		var t: Train=world.trains[inspected_train]
		center_s=_s(t.path[0].edge,t.head_s)-t.path[0].dir*t.length*.25
	queue_redraw()
