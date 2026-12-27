extends Node
## Live station information boards. Renders the nearest station's departures
## and arrivals into the shared TV screen texture, finds the screen the walker
## is looking at, and runs the full-screen interactive board.
const Board := preload("res://game/station_board.gd")
const Screens := preload("res://game/station_board_screens.gd")
const Display := preload("res://game/station_board_display.gd")
const LIVE_RADIUS := 450.0
const REACH := 8.0
var game
var _viewport: SubViewport
var _pages: Array = []   # [departures, arrivals] for each platform group
const PAGE := Vector2i(1024,576)
const MAX_GROUPS := 8
var _sites := {}        # code -> sites relative to the coordinate origin
var _sites_origin := Vector3(INF,0,0)
var _live := ""
var _refresh := 0.0
# Interactive panel
var _layer: CanvasLayer
var _display
var _tabs: Array[Button] = []
var _detail: RichTextLabel
var _hint: Label
var _open := ""
var _panel_refresh := 0.0

func _ready() -> void:
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(PAGE.x*2,PAGE.y)
	_viewport.disable_3d=true
	_viewport.transparent_bg=false
	_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_build_panel()

## One pair of pages for each platform surface of the live station.
func _lay_pages(count: int) -> void:
	count=clampi(count,1,MAX_GROUPS)
	while _pages.size()>count*2:
		_pages.pop_back().queue_free()
	while _pages.size()<count*2:
		var k:=_pages.size()
		var page:=Display.new()
		page.kind="departures" if k%2==0 else "arrivals"
		page.position=Vector2(PAGE.x*(k%2),PAGE.y*(k/2));page.size=Vector2(PAGE)
		page.visible_rows=9
		_viewport.add_child(page)
		_pages.append(page)
	_viewport.size=Vector2i(PAGE.x*2,PAGE.y*count)

func _materials() -> Dictionary:
	if game==null or not game.geographic_drive or not "materials" in game.wv:return {}
	return game.wv.materials

func sites(code: String) -> Array:
	var origin: Vector3=game.wv.coordinate_origin
	if origin!=_sites_origin:_sites.clear();_sites_origin=origin
	if not _sites.has(code):
		_sites[code]=Screens.sites(game.world.graph,Board.station(game.world,code),origin)
	return _sites[code]

func _process(delta: float) -> void:
	if game==null or not game.geographic_drive or game.world==null:return
	var mats:=_materials()
	if mats.is_empty() or not mats.has("board_departures"):return
	var camera: Camera3D=get_viewport().get_camera_3d()
	if camera==null:return
	_refresh-=delta
	if _refresh<=0:
		_refresh=2.0
		var code:=_nearest_station(camera.global_position)
		if code!=_live:
			_live=code
			for m in [mats.board_departures,mats.board_arrivals]:
				m.set_shader_parameter("board_tex",_viewport.get_texture())
		var centre:=Vector3.ZERO
		if not _live.is_empty():
			for site in sites(_live):centre+=site.p
			centre/=maxf(1,sites(_live).size())
			_render_pages()
		for m in [mats.board_departures,mats.board_arrivals]:
			m.set_shader_parameter("live_centre",centre)
			m.set_shader_parameter("live_radius",0.0 if _live.is_empty() else LIVE_RADIUS)
	if not _open.is_empty():
		_panel_refresh-=delta
		if _panel_refresh<=0:_panel_refresh=1.0;_update_panel()

func _nearest_station(at: Vector3) -> String:
	var best:="";var best_d:=LIVE_RADIUS*LIVE_RADIUS
	var origin: Vector3=game.wv.coordinate_origin
	for st in game.world.stations:
		var rough: Vector3=st.origin-origin
		if Vector2(rough.x-at.x,rough.z-at.z).length_squared()>9.0e6:continue
		for site in sites(st.code):
			var d: float=site.p.distance_squared_to(at)
			if d<best_d:best_d=d;best=st.code
	return best

func _render_pages() -> void:
	var st:=Board.station(game.world,_live)
	var now: float=game.world.clock_seconds()
	var groups: Array=Screens.groups(st)
	_lay_pages(groups.size())
	var rows:={departures=Board.rows(game.world,_live,"departures",now),arrivals=Board.rows(game.world,_live,"arrivals",now)}
	var empty:=Board.empty_text(game.world,_live,now)
	for k in _pages.size():
		var page=_pages[k]
		page.station_name=st.name
		page.now=now
		page.here=groups[k/2].numbers if k/2<groups.size() else []
		page.here_rows=groups[k/2].rows if k/2<groups.size() else []
		page.rows=rows[page.kind]
		page.empty_text=empty
		page.queue_redraw()
	for m in [_materials().board_departures,_materials().board_arrivals]:
		m.set_shader_parameter("group_count",float(_pages.size()/2))
	_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

## The screen the camera is looking at within reach, as a walk interaction.
func target(eye: Transform3D) -> Dictionary:
	if _live.is_empty():return {}
	var forward: Vector3=-eye.basis.z
	for site in sites(_live):
		var to: Vector3=site.p-eye.origin
		var d:=to.length()
		if d>REACH or d<.4 or forward.dot(to/d)<.86:continue
		var face: float=signf(site.basis.z.dot(-to))
		var groups: Array=Screens.groups(Board.station(game.world,_live))
		var here: Dictionary=groups[site.group] if site.get("group",0)<groups.size() else {}
		return {kind="station_board",code=_live,page="departures" if face>=0 else "arrivals",here=here,label="View the departure and arrival boards"}
	return {}

# --- Interactive panel -------------------------------------------------------

func _build_panel() -> void:
	_layer=CanvasLayer.new();_layer.layer=8;add_child(_layer)
	var dim:=ColorRect.new();dim.color=Color(0,0,0,.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter=Control.MOUSE_FILTER_STOP
	_layer.add_child(dim)
	var frame:=VBoxContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left=48;frame.offset_right=-48;frame.offset_top=36;frame.offset_bottom=-28
	frame.add_theme_constant_override("separation",10)
	_layer.add_child(frame)
	var bar:=HBoxContainer.new();bar.add_theme_constant_override("separation",8)
	frame.add_child(bar)
	for pair in [["departures","Departures"],["arrivals","Arrivals"]]:
		var b:=Button.new();b.text=pair[1];b.toggle_mode=true;b.focus_mode=Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size",22)
		b.custom_minimum_size=Vector2(190,46)
		b.pressed.connect(_set_kind.bind(pair[0]))
		bar.add_child(b);_tabs.append(b)
	var platform:=Button.new();platform.text="Platform: all";platform.focus_mode=Control.FOCUS_NONE
	platform.add_theme_font_size_override("font_size",22);platform.custom_minimum_size=Vector2(220,46)
	platform.pressed.connect(_cycle_platform)
	platform.name="Platform"
	bar.add_child(platform)
	var spacer:=Control.new();spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(spacer)
	var close:=Button.new();close.text="Close";close.focus_mode=Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size",22);close.custom_minimum_size=Vector2(140,46)
	close.pressed.connect(close_panel)
	bar.add_child(close)
	var body:=HBoxContainer.new();body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	frame.add_child(body)
	_display=Display.new()
	_display.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_display.size_flags_stretch_ratio=3.0
	_display.visible_rows=14
	_display.selected=0
	_display.mouse_filter=Control.MOUSE_FILTER_STOP
	_display.gui_input.connect(_board_input)
	body.add_child(_display)
	_detail=RichTextLabel.new()
	_detail.bbcode_enabled=true
	_detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_detail.custom_minimum_size.x=330
	_detail.add_theme_font_size_override("normal_font_size",19)
	_detail.add_theme_font_size_override("bold_font_size",21)
	var back:=StyleBoxFlat.new();back.bg_color=Color(.02,.03,.05,.96);back.set_content_margin_all(16)
	back.border_color=Color(.04,.12,.30);back.set_border_width_all(2)
	_detail.add_theme_stylebox_override("normal",back)
	body.add_child(_detail)
	_hint=Label.new()
	_hint.add_theme_font_size_override("font_size",17)
	_hint.add_theme_color_override("font_color",Color(.75,.8,.86))
	_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(_hint)
	_layer.hide()

func panel_open() -> bool:
	return not _open.is_empty()

## `here`: the platform group (Screens.groups) of the screen it was opened from (their trains are marked).
func open_panel(code: String, kind: String="departures", here: Dictionary={}) -> void:
	if Board.station(game.world,code).is_empty():return
	_open=code
	_display.here=here.get("numbers",[])
	_display.here_rows=here.get("rows",[])
	_display.kind=kind
	_display.platform=0
	_display.first=0;_display.selected=0
	_layer.show()
	_update_panel()
	if game.walker!=null:game.walker.neutralize()

## Shows one platform's trains (its number on the boards; 0 every platform).
func show_platform(number: int) -> void:
	if _open.is_empty():return
	_display.platform=maxi(0,number)
	_display.first=0;_display.selected=0
	_update_panel()

func close_panel() -> void:
	_open=""
	_layer.hide()
	if game.walker!=null:game.walker.neutralize()

func _set_kind(kind: String) -> void:
	_display.kind=kind;_display.first=0;_display.selected=0
	_update_panel()

func _cycle_platform() -> void:
	var st:=Board.station(game.world,_open)
	_display.platform=(_display.platform+1)%(st.platform_tracks.size()+1)
	_display.first=0;_display.selected=0
	_update_panel()

func _move(step: int) -> void:
	if _display.rows.is_empty():return
	_display.selected=clampi(_display.selected+step,0,_display.rows.size()-1)
	if _display.selected<_display.first:_display.first=_display.selected
	if _display.selected>=_display.first+_display.visible_rows:_display.first=_display.selected-_display.visible_rows+1
	_update_panel()

func _update_panel() -> void:
	var st:=Board.station(game.world,_open)
	var now: float=game.world.clock_seconds()
	_display.station_name=st.name
	_display.now=now
	_display.rows=Board.rows(game.world,_open,_display.kind,now,_display.platform)
	_display.empty_text=Board.empty_text(game.world,_open,now)
	_display.selected=clampi(_display.selected,0,maxi(0,_display.rows.size()-1))
	_display.queue_redraw()
	_tabs[0].button_pressed=_display.kind=="departures"
	_tabs[1].button_pressed=_display.kind=="arrivals"
	var platform: Button=_tabs[0].get_parent().get_node("Platform")
	platform.text="Platform: "+("all" if _display.platform==0 else str(_display.platform))
	_detail.text=_detail_text()
	var pad: bool=game.hud!=null and game.hud.controller_active
	_hint.text=("LB/RB departures/arrivals · D-pad select · X platform · B close" if pad
		else "←/→ or Tab departures/arrivals · ↑/↓ or wheel select · P platform · Esc close")

func _detail_text() -> String:
	if _display.rows.is_empty():return "[color=#9aa4b0]%s.[/color]" % _display.empty_text
	var r: Dictionary=_display.rows[_display.selected]
	var t=game.world.trains.get(r.id)
	var lines:=["[b][color=#ffb32a]%s[/color]  %s[/b]" % [r.id,r.name]]
	lines.append("[color=#9aa4b0]%s %s · Platform %d · %s[/color]" % ["To" if _display.kind=="departures" else "From",r.other,r.platform,r.status])
	if t!=null and t.timetable!=null and t.id==game.train.id and game.get("player_tied")!=false:lines.append("[color=#59f272]Your train[/color]")
	lines.append("")
	if _display.kind=="arrivals":
		var tt=Board.schedule(t)
		lines.append("[b]Calling at[/b]" if not r.calls.is_empty() else "[b]Terminates here[/b]")
		if tt!=null and r.calls.is_empty():lines.append("Started from "+str(tt.stops[0].name))
	else:
		lines.append("[b]Calling at[/b]")
	for c in r.calls:
		var late: bool=c.expected-c.booked>90
		var expected: String="" if not late else "  [color=#ff5242]exp %s[/color]" % Board.hhmm(c.expected)
		lines.append("%s  %s%s" % [Board.hhmm(c.booked),c.name,expected])
	return "\n".join(lines)

func _board_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:_move(-1)
			MOUSE_BUTTON_WHEEL_DOWN:_move(1)
			MOUSE_BUTTON_LEFT:
				var k: int=_display.row_at(event.position)
				if k>=0:_display.selected=k;_update_panel()

func _unhandled_input(event: InputEvent) -> void:
	if _open.is_empty() or not event is InputEventKey or not event.pressed:return
	match event.physical_keycode:
		KEY_ESCAPE,KEY_E,KEY_BACKSPACE:close_panel()
		KEY_LEFT,KEY_RIGHT,KEY_TAB,KEY_Q:_set_kind("arrivals" if _display.kind=="departures" else "departures")
		KEY_UP,KEY_W:_move(-1)
		KEY_DOWN,KEY_S:_move(1)
		KEY_PAGEUP:_move(-_display.visible_rows)
		KEY_PAGEDOWN:_move(_display.visible_rows)
		KEY_P:_cycle_platform()
		_:return
	get_viewport().set_input_as_handled()

## Controller buttons while the panel is open (called by controller_input).
func pad(button: int) -> void:
	match button:
		JOY_BUTTON_B,JOY_BUTTON_Y,JOY_BUTTON_START:close_panel()
		JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT:_set_kind("arrivals" if _display.kind=="departures" else "departures")
		JOY_BUTTON_DPAD_UP:_move(-1)
		JOY_BUTTON_DPAD_DOWN:_move(1)
		JOY_BUTTON_X:_cycle_platform()
