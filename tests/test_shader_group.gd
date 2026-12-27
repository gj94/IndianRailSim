extends RefCounted
## game/shader_group.gd: the renderer's second shader group goes on before any other thread.

func test_it_is_switched_on_before_the_first_scene():
	var text := FileAccess.get_file_as_string("res://game/bootstrap.gd")
	var on := text.find("shader_group.gd\").switch_on(self)")
	var packs := text.find("load_resource_pack(")
	var scene := text.find("change_scene_to_file")
	return true if packs >= 0 and on > packs and scene > on else "it must come after the packs and before the first scene"

func test_it_leaves_nothing_behind():
	var under := Node.new()
	Engine.get_main_loop().root.add_child(under)
	load("res://game/shader_group.gd").switch_on(under)
	var left := under.get_child_count()
	under.free()
	return true if left == 0 else "%d nodes left behind" % left
