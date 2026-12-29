extends SceneTree
## Serial operating-day rehearsal: starts, timeline and traffic share one replay.
## Outputs stay in the requested staging folder until all validation passes.
const Pack:=preload("res://sim/service_pack.gd")
const Starts:=preload("res://persistence/service_starts.gd")
const Snapshot:=preload("res://sim/world_snapshot.gd")
const Times:=preload("res://persistence/railway_times.gd")
const Depot:=preload("res://sim/depot_workings.gd")
const Observer:=preload("res://tools/record_service_traffic.gd")
var pack_path:="res://art/timetables/kerala-coast-intensive.json"
var output:="res://.local/intensive-candidate"
var snapshots:=false
## With --defer-verify the run only writes each saved state. Proving that it
## restores to the same state (a fresh railway each time, about 7 s on the
## Kozhikode map, 544 times a day) is left to tools/verify-checkpoints.mjs,
## which does it afterwards in parallel. `verify-pending.json` marks the
## folder until then, and the installer refuses a folder that still has it.
var defer_verify:=false
var delay:=0.0
var delay_service:="K1"
var delay_at:=0.0
var standard:=false
var predictive:=false
var network:=false
## Lively policy (24 Nov 2026): long category-dependent sidelining waits are
## expected; only stalls far beyond a category's hold budget stop the run.
var lively:=false
## Shortest stand that stops a run as a stall (seconds). 45 minutes by default;
## --stall-floor raises it where a long stand is known not to be a deadlock.
var stall_floor:=2700.0
var disabled_rules:=[]
var enabled_rules:=[]
var dispatch_interval:=-1.0
var driver_slices:=-1
## --save-at=08:00,13:00,18:00: the world's state at those clocks only, in
## <output>/at/T<seconds>.bin, for timing the step from (tools/compare_state_hash.gd
## --dir). Not a prepared day: no catalogue, no restore check.
var save_at:=[]
var call_waits:={}
var signal_waits:={}
## Resume (24 Nov 2026): continue from an earlier run's saved state instead of
## midnight. Trains not yet started take the new pack's definitions.
var resume_from:=""
var resume_at:=-1.0
var resume_side:={}
var metrics:={}
var pending:={}
var maximum_wait:=0.0
var peak:=0
var raw: FileAccess
## Saved states written off the simulation thread (tools/checkpoint_writer.gd), with
## --snapshots --defer-verify; --no-writer writes them here as before.
var writer=null
var use_writer:=true
## Snapshot.capture's cache (as the game's autosave): a train that is not running and has
## not changed since the last capture is not copied again. Equal value for value
## (tests/test_snapshot_cache.gd); --no-capture-cache turns it off.
var capture_cache:={}
var use_capture_cache:=true
var capture_usec:=0
var write_usec:=0

func _initialize() -> void:call_deferred("run")

func json_file(path: String, value) -> void:
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(value,"\t"))

## The world as it is now, for a saved state.
func capture(w: RailWorld) -> Dictionary:
	var began:=Time.get_ticks_usec()
	var state:=Snapshot.capture(w,{},capture_cache if use_capture_cache else null)
	capture_usec+=Time.get_ticks_usec()-began
	return state

## A saved state to disk: handed to the writer (its checksum comes later, "" here), or
## written now. The caller never touches `state` again.
func save_state(path: String, state: Dictionary) -> String:
	if writer!=null:
		writer.state(path,state)
		return ""
	var began:=Time.get_ticks_usec()
	var digest:=write_state(path,state)
	write_usec+=Time.get_ticks_usec()-began
	return digest

## The departure catalogue so far (rewritten after each start, as a run stopped part way leaves it).
func catalogue_file(catalogue: Dictionary) -> void:
	var path:=output+"/starts/catalogue.json"
	if writer==null:
		json_file(path,catalogue)
		return
	var copy:=catalogue.duplicate(true)
	writer.ordered("json",path,copy,[[copy.services,output+"/starts"]])

## Writes what the writer still holds and fills the checksums into the rows. False if a write failed.
func finish_writing(catalogue: Dictionary, timeline: Dictionary) -> bool:
	if writer==null:return true
	var failed: String=writer.finish()
	if not failed.is_empty():
		printerr(failed)
		return false
	for row: Dictionary in catalogue.services:
		if str(row.get("sha256","")).is_empty():row.sha256=writer.sha(output+"/starts/"+row.file)
	for row: Dictionary in timeline.states:
		if str(row.get("sha256","")).is_empty():row.sha256=writer.sha(output+"/times/"+row.file)
	return true

func stop(code: int) -> void:
	if writer!=null:writer.finish()
	quit(code)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):pack_path=arg.trim_prefix("--pack=")
		elif arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		elif arg=="--snapshots":snapshots=true
		elif arg=="--defer-verify":defer_verify=true
		elif arg=="--standard":standard=true
		elif arg=="--predictive":predictive=true
		elif arg=="--network":network=true
		elif arg=="--lively":lively=true
		elif arg.begins_with("--stall-floor="):stall_floor=maxf(2700.0,float(arg.trim_prefix("--stall-floor=")))
		elif arg.begins_with("--disable-rule="):disabled_rules.append_array(arg.trim_prefix("--disable-rule=").split(","))
		elif arg.begins_with("--enable-rule="):enabled_rules.append_array(arg.trim_prefix("--enable-rule=").split(","))
		elif arg.begins_with("--driver-slices="):driver_slices=int(arg.trim_prefix("--driver-slices="))
		elif arg.begins_with("--dispatch-interval="):dispatch_interval=float(arg.trim_prefix("--dispatch-interval="))
		elif arg.begins_with("--resume-from="):resume_from=arg.trim_prefix("--resume-from=")
		elif arg.begins_with("--resume-at="):resume_at=parse_clock(arg.trim_prefix("--resume-at="))
		elif arg.begins_with("--delay="):delay=float(arg.trim_prefix("--delay="))
		elif arg.begins_with("--delay-at="):delay_at=float(arg.trim_prefix("--delay-at="))
		elif arg.begins_with("--delay-service="):delay_service=arg.trim_prefix("--delay-service=")
		elif arg=="--no-writer":use_writer=false
		elif arg=="--no-capture-cache":use_capture_cache=false
		elif arg.begins_with("--save-at="):
			for clock in arg.trim_prefix("--save-at=").split(","):save_at.append(parse_clock(clock))
	var decoded: Dictionary={ok=true,world=preload("res://sim/layouts/kerala_coast.gd").build_traffic(true)} if standard else Pack.decode(FileAccess.get_file_as_string(pack_path))
	if not decoded.ok:printerr(decoded.reason);quit(1);return
	var w: RailWorld=decoded.world
	if not resume_from.is_empty():
		var resumed:=resume_world(w)
		if not resumed.ok:printerr("Resume: "+resumed.reason);quit(1);return
		w=resumed.world
	if "--watch" in OS.get_cmdline_user_args():
		w.profile_enabled=true
		var watcher:=Thread.new()
		watcher.start(func():
			while true:
				OS.delay_msec(15000)
				printerr("WATCH clock=",w.clock_seconds()," ",w.profile_usec))
	for rule in disabled_rules:
		if not w.dispatcher().rules.has(rule):printerr("Unknown rule "+rule);quit(1);return
		w.dispatcher().rules[rule]=false
	for rule in enabled_rules:
		if not w.dispatcher().rules.has(rule):printerr("Unknown rule "+rule);quit(1);return
		w.dispatcher().rules[rule]=true
	if dispatch_interval>0:w.dispatcher().interval=dispatch_interval
	if driver_slices>0:w.lookahead_reuse_slices=driver_slices
	if not disabled_rules.is_empty() or not enabled_rules.is_empty() or dispatch_interval>0 or driver_slices>0:print("Rules: %s interval %.2f s driver slices %d" % [w.dispatcher().rules,w.dispatcher().interval,w.lookahead_reuse_slices])
	if network!=(w.scenery.get("boundary_network",false)):
		printerr("Network preparation flag must match the actual boundary railway");quit(1);return
	predictive=predictive or w.dispatcher().predictive.enabled
	if predictive and resume_side.is_empty():
		w.dispatcher().predictive.configure(true,false)
		w.dispatcher().predictive.offline_workers=4
	elif predictive:
		# Same execution mode as the original run, keeping its restored plans
		# and refresh time exactly (configure() would discard them).
		w.dispatcher().predictive.asynchronous=false
		w.dispatcher().predictive.offline_workers=4
	for t: Train in w.trains.values():t.automatic=true
	w.dispatcher().manual_service=""
	if not w.trains.has(delay_service):printerr("Unknown delayed train");quit(1);return
	if snapshots and delay>0:printerr("Disturbed runs are audits, never baseline starts");quit(1);return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	for sub in ["starts","times"]:DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.path_join(sub)))
	if snapshots and defer_verify:json_file(output+"/verify-pending.json",{reason="Saved states were written without the restore check. Run tools/verify-checkpoints.mjs on this folder."})
	# The restore check (without --defer-verify) reads each state back at once: written here then.
	if (snapshots and defer_verify or not save_at.is_empty()) and use_writer:writer=preload("res://tools/checkpoint_writer.gd").new()
	var began:=Time.get_ticks_msec()
	var sources:=preload("res://persistence/prepared_sources.gd").collect()
	if not standard:sources[pack_path.trim_prefix("res://")]=FileAccess.get_file_as_string(pack_path).replace("\r\n","\n").sha256_text()
	var catalogue:={version=1,engine=Engine.get_version_info().string,complete=false,services=[],sources=sources,layout_signature=Snapshot.signature(w),dispatcher="predictive" if predictive else "classic"}
	var timeline:={version=1,engine=Engine.get_version_info().string,complete=false,states=[],sources=sources,layout_signature=catalogue.layout_signature,dispatcher=catalogue.dispatcher}
	pending={};metrics={};maximum_wait=0.0;peak=0
	for t: Train in w.trains.values():
		var tt=t.timetable
		pending[t.id]=true
		metrics[t.id]={name=t.service_name,priority=t.dispatch_priority,departure=tt.departure,booked_stops=tt.stops.duplicate(true),wait_seconds=0.0,max_wait_seconds=0.0,current_wait=0.0}
	raw=FileAccess.open(output+"/traffic.jsonl",FileAccess.WRITE)
	var next_snapshot:=w.clock_seconds()
	if not resume_side.is_empty():
		next_snapshot=apply_resume(w,catalogue,timeline)
		if next_snapshot<0:quit(1);return
	var trial:=preload("res://sim/service_trial.gd").new(w)
	var stations:=w.stations.map(func(s):return {code=s.code,name=s.name,s=s.s,half=s.yard_half})
	while not trial.done:
		if snapshots:
			for id in pending.keys():
				var t: Train=w.trains[id]
				if t.lifecycle!="active":continue
				# A rake still coming out of its depot is saved once at its platform.
				if t.depot.get("phase","")=="positioning":continue
				if t.speed>.01 or not t.timetable.at_stop or t.timetable.index!=0:printerr("Missed origin "+id);stop(1);return
				var row:=preload("res://persistence/service_briefing.gd").describe(w,t)
				var formation:=preload("res://sim/stock/ported_stock.gd").formation(t.stock_kind.trim_prefix("ported:"),t.rake_profile)
				row.merge({id=id,name=t.service_name,origin=t.timetable.stops[0].name,destination=t.timetable.stops[-1].name,stock=t.stock_kind.trim_prefix("ported:"),
					departure=t.timetable.departure,start_clock=w.clock_seconds(),duration=t.timetable.planned_arrival(t.timetable.stops.size()-1)-t.timetable.departure,
					stops=t.timetable.stops.size(),cars=formation.size(),file=id+".bin"})
				var state:=capture(w)
				row.sha256=save_state(output+"/starts/"+row.file,state)
				if not defer_verify:
					var restored:=Starts.load_start(row,output+"/starts")
					if not restored.ok or var_to_bytes(Snapshot.capture(restored.world))!=var_to_bytes(state):printerr("Departure restore mismatch "+id);quit(1);return
				catalogue.services.append(row);pending.erase(id)
				catalogue_file(catalogue)
			if w.clock_seconds()>=next_snapshot-.001:
				if not write_time(w,timeline):stop(1);return
				write_side(w,timeline,catalogue)
				next_snapshot+=300
		raw.store_line(JSON.stringify([w.clock_seconds(),Observer.positions(w)]))
		var held: bool=delay>0 and w.time>=delay_at and w.time<delay_at+delay
		w.trains[delay_service].automatic=not held
		if held:w.trains[delay_service].controller=-1
		trial.step()
		observe_station_waits(w,delay_service if held else "")
		observe_starts_and_shunts(w)
		while not save_at.is_empty() and w.clock_seconds()>=float(save_at[0])-.001:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.path_join("at")))
			save_state(output+"/at/T%06d.bin" % roundi(float(save_at[0])),capture(w));save_at.pop_front()
		peak=maxi(peak,w.active_trains().size())
		for t: Train in w.active_trains():
			var m: Dictionary=metrics[t.id]
			var waiting: bool=not t.service_complete and t.speed<.1 and (not t.timetable.at_stop or w.clock_seconds()>t.timetable.release_time()+2) and not (held and t.id==delay_service) and not before_service(w,t)
			m.current_wait=m.current_wait+2 if waiting else 0.0
			if waiting:m.wait_seconds+=2
			m.max_wait_seconds=maxf(m.max_wait_seconds,m.current_wait);maximum_wait=maxf(maximum_wait,m.current_wait)
			var stall_limit:=stall_seconds(t)
			if m.current_wait>stall_limit:trial.done=true;trial.ok=false;trial.report="Wait exceeded %d minutes: %s" % [roundi(stall_limit/60),t.id]
		if trial.ticks%300==0:
			raw.flush()
			print("%s complete=%d/%d peak=%d max_wait=%.1fm wall=%.1fs" % [w.clock_text(),w.trains.values().filter(func(t):return Depot.finished(w,t)).size(),w.trains.size(),peak,maximum_wait/60,(Time.get_ticks_msec()-began)*.001])
			if snapshots or not save_at.is_empty():
				var stats: Dictionary=writer.stats() if writer!=null else {written=-1,work_usec=write_usec,waited_usec=0}
				print("CHECKPOINTS capture=%.1fs write=%.1fs waited=%.1fs written=%d" % [capture_usec*1e-6,stats.work_usec*1e-6,stats.waited_usec*1e-6,stats.written])
			var waiting:=w.active_trains().filter(func(t):return metrics[t.id].current_wait>180).map(func(t):return {id=t.id,road=t.path[0].edge,wait=metrics[t.id].current_wait,reason=w.dispatcher().states.get(t.id,{}).get("reason",t.status)})
			if not waiting.is_empty():print("WAITS "+JSON.stringify(waiting))
	var finished: int=w.trains.values().filter(func(t):return Depot.finished(w,t)).size()
	if trial.ok:
		var final_clock:=ceili(w.clock_seconds()/300)*300
		while w.clock_seconds()<final_clock-.001:
			raw.store_line(JSON.stringify([w.clock_seconds(),Observer.positions(w)]))
			w.step(minf(2,final_clock-w.clock_seconds()))
		if snapshots and not write_time(w,timeline):stop(1);return
	if not finish_writing(catalogue,timeline):quit(1);return
	raw.store_line(JSON.stringify([w.clock_seconds(),Observer.positions(w)]));raw.close()
	for t: Train in w.trains.values():
		var tt=t.completed_timetable if t.completed_timetable!=null else t.timetable
		metrics[t.id].actual_arrivals=tt.actual_arrivals
		metrics[t.id].actual_departures=tt.actual_departures
		metrics[t.id].stabled=Depot.finished(w,t)
		if network:
			metrics[t.id].terminal_kind="boundary_exit" if t.lifecycle=="exited" else "depot"
			metrics[t.id].journey=t.journey.duplicate(true)
		metrics[t.id].arrival_delay=maxf(0,tt.actual_arrivals[-1]-tt.planned_arrival(tt.stops.size()-1)) if t.service_complete else -1
	var wait_quality:=preload("res://tools/wait_quality.gd").summarize(call_waits.values()+signal_waits.values())
	var station_quality:=preload("res://tools/wait_quality.gd").summarize(call_waits.values())
	var longest_station:=0.0;var over_budget:=[]
	for row in call_waits.values():
		longest_station=maxf(longest_station,row.seconds)
		if row.seconds>600:over_budget.append(row)
	over_budget.sort_custom(func(a,b):return a.seconds>b.seconds)
	var strict_ok: bool=maximum_wait<2700 and wait_quality.ok and station_quality.ok
	var audit:={ok=trial.ok and w.events.is_empty() and (lively or strict_ok),wait_policy="lively" if lively else "strict",strict_wait_ok=strict_ok,report=trial.report,maximum_wait=maximum_wait,
		wall_seconds=(Time.get_ticks_msec()-began)*.001,clock=w.clock_seconds(),events=w.events,finished=finished,total=w.trains.size(),peak_active=peak,
		pack_sha256="" if standard else FileAccess.get_sha256(pack_path),operating_day="network" if network else ("standard" if standard else "intensive"),
		dispatcher="predictive" if predictive else "classic",
		delay=delay,delay_service=delay_service,delay_at=delay_at,
		wait_quality=wait_quality,station_wait_quality=station_quality,maximum_station_wait=longest_station,over_ten_minute_calls=over_budget}
	audit.starts=summarize_starts(w)
	json_file(output+"/audit.json",{audit=audit,services=metrics,stations=stations,history=w.dispatch_history,station_waits=call_waits.values(),signal_waits=signal_waits.values(),sources=sources})
	if snapshots:
		catalogue.services.sort_custom(func(a,b):return a.departure<b.departure if a.departure!=b.departure else a.id<b.id)
		catalogue.audit=audit;catalogue.complete=audit.ok and pending.is_empty()
		json_file(output+"/starts/catalogue.json",catalogue)
		timeline.departure_catalogue_sha256=FileAccess.get_sha256(output+"/starts/catalogue.json")
		timeline.complete=catalogue.complete
		timeline.audit={ok=timeline.complete,states=timeline.states.size(),round_trips=timeline.states.size(),events=w.events}
		json_file(output+"/times/catalogue.json",timeline)
	if not audit.ok:
		FileAccess.open(output+"/failure.bin",FileAccess.WRITE).store_var(Snapshot.capture(w))
	# Which simulation path ran (docs/native-core-brief.md): --native-core after `--`.
	print("NATIVE flag=%s mirror=%s verify=%s mismatches=%d" % [RailWorld.native_core,w._core!=null,RailWorld.verify_native,RailWorld.native_mismatches])
	# Shunting moves through a headshunt made in this run (sim/shunt.gd, docs/yards.md).
	var shunts: Array=preload("res://sim/shunt.gd").made
	if not shunts.is_empty():
		var tally:={}
		for row in shunts:tally[row[1]+" "+row[2]]=int(tally.get(row[1]+" "+row[2],0))+1
		print("SHUNTS "+JSON.stringify(tally))
		for row in shunts:print("SHUNT %s %s %s %s %s %s" % [preload("res://sim/world_clock.gd").format_time(row[0]),row[1],row[2],row[3],row[4],row[5]])
	# What the way-out check did (sim/way_out.gd): questions, cost, and each move it refused.
	var way_out=w.dispatcher()._planner.way_out
	print("WAY OUT "+JSON.stringify(way_out.stats))
	for note in way_out.refusals:print("REFUSED %s %s-%s stuck %s" % [note,preload("res://sim/world_clock.gd").format_time(way_out.refusals[note][0]),preload("res://sim/world_clock.gd").format_time(way_out.refusals[note][1]),way_out.refusals[note][2]])
	print("AUDIT "+JSON.stringify(audit));quit(0 if audit.ok else 1)

func write_state(path: String, state: Dictionary) -> String:
	var f:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	f.store_var(state);f.close()
	return FileAccess.get_sha256(path)

func write_time(w: RailWorld, timeline: Dictionary) -> bool:
	var id:="T%06d" % roundi(w.clock_seconds())
	var row:={id=id,file=id+".bin",clock=float(roundi(w.clock_seconds())),active=Times.available(w).size()}
	var state:=capture(w)
	row.sha256=save_state(output+"/times/"+row.file,state)
	if not defer_verify:
		var restored:=Times.load_state(row,output+"/times")
		if not restored.ok or var_to_bytes(Snapshot.capture(restored.world))!=var_to_bytes(state):printerr("Timeline restore mismatch "+id+": "+restored.get("reason","state differs"));return false
	timeline.states.append(row)
	return true

## The place a wait is written down for: "STKT_P3" -> "STKT"; a block of the line keeps its
## name ("PLL_PGT_D6" was cut to "PLL", the station behind, wherever the next one begins with P).
static func place_of(edge: String) -> String:
	var at := edge.rfind("_P")
	return edge.left(at) if at>0 and edge.substr(at+2).is_valid_int() else edge

func observe_station_waits(w: RailWorld, held_id: String) -> void:
	# Accumulate by booked call or signal, including multiple blockers/brief
	# creeps. Exclude scheduled dwell, passenger exchange and injected pauses.
	for t: Train in w.active_trains():
		if t.service_complete or t.id==held_id or t.speed>=.1 or t.timetable==null or before_service(w,t):continue
		var at_timing_point: bool=t.timetable.at_stop
		if at_timing_point and w.clock_seconds()<=t.timetable.release_time()+2:continue
		var booked: bool=at_timing_point and t.timetable.stops[t.timetable.index].get("boundary","").is_empty()
		var signal_id: String=w.next_signal(t).get("id",t.path[0].edge)
		var key:="%s:call:%d" % [t.id,t.timetable.index] if booked else t.id+":signal:"+signal_id
		var rows: Dictionary=call_waits if booked else signal_waits
		if not rows.has(key):rows[key]={id=t.id,call=t.timetable.index,station=place_of(t.path[0].edge),signal_id="" if booked else signal_id,seconds=0.0,reasons={}}
		var row: Dictionary=rows[key]
		var reason: String=w.dispatcher().states.get(t.id,{}).get("reason",t.status)
		row.seconds+=2
		row.reasons[reason]=row.reasons.get(reason,0.0)+2

## Job C Stage 2. Where each service first appears (a depot road or a platform),
## when its rake came out of the depot and reached its platform, and how long
## each passenger train waited with an empty move among its blockers. Kept in
## `metrics`, so a resumed run carries them on.
func observe_starts_and_shunts(w: RailWorld) -> void:
	for t: Train in w.active_trains():
		var m: Dictionary=metrics[t.id]
		var phase: String=t.depot.get("phase","")
		if not m.has("first_road"):
			m.first_road=t.path[0].edge;m.first_clock=w.clock_seconds()
			if phase=="positioning":m.depot_start={road=t.depot.road,booked=t.depot.booked,platform=t.timetable.stops[0].block,spawned=w.clock_seconds()}
		if m.has("depot_start") and not m.depot_start.has("arrived") and phase!="positioning":m.depot_start.arrived=w.clock_seconds()
		if t.service_complete or phase=="positioning" or t.speed>=.1 or t.timetable==null:continue
		if t.timetable.at_stop and w.clock_seconds()<=t.timetable.release_time()+2:continue
		for b: Dictionary in w.dispatcher().states.get(t.id,{}).get("blockers",[]):
			var other: Train=w.trains.get(b.get("train",""))
			if other==null or other==t or other.depot.get("phase","") not in ["positioning","working"]:continue
			if not m.has("shunt_waits"):m.shunt_waits={}
			m.shunt_waits[other.id]=float(m.shunt_waits.get(other.id,0.0))+2
			break

func summarize_starts(w: RailWorld) -> Dictionary:
	const DepotStarts := preload("res://sim/depot_starts.gd")
	var result:={depot=0,platform=0,portal=0,platform_at_depot_stations=[],by_station={},spawn_lead_minutes=[],ready_before_minutes=[],late_departures=[],shunt_waits=[]}
	for id: String in metrics:
		var m: Dictionary=metrics[id]
		var road: String=m.get("first_road","")
		if road.is_empty():continue
		var code: String=road.get_slice("_",0)
		if not result.by_station.has(code):result.by_station[code]={depot=0,platform=0,portal=0}
		if m.has("depot_start"):
			result.depot+=1;result.by_station[code].depot+=1
			result.spawn_lead_minutes.append(snappedf((float(m.departure)-float(m.depot_start.spawned))/60,.1))
			if m.depot_start.has("arrived"):result.ready_before_minutes.append(snappedf((float(m.departure)-float(m.depot_start.arrived))/60,.1))
			var left=w.trains[id].timetable.actual_departures[0] if w.trains[id].completed_timetable==null else w.trains[id].completed_timetable.actual_departures[0]
			if float(left)>float(m.departure)+30:result.late_departures.append({id=id,minutes=snappedf((float(left)-float(m.departure))/60,.1)})
		elif "_PORTAL_" in road:
			result.portal+=1;result.by_station[code].portal+=1
		else:
			result.platform+=1;result.by_station[code].platform+=1
			if not DepotStarts.exits(w,code,1).is_empty() or not DepotStarts.exits(w,code,-1).is_empty():result.platform_at_depot_stations.append({id=id,road=road})
		for other: String in m.get("shunt_waits",{}):
			result.shunt_waits.append({id=id,priority=m.priority,shunt=other,minutes=snappedf(float(m.shunt_waits[other])/60,.1)})
	result.shunt_waits.sort_custom(func(a,b):return a.minutes>b.minutes)
	return result

## A rake coming out of its depot before its booked departure is not a service
## waiting: nobody is aboard and nothing is late yet (R89). From its booked
## departure on, its wait counts like any other.
static func before_service(w: RailWorld, t: Train) -> bool:
	return t.depot.get("phase","")=="positioning" and w.clock_seconds()<t.timetable.departure

func stall_seconds(t: Train) -> float:
	if not lively:return 2700.0
	return maxf(stall_floor,2.0*preload("res://sim/precedence.gd").hold_budget(t.dispatch_priority))

static func parse_clock(text: String) -> float:
	var parts:=text.split(":")
	var seconds:=0.0
	for i in parts.size():seconds+=float(parts[i])*[3600.0,60.0,1.0][i]
	return seconds

## Trial bookkeeping beside each saved state, so a later run can resume here.
func write_side(w: RailWorld,timeline: Dictionary,catalogue: Dictionary) -> void:
	var id:="T%06d" % roundi(w.clock_seconds())
	if timeline.states.is_empty() or timeline.states[-1].id!=id:return # state skipped
	raw.flush()
	var side:={version=1,clock=w.clock_seconds(),metrics=metrics,pending=pending,maximum_wait=maximum_wait,peak=peak,
		call_waits=call_waits,signal_waits=signal_waits,traffic_bytes=raw.get_position(),starts=catalogue.services,times=timeline.states}
	var path:=output+"/times/"+id+".side.bin"
	if writer!=null:
		# Its own copy: the run goes on changing these; the writer fills the rows' checksums.
		var copy:=side.duplicate(true)
		writer.ordered("var",path,copy,[[copy.starts,output+"/starts"],[copy.times,output+"/times"]])
		return
	var f:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	f.store_var(side);f.close()

## A service's booked definition: as it was at the start of a run (the
## trial's metrics), not its live state, which depot workings and platform
## choices rewrite while it runs.
static func _definition(departure,priority,stops: Array) -> Dictionary:
	var calls:=[]
	for stop: Dictionary in stops:
		calls.append([str(stop.get("block","")).get_slice("_P",0),stop.get("direction"),stop.get("minutes_from_origin"),stop.get("dwell_minutes"),stop.get("boundary","")])
	return {departure=departure,priority=priority,stops=calls}

## Load the earlier run's state at resume_at; trains that hadn't started there
## are replaced by this pack's versions. Started trains must be unchanged.
func resume_world(fresh: RailWorld) -> Dictionary:
	if resume_at<0:return {ok=false,reason="--resume-at=HH:MM is required"}
	var id:="T%06d" % roundi(resume_at)
	var dir:=resume_from.path_join("times")
	var side_file:=FileAccess.open_compressed(dir.path_join(id+".side.bin"),FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var state_file:=FileAccess.open_compressed(dir.path_join(id+".bin"),FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if side_file==null or state_file==null:return {ok=false,reason="No saved state %s with trial bookkeeping in %s (the earlier run needs --snapshots)" % [id,dir]}
	resume_side=side_file.get_var(false);side_file.close()
	var old: Dictionary=state_file.get_var(false);state_file.close()
	var now: Dictionary=Snapshot.capture(fresh)
	if old.layout_signature!=now.layout_signature:return {ok=false,reason="Railway layout differs from the earlier run"}
	var old_by_id:={}
	for train: Dictionary in old.trains:old_by_id[train.id]=train
	var new_ids:={}
	var merged: Array=[]
	for train: Dictionary in now.trains:
		new_ids[train.id]=true
		var before: Dictionary=old_by_id.get(train.id,{})
		if not before.is_empty() and before.lifecycle!="scheduled":
			var booked: Dictionary=resume_side.metrics.get(train.id,{})
			var original:=_definition(booked.get("departure"),booked.get("priority"),booked.get("booked_stops",[]))
			var wanted:=_definition(train.timetable.departure,train.dispatch_priority,train.timetable.stops)
			if booked.is_empty() or var_to_bytes(original)!=var_to_bytes(wanted) or before.stock_kind!=train.stock_kind or before.rake_profile!=train.rake_profile:
				return {ok=false,reason="%s already started before %s but changed in the new pack; resume earlier" % [train.id,preload("res://sim/world_clock.gd").format_time(resume_at)]}
			merged.append(before)
		else:merged.append(train)
	for train: Dictionary in old.trains:
		if not new_ids.has(train.id) and train.lifecycle!="scheduled":
			return {ok=false,reason="%s already started before %s but is missing from the new pack" % [train.id,preload("res://sim/world_clock.gd").format_time(resume_at)]}
	old.trains=merged
	var restored:=Snapshot.restore(old)
	if not restored.ok:return restored
	return {ok=true,world=restored.world}

## Carry the earlier run's bookkeeping, traffic log, starts and saved states
## up to the resume point. Returns the next snapshot clock, or -1 on error.
func apply_resume(w: RailWorld,catalogue: Dictionary,timeline: Dictionary) -> float:
	metrics.clear();pending.clear()
	for t: Train in w.trains.values():
		var kept: Dictionary=resume_side.metrics.get(t.id,{})
		var started: bool=t.lifecycle!="scheduled"
		if started and not kept.is_empty():metrics[t.id]=kept
		else:
			var tt=t.timetable
			metrics[t.id]={name=t.service_name,priority=t.dispatch_priority,departure=tt.departure,booked_stops=tt.stops.duplicate(true),wait_seconds=0.0,max_wait_seconds=0.0,current_wait=0.0}
		if resume_side.pending.has(t.id) or not started:pending[t.id]=true
	for row: Dictionary in resume_side.call_waits.values()+resume_side.signal_waits.values():
		if not w.trains.has(row.id) or w.trains[row.id].lifecycle=="scheduled":
			printerr("Resume: wait recorded for a train that hasn't started: "+row.id);return -1.0
	call_waits=resume_side.call_waits;signal_waits=resume_side.signal_waits
	maximum_wait=resume_side.maximum_wait;peak=resume_side.peak
	var old_traffic:=FileAccess.open(resume_from+"/traffic.jsonl",FileAccess.READ)
	if old_traffic==null:printerr("Resume: earlier traffic log missing");return -1.0
	raw.store_buffer(old_traffic.get_buffer(resume_side.traffic_bytes));old_traffic.close()
	for row: Dictionary in resume_side.starts:
		if not w.trains.has(row.id):continue
		DirAccess.copy_absolute(ProjectSettings.globalize_path(resume_from+"/starts/"+row.file),ProjectSettings.globalize_path(output+"/starts/"+row.file))
		catalogue.services.append(row)
	for row: Dictionary in resume_side.times:
		for suffix in [".bin",".side.bin"]:
			var name: String=row.id+suffix
			DirAccess.copy_absolute(ProjectSettings.globalize_path(resume_from+"/times/"+name),ProjectSettings.globalize_path(output+"/times/"+name))
		timeline.states.append(row)
	print("Resumed from %s at %s: %d trains already started" % [resume_from,w.clock_text(),w.trains.values().filter(func(t):return t.lifecycle!="scheduled").size()])
	return resume_side.clock+300.0
