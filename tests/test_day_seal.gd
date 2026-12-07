extends RefCounted
## The prepared day's seal (docs/day-seal.md). Whether the day is sealed for the
## current code is the build gate's question (tools/verify-timetable-variants.mjs);
## these tests check the proof itself and that Godot and the Node tools agree on
## the digest. The check's rules have their own tests: tests/day_seal.test.mjs.
const Sources:=preload("res://persistence/prepared_sources.gd")
const FOLDER:="res://data/timetables/round_the_clock"

func _json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_the_shipped_day_has_a_replay_proof_about_its_own_states():
	var proof=_json(FOLDER+"/replay-proof.json")
	if not proof is Dictionary or proof.get("format")!="train-game-day-seal" or proof.get("version")!=1:return "No day seal in replay-proof.json"
	var states: Array=_json(FOLDER+"/times/catalogue.json").states
	var shas:={}
	for row in states:shas[row.id]=row.sha256
	var minutes:=int(proof.replay.minutes)
	if minutes<5 or int(proof.replay.hz)!=30 or not proof.replay.native_core:return "Replays must run several minutes at the game's step on the native core"
	var clocks:=[]
	for r in proof.replays:
		if shas.get(r.state)!=r.state_sha256:return "Replay of another state: "+str(r.state)
		if r.hashes.size()!=minutes or r.sha!=r.hashes[-1]:return "Incomplete replay "+str(r.state)
		clocks.append(float(r.clock))
	# Spread over the whole day, an hour apart at most.
	if clocks.size()<24 or clocks[0]>states[0].clock+3600 or clocks[-1]<states[-1].clock-3600:return "Replays do not cover the day: %d" % clocks.size()
	for i in range(1,clocks.size()):
		if clocks[i]-clocks[i-1]>3600:return "Gap in the replays after "+str(proof.replays[i-1].state)
	return true

func test_godot_and_the_reseal_tool_make_the_same_digest():
	var proof=_json(FOLDER+"/replay-proof.json")
	var made: Dictionary=_json(FOLDER+"/starts/catalogue.json").sources
	# The seal covers the day's railway data as made and the resealed sim/ sources.
	var sealed:={}
	for path in made:
		if not path.begins_with("sim/"):sealed[path]=made[path]
	sealed.merge(proof.seal.sim_sources)
	if Sources.listing_digest(sealed)!=proof.seal.sources_digest:return "Sources digest differs from the Node tool's"
	if Sources.listing_digest(proof.seal.native_sources)!=proof.seal.native_digest:return "Native digest differs from the Node tool's"
	return true

func test_listing_digest_ignores_order_and_sees_every_entry():
	var a:=Sources.listing_digest({b="2",a="1"})
	if a!=Sources.listing_digest({a="1",b="2"}):return "Order changed the digest"
	if a==Sources.listing_digest({a="1",b="3"}) or a==Sources.listing_digest({a="1"}):return "A change was not seen"
	# The same text the Node tool hashes: "path sha\n" lines in path order.
	return true if a=="a 1\nb 2\n".sha256_text() else "Unexpected listing format"

func test_sealed_sources_are_the_catalogue_inventory_plus_the_pack():
	var sealed:=Sources.sealed("art/timetables/kerala-round-the-clock.json")
	if not sealed.has("art/timetables/kerala-round-the-clock.json") or not sealed.has("sim/rail_world.gd"):return "Missing sealed inputs"
	if sealed.keys().any(func(p):return not (p.begins_with("sim/") or p.begins_with("data/routes/kerala_coast/") or p.begins_with("art/"))):return "Unexpected sealed input"
	return true if Sources.native().has("tools/native/railcore/src/rail_track.cpp") else "Native sources missing"
