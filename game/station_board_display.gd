extends Control
## One station information board page (departures or arrivals), drawn like a
## platform LCD: navy header with the station name and clock, amber rows on
## black. Used both inside the in-world TV screens (SubViewport) and in the
## full-screen interactive board.
const Board := preload("res://game/station_board.gd")
const NAVY := Color(.04,.12,.30)
const BLACK := Color(.012,.016,.024)
const STRIPE := Color(.035,.045,.065)
const AMBER := Color(1.0,.70,.16)
const WHITE := Color(.95,.96,.98)
const DIM := Color(.62,.66,.72)
const GREEN := Color(.35,.95,.45)
const RED := Color(1.0,.32,.26)
const SELECT := Color(.12,.30,.62)

var station_name := ""
var kind := "departures"
var rows: Array = []
var empty_text := "No trains in the next four hours" # shown without rows (Board.empty_text)
var now := 0.0
var first := 0          # first row shown (scrolling)
var selected := -1      # highlighted row, -1 for none (TV screens)
var platform := 0       # 0 = all platforms
var here_rows: Array = [] # the board numbers of those platforms' rows (Screens.groups)
var here: Array = []    # platform numbers of the surface this screen hangs over: named in the header, their trains marked
var visible_rows := 9
var font: Font

func _ready() -> void:
	font=ThemeDB.fallback_font

func row_height() -> float:
	return (size.y-header_height()-column_height())/float(visible_rows)

func header_height() -> float:
	return size.y*.15

func column_height() -> float:
	return size.y*.075

## Row index under a point in local coordinates, or -1.
func row_at(point: Vector2) -> int:
	var top:=header_height()+column_height()
	if point.y<top:return -1
	var k:=first+int((point.y-top)/row_height())
	return k if k<rows.size() else -1

func _columns() -> Array:
	# [title, fraction of width where the column starts]
	var other:="To" if kind=="departures" else "From"
	return [["Time",.015],["Train",.10],["Name",.19],[other,.49],["Exp",.715],["Pf",.815],["Status",.865]]

func _draw() -> void:
	var w:=size.x
	draw_rect(Rect2(Vector2.ZERO,size),BLACK)
	var hh:=header_height()
	draw_rect(Rect2(0,0,w,hh),NAVY)
	var big:=int(hh*.48)
	var title:="DEPARTURES" if kind=="departures" else "ARRIVALS"
	draw_string(font,Vector2(w*.015,hh*.66),title,HORIZONTAL_ALIGNMENT_LEFT,-1,big,AMBER)
	var name_x:=w*.015+font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,big).x+w*.025
	var label:=station_name+("   ·   Platform %d" % platform if platform>0 else "")
	var name_end:=w*.72
	if not here.is_empty() and platform==0:
		# This screen's own platform, as an amber plate (the colour of its rows' platform boxes).
		var plate:=("PLATFORM " if here.size()==1 else "PLATFORMS ")+" · ".join(here.map(func(n):return str(n)))
		var ps:=int(hh*.36)
		var pw:=font.get_string_size(plate,HORIZONTAL_ALIGNMENT_LEFT,-1,ps).x+hh*.3
		name_end=w*.715-pw
		draw_rect(Rect2(name_end,hh*.2,pw,hh*.6),AMBER)
		draw_string(font,Vector2(name_end+hh*.15,hh*.64),plate,HORIZONTAL_ALIGNMENT_LEFT,-1,ps,BLACK)
		name_end-=w*.015
	draw_string(font,Vector2(name_x,hh*.64),label,HORIZONTAL_ALIGNMENT_LEFT,name_end-name_x,int(hh*.36),WHITE)
	draw_string(font,Vector2(w*.735,hh*.66),Board.hhmm(now)+(":%02d" % (int(now)%60)),HORIZONTAL_ALIGNMENT_RIGHT,w*.25,big,WHITE)
	var ch:=column_height()
	var small:=int(ch*.58)
	draw_rect(Rect2(0,hh,w,ch),Color(.06,.07,.10))
	for c in _columns():draw_string(font,Vector2(w*c[1],hh+ch*.72),c[0],HORIZONTAL_ALIGNMENT_LEFT,-1,small,DIM)
	var rh:=row_height()
	var text:=int(rh*.5)
	var top:=hh+ch
	if rows.is_empty():
		draw_string(font,Vector2(0,top+rh*1.6),empty_text,HORIZONTAL_ALIGNMENT_CENTER,w,text,DIM)
		return
	for k in visible_rows:
		var index:=first+k
		if index>=rows.size():break
		var r: Dictionary=rows[index]
		var y:=top+k*rh
		var back:=SELECT if index==selected else (STRIPE if k%2==1 else BLACK)
		draw_rect(Rect2(0,y,w,rh),back)
		var mine: bool=int(r.platform) in here_rows
		if mine and index!=selected:
			draw_rect(Rect2(0,y,w,rh),Color(.10,.20,.42,.55))
			draw_rect(Rect2(0,y,w*.006,rh),AMBER)
		var base:=y+rh*.68
		var cols:=_columns()
		var colour:=AMBER
		draw_string(font,Vector2(w*cols[0][1],base),Board.hhmm(r.booked),HORIZONTAL_ALIGNMENT_LEFT,-1,text,colour)
		draw_string(font,Vector2(w*cols[1][1],base),str(r.id),HORIZONTAL_ALIGNMENT_LEFT,w*(cols[2][1]-cols[1][1])-6,text,colour)
		draw_string(font,Vector2(w*cols[2][1],base),_short(r.name),HORIZONTAL_ALIGNMENT_LEFT,w*(cols[3][1]-cols[2][1])-10,text,colour)
		draw_string(font,Vector2(w*cols[3][1],base),str(r.other),HORIZONTAL_ALIGNMENT_LEFT,w*(cols[4][1]-cols[3][1])-10,text,colour)
		var late: bool=r.expected-r.booked>90
		draw_string(font,Vector2(w*cols[4][1],base),Board.hhmm(r.expected),HORIZONTAL_ALIGNMENT_LEFT,-1,text,RED if late else colour)
		if mine:
			var box:=Rect2(w*cols[5][1]-rh*.14,y+rh*.14,rh*.86,rh*.72)
			draw_rect(box,AMBER)
			draw_string(font,Vector2(box.position.x,base),str(r.platform),HORIZONTAL_ALIGNMENT_CENTER,box.size.x,text,BLACK)
		else:
			draw_string(font,Vector2(w*cols[5][1],base),str(r.platform),HORIZONTAL_ALIGNMENT_LEFT,-1,text,WHITE)
		draw_string(font,Vector2(w*cols[6][1],base),r.status,HORIZONTAL_ALIGNMENT_LEFT,w*(1.0-cols[6][1])-6,text,_status_colour(r.status))
	if rows.size()>visible_rows:
		# Scroll position bar on the right edge.
		var track:=size.y-top
		var bar:=track*float(visible_rows)/rows.size()
		var at:=top+track*float(first)/rows.size()
		draw_rect(Rect2(w-5,at,4,bar),Color(1,1,1,.35))

func _status_colour(status: String) -> Color:
	if status in ["Boarding","Approaching","At platform","Arrived"]:return GREEN
	if status.begins_with("Late") or status=="Not stopping":return RED
	if status=="Departed":return DIM
	return AMBER

## Abbreviate long place names the way Indian Railways boards do.
static func _short(name: String) -> String:
	return name.replace("Junction","Jn").replace("Thiruvananthapuram","Tvm")
