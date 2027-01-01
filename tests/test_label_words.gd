extends RefCounted
## Labels are laid out by the engine on the main thread, by a call their first setter asks for: a builder on a pool thread that goes on
## setting them has the label in two hands, and the game stops (game/label_words.gd). So the builders write their wishes down.
const Words := preload("res://game/label_words.gd")
## Made on the main thread only: the world's markers, a cab's displays.
const MAIN := ["world_view.gd", "wap7_cab_view.gd"]

static func _scripts(folder: String) -> Array:
	var out := []
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"): out.append(folder + "/" + name)
	for name in DirAccess.get_directories_at(folder): out += _scripts(folder + "/" + name)
	return out

func test_no_builder_sets_a_label_with_its_own_hands():
	var made := RegEx.create_from_string("(?:var )?(\\w+)(?: *: *Label3D)? *:?= *Label3D\\.new\\(\\)")
	var seen := 0
	for path: String in _scripts("res://game"):
		if path.get_file() in MAIN or path.get_file() == "label_words.gd": continue
		var text := FileAccess.get_file_as_string(path)
		if not "Label3D.new()" in text: continue
		if not "label_words.gd" in text: return "%s makes labels without label_words.gd" % path
		for found in made.search_all(text):
			seen += 1
			# (From where it is made to the end of its function.)
			var end := text.find("\nstatic func", found.get_start()); var other := text.find("\nfunc", found.get_start())
			if end < 0 or (other >= 0 and other < end): end = other
			var body := text.substr(found.get_start(), (end if end >= 0 else text.length()) - found.get_start())
			var own := RegEx.create_from_string("\\b%s\\.(%s) *=[^=]" % [found.get_string(1), "|".join(Words.OWN)]).search(body)
			if own != null: return "%s sets %s itself" % [path, own.get_string(0)]
	return true if seen >= 25 else "only %d labels found" % seen

func test_a_label_from_a_thread_says_what_was_written_down():
	var root: Window = Engine.get_main_loop().root
	var group := Node3D.new(); var before: int = Words._ready.size()   # (sections other tests have dropped: cleared with the next frame)
	var job := WorkerThreadPool.add_task(func():
		for i in 20:
			var label := Label3D.new()
			Words.put(label, &"text", "ERNAKULAM %d" % i); Words.put(label, &"font_size", 40)
			OS.delay_usec(50)
			Words.put(label, &"font_size", 48 + i); Words.put(label, &"double_sided", false)
			group.add_child(label))
	WorkerThreadPool.wait_for_task_completion(job)
	root.add_child(group)
	var wrong := ""
	for i in 20:
		var label: Label3D = group.get_child(i)
		if label.text != "ERNAKULAM %d" % i or label.font_size != 48 + i or label.double_sided: wrong = "%d says %s in %d" % [i, label.text, label.font_size]
	var left: int = Words._ready.size() - before
	group.free()
	if wrong != "": return wrong
	return true if left == 0 else "%d labels' words were never said" % left

func test_on_the_main_thread_it_is_set_at_once():
	var label := Label3D.new()
	Words.put(label, &"text", "A"); var said := label.text
	label.free()
	return true if said == "A" else "it says '%s'" % said
