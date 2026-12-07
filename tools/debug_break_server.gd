extends SceneTree
## Plays the Godot editor's side of the remote debugger, to get a hung game's script call
## stack without the editor (6 Dec 2026: R111's benchmark hung at 07:20:18).
##   <godot console> --headless --script res://tools/debug_break_server.gd -- [--port=6007] [--trigger=<file>] [--after=<s>]
## Start it first, then the game from source with `--remote-debug tcp://127.0.0.1:6007`.
## When <file> appears (or <after> seconds after the game connects) it sends "break";
## when the game stops it asks for the stack dump and prints it as STACK lines, then lets
## the game continue and asks again after 5 s (three dumps), then quits. If the game never
## answers the break, its main thread is stuck outside scripts (in the engine).
## Messages are [name, thread_id, data] Variants with a 4-byte length (PacketPeerStream).
var server := TCPServer.new()
var peer: StreamPeerTCP
var packets := PacketPeerStream.new()
var port := 6007
var trigger := ""
var after := -1.0
var connected_at := 0
var main_thread := 0
var broke_at := 0
var dumps := 0
var waiting_break := false
var last_break := 0
var seen := {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="): port = int(arg.get_slice("=", 1))
		if arg.begins_with("--trigger="): trigger = arg.get_slice("=", 1)
		if arg.begins_with("--after="): after = float(arg.get_slice("=", 1))
	var err := server.listen(port, "127.0.0.1")
	print("DEBUGSRV listening on %d: %s" % [port, error_string(err)])
	if err != OK: quit(1)

func _send(name: String, data: Array = []) -> void:
	packets.put_var([name, main_thread, data])

func _process(_delta: float) -> bool:
	if peer == null:
		if server.is_connection_available():
			peer = server.take_connection()
			packets.stream_peer = peer
			packets.input_buffer_max_size = 64 * 1024 * 1024
			connected_at = Time.get_ticks_msec()
			print("DEBUGSRV game connected")
		return false
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		print("DEBUGSRV game disconnected"); quit(0); return true
	while packets.get_available_packet_count() > 0:
		var msg = packets.get_var()
		if not (msg is Array) or msg.size() < 3: continue
		var name := str(msg[0])
		if main_thread == 0 and int(msg[1]) != 0: main_thread = int(msg[1])
		if not seen.has(name):
			seen[name] = true
			print("DEBUGSRV first '%s' from thread %s" % [name, msg[1]])
		if name == "debug_enter":
			print("DEBUGSRV game stopped after %d ms: %s" % [Time.get_ticks_msec() - broke_at, str(msg[2]).left(300)])
			main_thread = int(msg[1])
			_send("get_stack_dump")
		elif name == "stack_dump":
			if not waiting_break:
				# The game stopped on a script error by itself: show where, and go on.
				print("ERRSTACK (thread %s): %s" % [msg[1], str(msg[2]).left(600)])
				_send("continue")
				continue
			dumps += 1
			print("STACK dump %d (thread %s):" % [dumps, msg[1]])
			for frame in msg[2]:
				print("STACK   %s" % str(frame))
			_send("continue")
			waiting_break = false
			if dumps >= 3:
				print("DEBUGSRV done"); quit(0); return true
			last_break = Time.get_ticks_msec()
		elif name == "output" or name == "error":
			pass
	var due := false
	if not waiting_break:
		if dumps == 0:
			if trigger != "" and FileAccess.file_exists(trigger): due = true
			if after >= 0.0 and Time.get_ticks_msec() - connected_at > after * 1000.0: due = true
		elif Time.get_ticks_msec() - last_break > 5000: due = true
	if due:
		waiting_break = true; broke_at = Time.get_ticks_msec()
		print("DEBUGSRV sending break")
		_send("break")
	elif waiting_break and Time.get_ticks_msec() - broke_at > 60000 and broke_at > 0:
		print("DEBUGSRV no answer to break in 60 s: the main thread is stuck outside scripts")
		broke_at = 0
	return false
