extends RefCounted
## The words painted on Tamil Nadu's shop boards, wall adverts and the state-border
## boards, with the English beside each (docs/tamil-nadu-look.md). They are drawn
## once into assets/textures/tamil_signs.png by tools/make_tamil_sign_atlas.gd
## (Godot's own text shaping, Nirmala UI), four columns of 18 cells, 512 x 64 px each;
## a word's cell is its index here. KERALA below holds Kerala's shop names (docs/houses.md):
## invented, in Malayalam, English or both, each with its trade. Change this list -> re-run the tool and import.
const COLUMNS := 4
const ROWS := 18
const WORDS := [
	["மளிகை ஸ்டோர்ஸ்", "grocery stores"],
	["டீ ஸ்டால்", "tea stall"],
	["உணவகம்", "restaurant"],
	["ஜவுளிக்கடை", "textile shop"],
	["மருந்தகம்", "pharmacy"],
	["நகை மாளிகை", "jewellery house"],
	["பேக்கரி", "bakery"],
	["சலூன்", "saloon (barber)"],
	["ஹோட்டல்", "hotel"],
	["ஸ்ரீ முருகன் ஸ்டோர்ஸ்", "Sri Murugan Stores"],
	["ஸ்ரீ லட்சுமி டெக்ஸ்டைல்ஸ்", "Sri Lakshmi Textiles"],
	["பாத்திரக்கடை", "vessels shop"],
	["எலக்ட்ரிக்கல்ஸ்", "electricals"],
	["அச்சகம்", "printing press"],
	["மொபைல்ஸ்", "mobiles"],
	["காய்கறி கடை", "vegetable shop"],
	["கூல் டிரிங்க்ஸ்", "cool drinks"],
	["டெய்லர்ஸ்", "tailors"],
	["சைக்கிள் கடை", "cycle shop"],
	["சைவ உணவகம்", "vegetarian restaurant"],
	["பல்பொருள் அங்காடி", "department store"],
	["ஸ்ரீ விநாயகா இன்ஜினியரிங்", "Sri Vinayaka Engineering"],
	# Wall adverts and other painted walls.
	["திருமண மண்டபம்", "wedding hall"],
	["டியூஷன் சென்டர்", "tuition centre"],
	["கட்டுமான பொருட்கள்", "building materials"],
	["சிமெண்ட்", "cement"],
	["பஞ்சாலை", "textile (cotton) mill"],
	# The state border boards (ghat.json border_boards).
	["தமிழ்நாடு", "Tamil Nadu"],
	["உங்களை அன்புடன் வரவேற்கிறது", "welcomes you with love"],
	["WELCOME TO TAMIL NADU", "(English)"],
	["കേരളത്തിലേക്ക് സ്വാഗതം", "Welcome to Kerala (Malayalam)"],
]
## Shop boards draw from the first SHOPS words, wall adverts from ADVERTS.
const SHOPS := 22
const ADVERTS := [22, 23, 24, 25, 9, 10, 3, 20]
const MILL := 26
const BORDER_TAMIL := 27 # two lines: 27 and 28
const BORDER_TN_ENGLISH := 29
const BORDER_KERALA := 30
const BORDER_KERALA_ENGLISH := 31
const EXTRA := ["WELCOME TO KERALA"]
## Trades: how a shop looks inside (scenery_architecture.gdshader) and what stands before it.
enum {GROCERY,BAKERY,TEXTILE,MEDICAL,MOBILE,HARDWARE,JEWELLER,SALON,HOTEL,VEGETABLES}
## The trade of each of the first SHOPS words above.
const TAMIL_TRADES := [0,8,8,2,3,6,1,7,8,0,2,5,5,7,4,9,1,7,5,8,0,5]
const KERALA_FROM := 32
const KERALA := [
	["ശ്രീലക്ഷ്മി സ്റ്റോഴ്സ്",GROCERY],["മലബാർ ബേക്കറി",BAKERY],["കൈരളി ടെക്സ്റ്റൈൽസ്",TEXTILE],["ജീവൻ മെഡിക്കൽസ്",MEDICAL],
	["നിള മൊബൈൽസ്",MOBILE],["ഗ്രാമീണ ഹാർഡ്‌വെയർ",HARDWARE],["പൊന്നി ജ്വല്ലറി",JEWELLER],["സ്റ്റൈൽ ബാർബർ ഷോപ്പ്",SALON],
	["ഹോട്ടൽ അന്നപൂർണ്ണ",HOTEL],["പച്ചക്കറി കട",VEGETABLES],["പലചരക്ക് കട",GROCERY],["ചായക്കട",HOTEL],
	["ഫാമിലി സ്റ്റോർ",GROCERY],["കായൽ ഹോട്ടൽ",HOTEL],["പെരിയാർ സ്റ്റോഴ്സ്",GROCERY],["മഴവിൽ ഫാൻസി",TEXTILE],
	["പഴം പച്ചക്കറി",VEGETABLES],["തണൽ മെഡിക്കൽസ്  MEDICALS",MEDICAL],["ഓണം ടെക്സ്റ്റൈൽസ്",TEXTILE],["പുഴയോരം ബേക്കറി",BAKERY],
	["ഇലക്ട്രിക്കൽസ് & പ്ലംബിംഗ്",HARDWARE],["തയ്യൽക്കട",SALON],["കോഴിക്കട",VEGETABLES],["സ്റ്റുഡിയോ മഞ്ജരി",MOBILE],
	["ലോട്ടറി ഏജൻസി",MOBILE],["ഊണ് തയ്യാർ",HOTEL],["GREEN LEAF BAKERY",BAKERY],["ROYAL TIMES FOOTWEAR",TEXTILE],
	["CITY MOBILE CARE",MOBILE],["HOTEL SEA BREEZE",HOTEL],["PEARL FANCY & GIFTS",GROCERY],["KAYAL PAINTS & HARDWARE",HARDWARE],
	["SREE GANGA SILKS",TEXTILE],["COCONUT GROVE SUPER MARKET",GROCERY],["മേഘ കമ്പ്യൂട്ടർ",MOBILE],["ഇളനീർ കൂൾബാർ",BAKERY],
	["ന്യൂ വിജയ വർക്ക്‌ഷോപ്പ്",HARDWARE],["സ്പൈസ് ഗാർഡൻ",GROCERY],["SMILE DENTAL CLINIC",MEDICAL],["വാടകയ്ക്ക്  TO LET",SALON],
]

static func all_texts() -> Array:
	var out: Array = []
	for w in WORDS: out.append(w[0])
	for e in EXTRA: out.append(e)
	while out.size()<KERALA_FROM: out.append("")
	for k in KERALA: out.append(k[0])
	return out

## UV rectangle (position, size in 0..1) of cell `index` in the atlas.
static func cell(index: int) -> Rect2:
	var size := Vector2(1.0 / COLUMNS, 1.0 / ROWS)
	return Rect2(Vector2(index % COLUMNS, index / COLUMNS) * size, size)

## A shop's word and trade: x the cell, y the trade.
static func shop(share: float,tamil: bool) -> Vector2i:
	if tamil:
		var i:=int(share*7717.0)%SHOPS
		return Vector2i(i,TAMIL_TRADES[i])
	var k:=int(share*7717.0)%KERALA.size()
	return Vector2i(KERALA_FROM+k,KERALA[k][1])
