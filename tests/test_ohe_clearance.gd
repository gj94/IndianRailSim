extends RefCounted
const Layout := preload("res://game/geographic_ohe_layout.gd")

func tracks(offsets: Array,curved: bool=false) -> RailWorld:
	var w:=RailWorld.new()
	for i in offsets.size():
		var eid:="R"+str(i)
		w.graph.add_node(eid+"A",Vector3(0,0,offsets[i]))
		w.graph.add_node(eid+"B",Vector3(220,0,offsets[i]))
		w.graph.add_edge(eid,eid+"A",eid+"B",[Vector3(110,0,offsets[i]+12)] if curved else [])
		w.graph.edges[eid].merge({chainage_start=0.0,chainage_end=220.0})
	return w

func clear_of_segments(w: RailWorld,plan: Dictionary) -> bool:
	for post: Vector3 in plan.posts:
		for edge in w.graph.edges.values():
			for i in range(1,edge.points.size()):
				var a:=Vector2(edge.points[i-1].x,edge.points[i-1].z)
				var b:=Vector2(edge.points[i].x,edge.points[i].z)
				var p:=Vector2(post.x,post.z)
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))<3.0:return false
	return true

func test_double_track_supports_are_outside_both_lines():
	var w:=tracks([0.0,5.3])
	var layout:=Layout.new(w)
	if layout.clearance.clear_point(Vector3(55,0,3.6),3.0):return "Fixture must reproduce the old pillar collision"
	var plan: Dictionary=layout.plans("R0",0,220,Vector3.ZERO)[1]
	return plan.posts.size()==2 and plan.posts[0].z<0 and plan.posts[1].z>5.3 and clear_of_segments(w,plan)

func test_curved_parallel_track_supports_clear_actual_segments():
	var w:=tracks([0.0,4.8,10.4],true)
	var layout:=Layout.new(w)
	for plan in layout.plans("R0",0,w.graph.edges.R0.length,Vector3.ZERO):
		if not clear_of_segments(w,plan):return "Pillar inside curved track clearance"
	return true

func test_shared_yard_gantry_clears_tracks_and_outer_platforms():
	var w:=tracks([0.0,5.3,11.0,16.3,25.0,30.3])
	w.stations=[{s=110.0,platform_tracks=["R0","R5"],platform_details={
		R0={platform_width=8.0,platform_side=-1},R5={platform_width=7.0,platform_side=1}}}]
	var plan: Dictionary=Layout.new(w).plans("R0",0,220,Vector3.ZERO)[1]
	return plan.portal and plan.posts[0].z<-10 and plan.posts[1].z>39 and clear_of_segments(w,plan)

func test_chunk_and_parallel_road_boundaries_do_not_duplicate_supports():
	var w:=tracks([0.0,5.3])
	var layout:=Layout.new(w)
	var chains:=[]
	for eid in w.graph.edges:
		for limits in [[0.0,55.0],[55.0,110.0],[110.0,220.0]]:
			for plan in layout.plans(eid,limits[0],limits[1],Vector3.ZERO):
				if plan.chainage in chains:return "Duplicate mast row"
				chains.append(plan.chainage)
	var expected:=[]
	for row in layout.rows:
		if row<220.0:expected.append(row)
	return chains==expected and expected.size()>=4

func test_yard_support_row_avoids_the_passenger_footbridge():
	var w:=tracks([0.0,5.3,11.0])
	w.stations=[{s=50.0,through_halt=false,platform_tracks=[]}]
	var plans: Array=Layout.new(w).plans("R0",0,220,Vector3.ZERO)
	return plans.size()==4 and plans.all(func(p):return absf(p.chainage-110)>5)

func test_shifted_support_belongs_to_its_actual_chunk():
	var w:=tracks([0.0,5.3,11.0])
	w.stations=[{s=50.0,through_halt=false,platform_tracks=[]}]
	var layout:=Layout.new(w)
	var before: Array=layout.plans("R0",0,115,Vector3.ZERO).map(func(p):return p.chainage)
	var after: Array=layout.plans("R0",115,220,Vector3.ZERO).map(func(p):return p.chainage)
	if before.any(func(c):return c>=115) or after.any(func(c):return c<115):return "Support drawn by the wrong chunk"
	var expected:=[]
	for row in layout.rows:
		if row<220.0:expected.append(row)
	return before+after==expected

func test_every_registration_touches_its_contact_and_messenger():
	var w:=tracks([0.0,5.3,11.0],true)
	w.stations=[{s=50.0,through_halt=false,platform_tracks=[]}]
	var layout:=Layout.new(w)
	for support in layout.plans("R0",0,w.graph.edges.R0.length,Vector3.ZERO):
		for anchor in support.anchors:
			var contacts:=[];var messengers:=[]
			for eid in w.graph.edges:
				for span in layout.wire_spans(eid,0,w.graph.edges[eid].length,Vector3.ZERO):
					contacts.append_array(span.contacts);messengers.append_array(span.messengers)
			if not contacts.any(func(p):return p.distance_to(anchor.contact)<.0001):return "Registration misses contact"
			if not messengers.any(func(p):return p.distance_to(anchor.contact+Vector3.UP)<.0001):return "Suspension misses messenger"
	return true

func test_non_grid_edge_join_has_no_contact_or_messenger_gap():
	var w:=RailWorld.new()
	w.graph.add_node("a",Vector3.ZERO);w.graph.add_node("b",Vector3(103,0,0));w.graph.add_node("c",Vector3(220,1,7))
	w.graph.add_edge("first","a","b");w.graph.add_edge("next","b","c")
	w.graph.edges.first.merge({chainage_start=13.0,chainage_end=116.0})
	w.graph.edges.next.merge({chainage_start=116.0,chainage_end=233.0})
	var layout:=Layout.new(w)
	var a: Array=layout.wire_spans("first",0,w.graph.edges.first.length,Vector3.ZERO)
	var b: Array=layout.wire_spans("next",0,w.graph.edges.next.length,Vector3.ZERO)
	return a[-1].contacts[-1].distance_to(b[0].contacts[0])<.0001 and a[-1].messengers[-1].distance_to(b[0].messengers[0])<.0001

func test_partial_chunks_cover_wire_once_with_identical_join():
	var w:=tracks([0.0],true);var layout:=Layout.new(w)
	var length: float=w.graph.edges.R0.length
	var whole: Array=layout.wire_spans("R0",0,length,Vector3.ZERO)
	var a: Array=layout.wire_spans("R0",0,83.4,Vector3.ZERO)
	var b: Array=layout.wire_spans("R0",83.4,length,Vector3.ZERO)
	if a[-1].contacts[-1].distance_to(b[0].contacts[0])>.0001:return "Chunk contact seam"
	if a[-1].messengers[-1].distance_to(b[0].messengers[0])>.0001:return "Chunk messenger seam"
	var count:=0;var expected:=0
	for span in a+b:count+=span.droppers.size()
	for span in whole:expected+=span.droppers.size()
	return count==expected and a[0].start==whole[0].start and b[-1].end==whole[-1].end

func test_wire_shadow_proxy_is_invisible_and_does_not_double_cast():
	var batch=preload("res://game/geographic_mesh.gd").new()
	batch.beam("wire",Vector3.ZERO,Vector3(55,0,0),.012)
	batch.beam("wire_shadow",Vector3.ZERO,Vector3(55,0,0),.04)
	var holder:=Node3D.new()
	batch.finish(holder,{wire=StandardMaterial3D.new()},"OHE")
	var visible_wire: MeshInstance3D=holder.get_node("OHE_wire")
	var caster: MeshInstance3D=holder.get_node("OHE_wire_shadow")
	var good:=visible_wire.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	good=good and absf(visible_wire.mesh.get_aabb().size.y-.012)<.0001 and absf(caster.mesh.get_aabb().size.y-.04)<.0001
	holder.free()
	return good

func test_wide_platforms_use_supported_portals_instead_of_oversized_arms():
	for offsets in [[0.0],[0.0,5.3]]:
		var w:=tracks(offsets)
		var last: String="R"+str(offsets.size()-1)
		w.stations=[{s=110.0,platform_tracks=[last],platform_details={last:{platform_width=12.0,platform_side=1}}}]
		var plan: Dictionary=Layout.new(w).plans("R0",0,220,Vector3.ZERO)[1]
		if not plan.portal or plan.posts.size()!=2 or not clear_of_segments(w,plan):return "Wide platform has an unsupported cantilever"
	return true

func arc(radius: float,length: float,offsets: Array=[0.0]) -> RailWorld:
	var w:=RailWorld.new()
	for i in offsets.size():
		var r: float=radius-offsets[i]
		var eid:="C"+str(i)
		var pts:=[]
		var s:=0.0
		while s<=length+.01:
			var angle:=s/radius
			pts.append(Vector3(r*sin(angle),0,radius-r*cos(angle)))
			s+=5.0
		w.graph.add_node(eid+"A",pts[0]);w.graph.add_node(eid+"B",pts[-1])
		w.graph.add_edge(eid,eid+"A",eid+"B",pts.slice(1,pts.size()-1))
		w.graph.edges[eid].merge({chainage_start=0.0,chainage_end=length})
	return w

func _contact_offsets(w: RailWorld,layout) -> float:
	var worst:=0.0
	for eid in w.graph.edges:
		for span in layout.wire_spans(eid,0,w.graph.edges[eid].length,Vector3.ZERO):
			if span.kind!="run":continue
			for j in span.contacts.size():
				var track: Vector3=layout.at_chainage(eid,span.chains[j],Vector3.ZERO)
				worst=maxf(worst,Vector2(track.x-span.contacts[j].x,track.z-span.contacts[j].z).length())
	return worst

func test_contact_wire_stays_over_a_sharp_curve():
	for radius in [250.0,600.0,1500.0]:
		var w:=arc(radius,900.0,[0.0,5.3])
		var layout:=Layout.new(w)
		var worst:=_contact_offsets(w,layout)
		if worst>.42:return "R%d m: contact wire %.2f m off the track" % [radius,worst]
	return true

func test_spans_shorten_on_curves_in_ir_steps():
	var straight:=Layout.new(tracks([0.0]))
	if straight.rows[1]-straight.rows[0]!=72.0:return "Straight span %s, not 72 m" % (straight.rows[1]-straight.rows[0])
	var curve:=Layout.new(arc(250.0,900.0))
	var span: float=curve.rows[3]-curve.rows[2]
	if span>40.5 or span<27.0 or fmod(span,4.5)>.001:return "R250 span %s m" % span
	return true

func test_stagger_zigzags_on_straight_track():
	var w:=tracks([0.0],false)
	w.graph.add_node("LA",Vector3(220,0,0));w.graph.add_node("LB",Vector3(1000,0,0))
	w.graph.add_edge("long","LA","LB");w.graph.edges.long.merge({chainage_start=220.0,chainage_end=1000.0})
	var layout:=Layout.new(w)
	var last:=0.0
	for k in range(5,9):
		var side: float=layout.attachment("long",layout.rows[k],k,Vector3.ZERO).z
		if absf(absf(side)-.2)>.01 or side*last>0:return "Stagger %s after %s" % [side,last]
		last=side
	return true

func test_tension_lengths_end_in_overlaps_with_weight_anchors():
	var w:=RailWorld.new()
	for i in 2:
		var z:=i*5.3
		w.graph.add_node("A"+str(i),Vector3(0,0,z));w.graph.add_node("B"+str(i),Vector3(4000,0,z))
		w.graph.add_edge("L"+str(i),"A"+str(i),"B"+str(i))
		w.graph.edges["L"+str(i)].merge({chainage_start=0.0,chainage_end=4000.0})
	var layout:=Layout.new(w)
	if layout.overlaps.size()<4:return "No overlap in 4 km"
	var first: int=layout.overlaps.keys().min()
	var terminations:=0;var doubles:=0
	for i in 4:
		var plan: Dictionary=layout._support("L0",layout.rows[first+i],Vector3.ZERO,false)
		for anchor in plan.anchors:
			if anchor.has("terminate"):terminations+=1
			if anchor.has("extra"):doubles+=1
	if terminations!=4 or doubles!=4:return "Overlap fittings %d anchors, %d double registrations" % [terminations,doubles]
	var spans: Array=layout.wire_spans("L0",layout.rows[first]+1,layout.rows[first+3]-1,Vector3.ZERO)
	var out:=spans.filter(func(s):return s.kind=="out")
	var middle:=spans.filter(func(s):return s.kind=="run" and s.start>layout.rows[first+1]-.01 and s.end<layout.rows[first+2]+.01)
	if out.size()!=2 or middle.size()!=2:return "Overlap wires: %d out of running, %d in the middle span" % [out.size(),middle.size()]
	var gap: float=middle[0].contacts[4].distance_to(middle[1].contacts[4])
	return true if gap>.3 and gap<.6 else "Overlap wires %.2f m apart" % gap

func test_supports_keep_out_of_a_road_overbridge():
	var w:=tracks([0.0,5.3])
	w.graph.edges.R0.chainage_end=600.0;w.graph.edges.R1.chainage_end=600.0
	for eid in ["R0","R1"]:
		w.graph.nodes[eid+"B"].pos.x=600.0
		w.graph.edges[eid].points[-1].x=600.0
		w.graph.edges[eid].cum[-1]=600.0;w.graph.edges[eid].length=600.0
	var layout:=Layout.new(w)
	# A 30 degree skewed deck 10 m over the rails, crossing at x=150.
	var a:=Vector2(150-60*cos(PI/6),-60*sin(PI/6));var b:=Vector2(150+60*cos(PI/6),60*sin(PI/6))
	layout._index_deck(a,b,10.0,10.0)
	layout.rows=PackedFloat64Array();layout.soffit={};layout._build_rows()
	for plan in layout.plans("R0",0,600,Vector3.ZERO):
		if plan.get("soffit",false):continue
		if not layout._clear_of_decks(plan,Vector3.ZERO):return "Support at %s enters the deck" % plan.chainage
	return true
