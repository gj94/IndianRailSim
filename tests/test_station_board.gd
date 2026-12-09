extends RefCounted
const Board := preload("res://game/station_board.gd")
const Pack := preload("res://sim/service_pack.gd")
const Clock := preload("res://sim/world_clock.gd")
static var _world = null

func world():
	if _world==null:
		var pack=JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))
		var built: Dictionary=Pack.build(pack)
		assert(built.ok,built.reason)
		_world=built.world
	return _world

func test_departures_list_booked_services_with_platform_and_destination():
	var w=world()
	var now:=Clock.parse_time("05:50")
	var rows:=Board.rows(w,"ERS","departures",now)
	var k1: Array=rows.filter(func(r):return r.id=="K1")
	if k1.is_empty():return "K1 missing from the Ernakulam departures"
	var row: Dictionary=k1[0]
	var st:=Board.station(w,"ERS")
	if row.platform!=st.platform_tracks.find("ERS_P3")+1:return "Wrong platform %d" % row.platform
	if row.other!="Nagercoil Junction":return "Destination "+row.other
	if row.status!="On time" or Board.hhmm(row.expected)!=Board.hhmm(w.trains.K1.timetable.planned_departure(0)):return "Status %s %s" % [row.status,Board.hhmm(row.expected)]
	if row.calls.is_empty() or row.calls[0].name!="Kumbalam":return "Calling points should start at Kumbalam"
	for k in range(1,rows.size()):
		if rows[k].expected<rows[k-1].expected:return "Board not in time order"
	if rows.any(func(r):return r.booked-now>Board.HORIZON):return "Row beyond the look-ahead"
	return true

func test_terminating_trains_only_arrive_and_originating_trains_only_depart():
	var w=world()
	var now:=Clock.parse_time("12:00")
	for kind in ["departures","arrivals"]:
		for r in Board.rows(w,"ERS",kind,now):
			var tt=Board.schedule(w.trains[r.id])
			if kind=="departures" and r.stop==tt.stops.size()-1:return r.id+" terminates but is listed as a departure"
			if kind=="arrivals" and r.stop==0:return r.id+" starts here but is listed as an arrival"
	if Board.rows(w,"ERS","arrivals",now).is_empty():return "No arrivals at Ernakulam around noon"
	return true

func test_overdue_train_shows_its_lateness_and_platform_filter_narrows():
	var w=world()
	var t: Train=w.trains.K1
	var now: float=t.timetable.planned_departure(0)+10*60
	var row: Dictionary=Board.rows(w,"ERS","departures",now).filter(func(r):return r.id=="K1")[0]
	if row.status!="Late 10 min":return "Status "+row.status
	if absf(row.expected-now)>1:return "Expected time should be now"
	if row.calls[0].expected-row.calls[0].booked<599:return "Calling points should carry the delay"
	var only: Array=Board.rows(w,"ERS","departures",now,row.platform)
	if only.is_empty() or only.any(func(r):return r.platform!=row.platform):return "Platform filter"
	return true

func test_departed_train_drops_off_after_a_short_hold():
	var w=world()
	var t: Train=w.trains.K1
	var tt=t.timetable
	var gone: float=tt.planned_departure(0)+30
	tt.actual_departures[0]=gone
	tt.index=1;tt.at_stop=false
	var shown: Array=Board.rows(w,"ERS","departures",gone+30).filter(func(r):return r.id=="K1")
	var later: Array=Board.rows(w,"ERS","departures",gone+Board.DEPARTED_HOLD+5).filter(func(r):return r.id=="K1")
	tt.actual_departures[0]=-1.0;tt.index=0;tt.at_stop=true
	if shown.is_empty() or shown[0].status!="Departed":return "Just-departed train should read Departed"
	if not later.is_empty():return "Departed train should drop off the board"
	return true

func test_screens_hang_between_shelter_columns_on_every_sheltered_platform():
	var w=world()
	var Screens:=preload("res://game/station_board_screens.gd")
	for st in w.stations:
		var sites: Array=Screens.sites(w.graph,st,Vector3.ZERO)
		if st.code=="VRLR":
			if not sites.is_empty():return "VRLR has authored shelters and no screens"
			continue
		if sites.is_empty():return "No departure screens at "+st.code
		for site in sites:
			var s: float=site.s
			var mid: float=w.graph.edges[site.road].length*.5
			var first:=ceilf(mid-(48.0 if st.get("through_halt",false) else 180.0))
			if absf(fposmod(s-first,12.0)-6.0)>1.0:return "%s screen at %.1f m is on a shelter column" % [st.code,s]
	return true

## Each screen names the platforms of the surface it hangs over (an island: both).
func test_each_screen_knows_its_own_platforms():
	var w=world()
	var Screens:=preload("res://game/station_board_screens.gd")
	for st in w.stations:
		var groups: Array=Screens.groups(st)
		# (A road with a face on each side and one number is on two surfaces: Kozhikode's 4.)
		for group in groups:
			var g: Array=group.numbers
			if g.is_empty() or g.size()>2:return "%s: a platform surface serves %s" % [st.code,str(g)]
			if group.rows.is_empty():return "%s: no board rows for platforms %s" % [st.code,str(g)]
		for site in Screens.sites(w.graph,st,Vector3.ZERO):
			if site.group<0 or site.group>=groups.size():return "%s: a screen has no platform group" % st.code
			if Board.platform_number(st,site.road) not in groups[site.group].rows:return "%s: the screen over %s is given platforms %s" % [st.code,site.road,str(groups[site.group])]
	return true
