extends SceneTree
## Paints the Walayar ghat's board faces into one 1024 px atlas
## (assets/textures/ghat/ghat_boards.png), read by game/ghat_boards.gd through
## game/ghat_works.gd. Made here: text in the system's Arial and Nirmala UI
## (Malayalam, Tamil), the elephant drawn from shapes. Windowed (it renders):
##   <godot> --path . --resolution 1024x1024 --script res://tools/make_ghat_atlas.gd
## The cells (pixels) are listed in game/ghat_boards.gd CELLS; change both together.
const OUT := "res://assets/textures/ghat/ghat_boards.png"

class Painter extends Node2D:
	var latin: SystemFont
	var heavy: SystemFont
	var indic: SystemFont
	const YELLOW := Color("f2c318")
	const BLACK := Color("161616")
	const WHITE := Color("f1efe8")
	const RED := Color("c4161c")
	const GREEN := Color("17603a")
	func _ready() -> void:
		latin=SystemFont.new();latin.font_names=PackedStringArray(["Arial"]);latin.font_weight=700
		heavy=SystemFont.new();heavy.font_names=PackedStringArray(["Arial Black","Arial"]);heavy.font_weight=900
		indic=SystemFont.new();indic.font_names=PackedStringArray(["Nirmala UI"]);indic.font_weight=700
		queue_redraw()
	func text(font: Font,box: Rect2,y: float,s: String,size: int,colour: Color) -> void:
		# Centred in the box's width; shrunk to fit.
		var w:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		while w>box.size.x-16 and size>8:
			size-=1;w=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		draw_string(font,Vector2(box.position.x+(box.size.x-w)*.5,box.position.y+y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,colour)
	func panel(box: Rect2,fill: Color,border: Color,width: float) -> void:
		draw_rect(box,border)
		draw_rect(box.grow(-width),fill)
	## A side-on elephant facing right, in a box (its feet on the box's bottom).
	func elephant(box: Rect2,colour: Color) -> void:
		var u:=box.size.x/100.0;var o:=box.position
		var p:=func(x: float,y: float) -> Vector2:return o+Vector2(x*u,y*u)
		# Body, a rounded back, the head high at the front.
		draw_set_transform(p.call(42,40),0,Vector2(1.0,.68))
		draw_circle(Vector2.ZERO,30*u,colour)
		draw_set_transform(Vector2.ZERO)
		draw_circle(p.call(74,30),16*u,colour)
		# Ear (a darker flap would vanish at a distance: the same colour).
		draw_colored_polygon(PackedVector2Array([p.call(62,18),p.call(70,16),p.call(72,44),p.call(62,46)]),colour)
		# Trunk: down from the face, curling forward at the foot.
		var trunk:=PackedVector2Array([p.call(84,30),p.call(90,42),p.call(91,56),p.call(90,68),p.call(95,74)])
		draw_polyline(trunk,colour,7*u,true)
		# Tusk.
		draw_polyline(PackedVector2Array([p.call(82,42),p.call(88,48),p.call(94,47)]),WHITE if colour!=WHITE else BLACK,2.2*u,true)
		# Legs, the tail.
		for x in [18.0,32.0,54.0,66.0]:
			draw_rect(Rect2(p.call(x,50),Vector2(10*u,25*u)),colour)
		draw_polyline(PackedVector2Array([p.call(13,36),p.call(8,48),p.call(9,58)]),colour,2*u,true)
	func _draw() -> void:
		draw_rect(Rect2(0,0,1024,1024),Color(.5,.5,.5))
		# A, B: the forest department's caution boards (Kerala: Malayalam; Tamil Nadu: Tamil).
		for k in 2:
			var box:=Rect2(k*512,0,512,256)
			panel(box,YELLOW,BLACK,10)
			text(heavy,box,52,"CAUTION",40,BLACK)
			elephant(Rect2(box.position+Vector2(24,64),Vector2(150,150)),BLACK)
			var right:=Rect2(box.position+Vector2(170,64),Vector2(330,180))
			text(heavy,right,40,"ELEPHANT",38,BLACK)
			text(heavy,right,82,"CROSSING ZONE",34,BLACK)
			text(indic,right,138,"ആനത്താര - ശ്രദ്ധിക്കുക" if k==0 else "யானைகள் கடக்கும் பகுதி",30,BLACK)
			text(latin,right,176,"DRIVE SLOW - DO NOT HALT",22,BLACK)
		# C: the night restriction for the elephants (display; the sim's zones are sealed).
		var c:=Rect2(0,256,512,256)
		panel(c,WHITE,RED,14)
		text(heavy,c,58,"ELEPHANT ZONE",42,BLACK)
		draw_circle(Vector2(100,256+150),64,RED);draw_circle(Vector2(100,256+150),50,WHITE)
		text(heavy,Rect2(36,256+108,128,90),66,"45",56,BLACK)
		text(heavy,Rect2(170,256+92,330,60),44,"NIGHT 18.00 - 06.00",30,BLACK)
		text(latin,Rect2(170,256+140,330,60),40,"DAY 65 KM/H",30,BLACK)
		text(latin,Rect2(170,256+184,330,60),40,"GOODS NIGHT 25 KM/H",26,BLACK)
		# D: the whistle board ("W/L": whistle, sound continuously in the zone).
		var d:=Rect2(512,256,256,256)
		panel(d,YELLOW,BLACK,8)
		text(heavy,d,140,"W/L",96,BLACK)
		text(indic,d,214,"सी / ल",40,BLACK)
		# E: the triangle warning sign: red border, white field, black elephant.
		var e:=Rect2(768,256,256,256)
		draw_rect(e,WHITE)
		var tri:=PackedVector2Array([Vector2(896,256+14),Vector2(768+246,256+236),Vector2(768+10,256+236)])
		draw_colored_polygon(tri,RED)
		var inner:=PackedVector2Array([Vector2(896,256+62),Vector2(768+206,256+212),Vector2(768+50,256+212)])
		draw_colored_polygon(inner,WHITE)
		elephant(Rect2(768+78,256+118,100,100),BLACK)
		# F, G: forest department boards, white on green.
		for k in 2:
			var box:=Rect2(k*512,512,512,256)
			panel(box,GREEN,WHITE,8)
			text(heavy,box,62,"KERALA FOREST DEPARTMENT" if k==0 else "TAMIL NADU FOREST DEPARTMENT",30,WHITE)
			text(heavy,box,122,"WALAYAR RANGE" if k==0 else "MADUKKARAI RANGE",44,WHITE)
			text(latin,box,176,"RESERVE FOREST - NO ENTRY",28,WHITE)
			text(indic,box,226,"വനം വകുപ്പ് - സംരക്ഷിത വനം" if k==0 else "வனத்துறை - காப்புக்காடு",26,WHITE)
		# H: digits 0-9 (64 x 128 each) for the gradient posts, black on white.
		for k in 10:
			var box:=Rect2(k*64,768,64,128)
			draw_rect(box,WHITE)
			text(heavy,box,104,str(k),92,BLACK)
		# I: "1 IN" and "LEVEL" plates, black on white.
		draw_rect(Rect2(640,768,128,128),WHITE);text(heavy,Rect2(640,768,128,128),88,"1 IN",50,BLACK)
		draw_rect(Rect2(768,768,256,128),WHITE);text(heavy,Rect2(768,768,256,128),88,"LEVEL",60,BLACK)
		# J: plain swatches (64 x 64): white (lamp heads, plates), yellow, black,
		# solar cell blue, camera glass.
		var swatches:=[WHITE,YELLOW,BLACK,Color("1d2a4a"),Color("0b0d10"),Color("d9dcd8"),RED,GREEN]
		for k in swatches.size():draw_rect(Rect2(k*64,896,64,64),swatches[k])
		# Solar panel cells: a 4 x 6 grid of blue cells with silver lines (128 x 64).
		var sp:=Rect2(512,896,128,64)
		draw_rect(sp,Color("c9ccc8"))
		for i in 6:
			for j in 4:draw_rect(Rect2(sp.position+Vector2(2+i*21,2+j*15),Vector2(19,13)),Color("1f2f57"))
		# AI camera tower plate: "AI ELEPHANT DETECTION" (384 x 64).
		var pl:=Rect2(640,896,384,64)
		panel(pl,WHITE,Color("0d4c8c"),5)
		text(latin,pl,42,"AI ELEPHANT EARLY WARNING",26,Color("0d4c8c"))
		# K: gang hut / km plate "PWI GANG HUT" not needed. Bottom row left free.

func _initialize() -> void:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(1024,1024)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg=false
	root.add_child(viewport)
	var painter:=Painter.new()
	viewport.add_child(painter)
	for i in 6:await process_frame
	var image:=viewport.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/textures/ghat"))
	image.save_png(OUT)
	print("ATLAS saved ",OUT," ",image.get_size())
	quit()
