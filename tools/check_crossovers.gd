extends SceneTree
## Station access check: at every station with a platform fan, each passenger
## road must be enterable from both running lines and must lead out onto both,
## so any platform serves Up and Down trains. Also reports crossover counts and
## the shortest plain-line block left between stations.
## Usage: <godot> --headless --path . --script res://tools/check_crossovers.gd [-- --network]
func _initialize() -> void:
	var network:="--network" in OS.get_cmdline_user_args()
	var w: RailWorld=preload("res://sim/layouts/kerala_coast.gd").build(network)
	var g: TrackGraph=w.graph
	var failures:=[]
	var crossovers:=0
	for id in g.edges:
		if "_XOVER_" in id:crossovers+=1
	var shortest:=INF;var shortest_id:=""
	for id in g.edges:
		if g.edges[id].get("allowed_dir",0)!=0 and g.edges[id].length<shortest:shortest=g.edges[id].length;shortest_id=id
	var checked:=0
	for i in w.stations.size():
		var st: Dictionary=w.stations[i]
		if st.through_halt:continue
		for road: String in st.platform_tracks:
			if st.platform_details[road].get("storage",false):continue
			if st.platform_details[road].get("platform_width",0)<=0:continue
			checked+=1
			for d in [1,-1]:
				var from: Dictionary=w.stations[i-d] if i-d>=0 and i-d<w.stations.size() else {}
				var to: Dictionary=w.stations[i+d] if i+d>=0 and i+d<w.stations.size() else {}
				if not from.is_empty() and not _connects(w,from,road,d,true):failures.append("%s %s not reachable from %s (dir %d)" % [st.code,road,from.code,d])
				if not to.is_empty() and not _connects(w,to,road,d,false):failures.append("%s %s cannot leave towards %s (dir %d)" % [st.code,road,to.code,d])
	print("CROSSOVERS diagonals=",crossovers," switches=",g.switches.size()," roads_checked=",checked," shortest_block=",snappedf(shortest,1)," ",shortest_id)
	for f in failures.slice(0,40):print("ACCESS_FAIL ",f)
	print("CROSSOVERS_END failures=",failures.size())
	quit(0 if failures.is_empty() else 1)

func _connects(w: RailWorld,other: Dictionary,road: String,d: int,before: bool) -> bool:
	for o in other.platform_tracks:
		if not w.graph.allows(o,d):continue
		var a: String=o if before else road
		var b: String=road if before else o
		var goal:={block=b,direction=d,s=w.graph.edges[b].length*.5}
		if is_finite(w._stop_distance(a,d,w.graph.edges[a].length*.5,goal,[])):return true
	return false
