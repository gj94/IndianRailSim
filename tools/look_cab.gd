extends "res://tools/land_look.gd"
## The working cab of any vehicle in the game's own scenery, light and weather, without a journey: the train
## stands at the place, its desk works as in play (game/cab/works.gd) and shows the speed and handle given.
## Windowed, on top of land_look.gd's places, --time and --states (name:film,saturation,supply,rain,sky,level):
##   <godot> --path . --resolution 1600x900 --script res://tools/look_cab.gd -- --at=between:KYJ-OCR --stock=wag9 \
##       --views=in:seat,in:desk --aa --time=15:00 --kmh=62 --handle=.6 --states=day:0,0,0,0,clear,clear
##   --stock=<choice>   of sim/stock/ported_stock.gd (icf = WAP7, lhb_wap5, ...), or wag9, wag12 (tests/freight_view.gd)
##   --rear             driven from the other end, as after a change of ends: the locomotive's rear cab, or the last vehicle's
##   --kmh= --handle=   what the desk shows; --lamp-off: the cab's lamp switched off; --emergency
##   --walk=<x>,<z>     the player stands there in the first car (metres in its frame) instead of sitting
## Views: in:<name> of VIEWS, or in:<eye x|y|z>><target x|y|z> in the front cab's frame (the rear cab turned round).
const Fleet := preload("res://sim/stock/ported_stock.gd")
const Freight := preload("res://tests/freight_view.gd")
const CabClasses := preload("res://game/cab/classes.gd")
const Navigation := preload("res://game/interior_navigation.gd")
## From the driver's eye, metres right, up and ahead: where the camera is, and what it looks at.
const VIEWS := {seat = [Vector3.ZERO, Vector3(0, -.06, 1)], desk = [Vector3(.10, .02, .05), Vector3(.12, -.62, .75)], left = [Vector3.ZERO, Vector3(-.95, -.35, .40)],
	right = [Vector3.ZERO, Vector3(1.0, -.32, .72)], speed = [Vector3.ZERO, Vector3(.70, -.05, .92)], back = [Vector3(.65, .02, .45), Vector3(.60, -.45, -1.0)],
	across = [Vector3(-.40, .10, -.95), Vector3(1.0, -.55, .55)], corner = [Vector3(1.75, .12, -.95), Vector3(-1.2, -.50, .85)], screen = [Vector3(.35, -.02, .15), Vector3(.42, -.42, .50)],
	outside = [Vector3(-3.2, .1, 6.2), Vector3(3.0, -.45, -5.0)], front = [Vector3(.7, -.6, 7.5), Vector3(0, .05, -5.0)], side = [Vector3(-5.5, -.4, .4), Vector3(5.0, .0, -.6)]}

class Seat extends RefCounted:
	var mode := 1
	var _blend := 1.0
	var global_position := Vector3.ZERO
class Platform_ extends RefCounted:
	var outside := false
class Walker extends RefCounted:
	var active := false
	var bridge := {}
	var platform := Platform_.new()
	var car := 0
	var position := Vector2.ZERO
class Game extends Node:
	var tv
	var train
	var train_views := {}
	var world
	var wv
	var audio = null
	var cam
	var walker = Walker.new()
	var paused := false
	var time_scale := 1
	var benchmarking := false
	var hud = null
	var player_tied := true
	var geographic_drive := true
	var passenger_crowd = null
var play: Game
var view
var works
var lead := 0

func _make(place: Dictionary) -> void:
	var stock: String = str(args.get("stock", "wag9"))
	var train := Train.new("CAB", 20.0); train.lifecycle = "active"
	var freight: bool = Freight.RAKES.has(stock)
	if freight: Freight.make(train, stock, 2000.0)
	else: Fleet.configure(train, stock, str(args.get("rake", "")))
	# A train with a cab at each end (a push-pull, two sections) is driven from its last vehicle; a locomotive from its other cab.
	# (Said before the view is built: the path here may be shorter than the train, and what cannot be placed stays where it was.)
	var two_ended := stock in ["ab2", "wag12"]
	if args.has("rear") and two_ended: train.cab_end = 2
	train.automatic = false
	var at := _along(place.edge, place.s, int(str(args.get("dir", "1")).to_int()), 8.0)
	world.trains[train.id] = train
	world.place_train(train, at.edge, at.s, at.dir)
	train.speed = float(args.get("kmh", "0")) / 3.6; train.controller = float(args.get("handle", "0")); train.emergency = args.has("emergency")
	view = Freight.new() if freight else preload("res://game/ported_train_view.gd").new()
	view.motion = preload("res://game/train_motion.gd").new(train, world.graph)
	view.motion.coordinate_origin = wv.coordinate_origin
	view.build(train, world.graph, stage, wv)
	if args.has("rear") and not two_ended: view._flip = not view._flip
	if args.has("rear") and two_ended: _seat = view.cars.size() - 1
	if args.has("lamp-off"): view.cab_lamp = false
	view.headlight_mode = 1; view.apply_headlights()
	view.set_cab_view(true); view.update()
	play = Game.new(); play.name = "CabGame"; play.tv = view; play.train = train; play.train_views = {train.id: view}; play.world = world; play.wv = wv; play.cam = Seat.new()
	root.add_child(play)
	works = preload("res://game/cab/works.gd").new(); works.game = play; play.add_child(works)
	var glass = preload("res://game/windshield_rain.gd").new(); glass.game = play; play.add_child(glass)
	var out_of := 1.0 if _seat > 0 or view._direction(0) > 0.0 else -1.0
	if args.has("walk"):
		var to := str(args.walk).split(",")
		play.walker.active = true; play.walker.position = Vector2(to[0].to_float(), to[1].to_float())
		view.walk_car = _seat; play.walker.car = _seat; view.walk_eye = Vector3(to[0].to_float(), 3.4, to[1].to_float()); view._apply_glass()
	if _seat > 0 and view.cars[0].global_position.distance_to(view.cars[_seat].global_position) < 15.0: print("LOOKCAB ERROR: the first vehicle stands in the driven one")
	print("LOOKCAB %s: %s, direction %d, eye %s" % [stock, view.formation[0].model, int(out_of), CabClasses.eye(view.formation[_seat].model, view.specs[_seat].eyes, out_of < 0.0)])

var _seat := 0             # the vehicle driven from
func _process(_delta: float) -> bool:
	if view != null and play != null:
		play.cam.global_position = cam.global_position
		view.update()
	return false

func _frame(place: Dictionary, name: String) -> bool:
	if not name.begins_with("in:"): return super._frame(place, name)
	if view == null: _make(place)
	lamp_car.visible = false
	_view_now = name.trim_prefix("in:").replace("|", "_").replace(">", "-"); _tag_now = str(args.get("tag", str(args.get("stock", "wag9")) + ("-rear" if args.has("rear") else "")))
	var rear: bool = _seat == 0 and view._direction(0) < 0.0 and view.specs[0].eyes.size() > 1
	var eye: Vector3 = CabClasses.eye(view.formation[_seat].model, view.specs[_seat].eyes, false)
	var from := eye; var to := eye
	if ">" in name:
		var p := name.trim_prefix("in:").split(">"); var a := p[0].split("|"); var b := p[1].split("|")
		from = Vector3(a[0].to_float(), a[1].to_float(), a[2].to_float()); to = Vector3(b[0].to_float(), b[1].to_float(), b[2].to_float())
	else:
		var row: Array = VIEWS[name.trim_prefix("in:")]
		from = eye + row[0] * Vector3(1, 1, -1); to = from + row[1] * Vector3(1, 1, -1)
	var car: Transform3D = view.cars[_seat].global_transform * Transform3D(Basis(Vector3.UP, PI if rear else 0.0), Vector3.ZERO)
	var inside: bool = absf(from.x) < 1.6 and -from.z < 9.6
	view.set_cab_view(inside); play.cam.mode = 1 if inside else 0
	cam.near = .05; cam.fov = float(args.get("fov", "70"))
	cam.global_transform = Transform3D(Basis.looking_at(car.basis * (to - from), car.basis.y), car * from)
	return true
