extends RefCounted
## Service browser: the traffic-count sorts and starting in the depot
## (persistence/service_facts.gd, game/depot_start.gd, game/launch.gd).
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_first_of_the_day_at_alappuzha_starts_on_its_depot_road", "test_k1_depot_start_brings_the_rake_out_behind_a_red_signal", "test_new_lines_depot_starts", "test_single_line_depot_start"]
const Facts:=preload("res://persistence/service_facts.gd")
const Briefing:=preload("res://persistence/service_briefing.gd")
const Starts:=preload("res://persistence/service_starts.gd")
const Days:=preload("res://persistence/operating_days.gd")
const DepotStart:=preload("res://game/depot_start.gd")

func fixture() -> Dictionary:
	return {version=1,engine="x",start_sha256="current",services={
		A={traffic=5,crossings=3,overtakes=2,overtaken=0,depot={road="X_DEPOT_ROAD1",platform="X_P2",spawned=600.0}},
		B={traffic=1,crossings=0,overtakes=0,overtaken=1}}}

func test_facts_reject_stale_and_inconsistent_files():
	var facts:=Facts.validate(fixture(),"current")
	if facts.size()!=2 or facts.A.depot.road!="X_DEPOT_ROAD1" or facts.B.has("depot") or facts.A.overtakes!=2:return "Valid facts misread"
	if not Facts.validate(fixture(),"stale").is_empty():return "Facts of another catalogue accepted"
	var data:=fixture();data.services.A.traffic=6
	if not Facts.validate(data,"current").is_empty():return "Traffic that is not crossings plus overtakes accepted"
	data=fixture();data.services.B.overtaken=-1
	if not Facts.validate(data,"current").is_empty():return "Negative count accepted"
	data=fixture();data.services.A.depot.spawned=NAN
	if not Facts.validate(data,"current").is_empty():return "Invalid depot time accepted"
	return Facts.validate(null,"current").is_empty() and Facts.catalogue("res://.local/no-such-day/starts").is_empty()

func test_count_sorts_put_the_most_first_then_by_departure():
	var rows:=[{id="B",name="B",average_kmh=50,departure=900,traffic=4,overtakes=1,overtaken=0},
		{id="A",name="A",average_kmh=50,departure=900,traffic=4,overtakes=0,overtaken=2},
		{id="C",name="C",average_kmh=70,departure=800,traffic=9,overtakes=1,overtaken=0}]
	var ids:=func(mode: int):return Briefing.ordered(rows,mode).map(func(r):return r.id)
	if ids.call(4)!=["C","A","B"]:return "Traffic sort %s" % [ids.call(4)]
	if ids.call(5)!=["C","B","A"]:return "Overtakes sort %s" % [ids.call(5)]
	if ids.call(6)!=["A","C","B"]:return "Overtaken sort %s" % [ids.call(6)]
	return rows[0].id=="B"

func test_browser_labels_counts_and_skips_sorts_it_cannot_offer():
	var Launch:=preload("res://game/launch.gd")
	if Launch.SORTS.size()!=7 or Launch.COUNT_SORTS.size()!=3:return "Sorts missing"
	var row:={traffic=41,overtakes=1,overtaken=3}
	if Launch.count_text(4,row)!="41 met" or Launch.count_text(5,row)!="1 overtake" or Launch.count_text(6,row)!="3 overtaken":return "Row counts"
	var browser=Launch.new()
	var without: Array=[browser.next_sort(0),browser.next_sort(3)]
	browser.facts={A={}}
	var with: Array=[browser.next_sort(3),browser.next_sort(6)]
	browser.free()
	return without==[1,0] and with==[4,0]

func test_states_before_a_depot_start_are_the_earlier_ones_latest_first():
	var states:=[{clock=0},{clock=300},{clock=600},{clock=900}]
	var clocks:=func(spawned: float):return DepotStart.states_before(states,spawned).map(func(s):return s.clock)
	return clocks.call(600.0)==[300,0] and clocks.call(601.0)==[600,300,0] and clocks.call(0.0)==[]

## A rake is out on its depot road before its booked departure. Now and then a full yard makes one
## late: at most one in a hundred of a day's, and none by more than this. (The day of R121 has one,
## 14 s late at Thiruvananthapuram; R101's had five, by up to 24 minutes.)
const LATE_RAKES_IN_A_HUNDRED:=1.0
const LATE_BY:=300.0

func test_shipped_facts_cover_every_service_and_depot_starts_leave_from_stations():
	var day:=Days.definition("round_the_clock")
	var starts:=Starts.catalogue(day.starts)
	if not starts.ok:return starts.reason
	var facts:=Facts.catalogue(day.starts)
	if facts.size()!=starts.data.services.size():return "service-traffic.json missing or stale for the installed day (node tools/service-traffic.mjs)"
	var depots:=0;var late:=[]
	for row in starts.data.services:
		if not facts.has(row.id):return row.id+" has no facts"
		if not facts[row.id].has("depot"):continue
		depots+=1
		if row.calls[0].has("boundary"):return row.id+" enters from beyond the map yet has a depot start"
		var behind: float=facts[row.id].depot.spawned-row.departure
		if behind>=0.0:late.append("%s %.0f s" % [row.id,behind])
		if behind>LATE_BY:return "%s: rake out %.0f s after its departure" % [row.id,behind]
	if late.size()>ceilf(depots*LATE_RAKES_IN_A_HUNDRED/100.0):return "Rakes out after their departure: "+", ".join(late)
	return depots>200 and facts.K1.has("depot") and facts.K1.traffic>0

## The real thing: the made day run on from a five-minute state puts the rake on its
## depot road, behind a red exit signal, as the baseline did. K1 (Ernakulam), the first
## of the day at Alappuzha, one at Thiruvananthapuram's depot whose way out crosses a
## single line, and at Madurai and Tirunelveli once trains start there.
func depot_start(id: String):
	# The installed day runs on the railway with the five further lines on.
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var day:=Days.definition("round_the_clock")
	var starts:=Starts.catalogue(day.starts)
	if not starts.ok:return starts.reason
	var facts:=Facts.catalogue(day.starts)
	if not facts.has(id) or not facts[id].has("depot"):return "No depot start for "+id
	var depot: Dictionary=facts[id].depot
	var row: Dictionary=starts.data.services.filter(func(r):return r.id==id)[0]
	var result:=DepotStart.prepare(id,depot,float(row.departure),day)
	if not result.ok:return result.reason
	var w: RailWorld=result.world;var t: Train=w.trains[id]
	if t.path[0].edge!=depot.road:return "%s came out on %s, the baseline on %s" % [id,t.path[0].edge,depot.road]
	# The audit notes the rake at its next two-second sample.
	if w.clock_seconds()>depot.spawned+.01 or w.clock_seconds()<depot.spawned-2.01:return "Rake out at %.1f, baseline %.1f" % [w.clock_seconds(),depot.spawned]
	if t.speed>.01:return "Rake already moving"
	var exit: Dictionary=w.signals.get(t.path[0].edge+"-X",{})
	if exit.is_empty() or exit.cleared:return "Exit signal not red"
	Starts.select(w,id)
	return not t.automatic and w.dispatcher().manual_service==id and t.timetable.index==0 and not t.timetable.at_stop and t.controller==-1.0

func test_k1_depot_start_brings_the_rake_out_behind_a_red_signal():
	return depot_start("K1")

## The day's first service out of a yard ("" when none starts there).
func first_from(yard: String) -> String:
	var day:=Days.definition("round_the_clock")
	var starts:=Starts.catalogue(day.starts);var facts:=Facts.catalogue(day.starts)
	if not starts.ok:return ""
	var rows: Array=starts.data.services.filter(func(r):return facts.has(r.id) and facts[r.id].has("depot") and str(facts[r.id].depot.road).begins_with(yard))
	rows.sort_custom(func(a,b):return a.departure<b.departure)
	return "" if rows.is_empty() else str(rows[0].id)

func test_first_of_the_day_at_alappuzha_starts_on_its_depot_road():
	return depot_start(first_from("ALLP_DEPOT"))

func test_single_line_depot_start():
	return depot_start(first_from("TVC_DEPOT_RM"))

func test_new_lines_depot_starts():
	for yard in ["MDU_DEPOT","TEN_DEPOT"]:
		var id:=first_from(yard)
		if id.is_empty():continue # (the day of R121 has no train there)
		var result=depot_start(id)
		if result is String or result!=true:return "%s: %s" % [id,result]
	return true
