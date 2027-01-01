extends RefCounted
## Tamil Nadu's built look (docs/tamil-nadu-look.md): sign words, station boards,
## where the Tamil styles apply, the industry read from ghat.json.
const Words:=preload("res://game/tamil_sign_words.gd")
const Towns:=preload("res://game/tamil_towns.gd")
const Board:=preload("res://game/station_nameboard.gd")
const Station:=preload("res://game/kerala_station_building.gd")
const Industry:=preload("res://game/industry_view.gd")
const Glyphs:=preload("res://game/font_warmup.gd")
const CBE:=Vector3(72864,415,-114405)
const ERS:=Vector3(-17000,3,-2600) # anywhere on the coast

func test_every_sign_word_has_its_english_and_a_cell_in_the_atlas():
	var texts:=Words.all_texts()
	if texts.size()!=Words.COLUMNS*Words.ROWS:return "%d words for %d cells" % [texts.size(),Words.COLUMNS*Words.ROWS]
	for w in Words.WORDS:
		if str(w[0]).strip_edges().is_empty() or str(w[1]).strip_edges().is_empty():return "a word without its English: %s" % [w]
	for i in texts.size():
		var r:=Words.cell(i)
		if r.position.x<0 or r.position.y<0 or r.end.x>1.0001 or r.end.y>1.0001:return "cell %d outside the atlas" % i
	for i in Words.ADVERTS+[Words.MILL,Words.BORDER_TAMIL,Words.BORDER_TAMIL+1,Words.BORDER_TN_ENGLISH,Words.BORDER_KERALA,Words.BORDER_KERALA_ENGLISH]:
		if i<0 or i>=texts.size():return "word index %d outside the list" % i
	return true if ResourceLoader.exists("res://assets/textures/tamil_signs.png") else "the sign atlas is missing: run tools/make_tamil_sign_atlas.gd"

func test_tamil_words_are_in_tamil_script():
	for i in Words.SHOPS:
		var text: String=Words.WORDS[i][0]
		var tamil:=0
		for k in text.length():
			var ch:=text.unicode_at(k)
			if ch>=0x0B80 and ch<=0x0BFF:tamil+=1
		if tamil==0:return "shop word %d is not Tamil: %s" % [i,text]
	return true

func test_a_tamil_nadu_station_board_reads_tamil_hindi_english():
	var rows:=Board.lines({code="ETMD",name="Ettimadai",board_name="Ettimadai",board_local_name="எட்டிமடை",board_hindi="एट्टिमडै"})
	return true if rows==["எட்டிமடை","एट्टिमडै","ETTIMADAI"] else "rows %s" % [rows]

func test_guruvayur_hindi_is_devanagari_not_mojibake():
	for code in ["GUV","AMLR"]:
		var rows:=Board.lines({code=code,name=code,board_local_name="x",board_hindi="Ãƒ"})
		var hindi: String=rows[1]
		if hindi.unicode_at(0)<0x0900 or hindi.unicode_at(0)>0x097F:return "%s Hindi row is %s" % [code,hindi]
	return true

func test_the_board_font_has_tamil_and_malayalam_glyphs():
	var font:=Board.font()
	# க (Tamil KA), ക (Malayalam KA), क (Devanagari KA).
	for ch in [0x0B95,0x0D15,0x0915]:
		if not font.has_char(ch):return "the nameboard font (%s) has no U+%04X" % [font.font_names,ch]
	# The warm-up draws the Tamil rows a Tamil Nadu station's board shows.
	var texts:=Glyphs.station_texts([{name="Coimbatore Junction",board_name="Coimbatore Junction",board_local_name="கோயம்புத்தூர் சந்திப்பு",board_hindi="कोयम्बतूर जंक्शन"}]).map(func(r):return r.text)
	return true if "கோயம்புத்தூர் சந்திப்பு" in texts else "Tamil row not warmed"

func test_tamil_station_style_only_in_tamil_nadu():
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false) # the new lines on
	if not Station.tamil({state="TN",origin=CBE}):return "Coimbatore Junction should take the Tamil Nadu style"
	if Station.tamil({state="KL",origin=CBE}):return "a Kerala station took the Tamil Nadu style"
	if Station.tamil({state="TN",origin=ERS}):return "a station on the coast took the Tamil Nadu style"
	return true

func test_coimbatore_is_urban_and_the_coast_is_not():
	if Towns.urban(Vector2(CBE.x,CBE.z))<.99:return "Coimbatore Junction not urban"
	if Towns.urban(Vector2(ERS.x,ERS.z))>0.0:return "the coast counted as Coimbatore"
	return true

func test_industry_reads_two_cement_works_and_the_kanjikode_sheds():
	var sites:=Industry.sites()
	var cement:=sites.filter(func(s):return s.kind=="cement")
	var names:=cement.map(func(s):return s.name)
	if cement.size()!=2:return "cement works: %s" % [names]
	if sites.any(func(s):return str(s.name).ends_with(" R F")):return "a reserve forest counted as industry"
	if sites.filter(func(s):return s.kind=="sheds").size()<20:return "too few shed sites: %d" % sites.size()
	return true
