extends Control
## Honest scenery work counters, not an estimated time-to-ready percentage.
## The railway photograph from Home, dimmed, with the words set low on the left and
## one thin line of progress across the foot of the screen.
const Style:=preload("res://game/menu_theme.gd")
var detail: Label
var _progress: ProgressBar
var _count: Label
var _phases: Label
var _elapsed: Label
var _since:=Time.get_ticks_msec()
## The backdrop both waiting screens share: the Home photograph, dimmed, darkest at the foot.
static func backdrop(parent: Control) -> void:
	var bg:=ColorRect.new();bg.color=Style.INK;bg.mouse_filter=MOUSE_FILTER_IGNORE;parent.add_child(bg);bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if ResourceLoader.exists("res://assets/ui/kerala_home.png"):
		var picture:=TextureRect.new();picture.texture=load("res://assets/ui/kerala_home.png")
		picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.modulate=Color(1,1,1,.20);picture.mouse_filter=MOUSE_FILTER_IGNORE
		parent.add_child(picture);picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade:=GradientTexture2D.new();shade.width=4;shade.height=256;shade.fill_from=Vector2.ZERO;shade.fill_to=Vector2(0,1)
	shade.gradient=Gradient.new();shade.gradient.offsets=PackedFloat32Array([0,.45,1])
	shade.gradient.colors=PackedColorArray([Color(Style.INK.r,Style.INK.g,Style.INK.b,.55),Color(Style.INK.r,Style.INK.g,Style.INK.b,.35),Color(Style.INK.r,Style.INK.g,Style.INK.b,.97)])
	var veil:=TextureRect.new();veil.texture=shade;veil.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;veil.stretch_mode=TextureRect.STRETCH_SCALE
	veil.mouse_filter=MOUSE_FILTER_IGNORE;parent.add_child(veil);veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT);theme=Style.theme();mouse_filter=MOUSE_FILTER_STOP
	backdrop(self)
	var margin:=MarginContainer.new();add_child(margin);margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","right"]:margin.add_theme_constant_override("margin_"+edge,64)
	margin.add_theme_constant_override("margin_top",48);margin.add_theme_constant_override("margin_bottom",40)
	var body:=VBoxContainer.new();body.add_theme_constant_override("separation",10);body.alignment=BoxContainer.ALIGNMENT_END;margin.add_child(body)
	Style.kicker(body,"Kerala Coast   /   Preparing your journey")
	var title:=Style.label(body,"Bringing the railway into view",40);title.add_theme_font_override("font",Style.font(600))
	detail=Style.label(body,"Preparing nearby scenery…",20,Style.TEXT);detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var gap:=Control.new();gap.custom_minimum_size.y=10;body.add_child(gap)
	var counts:=HBoxContainer.new();counts.add_theme_constant_override("separation",24);body.add_child(counts)
	_count=Style.label(counts,"",16);_count.add_theme_font_override("font",Style.figures(500))
	_phases=Style.label(counts,"",16,Style.MUTED);_phases.add_theme_font_override("font",Style.figures(400))
	_phases.size_flags_horizontal=SIZE_EXPAND_FILL
	_elapsed=Style.label(counts,"",14,Style.MUTED);_elapsed.add_theme_font_override("font",Style.figures(400))
	_progress=ProgressBar.new();_progress.custom_minimum_size.y=4;_progress.show_percentage=false
	var track:=StyleBoxFlat.new();track.bg_color=Color(1,1,1,.10);track.set_corner_radius_all(2)
	var fill:=StyleBoxFlat.new();fill.bg_color=Style.ACCENT;fill.set_corner_radius_all(2)
	_progress.add_theme_stylebox_override("background",track);_progress.add_theme_stylebox_override("fill",fill);body.add_child(_progress)
	var foot:=HBoxContainer.new();foot.add_theme_constant_override("separation",24);body.add_child(foot)
	var note:=Style.label(foot,"The railway clock stays paused until your surroundings are ready. Large stations take longest.",14,Style.MUTED)
	note.size_flags_horizontal=SIZE_EXPAND_FILL
	Style.label(foot,"Map data © OpenStreetMap contributors · ODbL 1.0    /    Terrain: NASA / USGS SRTM\nBuildings and heights: Google Open Buildings    /    Tree heights: WRI and Meta, imagery © 2016 Vantor    /    Coconut groves: Descals 2023    ·    CC BY 4.0",12,Style.FAINT)
	var version:=Style.label(self,preload("res://game/build_version.gd").current(),13,Style.MUTED)
	version.name="BuildVersion";version.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	version.grow_horizontal=Control.GROW_DIRECTION_BEGIN;version.offset_right=-64;version.offset_top=48
## One bar for the whole wait: the set-up, then the scenery and the pipelines side by side.
## Never backwards; from nothing again each time the screen comes up.
const SET_UP:=.40
const SCENERY:=.35
var _bar:=0.0
var _start:=0.0
var _pieces:=0.0
var _pipes:=0.0
var _lifted:=false
func _show_bar(value: float) -> void:
	_bar=maxf(_bar,clampf(value,0.0,1.0));_progress.max_value=1.0;_progress.step=.0;_progress.value=_bar

func _notification(what: int) -> void:
	if what==NOTIFICATION_VISIBILITY_CHANGED and _progress!=null:
		if not is_visible_in_tree():_lifted=true
		elif _lifted:_lifted=false;_since=Time.get_ticks_msec();_bar=0;_start=0;_pieces=0;_pipes=0;_progress.value=0
	elif what==NOTIFICATION_PREDELETE:_clear_ink()

## From inside the set-up (game/start_screen.gd): labels are only redrawn once a frame's
## calls are over, and this frame has none, so the words and the bar go straight to the
## renderer. A light runs along the bar: it moves also while one step takes a while.
var _ink:=RID()
func set_up(what: String,share: float) -> void:
	if not _ink.is_valid():
		_ink=RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_ink,get_canvas_item())
		RenderingServer.canvas_item_set_draw_index(_ink,100)
	RenderingServer.canvas_item_clear(_ink)
	_bar=maxf(_bar,SET_UP*clampf(share,0.0,1.0));_start=_bar
	var place:=get_global_transform().affine_inverse()
	var rail:=Rect2(place*_progress.get_global_rect().position,_progress.size)
	RenderingServer.canvas_item_add_rect(_ink,Rect2(rail.position,Vector2(rail.size.x*_bar,rail.size.y)),Style.ACCENT)
	var phase:=fmod(Time.get_ticks_msec()*.001,1.8)/1.8
	var at:=rail.size.x*(phase*1.12-.12);var from:=clampf(at,0,rail.size.x);var to:=clampf(at+rail.size.x*.12,0,rail.size.x)
	if to>from:RenderingServer.canvas_item_add_rect(_ink,Rect2(rail.position+Vector2(from,0),Vector2(to-from,rail.size.y)),Color(1,1,1,.35))
	_write(what,_count,_count.get_theme_font("font"),16,Style.TEXT,place)
	var seconds:="%d s" % ((Time.get_ticks_msec()-_since)/1000)
	var figures:=_elapsed.get_theme_font("font")
	var line:=TextLine.new();line.add_string(seconds,figures,14)
	line.draw(_ink,Vector2(rail.end.x-line.get_line_width(),(place*_count.get_global_rect().position).y+2),Style.MUTED)

func _write(text: String,like: Label,font: Font,size_: int,colour: Color,place: Transform2D) -> void:
	if text.is_empty():return
	var line:=TextLine.new();line.add_string(text,font,size_)
	line.draw(_ink,place*like.get_global_rect().position,colour)

func _clear_ink() -> void:
	if _ink.is_valid():RenderingServer.free_rid(_ink);_ink=RID()

func report(completed: int, required: int, assets: String, generating: int, waiting: int, attaching: int) -> void:
	_clear_ink()
	_pieces=float(completed)/maxi(1,required)
	_show_bar(_start+(1.0-_start)*(SCENERY*_pieces+(1.0-SCENERY)*_pieces*_pipes))
	_count.text="%d of %d nearby sections ready" % [completed,required]
	detail.text="Loading station assets · "+assets if not assets.is_empty() else ("Building nearby scenery" if generating>0 else ("Attaching scenery to the world" if attaching>0 else "Preparing nearby scenery"))
	_phases.text="Queued %d   ·   Building %d   ·   Attaching %d" % [waiting,generating,attaching]
	_elapsed.text="%d s" % ((Time.get_ticks_msec()-_since)/1000)
## The renderer's side of the wait: how many pipelines the graphics driver has made of those
## asked for (game/loading_curtain.gd). Hundreds on the first start after a new version or
## a new driver; on later ones the driver finds them in its cache.
func pipelines(done: int, asked: int, scenery_in: bool, trains: int=0) -> void:
	_pipes=float(done)/maxi(1,asked) if asked>0 else 0.0
	if not scenery_in:return
	if trains>0:
		detail.text="Coupling up the trains nearby";_count.text="%d still to come" % trains;_phases.text=""
		return
	detail.text="Preparing the graphics card"
	_count.text="%d of %d ready" % [done,asked]
	_phases.text="The first start on a PC takes longest"
