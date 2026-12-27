extends RefCounted
## Name-board rows the map data leaves out: the stations of the Dindigul and Pollachi
## lines whose OpenStreetMap entry has no Tamil (or Malayalam) or no Hindi name. The
## line files are sealed route data, so what the boards read is completed here, keyed by
## station code: [local script, Hindi]; "" where the map already has it. The spellings
## are transliterations in the railway's usual style, not read off photographs.
const ROWS := {
	# Nagercoil - Madurai - Dindigul, and its stubs
	"THX":["","तोवालै"], "AAY":["ஆரல்வாய்மொழி","आरल्वायमोली"], "NPK":["வடக்கு பணகுடி","उत्तर पणकुडि"],
	"VLY":["","वल्लियूर"], "DYS":["தளபதிசமுத்திரம்","दलपतिसमुद्रम"], "NNN":["","नांगुनेरि"],
	"SGLM":["செங்குளம்","सेंगुलम"], "MP":["","मेलप्पालैयम"], "TEN":["","तिरुनेलवेली जंक्शन"],
	"TAY":["","तालैयुत्तु"], "GDN":["","गंगैकोंडान"], "NRK":["நாரைக்கிணறு","नारैक्किणरु"],
	"IVL":["இளவேலங்கால்","इलवेलंगाल"], "KPM":["குமாரபுரம்","कुमारपुरम"], "CVP":["","कोविलपट्टी"],
	"NLL":["நள்ளி","नल्लि"], "SRT":["","सात्तूर"], "TY":["துலுக்கப்பட்டி","तुलुक्कपट्टी"],
	"VPT":["","विरुदुनगर जंक्शन"], "KGD":["கள்ளிக்குடி","कल्लिक्कुडि"], "SVK":["சிவரக்கோட்டை","शिवरक्कोट्टै"],
	"TDN":["திருப்பரங்குன்றம்","तिरुप्परंकुन्रम"], "MDU":["மதுரை சந்திப்பு","मदुरै जंक्शन"],
	"KYR":["கருப்பட்டி","करुप्पट्टी"], "TMP":["","तामरैप्पाडि"], "KUTR":["","कुलत्तूर"],
	"MES":["","मदुरै पूर्व"], "PCO":["","पालैयंकोट्टै"], "TYT":["திருநெல்வேலி டவுன்","तिरुनेलवेली टाउन"],
	# Palakkad - Pollachi - Dindigul
	"PGTN":["","पालक्काड टाउन"], "PDGM":["","पुदुनगरम"], "VDK":["","वडकन्निकापुरम"], "KLGD":["","कोल्लंगोड"],
	"MMDA":["","मुतलमडा"], "MXM":["","मीनाक्षीपुरम"], "ANM":["","आनैमलै रोड"], "POY":["","पोल्लाच्चि जंक्शन"],
	"GMGM":["","गोमंगलम"], "UDT":["","उडुमलैपेट्टै"], "MVRD":["","मैवाडि रोड"], "MDKM":["","मडत्तुक्कुलम"],
	"PPTR":["","पुष्पत्तूर"], "PLNI":["","पलनि"], "CHPT":["","सत्तिरप्पट्टी"], "ODC":["","ओट्टनछत्रम"],
	"API":["","अक्करैप्पट्टी"],
	# Pollachi - Podanur
	"CVM":["கோவில்பாளையம்","कोविलपालैयम"], "NLPM":["நல்லட்டிப்பாளையம்","नल्लट्टिप्पालैयम"],
	"CNV":["","किणत्तुक्कडवु"], "CIM":["செட்டிபாளையம்","चेट्टिपालैयम"],
}
## Hindi rows whose sealed sign data was saved double-encoded (the Guruvayur
## branch's line file shows mojibake there).
const HINDI_FIXES := {"GUV":"गुरुवायूर","AMLR":"अमला नगर"}

## The station's name in its own state's script, or "".
static func local(station: Dictionary) -> String:
	var name := str(station.get("board_local_name", station.get("local_name", "")))
	return name if not name.is_empty() else str(ROWS.get(str(station.get("code", "")), ["", ""])[0])

static func hindi(station: Dictionary) -> String:
	var code := str(station.get("code", ""))
	if HINDI_FIXES.has(code): return HINDI_FIXES[code]
	var name := str(station.get("board_hindi", ""))
	return name if not name.is_empty() else str(ROWS.get(code, ["", ""])[1])

## Tamil Nadu's: by the state, or by the script of its own board (the coast's stations
## carry no state).
static func tamil(station: Dictionary) -> bool:
	if str(station.get("state", "")) == "TN": return true
	var name := local(station)
	for i in name.length():
		var ch := name.unicode_at(i)
		if ch >= 0x0B80 and ch <= 0x0BFF: return true
	return false
