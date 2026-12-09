extends SceneTree
## Paints the permanent-way lineside lettering into one 1024 x 512 atlas
## (assets/textures/pway/pway_letters.png), read by game/pway_scenery.gd (agent pway,
## docs/pway-scenery.md). Made here: black letters on white in the system's Arial
## (bold), the Malayalam lines in Nirmala UI; no font file is shipped.
##   <godot> --path . --resolution 1024x512 --script res://tools/make_pway_atlas.gd
## Layout (pixels), mirrored in game/pway_scenery.gd:
##   glyphs: CHARS in cells of 48 x 80, 21 to a row from (0, 0);
##   Malayalam lines 512 x 80 from y 160: 0 "gang hut", 1 "railway boundary";
##   plain swatches 64 x 64 from (0, 448): white, black, yellow.
const OUT := "res://assets/textures/pway/pway_letters.png"
const CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./- "
const CELL := Vector2(48,80)
const PER_ROW := 21
const MALAYALAM := ["ഗ്യാങ് ഹട്ട്","റെയിൽവേ അതിർത്തി"]

class Painter extends Node2D:
	var latin: SystemFont
	var indic: SystemFont
	func _ready() -> void:
		latin=SystemFont.new();latin.font_names=PackedStringArray(["Arial"]);latin.font_weight=700
		indic=SystemFont.new();indic.font_names=PackedStringArray(["Nirmala UI"]);indic.font_weight=700
		queue_redraw()
	func centred(font: Font,box: Rect2,baseline: float,s: String,size: int) -> void:
		var w:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		while w>box.size.x-2 and size>8:
			size-=1;w=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		draw_string(font,Vector2(box.position.x+(box.size.x-w)*.5,box.position.y+baseline),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color("141414"))
	func _draw() -> void:
		draw_rect(Rect2(0,0,1024,512),Color("f2f0ea"))
		for i in CHARS.length():
			var box:=Rect2(Vector2(i%PER_ROW,int(i/PER_ROW))*CELL,CELL)
			centred(latin,box,62,CHARS[i],52)
		for i in MALAYALAM.size():
			centred(indic,Rect2(512*i,160,512,80),58,MALAYALAM[i],44)
		for pair in [[0,Color("f2f0ea")],[1,Color("141414")],[2,Color("f0c419")]]:
			draw_rect(Rect2(pair[0]*64,448,64,64),pair[1])

func _initialize() -> void:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(1024,512)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg=false
	root.add_child(viewport)
	viewport.add_child(Painter.new())
	for i in 6:await process_frame
	var image:=viewport.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/textures/pway"))
	image.save_png(OUT)
	print("ATLAS saved ",OUT," ",image.get_size())
	quit()
