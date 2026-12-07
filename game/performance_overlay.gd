extends CanvasLayer
## Optional live diagnostics for target-PC playtests (F10).
var game
var enabled := false
var _label: Label
var _panel: PanelContainer
var _elapsed := 0.0
var _frames: Array=[]
var _last_frame_usec:=0
var _render_timing:=preload("res://game/render_telemetry.gd").new()

func _exit_tree() -> void:
	_render_timing.close()

func _ready() -> void:
	layer=20
	# A panel in the lower left, clear of the driver's strip, in figures of one width
	# so the numbers do not shuffle as they change.
	const Look:=preload("res://game/menu_theme.gd")
	_panel=PanelContainer.new();add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical=Control.GROW_DIRECTION_BEGIN
	_panel.offset_left=16;_panel.offset_bottom=-48
	_panel.add_theme_stylebox_override("panel",Look.glass(14,.86))
	_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_label=Label.new()
	_label.add_theme_font_override("font",Look.figures(500))
	_label.add_theme_font_size_override("font_size",14)
	_label.add_theme_color_override("font_color",Look.TEXT)
	_label.add_theme_constant_override("line_spacing",3)
	_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	_panel.visible=false
	set_process(false)

func toggle() -> void:
	enabled=not enabled
	_panel.visible=enabled
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),enabled)
	set_process(enabled)
	_elapsed=1
	_frames.clear()
	_last_frame_usec=Time.get_ticks_usec()

func _process(delta: float) -> void:
	var now:=Time.get_ticks_usec()
	_frames.append((now-_last_frame_usec)*.001)
	_last_frame_usec=now
	if _frames.size()>240:_frames.pop_front()
	_elapsed+=delta
	if _elapsed<.5 or game==null: return
	_elapsed=0
	var audio_ms:=0.0
	var pending:=0
	for sound in game.train_audio.values():
		audio_ms+=sound.last_process_ms
		pending+=sound._events.size()
	var fps:=Performance.get_monitor(Performance.TIME_FPS)
	var gpu:=_render_timing.sample(get_viewport().get_viewport_rid()).x
	var timing = preload("res://game/audio_output_timing.gd")
	timing.refresh()
	var ordered:=_frames.duplicate();ordered.sort()
	_label.text="PERFORMANCE · F10 hide\n%d FPS · %.1f ms/frame · p95 %.1f · p99 %.1f · GPU %.1f ms\nAudio control %.2f ms · queued impacts %d · buses %d\nAudio output %s · buffer estimate %.1f ms + mix\nDraw calls %d · primitives %.2f M · nodes %d\nWindow %d × %d" % [
		roundi(fps),1000/maxf(1,fps),ordered[floori((ordered.size()-1)*.95)],ordered[floori((ordered.size()-1)*.99)],gpu,audio_ms,pending,AudioServer.bus_count,
		AudioServer.get_driver_name(),timing.output_latency*1000,
		roundi(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000000,
		roundi(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		get_window().size.x,get_window().size.y]
	_label.text+="\nGPU allocations %.2f GiB · textures %.2f · buffers %.2f" % [
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1073741824.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1073741824.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)/1073741824.0]
	if game.time_scale>1:
		# Paced fast-forward (game/step_pacer.gd): the speed reached and what the step costs.
		var pacer=game.step_pacer
		_label.text+="\nFast-forward ×%d · reached ×%.1f · step %.0f ms per simulated s · %s" % [game.time_scale,pacer.achieved(),pacer.cost_ms_per_s,
			("paced, %.0f ms a frame" % pacer.budget_ms) if pacer.enabled else "not paced"]
	if game.geographic_drive:
		var active:=0
		for worker in game.wv.workers:active+=int(not worker.runner.job.is_empty())
		_label.text+="\nScenery workers %d/%d · pending %d · warm %d · reuse %d\nStream main-thread %.2f ms" % [active,game.wv.workers.size(),game.wv.queue.size(),game.wv._warm.size(),game.wv.cache_hits,game.wv.last_stream_ms]
