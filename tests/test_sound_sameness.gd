extends RefCounted
## The train sound's main-thread work is made cheaper without changing what is heard
## (hitch hunt, 5 December 2026): over a fixed stretch (tests/sound_sameness_scene.gd:
## a rake over points onto a curve to a stand, a train passing, one standing, heard
## head out of the cab) every value handed to the mixer must be bit for bit what it was.
## tests/sound_sameness.digest was written by the code before those changes. A change
## that is meant to be heard differently writes it again:
##   godot --headless --path . --script res://tools/sound_sameness.gd -- --digest=tests/sound_sameness.digest
## and --dump=<file> on both sides shows what differs.
const Scene := preload("res://tests/sound_sameness_scene.gd")
const DIGEST := "res://tests/sound_sameness.digest"

func test_the_mixer_is_handed_exactly_what_it_was():
	var expected := FileAccess.get_file_as_string(DIGEST).strip_edges().split("\n")
	var found := Scene.digest(Scene.run())
	if found.size() != expected.size(): return "%d frames recorded, the digest has %d" % [found.size(), expected.size()]
	for i in found.size():
		if found[i] != expected[i].strip_edges():
			return "Frame %d differs (%s, was %s): the sound handed to the mixer changed" % [i, found[i], expected[i].strip_edges()] if i < found.size() - 1 else "The heard contacts (debug_events) differ"
	return true
