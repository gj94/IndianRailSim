extends RefCounted
## The game's visual system: one palette, one typeface, one set of components.
## No railway state or settings live here.
##
## Design notes (R81). The look is a signalling panel at night: near-black
## blue-grey surfaces, quiet hairlines, one mint accent for focus and choice, and
## signal colours kept for signal meanings (green proceed, amber caution, red
## stop). The typeface is Bahnschrift, the DIN-style face of road and railway
## signs, which Windows ships; numerals are tabular so that speeds and clocks do
## not jitter as they change. Station names are shown as nameboards: black on
## Indian Railways yellow.

# --- Palette ----------------------------------------------------------------
const INK := Color("0a0f14")       # the page behind everything
const SURFACE := Color("121a22")   # panels
const RAISED := Color("1b2732")    # hover, selected rows, cards on panels
const LINE := Color("2a3946")      # hairlines and borders
const TEXT := Color("e9eef2")
const MUTED := Color("93a5b4")
const FAINT := Color("5d6d7b")
const ACCENT := Color("7adccb")    # focus, the chosen thing
const GOLD := Color("f0b24a")      # caution, notices
const DANGER := Color("ef6f64")    # stop, emergencies, destructive actions
const PROCEED := Color("62d39a")   # a green aspect
const NAMEBOARD := Color("f4c542") # station nameboard yellow
const NAMEBOARD_INK := Color("15140f")

# --- Type scale -------------------------------------------------------------
const CAPTION := 12
const SMALL := 14
const BODY := 16
const LEAD := 20
const TITLE := 28
const DISPLAY := 44

# --- Spacing and shape ------------------------------------------------------
const RADIUS := 10
const RADIUS_SMALL := 7
const GAP := 12

static var _fonts := {}
static var _theme: Theme

## The interface typeface at a weight (400 text, 600 emphasis) and width
## (100 normal, 87 semi-condensed). `tabular` fixes the width of figures;
## `tracking` adds space between letters, for small capitals.
static func font(weight: int=400, stretch: int=100, tabular: bool=false, tracking: int=0) -> Font:
	var key := "%d:%d:%s:%d" % [weight, stretch, tabular, tracking]
	if _fonts.has(key): return _fonts[key]
	var base := SystemFont.new()
	base.font_names = PackedStringArray(["Bahnschrift", "Segoe UI Variable Text", "Segoe UI", "Noto Sans", "sans-serif"])
	base.font_weight = weight
	base.font_stretch = stretch
	base.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	base.hinting = TextServer.HINTING_LIGHT
	base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	base.allow_system_fallback = true
	var result: Font = base
	if tabular or tracking != 0:
		var variation := FontVariation.new()
		variation.base_font = base
		if tabular: variation.opentype_features = {"tnum": 1, "lnum": 1}
		if tracking != 0: variation.spacing_glyph = tracking
		result = variation
	_fonts[key] = result
	return result

## Figures that keep their width: speeds, clocks, distances.
static func figures(weight: int=600) -> Font:
	return font(weight, 100, true)

# --- Boxes ------------------------------------------------------------------
static func box(color: Color=SURFACE, padding: int=16, border: Color=LINE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color; s.border_color = border; s.set_border_width_all(1)
	s.set_corner_radius_all(RADIUS_SMALL); s.set_content_margin_all(padding)
	s.anti_aliasing = true
	return s

## A panel that floats over the railway: slightly see-through, with a soft
## shadow so that it reads against bright scenery without a heavy border.
static func glass(padding: int=16, alpha: float=.88, radius: int=RADIUS) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(INK.r, INK.g, INK.b, alpha)
	s.border_color = Color(1, 1, 1, .07); s.set_border_width_all(1)
	s.set_corner_radius_all(radius); s.set_content_margin_all(padding)
	s.shadow_color = Color(0, 0, 0, .35); s.shadow_size = 12; s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing = true
	return s

## A dialog or card: opaque, with a deeper shadow.
static func card(color: Color=SURFACE, padding: int=28) -> StyleBoxFlat:
	var s := box(color, padding, Color(1, 1, 1, .06))
	s.set_corner_radius_all(RADIUS + 4)
	s.shadow_color = Color(0, 0, 0, .45); s.shadow_size = 28; s.shadow_offset = Vector2(0, 8)
	return s

static func focus() -> StyleBoxFlat:
	var s := box(Color(0, 0, 0, 0), 0, ACCENT)
	s.set_border_width_all(2)
	s.set_expand_margin_all(2)
	return s

static func pill(color: Color, padding_x: int=10, padding_y: int=3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color; s.set_corner_radius_all(999)
	s.content_margin_left = padding_x; s.content_margin_right = padding_x
	s.content_margin_top = padding_y; s.content_margin_bottom = padding_y
	s.anti_aliasing = true
	return s

static func _button_box(color: Color, border: Color) -> StyleBoxFlat:
	var s := box(color, 12, border)
	s.content_margin_left = 16; s.content_margin_right = 16
	return s

# --- Theme ------------------------------------------------------------------
static func theme() -> Theme:
	if _theme != null: return _theme
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = BODY
	for kind in ["Label", "Button", "OptionButton", "CheckButton", "CheckBox", "LineEdit", "ItemList", "PopupMenu", "RichTextLabel", "TabBar", "TabContainer", "SpinBox", "HSlider"]:
		t.set_color("font_color", kind, TEXT)
		t.set_color("font_hover_color", kind, TEXT)
		t.set_color("font_focus_color", kind, TEXT)
		t.set_color("font_pressed_color", kind, TEXT)
		t.set_color("font_hover_pressed_color", kind, TEXT)
		t.set_color("font_disabled_color", kind, FAINT)
	for kind in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", kind, _button_box(Color(1, 1, 1, .035), Color(1, 1, 1, .07)))
		t.set_stylebox("hover", kind, _button_box(RAISED, Color(ACCENT.r, ACCENT.g, ACCENT.b, .45)))
		t.set_stylebox("pressed", kind, _button_box(Color("1f3a3a"), ACCENT))
		t.set_stylebox("hover_pressed", kind, _button_box(Color("1f3a3a"), ACCENT))
		t.set_stylebox("disabled", kind, _button_box(Color(1, 1, 1, .015), Color(1, 1, 1, .04)))
		t.set_stylebox("focus", kind, focus())
		t.set_font("font", kind, font(500))
	t.set_constant("h_separation", "Button", 10)
	for kind in ["LineEdit", "ItemList", "PopupMenu"]:
		t.set_stylebox("normal" if kind == "LineEdit" else "panel", kind, box(INK, 12))
		t.set_stylebox("focus", kind, focus())
	t.set_stylebox("hover", "PopupMenu", box(RAISED, 8, RAISED))
	t.set_color("font_hover_color", "PopupMenu", TEXT)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("selected", "ItemList", box(RAISED, 10, Color(ACCENT.r, ACCENT.g, ACCENT.b, .6)))
	t.set_stylebox("selected_focus", "ItemList", box(RAISED, 10, ACCENT))
	t.set_stylebox("hovered", "ItemList", box(Color(1, 1, 1, .03), 10, Color(0, 0, 0, 0)))
	t.set_constant("v_separation", "ItemList", 6)
	t.set_stylebox("panel", "PanelContainer", box())
	t.set_stylebox("panel", "TabContainer", box(INK, 14))
	for kind in ["TabBar", "TabContainer"]:
		t.set_stylebox("tab_selected", kind, box(RAISED, 12, ACCENT))
		t.set_stylebox("tab_hovered", kind, box(RAISED, 12, LINE))
		t.set_stylebox("tab_unselected", kind, box(INK, 12, Color(0, 0, 0, 0)))
		t.set_stylebox("tab_focus", kind, focus())
		t.set_color("font_selected_color", kind, TEXT)
		t.set_color("font_unselected_color", kind, MUTED)
		t.set_color("font_hovered_color", kind, TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font(400))
	t.set_font("bold_font", "RichTextLabel", font(600))
	t.set_constant("line_separation", "RichTextLabel", 5)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT.r, ACCENT.g, ACCENT.b, .3))
	# Progress bars, sliders and scroll bars: thin, quiet, mint when active.
	t.set_stylebox("background", "ProgressBar", pill(Color(1, 1, 1, .08), 0, 0))
	t.set_stylebox("fill", "ProgressBar", pill(ACCENT, 0, 0))
	var track := pill(Color(1, 1, 1, .10), 0, 0); track.content_margin_top = 3; track.content_margin_bottom = 3
	var filled := pill(ACCENT, 0, 0); filled.content_margin_top = 3; filled.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, pill(Color(1, 1, 1, .04), 3, 3))
		t.set_stylebox("grabber", kind, pill(Color(1, 1, 1, .22), 3, 3))
		t.set_stylebox("grabber_highlight", kind, pill(Color(1, 1, 1, .34), 3, 3))
		t.set_stylebox("grabber_pressed", kind, pill(ACCENT, 3, 3))
	t.set_constant("separation", "HSeparator", 1)
	t.set_stylebox("separator", "HSeparator", _rule())
	t.set_stylebox("panel", "TooltipPanel", box(RAISED, 8, LINE))
	t.set_color("font_color", "TooltipLabel", TEXT)
	_theme = t
	return t

static func _rule() -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = LINE; s.thickness = 1
	return s

# --- Components -------------------------------------------------------------
static func label(parent: Node, text: String, size: int=BODY, color: Color=TEXT) -> Label:
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Headings are set in the heavier cut; running text in the regular one.
	l.add_theme_font_override("font", font(600 if size >= LEAD else 400))
	parent.add_child(l); return l

## A small capital label that names a group: "DEPARTURES", "GRAPHICS".
static func kicker(parent: Node, text: String, color: Color=ACCENT) -> Label:
	var l := label(parent, text.to_upper(), CAPTION, color)
	l.add_theme_font_override("font", font(600, 100, false, 2))
	return l

static func button(b: Button, height: float=44) -> void:
	b.custom_minimum_size.y = height; b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", BODY)
	b.add_theme_stylebox_override("focus", focus())

## The one action a screen is for: filled mint, dark text.
static func primary(b: Button) -> void:
	button(b, 48)
	b.add_theme_font_override("font", font(600))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var shade := ACCENT if state == "normal" else (ACCENT.lightened(.12) if state == "hover" else ACCENT.darkened(.12))
		b.add_theme_stylebox_override(state, _button_box(shade, shade))
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(name, INK)

static func divider(parent: Node) -> void:
	var line := HSeparator.new(); parent.add_child(line)

## A key or controller button drawn as a key cap: "Esc", "F12", "A".
static func keycap(parent: Node, text: String) -> Label:
	var l := label(parent, text, CAPTION, TEXT)
	l.add_theme_font_override("font", font(600))
	l.add_theme_stylebox_override("normal", keycap_box())
	return l

## The key cap's box, also for views that draw it themselves (the driver's strip).
static func keycap_box() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1, .10); s.border_color = Color(1, 1, 1, .16); s.set_border_width_all(1)
	s.border_width_bottom = 2; s.set_corner_radius_all(5)
	s.content_margin_left = 7; s.content_margin_right = 7; s.content_margin_top = 1; s.content_margin_bottom = 2
	return s

## A status word in a coloured pill: "AI", "MANUAL", "×8".
static func chip(parent: Node, text: String, color: Color=ACCENT, filled: bool=false) -> Label:
	var l := label(parent, text, CAPTION, INK if filled else color)
	l.add_theme_font_override("font", font(600, 100, false, 1))
	l.add_theme_stylebox_override("normal", pill(color if filled else Color(color.r, color.g, color.b, .16), 9, 2))
	return l

## A station name as its nameboard: black on railway yellow.
static func nameboard(parent: Node, text: String, size: int=SMALL) -> Label:
	var l := label(parent, text.to_upper(), size, NAMEBOARD_INK)
	l.add_theme_font_override("font", font(600, 100, false, 1))
	var s := StyleBoxFlat.new()
	s.bg_color = NAMEBOARD; s.set_corner_radius_all(4)
	s.content_margin_left = 10; s.content_margin_right = 10; s.content_margin_top = 2; s.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", s)
	return l
