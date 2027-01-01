extends RefCounted
## The driver's "next limit" readout and the yellow boards share one rule
## (track_speed_board_view.gd unposted()): they must agree on what is boarded.
const RouteAhead := preload("res://game/route_ahead.gd")
const Boards := preload("res://game/track_speed_board_view.gd")
const Plan := preload("res://sim/track_speed_boards.gd")

## Two stations: line AA-BB at 130 into BB. At BB's points the main road (BB_P1, 95)
## runs straight on to the line BB-CC (130); a crossover (30) diverges to a loop (35).
func station() -> RailWorld:
	var w:=RailWorld.new()
	w.stations=[{code="AA"},{code="BB"},{code="CC"}]
	var g:=w.graph
	g.add_node("N0",Vector3.ZERO);g.add_node("N1",Vector3(3000,0,0))
	g.add_node("N2",Vector3(3600,0,0));g.add_node("N3",Vector3(8000,0,0))
	g.add_node("X",Vector3(3100,0,5));g.add_node("L",Vector3(3600,0,5))
	g.add_edge("AA_BB_D0","N0","N1",[],130/3.6)
	g.add_edge("BB_P1","N1","N2",[],95/3.6)
	g.add_edge("BB_CC_D0","N2","N3",[],130/3.6)
	g.add_edge("BB_XOVER_L0","N1","X",[],30/3.6)
	g.add_edge("BB_P3","X","L",[],35/3.6)
	g.add_switch("N1","AA_BB_D0","BB_P1","BB_XOVER_L0")
	return w

func test_shared_rule_boards_the_main_road_and_names_the_points():
	var w:=station();var g:=w.graph;var codes:=Boards.station_codes(w)
	if not Boards.unposted(g,"AA_BB_D0","BB_P1",codes).is_empty():return "Main road through the station must be boarded"
	if Boards.unposted(g,"AA_BB_D0","BB_XOVER_L0",codes)!="points":return "Crossover not named points"
	if Boards.unposted(g,"BB_XOVER_L0","BB_P3",codes)!="points":return "Rise off the crossover not named points"
	if Boards.unposted(g,"BB_P3","BB_XOVER_L0",codes)!="points":return "Loop to crossover not named points"
	if not Boards.unposted(g,"BB_P1","BB_CC_D0",codes).is_empty():return "Release off the main road must be boarded"
	var drawn:=Boards.posted(w)
	var boundary: float=g.exit_s("AA_BB_D0",1)
	if not drawn.has(Boards._key("speed","AA_BB_D0",1,boundary,95/3.6)):return "No 95 board at the main-road reduction"
	if drawn.has(Boards._key("speed","AA_BB_D0",1,boundary,30/3.6)):return "Board at the turnout"
	for key: String in drawn:
		if "XOVER" in key or "_P3" in key:return "Board fanned onto the crossover/loop: "+key
	# The view draws exactly these: the plan's boards that the rule posts.
	var view=Boards.new(w)
	var plates:=0
	for post in view.jobs:
		for plate in post.plates:
			plates+=1
			if "XOVER" in plate.edge or "_P3" in plate.edge:return "Plate on "+plate.edge
	return true if plates>=3 else "Only %d plates" % plates

func test_readout_names_points_and_agrees_with_the_board():
	var w:=station();var g:=w.graph
	var t:=Train.new("T",200);w.place_train(t,"AA_BB_D0",2500,1)
	var facts:=RouteAhead.parts(w,t)
	if not is_equal_approx(facts.next_limit*3.6,95) or not is_equal_approx(facts.limit_in,500) or facts.limit_road!="":
		return "Main road: %s" % facts
	if RouteAhead.text_for(facts,func(_id):return true).find("95 km/h in 500 m")<0:return "Main road text"
	g.switches.N1.reversed=true
	facts=RouteAhead.parts(w,t)
	if not is_equal_approx(facts.next_limit*3.6,30) or not is_equal_approx(facts.limit_in,500) or facts.limit_road!="points":
		return "Points: %s" % facts
	var all:=RouteAhead.text_for(facts,func(id):return id!="gradient")
	if all!="Points 30 km/h in 500 m":return "Points text: "+all
	var far:=RouteAhead.text_for(facts,func(id):return id=="limit_next_distance")
	if far!="Points limit in 500 m":return "Distance only: "+far
	var value:=RouteAhead.text_for(facts,func(id):return id=="limit_next_value")
	return true if value=="Next limit 30 km/h (points)" else "Value only: "+value

func test_rise_counts_to_where_this_trains_limit_rises():
	var w:=station();var g:=w.graph
	var t:=Train.new("T",200);w.place_train(t,"BB_P1",500,1)
	# Head 100 m short of the boundary: the limit rises when the tail clears it.
	var facts:=RouteAhead.parts(w,t)
	if not facts.limit_rise or not is_equal_approx(facts.next_limit*3.6,130) or not is_equal_approx(facts.limit_in,300) or facts.limit_road!="":
		return "Rise: %s" % facts
	# The T/P board stands no earlier than that point, a clearance length on.
	var tp:=Plan.build(w).filter(func(b):return b.kind=="termination" and b.edge=="BB_CC_D0" and b.dir==1)
	if tp.size()!=1 or tp[0].s<300-100-.01:return "T/P board placement %s" % [tp]
	if not Boards.posted(w).has(Boards._key("termination","BB_CC_D0",1,tp[0].s,130/3.6)):return "T/P not drawn"
	# The head past the boundary, the tail still on the 95 road: the sim still holds
	# the train to 95, and the readout keeps counting to the release.
	w.place_train(t,"BB_CC_D0",50,1)
	if not is_equal_approx(w.speed_limit_for(t)*3.6,95):return "Fixture: sim limit"
	facts=RouteAhead.parts(w,t)
	if not facts.limit_rise or not is_equal_approx(facts.limit_in,150):return "Rise under the train: %s" % facts
	# Leaving the loop over the crossover: an unboarded release, named.
	g.switches.N1.reversed=true
	w.place_train(t,"BB_XOVER_L0",60,-1)
	facts=RouteAhead.parts(w,t)
	if not facts.limit_rise or facts.limit_road!="points" or not is_equal_approx(facts.next_limit*3.6,130):return "Points release: %s" % facts
	var text:=RouteAhead.text_for(facts,func(id):return id!="gradient")
	return true if text=="Clear of points 130 km/h in %d m" % roundi(facts.limit_in) else "Release text: "+text
