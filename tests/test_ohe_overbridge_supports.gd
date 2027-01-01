extends RefCounted
## Overhead-line supports by road overbridges (every registration held by a real
## support) and IR mast numbers (geographic_ohe_layout.gd).
const Layout := preload("res://game/geographic_ohe_layout.gd")

func double_line(length: float) -> RailWorld:
	var w:=RailWorld.new()
	for i in 2:
		var eid:="R"+str(i)
		w.graph.add_node(eid+"A",Vector3(0,0,i*5.3))
		w.graph.add_node(eid+"B",Vector3(length,0,i*5.3))
		w.graph.add_edge(eid,eid+"A",eid+"B")
		w.graph.edges[eid].merge({chainage_start=0.0,chainage_end=length})
	return w

func with_deck(w: RailWorld,a: Vector2,b: Vector2,height: float) -> Object:
	var layout:=Layout.new(w)
	layout._index_deck(a,b,height,height)
	layout.rows=PackedFloat64Array();layout.soffit={};layout._build_rows()
	return layout

## Every registration at every row is on a support, and no support enters a deck.
func all_held(w: RailWorld,layout) -> Variant:
	for k in layout.rows.size():
		var chain: float=layout.rows[k]
		for eid in w.graph.edges:
			var e: Dictionary=w.graph.edges[eid]
			if chain<e.chainage_start or chain>=e.chainage_end:continue
			var plan: Dictionary=layout._support(eid,chain,Vector3.ZERO,false)
			if plan.is_empty():return "No support at %.1f on %s" % [chain,eid]
			if not plan.get("soffit",false):
				if not layout._clear_of_decks(plan,Vector3.ZERO):return "Support at %.1f enters the deck" % chain
				continue
			for anchor in plan.anchors:
				if not anchor.held:return "Registration of %s at %.1f floats" % [anchor.road,chain]
			for fixture in plan.fixtures:
				if fixture.kind=="boom" and not layout._line_clear(fixture.post,fixture.end,Vector3.ZERO):return "Boom at %.1f enters the deck" % chain
	for k in range(1,layout.rows.size()):
		if layout.rows[k]-layout.rows[k-1]>Layout.SPANS[0]+.01:return "Span %.1f m" % (layout.rows[k]-layout.rows[k-1])
	return true

func test_skewed_overbridge_wire_is_held_on_both_sides():
	for angle in [90.0,45.0,25.0,15.0]:
		var w:=double_line(900.0)
		var d:=Vector2(cos(deg_to_rad(angle)),sin(deg_to_rad(angle)))
		var layout=with_deck(w,Vector2(400,2.65)-d*80,Vector2(400,2.65)+d*80,10.0)
		var result=all_held(w,layout)
		if result is String:return "%d degrees: %s" % [angle,result]
	return true

func test_a_deck_along_the_line_hangs_or_reaches_every_wire():
	# An elevated road running beside and over the line (the Ambalappuzha case).
	for offset in [0.0,-4.0,-8.0]:
		var w:=double_line(900.0)
		var layout=with_deck(w,Vector2(150,offset),Vector2(750,offset),10.0)
		var result=all_held(w,layout)
		if result is String:return "Deck at %.0f m: %s" % [offset,result]
	return true

func test_mast_numbers_count_masts_within_each_kilometre_odd_up_even_down():
	var w:=double_line(2600.0)
	var layout:=Layout.new(w)
	var seen:={}
	for plan in layout.plans("R0",0,2600,Vector3.ZERO):
		for post: Vector3 in plan.posts:
			var text: String=layout.mast_number(plan,post)
			var km:=floori(plan.chainage/1000.0)
			if text.get_slice("/",0).to_int()!=km:return "Mast at %.0f m numbered %s" % [plan.chainage,text]
			var n:=text.get_slice("/",1).to_int()
			# Up side (right of rising chainage) odd, Down side even.
			if (post.z>2.65)!=(n%2==1):return "Side and number disagree: %s at z %.1f" % [text,post.z]
			if seen.has(text):return "Number %s twice" % text
			seen[text]=true
	for km in 3:
		if not seen.has("%d/1" % km) or not seen.has("%d/2" % km):return "Kilometre %d does not start at 1 and 2" % km
	return true

func test_mast_numbers_count_outwards_north_of_zero():
	var w:=RailWorld.new()
	w.graph.add_node("A",Vector3(-1500,0,0));w.graph.add_node("B",Vector3(0,0,0))
	w.graph.add_edge("N","A","B");w.graph.edges.N.merge({chainage_start=-1500.0,chainage_end=0.0})
	var layout:=Layout.new(w)
	var nearest:="";var nearest_chain:=-INF
	for plan in layout.plans("N",0,1500,Vector3.ZERO):
		if plan.chainage<0.0 and plan.chainage>-1000.0 and plan.chainage>nearest_chain:
			nearest_chain=plan.chainage;nearest=layout.mast_number(plan,plan.posts[0])
	return true if nearest=="0/1" else "Mast nearest zero numbered "+nearest
