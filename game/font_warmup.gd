extends RefCounted
## Draws, behind the loading screen, the glyphs the 3D labels will ask for in play:
## speed boards, mast and km plates, platform numbers, station nameboards.
##
## A 3D label has its glyphs drawn into the font's atlas the first time it is built,
## and the atlas picture is then handed to the renderer. With the renderer on its own
## thread (the packaged game since R102) that hand-over is not safe in the engine: the
## text server keeps drawing later glyphs into the same picture while the render
## thread reads it, and the render thread logs
## `Condition "p_image.is_null() || p_image->is_empty()" is true` and skips that
## update (5-12 times a run; 5 Dec 2026, traced with a probe: only a 3D label does it,
## and only on the separate render thread). With every glyph drawn before play there
## is nothing left to draw into a picture the renderer holds, and no glyph is drawn on
## the main thread in play either.
const SIZES := [28,32,36,40,48,64,72,96,112]   # every font size a Label3D in game/ uses
## Labels with an outline keep a second atlas for it, and it is those that trip the
## engine: the label's glyphs and their outlines are drawn turn about while the first
## picture is already with the renderer. [font size, outline]: coach letters on the
## LHB rake (lhb_train_view.gd), the dispatcher's signal and point markers (world_view.gd).
const OUTLINED := [[72,6],[36,5],[32,12],[36,12]]
const FIRST := 32
const LAST := 126

## `texts`: [{font: Font, size: int, text: String}], for scripts beyond plain Latin
## (station names in Malayalam and Hindi). Returns what it did, for the start-up log.
static func warm(texts: Array=[]) -> Dictionary:
	var began:=Time.get_ticks_usec()
	var server:=TextServerManager.get_primary_interface()
	var drawn:=0
	var plain:={}
	for font: Font in [ThemeDB.fallback_font,ThemeDB.get_default_theme().default_font,ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme()!=null else null]:
		if font==null:continue
		for rid in font.get_rids():plain[rid]=true
	for rid: RID in plain:
		for size: int in SIZES:
			server.font_render_range(rid,Vector2i(size,0),FIRST,LAST)
			drawn+=LAST-FIRST+1
		for pair: Array in OUTLINED:
			server.font_render_range(rid,Vector2i(int(pair[0]),0),FIRST,LAST)
			server.font_render_range(rid,Vector2i(int(pair[0]),int(pair[1])),FIRST,LAST)
			drawn+=(LAST-FIRST+1)*2
	for item: Dictionary in texts:
		drawn+=text(server,item.font,int(item.size),str(item.text))
	return {glyphs=drawn,ms=(Time.get_ticks_usec()-began)*.001}

## Shapes the text as a label would and draws each glyph it needs.
static func text(server: TextServer,font: Font,size: int,value: String) -> int:
	if font==null or value.is_empty():return 0
	var line:=TextLine.new()
	line.add_string(value,font,size)
	var drawn:=0
	for glyph: Dictionary in server.shaped_text_get_glyphs(line.get_rid()):
		var rid: RID=glyph.get("font_rid",RID())
		if not rid.is_valid() or int(glyph.get("index",0))==0:continue
		server.font_render_glyph(rid,Vector2i(int(glyph.get("font_size",size)),0),int(glyph.index))
		drawn+=1
	return drawn

## Every station's nameboard and building name, as the station code draws them.
static func station_texts(stations: Array) -> Array:
	var Nameboard:=preload("res://game/station_nameboard.gd")
	var Chunk:=preload("res://game/geographic_railway_chunk.gd")
	var result:=[]
	for station: Dictionary in stations:
		for row: String in Nameboard.lines(station):
			result.append({font=Nameboard.font(),size=96,text=row})
		result.append({font=Chunk.label_font(),size=64,text=str(station.get("board_name",station.get("name",""))).to_upper()})
	return result
