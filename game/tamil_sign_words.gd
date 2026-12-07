extends RefCounted
## The words painted on Tamil Nadu's shop boards, wall adverts and the state-border
## boards, with the English beside each (docs/tamil-nadu-look.md). They are drawn
## once into assets/textures/tamil_signs.png by tools/make_tamil_sign_atlas.gd
## (Godot's own text shaping, Nirmala UI), two columns of 16 cells, 512 x 64 px each;
## a word's cell is its index here. Change this list -> re-run the tool and import.
const COLUMNS := 2
const ROWS := 16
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

static func all_texts() -> Array:
	var out: Array = []
	for w in WORDS: out.append(w[0])
	for e in EXTRA: out.append(e)
	return out

## UV rectangle (position, size in 0..1) of cell `index` in the atlas.
static func cell(index: int) -> Rect2:
	var size := Vector2(1.0 / COLUMNS, 1.0 / ROWS)
	return Rect2(Vector2(index % COLUMNS, index / COLUMNS) * size, size)
