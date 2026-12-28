extends RefCounted
## Printed faces of the village scenery (docs/village-scenery.md): roadside hoardings
## and the boards of petty shops, bus waiting sheds and auto stands, in Malayalam with
## English as Kerala boards are. Invented names and products only (no brands, logos,
## people or parties). Drawn once, in full colour, into assets/textures/village_signs.png
## (1024 x 1536) by tools/make_village_sign_atlas.gd (Godot's text shaping, Nirmala UI):
## four hoardings of 512 x 192 at the top, then cells of 512 x 128: six boards and
## twelve adverts painted on the walls that line the railway.
## Change these lists -> re-run the tool and import.
const ATLAS := "res://assets/textures/village_signs.png"
const HOARDINGS := [
	{ml="നിള ഗോൾഡ് & ഡയമണ്ട്സ്", en="NILA GOLD & DIAMONDS", sub="916 HALLMARK  •  WEDDING COLLECTION", bg=Color(.42,.04,.07), ink=Color(.98,.80,.30), art="rings"},
	{ml="ആവണി സിൽക്സ്", en="AVANI SILKS", sub="KASAVU  •  WEDDING SAREES  •  KIDS WEAR", bg=Color(.05,.30,.20), ink=Color(.98,.90,.62), art="kasavu"},
	{ml="സാന്ത്വനം ഹോസ്പിറ്റൽ", en="SANTHWANAM HOSPITAL", sub="24 x 7 CASUALTY  •  PHARMACY  •  LAB", bg=Color(.96,.96,.94), ink=Color(.06,.22,.55), art="cross"},
	{ml="ദീപ്തി അക്കാദമി", en="DEEPTHI ACADEMY", sub="MEDICAL & ENGINEERING ENTRANCE COACHING", bg=Color(.08,.20,.52), ink=Color(1,.86,.20), art="badge"},
]
const BOARDS := [
	{ml="ശ്രീ ദുർഗ്ഗ സ്റ്റോഴ്സ്", en="SREE DURGA STORES", bg=Color(.98,.82,.18), ink=Color(.65,.06,.05)},
	{ml="ചായക്കട", en="TEA STALL  •  SNACKS", bg=Color(.10,.30,.62), ink=Color(.98,.97,.92)},
	{ml="ബേക്കറി & കൂൾബാർ", en="BAKERY & COOL BAR", bg=Color(.72,.08,.07), ink=Color(1,.88,.30)},
	{ml="ബസ് കാത്തിരിപ്പ് കേന്ദ്രം", en="GRAMA PANCHAYAT  •  BUS WAITING SHED", bg=Color(.95,.95,.92), ink=Color(.08,.22,.52)},
	{ml="ഓട്ടോ സ്റ്റാൻഡ്", en="AUTO STAND", bg=Color(.98,.85,.15), ink=Color(.06,.06,.06)},
	{ml="ഫാത്തിമ ഫ്രൂട്ട്സ്", en="FATHIMA FRUITS & VEGETABLES", bg=Color(.95,.45,.08), ink=Color(.99,.98,.94)},
]
## Adverts painted along a wall (white field, a coloured band below, as the matrimony,
## tile and school adverts on the walls beside the coast line are painted).
const WALL_ADS := [
	{ml="മംഗല്യം മാട്രിമോണി", en="MANGALYAM MATRIMONY  •  ALL COMMUNITIES", bg=Color(.97,.97,.95), ink=Color(.40,.12,.50), band=Color(.40,.12,.50)},
	{ml="ലക്ഷ്മി ടൈൽസ് & സാനിറ്ററി", en="LAKSHMI TILES & SANITARY WARE", bg=Color(.80,.08,.07), ink=Color(.99,.98,.94), band=Color(.08,.20,.55)},
	{ml="ഗ്രീൻവാലി ഇംഗ്ലീഷ് സ്കൂൾ", en="GREEN VALLEY ENGLISH SCHOOL  •  ADMISSION OPEN", bg=Color(.96,.96,.92), ink=Color(.05,.38,.22), band=Color(.05,.38,.22)},
	{ml="നാടൻ വെളിച്ചെണ്ണ", en="NADAN PURE COCONUT OIL", bg=Color(.10,.40,.18), ink=Color(1,.88,.25), band=Color(.95,.80,.20)},
	{ml="ഉദയ ഡ്രൈവിംഗ് സ്കൂൾ", en="UDAYA DRIVING SCHOOL  •  CAR  •  TWO WHEELER", bg=Color(.97,.97,.94), ink=Color(.75,.07,.06), band=Color(.96,.76,.08), mark=Color(.75,.07,.06)},
	{ml="തുളസി ആയുർവേദ വൈദ്യശാല", en="THULASI AYURVEDA VAIDYASALA", bg=Color(.95,.95,.88), ink=Color(.08,.36,.16), band=Color(.48,.22,.08)},
	{ml="മഴവിൽ പെയിന്റ്സ്", en="MAZHAVIL PAINTS  •  EXTERIOR EMULSION", bg=Color(.08,.24,.58), ink=Color(.99,.98,.94), band=Color(.93,.45,.08), mark=Color(.95,.78,.15)},
	{ml="നിലാവ് ഫർണിച്ചർ", en="NILAVU FURNITURE  •  FACTORY PRICE", bg=Color(.96,.80,.14), ink=Color(.55,.05,.05), band=Color(.55,.05,.05)},
	{ml="സദ്യ കാറ്ററിംഗ് സർവീസ്", en="SADYA CATERING SERVICE  •  ALL FUNCTIONS", bg=Color(.97,.97,.95), ink=Color(.07,.20,.55), band=Color(.07,.45,.25), mark=Color(.07,.45,.25)},
	{ml="മലനാട് സിമന്റ് & സ്റ്റീൽ", en="MALANAD CEMENT & STEEL", bg=Color(.74,.09,.07), ink=Color(1,.90,.35), band=Color(.97,.97,.94)},
	{ml="തരംഗം കമ്പ്യൂട്ടർ സെന്റർ", en="THARANGAM COMPUTER CENTRE  •  ADMISSION STARTED", bg=Color(.96,.96,.95), ink=Color(.06,.28,.62), band=Color(.06,.28,.62), mark=Color(.85,.15,.10)},
	{ml="പരസ്യം പതിക്കരുത്", en="STICK NO BILLS", bg=Color(.93,.92,.87), ink=Color(.10,.10,.12), band=Color(.93,.92,.87)},
]
## Shop boards, the bus shed's board and the auto stand's board (indexes into BOARDS).
const SHOP_BOARDS := [0, 1, 2, 5]
const BUS_SHED := 3
const AUTO_STAND := 4

const TALL := 1.5 # the picture's height over its width

## UV rectangle of hoarding `i` (0..3).
static func hoarding(i: int) -> Rect2:
	return Rect2(Vector2(i % 2 * .5, (i / 2) * .1875 / TALL), Vector2(.5, .1875 / TALL))

## UV rectangle of board `i` (0..5), and of the adverts after them.
static func board(i: int) -> Rect2:
	return Rect2(Vector2(i % 2 * .5, (.375 + (i / 2) * .125) / TALL), Vector2(.5, .125 / TALL))

## UV rectangle of wall advert `i` (0..11): the cells after the boards.
static func wall_ad(i: int) -> Rect2:
	return board(BOARDS.size() + i)

## A face with atlas cell `r`: corners bottom-left, bottom-right, top-right, top-left as
## seen from the front (normal). `lit`: lamps at night (COLOR.a).
static func face(builder, a: Vector3, b: Vector3, d: Vector3, e: Vector3, normal: Vector3, r: Rect2, lit: bool) -> void:
	var uv := [Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.position.y)]
	builder.quad("village_sign", a, b, d, e, normal, Color(1, 1, 1, 1.0 if lit else 0.0), uv)

## The material (built once on the main thread before the tile builders start).
static func material() -> Material:
	if not ResourceLoader.exists(ATLAS):return null
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/village_sign.gdshader")
	m.set_shader_parameter("sign_atlas", load(ATLAS))
	return m
