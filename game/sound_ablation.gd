extends RefCounted
## Profiling aid (benchmark only, `--benchmark-sound-ablate=SECONDS`): switches one
## family of train sound off at a time, so that the engine's mixer thread, measured
## from outside the game, shows what each family costs. Nothing here runs in play.
## A family is switched off by pausing its players (a paused playback is not mixed)
## or by disabling effects; "all" puts everything back as the sound code left it.
const KINDS := ["all","no_rolling","all","no_clacks","all","no_squeal","all","no_traction",
	"all","no_reverb","all","no_effects","all","no_train_sound","all"]

static func apply(game, kind: String) -> void:
	for sound in game.train_audio.values():
		var awake: bool=not sound._asleep
		var families := {
			rolling=[sound._rolling],
			clacks=[sound._track,sound._body_player,sound._body_bus_player],
			squeal=[],
		}
		for route in sound._routes:families.clacks.append(route.player)
		for voice in sound._squeals:families.squeal.append(voice.player)
		for family: String in families:
			var off: bool=kind=="no_train_sound" or kind=="no_"+family
			for player in families[family]:
				if player!=null and is_instance_valid(player) and player.playing:player.stream_paused=off or sound._paused
		var engine=sound.engine
		if is_instance_valid(engine):engine.set_dormant(not awake or kind in ["no_traction","no_train_sound"])
		for node in sound.companions:
			if is_instance_valid(node) and node!=engine and node.has_method("set_dormant"):
				node.set_dormant(not awake or kind=="no_train_sound")
		for name: String in sound._buses:
			var index:=AudioServer.get_bus_index(name)
			if index<0:continue
			AudioServer.set_bus_bypass_effects(index,not awake or kind=="no_effects")
			for effect in AudioServer.get_bus_effect_count(index):
				if AudioServer.get_bus_effect(index,effect) is AudioEffectReverb:
					AudioServer.set_bus_effect_enabled(index,effect,kind!="no_reverb")

## How much sound there is right now, for the report.
static func census(game) -> Dictionary:
	var awake:=0;var rolling:=0;var routes:=0;var squeals:=0;var events:=0
	for sound in game.train_audio.values():
		if sound._asleep:continue
		awake+=1;routes+=sound._routes.size();squeals+=sound._squeals.size();events+=sound._events.size()
		for b in sound._bogies:if b.has("ids"):rolling+=2
	return {trains=game.train_audio.size(),awake=awake,rolling_voices=rolling,joint_routes=routes,
		squeal_voices=squeals,queued_impacts=events,buses=AudioServer.bus_count}

## Every player in the tree that is playing, grouped by its class and bus prefix, and
## the polyphonic voices our sound nodes hold: to find what accumulates in the mixer.
static func players(game) -> Dictionary:
	var counts := {}
	var stack: Array=[game]
	while not stack.is_empty():
		var node: Node=stack.pop_back()
		for child in node.get_children():stack.append(child)
		if (node is AudioStreamPlayer or node is AudioStreamPlayer3D) and node.playing:
			var bus: String=node.bus
			var key: String="%s %s%s" % [node.get_class(),bus.substr(0,bus.find("-")+1) if "-" in bus else bus,"(paused)" if node.stream_paused else ""]
			if bus.begins_with("P") and "-" in bus:key="%s P*-%s" % [node.get_class(),bus.get_slice("-",1).rstrip("0123456789")]
			counts[key]=int(counts.get(key,0))+1
	return counts

## `--benchmark-sound-probe=DELAY`: once the mixer has settled, single interventions,
## each left in place (cumulative), to see which one takes the mixer's load away.
const PROBE_STEPS := ["baseline","reapply_once","stop_route_players","bypass_all_train_buses",
	"stop_3d_players","stop_all_train_players"]
static func probe(game, step: String) -> void:
	match step:
		"reapply_once":apply(game,"all")
		"stop_route_players":
			for sound in game.train_audio.values():
				for route in sound._routes:route.player.stop()
		"bypass_all_train_buses":
			for index in AudioServer.bus_count:
				var name:=AudioServer.get_bus_name(index)
				if (name.begins_with("P") or name.begins_with("Journey")) and "-" in name:AudioServer.set_bus_bypass_effects(index,true)
		"stop_3d_players","stop_all_train_players":
			var stack: Array=[game]
			while not stack.is_empty():
				var node: Node=stack.pop_back()
				for child in node.get_children():stack.append(child)
				if node is AudioStreamPlayer3D or (step=="stop_all_train_players" and node is AudioStreamPlayer):node.stop()
