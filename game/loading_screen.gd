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
	Style.label(foot,"Map data © OpenStreetMap contributors · ODbL 1.0    /    Terrain: NASA / USGS SRTM",12,Style.FAINT)
	var version:=Style.label(self,preload("res://game/build_version.gd").current(),13,Style.MUTED)
	version.name="BuildVersion";version.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	version.grow_horizontal=Control.GROW_DIRECTION_BEGIN;version.offset_right=-64;version.offset_top=48
func report(completed: int, required: int, assets: String, generating: int, waiting: int, attaching: int) -> void:
	_progress.max_value=maxi(1,required);_progress.value=completed
	_count.text="%d of %d nearby sections ready" % [completed,required]
	detail.text="Loading station assets · "+assets if not assets.is_empty() else ("Building nearby scenery" if generating>0 else ("Attaching scenery to the world" if attaching>0 else "Preparing nearby scenery"))
	_phases.text="Queued %d   ·   Building %d   ·   Attaching %d" % [waiting,generating,attaching]
	_elapsed.text="%d s" % ((Time.get_ticks_msec()-_since)/1000)
