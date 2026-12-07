extends RefCounted
const Motion := preload("res://game/train_motion.gd")

func fixture() -> Dictionary:
	var g := TrackGraph.new()
	for i in 5: g.add_node(str(i), Vector3(i * 100, 0, 0))
	for i in 4: g.add_edge(str(i), str(i), str(i + 1))
	var t := Train.new("T", 20)
	t.path = [{edge="1", dir=1}]
	t.head_s = 50
	return {g=g, t=t, m=Motion.new(t,g)}

func test_uniform_render_motion_at_mismatched_frame_rates():
	for fps in [30, 60, 90, 144, 240]:
		var f := fixture()
		var next_tick := 0.0
		var previous := -1.0
		for frame in range(1, fps + 1):
			var now := frame / float(fps)
			while next_tick <= now + .0000001:
				f.m.begin_tick()
				f.t.advance(f.g, 20.0 / 60.0)
				f.m.end_tick()
				next_tick += 1.0 / 60.0
			f.m.sample((now - next_tick + 1.0 / 60.0) * 60.0)
			var x: float = f.m.point(5).x
			if previous >= 0 and absf((x - previous) - 20.0 / fps) > .0001:
				return "uneven frame displacement at %d FPS: %f" % [fps, x-previous]
			previous = x
	return true

func test_render_keeps_tail_history_across_edge_boundary():
	var f := fixture()
	f.t.path = [{edge="1",dir=1},{edge="0",dir=1}]
	f.t.head_s = 19.8
	f.m.reset()
	f.m.begin_tick()
	f.t.advance(f.g, .6) # Simulation drops edge 0 after the tail leaves it.
	f.m.end_tick()
	f.m.sample(.1)
	if f.t.path.size() != 1 or f.m.locate(20).edge != "0": return "old tail edge discarded before rendered tail cleared it"
	if absf(f.m.point(20).x - 99.86) > .0001: return "tail interpolation jumped at boundary"
	f.m.sample(.8)
	if f.m.locate(20).edge != "1": return "rendered tail failed to enter new edge"
	return true

func test_render_crossing_in_reverse_direction():
	var f := fixture()
	f.t.path = [{edge="2",dir=-1}]
	f.t.head_s = .2
	f.m.reset()
	f.m.begin_tick()
	f.t.advance(f.g, .6)
	f.m.end_tick()
	f.m.sample(.25)
	if absf(f.m.point(0).x - 200.05) > .0001: return "reverse boundary interpolation"
	f.m.sample(.75)
	if absf(f.m.point(0).x - 199.75) > .0001: return "reverse boundary transition"
	return true

func test_render_teleport_and_cab_reversal_snap():
	var f := fixture()
	f.m.begin_tick()
	f.t.advance(f.g, 1)
	f.m.end_tick()
	f.m.sample(.1)
	f.t.head_s = 80
	if absf(f.m.point(0).x - 180) > .0001: return "teleport swept from old position"
	f.t.reverse(f.g)
	if f.m.locate(0).dir != -1 or absf(f.m.point(0).x - 160) > .0001: return "cab reversal retained old interpolation"
	return true

func test_point_cache_follows_interpolation_rebase_and_external_edits():
	var f:=fixture()
	var initial: Vector3=f.m.point(5)
	if f.m.point(5)!=initial:return "Repeated sample moved"
	f.m.coordinate_origin=Vector3(1024,0,0)
	if f.m.point(5)!=initial-Vector3(1024,0,0):return "Cached point ignored origin shift"
	f.m.begin_tick();f.t.advance(f.g,2);f.m.end_tick()
	f.m.sample(.25)
	var a: Vector3=f.m.point(5)
	f.m.sample(.75)
	if absf(f.m.point(5).x-a.x-1)>.0001:return "Cached point ignored render fraction"
	f.t.path[0].edge="2"
	return absf(f.m.point(5).x-(247-1024))<.0001

func test_render_curve_stays_on_track_and_leaves_simulation_untouched():
	var f := fixture()
	f.g.edges["1"].points = PackedVector3Array([Vector3(100,0,0),Vector3(150,0,5),Vector3(200,0,0)])
	f.g.edges["1"].cum = PackedFloat32Array([0,sqrt(2525.0),2*sqrt(2525.0)])
	f.g.edges["1"].length = 2*sqrt(2525.0)
	f.m.reset()
	f.m.begin_tick()
	f.t.advance(f.g, 2)
	f.m.end_tick()
	var head: float = f.t.head_s
	var odometer: float = f.t.odometer
	for alpha in [.1,.4,.9]:
		f.m.sample(alpha)
		var expected: Vector3 = f.g.position("1",50+2*alpha-5)
		if f.m.point(5).distance_to(expected) > .0001: return "render cut across curved track"
		if f.t.head_s != head or f.t.odometer != odometer: return "render modified simulation"
		if absf(f.m.odometer()-2*alpha) > .0001: return "wheel rotation and rendered distance disagree"
	return true

func test_a_step_run_during_the_draw_is_shown_as_one_even_sweep():
	# The game steps the railway while a frame is drawn (R80): begin_tick before the
	# step, hold() when it has finished, and take_up() only when the next step
	# falls due. Frames drawn in between, including ones after the step has
	# already moved the train, must go on showing the previous step's sweep.
	for fps in [40, 47, 60, 75, 144]:
		var f := fixture()
		var tick := 1.0 / 30.0
		var next_tick := 0.0
		var stepping := false
		var previous := -1.0
		var shown := 0
		for frame in range(1, fps * 2 + 1):
			var now := frame / float(fps)
			while next_tick <= now + .0000001:
				# A step is due: show the finished one, then start the next "during this frame's draw".
				f.m.take_up()
				stepping = true
				next_tick += tick
			f.m.sample((now - next_tick + tick) / tick)
			var x: float = f.m.point(5).x
			if previous >= 0:
				shown += 1
				# The first two steps have nothing to show yet; after that every frame moves evenly.
				if now > tick * 3 and absf((x - previous) - 20.0 * 30.0 * tick / fps) > .0001:
					return "uneven frame displacement at %d FPS: %f" % [fps, x - previous]
			previous = x
			if stepping:
				# The draw of this frame: the step runs, and is noted but not shown.
				f.m.begin_tick()
				f.t.advance(f.g, 20.0 * 30.0 * tick / 30.0)
				f.m.hold()
				stepping = false
		if shown < fps:
			return "The test drew too few frames"
	return true

func test_a_held_step_does_not_move_what_is_shown():
	var f := fixture()
	f.m.begin_tick()
	f.t.advance(f.g, 1.0)
	f.m.hold()
	f.m.sample(1.0)
	var before: float = f.m.point(0).x
	if absf(before - 150.0) > .0001:
		return "A held step moved the shown train to %f" % before
	f.m.take_up()
	f.m.sample(0.0)
	if absf(f.m.point(0).x - 150.0) > .0001:
		return "Taking the step up must start from where the train was shown"
	f.m.sample(1.0)
	return absf(f.m.point(0).x - 151.0) < .0001
