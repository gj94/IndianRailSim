extends RefCounted
## Main-thread coach assembly after background resource loading.
## A partial formation stays hidden and is never published to cameras/audio.
const PoolJob := preload("res://game/pool_job.gd")
const View:=preload("res://game/ported_train_view.gd")
var pending:={}
var completed:=0
## Coaches assembled so far: lets a caller tell progress from waiting.
var steps:=0
var resources:={}
var requested:={}
var maximum_step_ms:=0.0
var timings:=[]
## Models whose materials are ready, and the one being prepared now.
var prepared:={}
var _preparing:=-1
var _preparing_model:=""
static var _catalog:={}
## Steps over 30 ms, kept for the benchmark report (capped).
var slow:=[]

## What game/engine_audio.gd plays for the blowers of a train.
const BLOWERS := ["res://assets/sounds/journey/fan-vb.wav","res://assets/sounds/journey/fan-wap.wav"]

## Files a detailed model's materials load the first time it is used.
static var _detail:={}
static func detail_paths(model: String,dress: String="") -> Array:
	var name:=model if dress.is_empty() else model+"+"+dress
	if _detail.has(name):return _detail[name]
	var paths:=[]
	var root: String="res://assets/models/ported/%s_detail/"%model
	if FileAccess.file_exists(root+"materials.json"):
		var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"materials.json"))
		paths.append(root+"shadows.glb")
		for entry: Dictionary in index.materials:
			for path: String in [root+"shaders/"+str(entry.shader)]+entry.get("textures",{}).values().map(func(name):return root+"textures/"+str(name)):
				if path not in paths:paths.append(path)
	paths.append_array(preload("res://game/far_train.gd").paths(model,dress))
	paths.append_array(preload("res://game/turned_panes.gd").paths(model))
	if dress=="orange":paths.append(View.Orange.MARKS)
	_detail[name]=paths
	return paths

func request(game,id: String,parent: Node3D,audio: bool=true) -> void:
	if pending.has(id):return
	var paths:=[];var models:=[]
	var choice: String=game.world.trains[id].stock_kind.trim_prefix("ported:")
	for entry in View.Stock.formation(choice,game.world.trains[id].rake_profile):
		var model_path: String="res://assets/models/ported/%s.glb"%entry.model
		if model_path in paths:continue
		var dress: String=entry.get("dress","")
		models.append(entry.model if dress.is_empty() else entry.model+"+"+dress)
		# The model, then what its detailed materials read on first use (shaders,
		# textures, shadow meshes): loaded here in the background, so assembly on
		# the main thread finds them ready and does no file reading of its own.
		for path: String in [model_path]+detail_paths(entry.model,dress):
			if path in paths:continue
			paths.append(path)
			if not resources.has(path) and not requested.has(path):
				# The dummy renderer cannot safely initialize shader RIDs from concurrent
				# resource threads. Native gameplay still uses background loading.
				if DisplayServer.get_name()=="headless":resources[path]=load(path)
				else:
					ResourceLoader.load_threaded_request(path,"PackedScene" if path==model_path else "")
					requested[path]=true
	# Its motor blowers: the player's own train has read one of the two at the start, the first
	# other train that needs the other read it from disk in the middle of a frame (370 ms, once).
	for path: String in BLOWERS if audio else []:
		paths.append(path)
		if resources.has(path) or requested.has(path):continue
		if DisplayServer.get_name()=="headless":resources[path]=load(path)
		else:
			ResourceLoader.load_threaded_request(path)
			requested[path]=true
	parent.hide()
	pending[id]={parent=parent,paths=paths,models=models,resources=[],view=null,audio=audio}

func advance(game,id: String="",blocking: bool=false) -> bool:
	for path in requested.keys():
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_LOADED:
			resources[path]=ResourceLoader.load_threaded_get(path);requested.erase(path)
	if pending.is_empty():return false
	# Nothing is assembled while a model's materials are being prepared on a worker
	# thread: both write the same material caches.
	if not _preparation_finished(blocking):return false
	if id.is_empty():id=pending.keys()[0]
	if not pending.has(id):return false
	var job: Dictionary=pending[id]
	var began:=Time.get_ticks_usec()
	if job.view==null:
		for path in job.paths:
			if resources.has(path):continue
			var status:=ResourceLoader.load_threaded_get_status(path)
			if status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("Train resource failed: "+path)
				game.traffic_presentation.release(id)
				return false
			if not blocking and status!=ResourceLoader.THREAD_LOAD_LOADED:return false
		for path in job.paths:
			if not resources.has(path):
				resources[path]=ResourceLoader.load_threaded_get(path);requested.erase(path)
		if not _materials_ready(job,blocking):return false
		job.view=View.new();job.view.motion=game.train_motions[id]
		job.view.begin_build(game.world.trains[id],game.world.graph,job.parent)
	var car: int=job.view.cars.size()
	var model: String=job.view.formation[car].model
	var done: bool=job.view.build_next_car()
	steps+=1
	if not blocking:preload("res://game/train_visibility.gd").settle(game,job.view,car,game.traffic_presentation.distance_to(id))
	var assembled:=Time.get_ticks_usec();var finalized:=assembled
	if done:
		job.view.finish_build()
		finalized=Time.get_ticks_usec()
		game.train_views[id]=job.view
		job.parent.show()
		pending.erase(id);completed+=1
		if job.audio:game.traffic_presentation.ensure_audio(id)
	if not blocking:
		var elapsed: float=(Time.get_ticks_usec()-began)*.001
		maximum_step_ms=maxf(maximum_step_ms,elapsed)
		timings.append({id=id,car=car,model=model,total_ms=elapsed,assembly_ms=(assembled-began)*.001,finish_ms=(finalized-assembled)*.001,audio_ms=(Time.get_ticks_usec()-finalized)*.001 if done else 0.0})
		if timings.size()>128:timings.pop_front()
		if elapsed>30.0 and slow.size()<600:
			var row: Dictionary=timings[-1].duplicate();row.merge(job.view.build_profile);slow.append(row)
			if OS.get_environment("TRAIN_GAME_LIFE_STATS")=="1":print("SLOWBUILD ",row)
	return done

## True once no preparation is running. A blocking caller waits for it.
func _preparation_finished(blocking: bool) -> bool:
	if _preparing<0:return true
	if not blocking and not PoolJob.is_task_completed(_preparing):return false
	PoolJob.wait_for_task_completion(_preparing)
	prepared[_preparing_model]=true;_preparing=-1
	return true

## Every model has its materials and its door cut-outs made ready on a worker thread,
## one model at a time, before the train is assembled. A blocking caller (the player's
## own train) assembles at once, as before.
func _materials_ready(job: Dictionary,blocking: bool) -> bool:
	if blocking or DisplayServer.get_name()=="headless":return true
	if _catalog.is_empty():_catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for name: String in job.models:
		if prepared.has(name):continue
		var model:=name.get_slice("+",0)
		_preparing_model=name
		_preparing=PoolJob.add_task(View.prepare_materials.bind(resources["res://assets/models/ported/%s.glb"%model],model,_catalog[model],name.get_slice("+",1) if "+" in name else ""),false,"Train materials")
		return false
	return true

func cancel(id: String) -> void:
	pending.erase(id)

## Joins the materials task (journey end): it writes the train views' shared material caches,
## and the next journey's queue would not know to wait for it (thread audit, 10 December
## 2026). The task is a static function: it holds nothing of this queue.
func close() -> void:
	if _preparing>=0:
		PoolJob.wait_for_task_completion(_preparing);_preparing=-1

func _notification(what: int) -> void:
	# (No calls to this object's own methods while it is being deleted: inline.)
	if what==NOTIFICATION_PREDELETE and _preparing>=0:
		PoolJob.wait_for_task_completion(_preparing);_preparing=-1
