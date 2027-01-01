extends RefCounted
## Physical, double-sided lettering with measured widths and script shaping.
const Words := preload("res://game/label_words.gd")
const WIDTH := 5.6
const HEIGHT := 1.5
static var _font: SystemFont
## Station builders run on worker threads and measure with this one font: its glyph
## cache is not safe to use from two threads at once (the thread audit of 10 December
## 2026 killed the process in 4 s that way), so the font is made and measured under a lock.
static var _font_lock := Mutex.new()
static func font() -> SystemFont:
	_font_lock.lock()
	if _font == null:
		var made:=SystemFont.new()
		made.font_weight=700
		made.font_names=PackedStringArray(["Nirmala UI","Noto Sans Malayalam","Noto Sans Tamil","Arial"])
		_font=made
	_font_lock.unlock()
	return _font
## Width of `text` and the font's line height at `size`, measured under the lock: (width, height).
static func measure(text: String, size: int=96) -> Vector2:
	var f:=font()
	_font_lock.lock()
	var out:=Vector2(f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x,f.get_height(size))
	_font_lock.unlock()
	return out
const Names := preload("res://game/station_board_names.gd")
static func lines(station: Dictionary) -> Array:
	var local:=Names.local(station)
	var english: String=station.get("board_name",station.name).to_upper()
	var hindi:=Names.hindi(station)
	var result: Array=[]
	if not local.is_empty():result.append(local)
	if not hindi.is_empty():result.append(hindi)
	result.append(english)
	return result
static func add(root: Node3D,station: Dictionary,position: Vector3,basis: Basis) -> void:
	var rows:=lines(station)
	for face in [1,-1]:
		var facing:=basis if face==1 else basis*Basis(Vector3.UP,PI)
		for index in rows.size():
			var label:=Label3D.new()
			label.name="StationName_"+str(face)+"_"+str(index)
			Words.put(label,&"font",font());Words.put(label,&"font_size",96);Words.put(label,&"text",rows[index])
			var m:=measure(rows[index])
			var measured:=maxf(1,m.x)
			var row_height:=.40 if rows.size()==3 else .53
			Words.put(label,&"pixel_size",minf(row_height/m.y,(WIDTH-.42)/measured))
			Words.put(label,&"modulate",Color(.035,.035,.025));Words.put(label,&"outline_size",0)
			Words.put(label,&"no_depth_test",false);Words.put(label,&"double_sided",false)
			var step:=.44 if rows.size()==3 else .58
			label.position=position+basis.z*face*.061+Vector3.UP*((rows.size()-1)*step*.5-index*step)
			label.basis=facing;label.visibility_range_end=330
			root.add_child(label)
