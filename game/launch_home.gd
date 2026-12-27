extends Control
## Lightweight front door: captured railway backdrop, no live world to load.
signal chosen(action: String)
const Style:=preload("res://game/menu_theme.gd")
const Assists := preload("res://game/assists.gd")
var buttons: Dictionary={}
var subtitle: Label
var info: Label
var info_heading: Label
var info_title: Label
var _resume_entry: Dictionary={}
var _hints: Dictionary={}
var footer: Label
var options: PanelContainer
var option_list: VBoxContainer
var settings_title: Label
var settings_kicker: Label
var settings_status: Label
var preferences:=preload("res://game/home_preferences.gd").new()
var guide
var graphics:=preload("res://game/graphics_options.gd").new()
var display:=preload("res://game/display_options.gd").new()
var _background: Texture2D
var _shade: GradientTexture2D
var _last_action:="services"
var _settings_group:=""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT);theme=Style.theme()
	mouse_filter=MOUSE_FILTER_STOP
	if ResourceLoader.exists("res://assets/ui/kerala_home.png"):_background=load("res://assets/ui/kerala_home.png")
	_shade=GradientTexture2D.new();_shade.width=512;_shade.height=1;_shade.fill_from=Vector2.ZERO;_shade.fill_to=Vector2(1,0)
	_shade.gradient=Gradient.new();_shade.gradient.offsets=PackedFloat32Array([0,.25,.6,1])
	_shade.gradient.colors=PackedColorArray([Color(.015,.035,.05,.98),Color(.015,.035,.05,.93),Color(.015,.035,.05,.40),Color(.015,.035,.05,.10)])
	var margin:=MarginContainer.new();add_child(margin);margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","right"]:margin.add_theme_constant_override("margin_"+edge,48)
	for edge in ["top","bottom"]:margin.add_theme_constant_override("margin_"+edge,28)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",12);margin.add_child(col)
	var top:=HBoxContainer.new();col.add_child(top)
	Style.kicker(top,"Train Game   /   Indian Railways").size_flags_horizontal=SIZE_EXPAND_FILL
	Style.kicker(top,"Drive   ·   Ride   ·   Dispatch",Style.MUTED)
	var space:=Control.new();space.custom_minimum_size.y=18;col.add_child(space)
	var hero:=Style.label(col,"KERALA\nCOAST",68);hero.add_theme_constant_override("line_spacing",-6)
	hero.add_theme_font_override("font",Style.font(700,100,false,1))
	subtitle=Style.label(col,preload("res://game/map_words.gd").subtitle(),20,Style.ACCENT)
	var places:=HBoxContainer.new();places.add_theme_constant_override("separation",8);col.add_child(places)
	for place in preload("res://game/map_words.gd").places():
		if places.get_child_count()>0:Style.label(places,"·",15,Style.FAINT)
		Style.label(places,place,15,Style.MUTED)
	var main:=HBoxContainer.new();main.size_flags_vertical=SIZE_EXPAND_FILL;main.add_theme_constant_override("separation",40);col.add_child(main)
	var menu:=VBoxContainer.new();menu.custom_minimum_size.x=360;menu.add_theme_constant_override("separation",6);main.add_child(menu)
	for entry in [["services","Choose your journey","Departures, stops and encounters for every service."],["drives","Short drives","Twenty to forty-five minutes of the real day, each with something to do."],["continue","Continue journey","Resume your most recent saved railway."],["explore","Explore by time","Visit a station or join a service throughout the day."],["saves","Saved journeys","Your manual saves and recovery checkpoints."],["logbook","Logbook","The journeys you have driven to their end, their totals and your bests."],["settings","Settings & controls","Tune your experience before you travel."],["benchmark","Benchmark this PC","Measure frame rate and fast-forward here, with your own graphics settings."],["quit","Quit to desktop","Leave the railway for now."]]:
		var b:=Button.new();b.text=entry[1];b.alignment=HORIZONTAL_ALIGNMENT_LEFT;Style.button(b,46);b.add_theme_font_size_override("font_size",19)
		b.add_theme_font_override("font",Style.font(500))
		# Quiet rows over the picture; the one in hand is lit and marked at its left edge.
		var row:=Style.glass(0,.62,8);row.content_margin_left=18;row.content_margin_right=14;row.shadow_size=0;row.border_color=Color(1,1,1,.06)
		var lit:=Style.glass(0,.90,8);lit.content_margin_left=18;lit.content_margin_right=14;lit.shadow_size=0
		lit.border_color=Style.ACCENT;lit.set_border_width_all(0);lit.border_width_left=3
		b.add_theme_stylebox_override("normal",row);b.add_theme_stylebox_override("hover",lit);b.add_theme_stylebox_override("pressed",lit)
		var ring:=Style.focus();ring.set_border_width_all(0);ring.border_width_left=3;ring.bg_color=Color(Style.ACCENT.r,Style.ACCENT.g,Style.ACCENT.b,.10)
		b.add_theme_stylebox_override("focus",ring)
		menu.add_child(b);buttons[entry[0]]=b
		b.pressed.connect(func():_activate(entry[0]))
		_hints[entry[0]]=entry[2]
		b.focus_entered.connect(func():_last_action=entry[0];_show_hint(entry[0]))
		b.mouse_entered.connect(func():_show_hint(entry[0]))
	var right:=VBoxContainer.new();right.size_flags_horizontal=SIZE_EXPAND_FILL;main.add_child(right)
	var fill:=Control.new();fill.size_flags_vertical=SIZE_EXPAND_FILL;right.add_child(fill)
	var card:=PanelContainer.new();card.add_theme_stylebox_override("panel",Style.glass(22,.84,12));right.add_child(card)
	var notes:=VBoxContainer.new();notes.add_theme_constant_override("separation",10);card.add_child(notes)
	info_heading=Style.kicker(notes,"ONE RAILWAY. YOUR WAY TO TRAVEL.")
	info_title=Style.label(notes,"Take the controls, find a window seat, or watch the traffic from a platform.",22)
	info_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	info=Style.label(notes,"Departures, stops and encounters for every service.",16,Style.MUTED);info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	Style.divider(col)
	var bottom:=HBoxContainer.new();col.add_child(bottom)
	var keys:=HBoxContainer.new();keys.add_theme_constant_override("separation",8);keys.size_flags_horizontal=SIZE_EXPAND_FILL;bottom.add_child(keys)
	for hint in [["A","Enter","Select"],["D-pad","↑ ↓","Move"],["F11","","Fullscreen"]]:
		Style.keycap(keys,hint[0])
		if not hint[1].is_empty():Style.keycap(keys,hint[1])
		Style.label(keys,hint[2]+"      ",14,Style.MUTED)
	footer=Style.label(bottom,"",14,Style.MUTED);footer.hide()
	Style.label(bottom,preload("res://game/build_version.gd").current(),12,Style.MUTED)
	options=PanelContainer.new();add_child(options);options.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# A page of its own: a comfortable measure on the left, not rows the width of the screen.
	var page:=Style.box(Style.INK,0);page.set_border_width_all(0);page.set_corner_radius_all(0)
	page.content_margin_left=64;page.content_margin_right=64;page.content_margin_top=44;page.content_margin_bottom=34
	options.add_theme_stylebox_override("panel",page);options.hide()
	var opt:=VBoxContainer.new();opt.add_theme_constant_override("separation",14);options.add_child(opt)
	opt.custom_minimum_size.x=1080;opt.size_flags_horizontal=SIZE_SHRINK_BEGIN
	settings_kicker=Style.kicker(opt,"Make yourself at home");settings_title=Style.label(opt,"Settings & controls",36)
	settings_title.add_theme_font_override("font",Style.font(600))
	var scroll:=ScrollContainer.new();scroll.follow_focus=true;scroll.size_flags_vertical=SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;opt.add_child(scroll)
	option_list=VBoxContainer.new();option_list.size_flags_horizontal=SIZE_EXPAND_FILL;option_list.add_theme_constant_override("separation",8);scroll.add_child(option_list)
	settings_status=Style.label(opt,"Changes are saved for your next journey.  B / Esc back",15,Style.MUTED)
	settings_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	guide=preload("res://game/controller_guide.gd").new()
	guide.go_back=func():guide.hide();show_settings();focus_setting("Controller layout")
	# The guide must be a sibling of the settings panel, above it.
	# The page behind is dimmed away while the guide is up, so the guide reads on its own.
	var shade:=ColorRect.new();shade.color=Color(Style.INK.r,Style.INK.g,Style.INK.b,.94);shade.mouse_filter=MOUSE_FILTER_STOP
	add_child(shade);shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT);shade.hide()
	guide.visibility_changed.connect(func():shade.visible=guide.visible)
	if guide.get_parent()==null:add_child(guide)
	guide.hide();resized.connect(queue_redraw)
	_make_weather_page()
	_drive_asked_for.call_deferred()
	resized.connect(_fit.bind(margin,col,hero,space));_fit(margin,col,hero,space)

func _fit(margin: MarginContainer, col: VBoxContainer, hero: Label, space: Control) -> void:
	var compact:=size.y<800
	col.add_theme_constant_override("separation",8 if compact else 12)
	hero.add_theme_font_size_override("font_size",50 if compact else 68)
	space.custom_minimum_size.y=6 if compact else 18
	for edge in ["top","bottom"]:margin.add_theme_constant_override("margin_"+edge,22 if compact else 28)
	for b in buttons.values():b.custom_minimum_size.y=42 if compact else 46

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("0b1721"))
	if _background!=null:
		var scale_factor:=maxf(size.x/_background.get_width(),size.y/_background.get_height())
		var extent:=_background.get_size()*scale_factor
		draw_texture_rect(_background,Rect2((size-extent)*.5,extent),false)
	if _shade!=null:draw_texture_rect(_shade,Rect2(Vector2.ZERO,size),false)
	for i in 32:
		var y:=float(i)/32
		draw_rect(Rect2(0,y*size.y,size.x,size.y/32+1),Color(.015,.035,.05,pow(y,4)*.65))

func _activate(action: String) -> void:
	if action=="settings":show_settings()
	elif action=="benchmark":show_benchmark()
	elif action=="logbook":show_logbook()
	elif action=="drives":show_drives()
	else:chosen.emit(action)

# ---- Short drives (docs/disruptions/drives.md) ----

var drives

## `start`: a drive to begin at once (the next one, from the report of the last).
func show_drives(start: String="") -> void:
	if drives==null:
		drives=preload("res://game/drive_page.gd").new();add_child(drives)
		drives.closed.connect(func():drives.hide();buttons.drives.grab_focus())
	drives.show();drives.open(start)

func drives_open() -> bool:
	return drives!=null and drives.visible

## A journey's report asked for another drive, or for the list.
func _drive_asked_for() -> void:
	var tree:=get_tree()
	if tree==null or not tree.has_meta("launch_drive"):return
	var wanted:=str(tree.get_meta("launch_drive"));tree.remove_meta("launch_drive")
	show_drives(wanted)

# ---- Logbook (docs/journey-report.md) ----

var logbook

func show_logbook() -> void:
	if logbook==null:
		logbook=preload("res://game/journey_pages.gd").new();add_child(logbook)
		logbook.closed.connect(func():logbook.hide();buttons.logbook.grab_focus())
	logbook.show();logbook.show_logbook()

func logbook_open() -> bool:
	return logbook!=null and logbook.visible

# ---- Benchmark ----

const Benchmark:=preload("res://game/performance_benchmark.gd")

## The benchmark page: what it does, the two ways to run it, and what the last
## runs found. `latest` is the run just finished, when there is one.
func show_benchmark(latest: Dictionary={}) -> void:
	_settings_group="benchmark";options.show();guide.hide()
	settings_kicker.text="HOW DOES IT RUN HERE?"
	settings_title.text="Benchmark this PC"
	settings_status.text="Runs with your own graphics settings, V-sync off.  B / Esc back";settings_status.modulate=Color.WHITE
	for c in option_list.get_children():option_list.remove_child(c);c.queue_free()
	_setting("Back",func():back())
	var runs: Array=Benchmark.history(6)
	if not latest.is_empty() and (runs.is_empty() or str(runs[0].get("when",""))!=str(latest.get("when",""))):runs.push_front(latest)
	var explain:=Style.label(option_list,"The game takes the %s railway with all %d services and rides the train that is running in to %s, where other trains are standing, with the AI driving: first from the cab, then with your head out, then turned to look back along the train as it comes to a stand. Then it fast-forwards at ×8 and ×16. Nothing is saved to your journeys." % [Benchmark.ARRIVAL.clock,int(preload("res://persistence/operating_days.gd").definition("round_the_clock").count),Benchmark.ARRIVAL.station],16,Style.MUTED)
	explain.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_setting("Run the full benchmark  ·  about 6 minutes",func():chosen.emit("benchmark_full"))
	_setting("Run the arrival only  ·  about 4 minutes, no fast-forward",func():chosen.emit("benchmark_quick"))
	if runs.is_empty():
		Style.label(option_list,"No runs yet. Results will be kept here, newest first.",16,Style.MUTED)
	else:
		var before:={}
		if _state(runs[0]) in ["full run","arrival only","quick check"]:
			for index in range(1,runs.size()):
				if _state(runs[index])==_state(runs[0]):
					before=runs[index];break
		_benchmark_result(runs[0],before,not latest.is_empty())
		if runs.size()>1:
			Style.kicker(option_list,"Earlier runs",Style.MUTED)
			for index in range(1,runs.size()):_benchmark_line(runs[index])
	option_list.get_child(2 if latest.is_empty() else 0).grab_focus()

static func _when(run: Dictionary) -> String:
	var unix:=float(run.get("unix",0))
	if unix<=0:return str(run.get("when",""))
	var zone: Dictionary=Time.get_time_zone_from_system()
	var local:=Time.get_datetime_dict_from_unix_time(int(unix)+int(zone.get("bias",0))*60)
	return "%d %s %d, %02d:%02d" % [local.day,["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"][local.month-1],local.year,local.hour,local.minute]

static func _state(run: Dictionary) -> String:
	if run.get("cancelled",false):return "stopped early"
	if not str(run.get("error","")).is_empty():return "did not finish"
	if run.get("arrival_only",false):return "arrival only"
	return "quick check" if run.get("quick",false) else "full run"

## Typical frame rate with the railway running: the middle of the running views.
static func _typical(run: Dictionary) -> float:
	var rates:=[]
	for row: Dictionary in run.get("views",[]):
		if str(row.view).begins_with("arrival_") or str(row.view).ends_with("_live") or str(row.view)=="day_live_cab":rates.append(float(row.fps))
	if rates.is_empty():
		for row: Dictionary in run.get("views",[]):rates.append(float(row.fps))
	if rates.is_empty():return 0.0
	rates.sort()
	return rates[rates.size()/2]

func _benchmark_line(run: Dictionary) -> void:
	var forward:=""
	for row: Dictionary in run.get("fast_forward",[]):forward+="   ×%d reached ×%.1f" % [int(row.asked),float(row.reached)]
	var line:=Style.label(option_list,"%s   ·   %s   ·   %d fps typical%s   ·   %s" % [_when(run),_state(run),roundi(_typical(run)),forward,str(run.get("build",""))],15,Style.MUTED)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _figure(parent: Node, caption: String, value: String, note: String, colour: Color=Style.TEXT) -> void:
	var tile:=PanelContainer.new();tile.size_flags_horizontal=SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel",Style.box(Style.RAISED,18));parent.add_child(tile)
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",2);tile.add_child(column)
	Style.kicker(column,caption,Style.MUTED)
	var number:=Style.label(column,value,40,colour);number.add_theme_font_override("font",Style.figures(600))
	Style.label(column,note,14,Style.MUTED)

func _benchmark_result(run: Dictionary, before: Dictionary, fresh: bool) -> void:
	var card:=PanelContainer.new();card.add_theme_stylebox_override("panel",Style.card(Style.SURFACE,24));option_list.add_child(card)
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",14);card.add_child(column)
	var heading:=HBoxContainer.new();heading.add_theme_constant_override("separation",10);column.add_child(heading)
	Style.kicker(heading,"Just measured" if fresh else "Latest run")
	Style.chip(heading,_state(run).to_upper(),Style.GOLD if _state(run)!="full run" else Style.ACCENT)
	var resolution: Array=run.get("resolution",[])
	var where:=Style.label(heading,"%s   ·   %s%s   ·   %s graphics   ·   %s" % [_when(run),str(run.get("adapter","")),("   ·   %d × %d" % [int(resolution[0]),int(resolution[1])]) if resolution.size()==2 else "",str(run.get("preset","Custom")),str(run.get("build",""))],14,Style.MUTED)
	# On a line of its own: beside the heading, a packaged build's long name pushed the date out of sight.
	heading.remove_child(where);column.add_child(where);where.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if not str(run.get("error","")).is_empty():Style.label(column,str(run.error),15,Style.GOLD)
	var views: Array=run.get("views",[])
	if views.is_empty():
		Style.label(column,"Stopped before the first view was measured.",16,Style.MUTED);return
	var tiles:=HBoxContainer.new();tiles.add_theme_constant_override("separation",12);column.add_child(tiles)
	var typical:=_typical(run)
	var change:=""
	if not before.is_empty() and _typical(before)>0:
		var difference:=typical-_typical(before)
		var kind:=_state(run)
		change=("no change since the last %s" % kind) if absf(difference)<.5 else "%s%d fps since the last %s" % ["+" if difference>0 else "−",roundi(absf(difference)),kind]
	_figure(tiles,"Typical, railway running","%d fps" % roundi(typical),change if not change.is_empty() else "the middle of the running views")
	var worst: Dictionary=views[0]
	for row: Dictionary in views:
		if float(row.low)<float(worst.low):worst=row
	_figure(tiles,"Roughest moments","%d fps" % roundi(float(worst.low)),"slowest 1% of frames, "+str(worst.name).get_slice(",",0))
	for row: Dictionary in run.get("fast_forward",[]):
		var met: bool=float(row.reached)>=float(row.asked)*.97
		# Paced fast-forward keeps the frames short and reaches less instead: say both.
		var note: String=("keeps up" if met else "the simulation is the limit")+("  ·  %d fps" % roundi(float(row.fps)) if row.has("fps") else "")
		_figure(tiles,"Fast-forward ×%d" % int(row.asked),"×%.1f" % float(row.reached),note,Style.TEXT if met else Style.GOLD)
	var table:=GridContainer.new();table.columns=4;table.add_theme_constant_override("h_separation",28);table.add_theme_constant_override("v_separation",6);column.add_child(table)
	for title in ["View","Frame rate","Slowest 1%","A typical frame"]:
		var head:=Style.kicker(table,title,Style.MUTED)
		if title=="View":head.size_flags_horizontal=SIZE_EXPAND_FILL
		else:head.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for row: Dictionary in views:
		Style.label(table,str(row.name),16).size_flags_horizontal=SIZE_EXPAND_FILL
		for cell in ["%d fps" % roundi(float(row.fps)),"%d fps" % roundi(float(row.low)),"%.1f ms" % float(row.median_ms)]:
			var figure:=Style.label(table,cell,16,Style.TEXT if cell.ends_with("fps") else Style.MUTED)
			figure.add_theme_font_override("font",Style.figures(500));figure.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if run.has("file"):
		var kept:=Style.label(column,"Full report: "+str(run.file),13,Style.FAINT);kept.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func open() -> void:
	show();options.hide()
	if weather_page!=null:weather_page.hide()
	if logbook!=null:logbook.hide()
	if drives!=null:drives.hide()
	guide.hide();buttons.get(_last_action,buttons.services).grab_focus()

# ---- Developer start (Ctrl+D; not in the menu) ----

## The development launcher's choices (game/dev_launch.gd, docs/dev-launcher.md) as flags.
signal developer_start(args: PackedStringArray)
const DEV_SETTINGS:="user://dev_launcher.cfg"
const DEV_CHOICES:={
	save=[["","None"],["latest","Latest save"],["quick","Quick save"],["1","Slot 1"],["2","Slot 2"],["3","Slot 3"],["4","Slot 4"],["5","Slot 5"],["auto1","Recovery 1"],["auto2","Recovery 2"],["auto3","Recovery 3"]],
	driver=[["","AI for a service or time; a save as saved"],["ai","The AI drives"],["drive","You drive"]],
	speed=[["","Normal time"],["2","×2"],["4","×4"],["8","×8"],["16","×16"],["32","×32"]],
	weather=[["","As in settings"],["clear","Clear"],["hazy","Humid haze"],["overcast","Overcast"],["light","Light rain"],["medium","Medium rain"],["heavy","Heavy rain"],["stormy","Stormy"],["changing","Monsoon (changing)"]],
	hud=[["","Shown"],["clean","Hidden (F4)"]]}
var _dev_fields:={}

## A page of its own for the development launcher, reached with Ctrl+D on Home: the same
## choices as tools/dev-launch.ps1, its command line to copy, and Start. `message` is a
## reason the last choice could not start.
func show_developer(message: String="") -> void:
	_settings_group="developer";options.show();guide.hide()
	settings_kicker.text="FOR DEVELOPMENT   ·   CTRL+D"
	settings_title.text="Developer start"
	settings_status.text="Starts straight away, with no menus: the same as tools/dev-launch.ps1 (docs/dev-launcher.md).  Esc back"
	settings_status.modulate=Color.WHITE
	for c in option_list.get_children():option_list.remove_child(c);c.queue_free()
	_setting("Back",func():back())
	var config:=ConfigFile.new();config.load(DEV_SETTINGS)
	var grid:=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",18);grid.add_theme_constant_override("v_separation",10);option_list.add_child(grid)
	_dev_fields={}
	_dev_text(grid,"service","Service","V001   ·   empty: none",config)
	_dev_text(grid,"time","Time","07:20   ·   07:21:30   ·   D2-06:30   ·   empty: the service's own start",config)
	_dev_choice(grid,"save","Save",config)
	_dev_text(grid,"view","View","cab · headout:left:back · passenger:middle · seat:3:41 · platform:ERS:1 · track:EDGE:250 · free · tied · outside:far · desk",config)
	_dev_choice(grid,"driver","Driver",config)
	_dev_choice(grid,"speed","Speed",config)
	_dev_choice(grid,"weather","Weather",config)
	_dev_choice(grid,"hud","HUD",config)
	_dev_fields._command=Style.label(option_list,"",15,Style.MUTED);_dev_fields._command.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_setting("Start",func():_dev_save();developer_start.emit(_dev_args()))
	_setting("Copy the command line",func():DisplayServer.clipboard_set(_dev_command());settings_status.text="Copied: "+_dev_command())
	_dev_update()
	if not message.is_empty():settings_status.text=message;settings_status.modulate=Color("ffb677")
	_dev_fields.service.grab_focus()

func _dev_text(grid: GridContainer,key: String,caption: String,hint: String,config: ConfigFile) -> void:
	Style.label(grid,caption,17)
	var field:=LineEdit.new();field.placeholder_text=hint;field.custom_minimum_size=Vector2(820,42);field.text=str(config.get_value("developer",key,""))
	field.text_changed.connect(func(_t):_dev_update());field.text_submitted.connect(func(_t):_dev_save();developer_start.emit(_dev_args()))
	grid.add_child(field);_dev_fields[key]=field

func _dev_choice(grid: GridContainer,key: String,caption: String,config: ConfigFile) -> void:
	Style.label(grid,caption,17)
	var picker:=OptionButton.new();picker.custom_minimum_size=Vector2(420,42);picker.size_flags_horizontal=SIZE_SHRINK_BEGIN
	var kept:=str(config.get_value("developer",key,""))
	for entry: Array in DEV_CHOICES[key]:
		picker.add_item(entry[1])
		if entry[0]==kept:picker.select(picker.item_count-1)
	picker.item_selected.connect(func(_i):_dev_update())
	grid.add_child(picker);_dev_fields[key]=picker

func _dev_value(key: String) -> String:
	var field=_dev_fields.get(key)
	if field is LineEdit:return field.text.strip_edges()
	if field is OptionButton:return str(DEV_CHOICES[key][maxi(field.selected,0)][0])
	return ""

## The choices as the game's flags.
func _dev_args() -> PackedStringArray:
	var args:=PackedStringArray()
	for key in ["service","time","save","view"]:
		if not _dev_value(key).is_empty():args.append("--dev-%s=%s" % [key,_dev_value(key)])
	if not _dev_value("driver").is_empty():args.append("--dev-"+_dev_value("driver"))
	if not _dev_value("speed").is_empty():args.append("--dev-speed="+_dev_value("speed"))
	if not _dev_value("weather").is_empty():args.append("--dev-weather="+_dev_value("weather"))
	if _dev_value("hud")=="clean":args.append("--dev-clean")
	return args

## The same choices for tools/dev-launch.ps1.
func _dev_command() -> String:
	var words:=["tools/dev-launch.ps1"]
	for pair in [["service","-Service"],["time","-Time"],["save","-Save"],["view","-View"],["speed","-Speed"],["weather","-Weather"]]:
		var value:=_dev_value(pair[0])
		if not value.is_empty():words.append(pair[1]+" "+("'"+value+"'" if " " in value else value))
	if _dev_value("driver")=="ai":words.append("-AI")
	if _dev_value("driver")=="drive":words.append("-Drive")
	if _dev_value("hud")=="clean":words.append("-Clean")
	return " ".join(words)

func _dev_update() -> void:
	if _dev_fields.has("_command"):_dev_fields._command.text="As a command:  "+_dev_command()+"\nIn the game:  TrainGame.exe -- "+" ".join(_dev_args())

func _dev_save() -> void:
	var config:=ConfigFile.new()
	for key in ["service","time","save","view","driver","speed","weather","hud"]:config.set_value("developer",key,_dev_value(key))
	config.save(DEV_SETTINGS)

func update_saves(entries: Array, checking: bool=false) -> void:
	var readable:=entries.filter(func(row):return row.get("readable",true))
	_resume_entry=readable[0].duplicate(true) if not checking and not readable.is_empty() else {}
	buttons.continue.disabled=checking or readable.is_empty()
	buttons.continue.text="Checking saved journeys…" if checking else "Continue journey"
	buttons.continue.tooltip_text="No readable saved journeys yet" if readable.is_empty() else readable[0].name+" · "+readable[0].clock
	if checking or readable.is_empty():buttons.continue.focus_mode=FOCUS_NONE
	else:buttons.continue.focus_mode=FOCUS_ALL
	if _last_action=="continue":_show_hint("continue")

func _show_hint(action: String) -> void:
	if info==null:return
	info_heading.text="ONE RAILWAY. YOUR WAY TO TRAVEL."
	info_title.text="Take the controls, find a window seat, or watch the traffic from a platform."
	info.text=_hints.get(action,"")
	if action!="continue" or _resume_entry.is_empty():return
	var summary: Dictionary=_resume_entry.get("summary",{})
	info_heading.text="RESUME PREVIOUS BACKUP" if _resume_entry.get("backup",false) else "RESUME YOUR RAILWAY"
	info_title.text=str(summary.get("title",_resume_entry.get("name","Saved journey")))
	info.text="%s · %s" % [_resume_entry.get("service",""),_resume_entry.get("clock","")]
	if not str(summary.get("viewpoint","")).is_empty():info.text+="\n"+str(summary.viewpoint)+" · "+str(summary.get("control",""))
	if summary.get("total",0)>0:info.text+="\n%d / %d stops completed" % [summary.get("stops",0),summary.total]
	info.text+="\nSaved "+str(summary.get("saved_at",_resume_entry.get("saved_at","Unknown time")))+" · resumes paused"

func load_feedback(message: String,failed: bool=false) -> void:
	info_heading.text="COULD NOT OPEN JOURNEY" if failed else "BACK AT HOME"
	info_title.text="Your saved journeys are unchanged."
	info.text=message

## The weather screen (game/weather_screen.gd): the presets and fixed levels beside an overview
## of the whole railway with the highlighted one's rain over it. A page of its own over the
## settings; B / Esc returns to Light & shadow.
var weather_page: PanelContainer
var weather_screen

func show_weather() -> void:
	_make_weather_page()
	graphics.restore()
	# A seed for the preview, kept for the session and handed to the next journey when a
	# weather is used (game/weather_driver.gd hand_seed).
	# (The same seed Explore by time shows, game/weather_map_rain.gd journey_seed.)
	var Rain:=preload("res://game/weather_map_rain.gd")
	if Rain.journey_seed<0:Rain.journey_seed=preload("res://game/weather_field.gd").random_seed()
	weather_page.show();weather_screen.open(str(graphics.values.weather),-1.0,Rain.journey_seed)

## Made with Home (hidden), so the screen opens without building anything.
func _make_weather_page() -> void:
	if weather_page==null:
		weather_page=PanelContainer.new();add_child(weather_page);weather_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var page:=Style.box(Style.INK,0);page.set_border_width_all(0);page.set_corner_radius_all(0)
		page.content_margin_left=56;page.content_margin_right=56;page.content_margin_top=40;page.content_margin_bottom=32
		weather_page.add_theme_stylebox_override("panel",page)
		weather_screen=preload("res://game/weather_screen.gd").new();weather_page.add_child(weather_screen)
		weather_screen.applied.connect(func(choice: String):
			if graphics.set_option("weather",choice):preference_result(graphics.save())
			# The next journey takes the seed previewed, so it meets the showers on the map.
			preload("res://game/weather_driver.gd").hand_seed(weather_screen.field_seed))
		weather_page.hide()

func weather_open() -> bool:
	return weather_page!=null and weather_page.visible

func show_settings(group: String="") -> void:
	if group=="lighting" or group.is_empty():preload("res://game/weather_overview.gd").warm()
	_settings_group=group;graphics.restore();options.show()
	settings_kicker.text="MAKE YOURSELF AT HOME"
	settings_title.text="Settings & controls"
	settings_status.text="Changes are saved for your next journey.  B / Esc back";settings_status.modulate=Color.WHITE
	for c in option_list.get_children():option_list.remove_child(c);c.queue_free()
	_setting("Back",func():back())
	if group.is_empty():
		_setting("Controller layout",func():guide.show();guide.open(0);guide.tabs[0].grab_focus())
		_setting("Controller preferences",func():show_settings("controller"))
		_setting("Sound mixer",func():show_settings("sound"))
		_setting("Display mode · "+("Fullscreen" if display.is_fullscreen() else "Windowed"),func():display.toggle();show_settings();focus_setting("Display mode"))
		_setting("Graphics preset · "+graphics.preset_name(),func():show_settings("presets"))
		_setting("Assists · "+Assists.preset_name(),func():show_settings("assists"))
		var Trouble:=preload("res://game/disruption_choice.gd")
		_setting(Trouble.TITLE+" · "+Trouble.words(Trouble.chosen()),func():show_settings("trouble"))
		for key in graphics.GROUPS:_setting(graphics.GROUPS[key].capitalize(),func():show_settings(key))
	elif group=="controller" or group.begins_with("sound"):
		preferences.build(self,group)
	elif group=="assists":
		settings_title.text="Assists"
		settings_status.text="Driving aids and notices on the HUD. Saved at once.  B / Esc back"
		for preset in Assists.PRESETS:
			var p:=_setting("Preset: "+preset+(" · selected" if Assists.preset_name()==preset else ""),func():var result: int=Assists.apply_preset(preset);show_settings(group);focus_setting("Preset: "+preset);preference_result(result))
			p.tooltip_text=Assists.PRESETS[preset]
		for heading in Assists.GROUPS:
			Style.label(option_list,heading.to_upper(),13,Style.MUTED)
			if heading=="Signals":_protection_setting(group)
			for row in Assists.LIST:
				if row[1]!=heading:continue
				var id: String=row[0];var name: String=row[2]
				var b:=_setting(name+" · "+("On" if Assists.on(id) else "Off"),func():var result: int=Assists.toggle(id);show_settings(group);focus_setting(name+" ·");preference_result(result))
				b.tooltip_text=row[3]
				var help:=Style.label(option_list,row[3],14,Style.MUTED);help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	elif group=="trouble":preload("res://game/disruption_choice.gd").build(self)
	elif group=="presets":
		settings_title.text="Graphics presets"
		for preset in graphics.PRESETS:_setting(preset+(" · selected" if graphics.preset_name()==preset else ""),func():graphics.preset(preset);var result: int=graphics.save();show_settings(group);focus_setting(preset);preference_result(result))
	else:
		settings_title.text=graphics.GROUPS.get(group,group).capitalize()
		for key in graphics.OPTIONS:
			var spec: Dictionary=graphics.OPTIONS[key]
			if spec.group!=group:continue
			var b:=_setting(spec.label+" · "+graphics.label_for(key),func():
				# The weather has a screen of its own: the choices beside a map of what each does.
				if key=="weather":show_weather();return
				var index: int=spec.values.find(graphics.values[key]);graphics.set_option(key,spec.values[(index+1)%spec.values.size()]);var result: int=graphics.save();show_settings(group)
				focus_setting(spec.label);preference_result(result))
			b.tooltip_text=spec.help
			var help:=Style.label(option_list,spec.help,15,Style.MUTED);help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	option_list.get_child(0).grab_focus()
	if mixer()!=null:mixer().grab_focus()

## The sound mixer's screen when its page is the one open (game/sound_mix_panel.gd).
func mixer() -> Control:
	if not options.visible or guide.visible or _settings_group!="sound":return null
	return preferences.mixer if preferences.mixer!=null and is_instance_valid(preferences.mixer) else null

func preference_result(result: int) -> void:
	settings_status.text="Saved for your next journey.  B / Esc back" if result==OK else "Could not save preferences. Check access to the user-data folder, then try again."
	settings_status.modulate=Color.WHITE if result==OK else Color("ffb677")

func focus_setting(prefix: String) -> void:
	for child in option_list.get_children():
		if child is Button and child.text.begins_with(prefix):child.grab_focus();return

func _setting(text: String, callback: Callable) -> Button:
	var b:=Button.new();b.text=text;b.alignment=HORIZONTAL_ALIGNMENT_LEFT;Style.button(b,46);option_list.add_child(b);b.pressed.connect(callback);return b

func back() -> void:
	if logbook_open():logbook.back();return
	if drives_open():drives.back();return
	if weather_open():weather_page.hide();show_settings("lighting");focus_setting("Weather")
	elif guide.visible:guide.hide();option_list.get_child(1).grab_focus()
	elif options.visible:
		if _settings_group=="benchmark":
			options.hide();buttons.benchmark.grab_focus()
		elif _settings_group=="developer":
			options.hide();buttons.get(_last_action,buttons.services).grab_focus()
		elif _settings_group=="controller" or _settings_group.begins_with("sound"):
			var parent: Dictionary=preferences.parent(_settings_group);show_settings(parent.page);focus_setting(parent.focus)
		elif _settings_group=="assists":
			show_settings();focus_setting("Assists")
		elif _settings_group=="trouble":
			show_settings();focus_setting(preload("res://game/disruption_choice.gd").TITLE)
		elif not _settings_group.is_empty():
			var prefix: String="Graphics preset" if _settings_group=="presets" else graphics.GROUPS.get(_settings_group,_settings_group).capitalize()
			show_settings();focus_setting(prefix)
		else:options.hide();buttons.settings.grab_focus()
	else:buttons.services.grab_focus()

## How strict the protection of a train driven by hand is (game/cab_protection.gd).
func _protection_setting(group: String) -> void:
	var cab:=preload("res://game/cab_protection.gd").new();cab.load_level()
	_setting("Train protection · "+cab.LEVEL_NAMES[cab.level],func():
		var result: int=cab.save_level(cab.next_level());show_settings(group);focus_setting("Train protection ·");preference_result(result))
	var help:=Style.label(option_list,"When you drive. "+cab.LEVEL_HELP[cab.level],14,Style.MUTED);help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func navigate(direction: Vector2i) -> void:
	if weather_open():weather_screen.navigate(direction);return
	if drives_open() and drives.navigate(direction):return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus==null:buttons.services.grab_focus();return
	var next:=focus.find_valid_focus_neighbor(SIDE_BOTTOM if direction.y>0 else SIDE_TOP if direction.y<0 else SIDE_RIGHT if direction.x>0 else SIDE_LEFT)
	if next!=null:next.grab_focus()

func confirm() -> void:
	if weather_open():weather_screen.apply();return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is Button and not focus.disabled:focus.pressed.emit()

func scroll(amount: float) -> void:
	if logbook_open():logbook.scroll(amount);return
	if drives_open():return
	if weather_open():return
	if guide.visible:guide.scroll.scroll_vertical+=roundi(amount)
	elif options.visible:option_list.get_parent().scroll_vertical+=roundi(amount)
