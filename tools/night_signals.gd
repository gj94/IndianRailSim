extends "res://tools/night_light_count.gd"
## tools/look.gd (with the LOOKLIGHTS line of tools/night_light_count.gd) for signals:
##   --at=sig:<id>       a signal's place: cab views face it along its approach
##   --at=sig#<n>        the n-th signal (sorted by id)
##   --list-signals      print the signals whose last 1 km of approach is nearly straight
##                       (lateral offset of the signal from the 1 km cab view's line of
##                       sight, in metres) and whether they carry route indicators; then quit
## Views take a trailing aspect letter: cab@1000r, cab@400y, cab@80g (r/y/g = danger,
## caution, clear; f = clear with the signal's first route-indicator arm lit). Every
## signal on the map shows that aspect while the picture is made.
const Asset := preload("res://game/signal_asset.gd")
const FeatherView := preload("res://game/route_feather_view.gd")
const Feathers := preload("res://sim/route_feathers.gd")
const ASPECTS := {"r":0,"y":1,"g":2,"f":2}
var forced := -1
var feather := false

class Forcer extends Node:
	var owner_tool
	func _process(_d: float) -> void:
		var t=owner_tool
		if t.forced<0 or t.wv==null:return
		for sid in t.wv.signal_lamps:
			var lamps: Array=t.wv.signal_lamps[sid]
			lamps[0].set_meta("aspect",-1)
			Asset.apply(lamps,t.forced)
		for sid in t.wv.signal_feathers:
			var arms: Dictionary=t.wv.signal_feathers[sid]
			var keys:=arms.keys()
			for k in keys:(arms[k] as Node3D).visible=t.feather and k==keys[0]
			if not keys.is_empty():(arms[keys[0]] as Node3D).set_meta("feather_state","forced")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a=="--list-signals":
			_list();return
	var f:=Forcer.new();f.owner_tool=self;f.process_priority=100;root.add_child.call_deferred(f)
	await super()

func _list() -> void:
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var g: TrackGraph=world.graph
	var ids:=world.signals.keys();ids.sort()
	for i in ids.size():
		var sid: String=ids[i];var sig: Dictionary=world.signals[sid]
		var at:=_back(sig.edge,sig.s,int(sig.dir),1000.0)
		var eye: Vector3=g.position(at.edge,at.s)
		var p: Vector3=g.position(sig.edge,sig.s)
		var dev:=0.0
		for k in range(1,10):
			var q:=_back(sig.edge,sig.s,int(sig.dir),1000.0-k*100.0)
			var m: Vector3=g.position(q.edge,q.s)
			var line:=Vector2(p.x-eye.x,p.z-eye.z).normalized()
			var rel:=Vector2(m.x-eye.x,m.z-eye.z)
			dev=maxf(dev,absf(rel.x*line.y-rel.y*line.x))
		var arms:=Feathers.arms(world,sid)
		if eye.distance_to(p)<900.0:continue
		if dev<4.0 or (not arms.is_empty() and dev<15.0):
			print("LOOKSIG sig#%d %s  bend %.1f m  arms %d  edge %s" % [i,sid,dev,arms.size(),sig.edge])
	quit()

func _place(text: String) -> Dictionary:
	if text.begins_with("sig:") or text.begins_with("sig#"):
		var g: TrackGraph=world.graph
		var sid:=text.trim_prefix("sig:")
		if text.begins_with("sig#"):
			var ids:=world.signals.keys();ids.sort()
			var n:=text.trim_prefix("sig#").to_int()
			if n<0 or n>=ids.size():return {}
			sid=ids[n]
		if not world.signals.has(sid):return {}
		var sig: Dictionary=world.signals[sid]
		return {tag="sig_"+sid.replace(":","_"),point=g.position(sig.edge,sig.s)+Vector3.UP*4.0,edge=sig.edge,s=sig.s,dir=int(sig.dir),sig_id=sid}
	return super(text)

func _frame(place: Dictionary, view: String) -> bool:
	var last:=view.right(1)
	if view.begins_with("cab") and last in ["r","y","g","f"]:
		forced=ASPECTS[last];feather=last=="f"
		view=view.left(-1)
	if place.has("sig_id") and view.begins_with("cab@"):
		# Running lines are one-way edges: walk back against the traffic ourselves.
		var at:=_back(place.edge,place.s,int(place.dir),view.trim_prefix("cab@").to_float())
		var cab:=place.duplicate();cab.edge=at.edge;cab.s=at.s;cab.dir=at.dir
		return super(cab,"cab@0")
	return super(place,view)

var _pred:={}
## The point `metres` before (edge, s) for a train running in `dir`, following
## whichever edge leads into each one (points as set).
func _back(edge: String, s: float, dir: int, metres: float) -> Dictionary:
	var g: TrackGraph=world.graph
	if _pred.is_empty():
		for id: String in g.edges:
			for d in [1,-1]:
				var n: Dictionary=g.next(id,d)
				if not n.is_empty():_pred["%s|%d" % [n.edge,n.dir]]=[id,d]
	var left:=metres
	for i in 64:
		var room:=absf(s-g.entry_s(edge,dir))
		if left<=room:return {"edge":edge,"s":s-dir*left,"dir":dir}
		left-=room
		var key:="%s|%d" % [edge,dir]
		if not _pred.has(key):return {"edge":edge,"s":g.entry_s(edge,dir),"dir":dir}
		edge=_pred[key][0];dir=_pred[key][1];s=g.exit_s(edge,dir)
	return {"edge":edge,"s":s,"dir":dir}
