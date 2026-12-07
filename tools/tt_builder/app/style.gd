extends RefCounted
## The app's look: Godot's default theme with a slightly larger font whose figures are all
## one width (times line up), and the few colours the views share. No fonts or pictures
## of its own.

const ERROR := Color(0.93, 0.33, 0.30)
const WARN := Color(0.96, 0.68, 0.20)
const INFO := Color(0.45, 0.70, 0.98)
const OK := Color(0.45, 0.82, 0.48)
const DIM := Color(0.62, 0.64, 0.68)
const SELECTED := Color(1.0, 0.92, 0.45)
const FONT_SIZE := 15

## Colours by stock kind, by words in the kind's name (the catalogue names the kinds).
## The catalogue's kinds are memu, mail, express, superfast and vande_bharat.
const KIND_WORDS := [
	["vande", Color(0.80, 0.55, 1.0)], ["premium", Color(0.80, 0.55, 1.0)],
	["superfast", Color(0.30, 0.86, 0.90)],
	["express", Color(0.42, 0.62, 1.0)],
	["mail", Color(0.50, 0.85, 0.45)], ["passenger", Color(0.50, 0.85, 0.45)],
	["memu", Color(1.0, 0.62, 0.25)], ["emu", Color(1.0, 0.62, 0.25)], ["suburban", Color(1.0, 0.62, 0.25)], ["local", Color(1.0, 0.62, 0.25)],
	["freight", Color(0.76, 0.60, 0.40)], ["goods", Color(0.76, 0.60, 0.40)]]


static func make_theme() -> Theme:
	var theme := Theme.new()
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	# Tabular figures: every digit one width, so times in a column line up.
	font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	theme.default_font = font
	theme.default_font_size = FONT_SIZE
	theme.set_constant("separation", "HBoxContainer", 6)
	theme.set_constant("separation", "VBoxContainer", 6)
	theme.set_constant("h_separation", "Tree", 6)
	theme.set_constant("v_separation", "Tree", 3)
	theme.set_color("font_disabled_color", "LineEdit", Color(0.55, 0.57, 0.6))
	theme.set_color("font_placeholder_color", "LineEdit", Color(0.48, 0.5, 0.54))
	return theme


static func severity_color(severity: String) -> Color:
	match severity:
		"error":
			return ERROR
		"warn", "warning":
			return WARN
	return INFO


static func kind_color(kind: String) -> Color:
	var k := kind.to_lower()
	for pair in KIND_WORDS:
		if k.contains(pair[0]):
			return pair[1]
	if k.is_empty():
		return Color(0.75, 0.77, 0.8)
	# Any other kind: a steady colour of its own.
	return Color.from_hsv(float(hash(k) % 360) / 360.0, 0.55, 0.95)


## A copy of the theme's `style` for `type`, tinted for a finding.
static func tinted(control: Control, type: String, style: String, tint: Color) -> StyleBox:
	var base: StyleBox = control.get_theme_stylebox(style, type)
	var box := StyleBoxFlat.new()
	if base is StyleBoxFlat:
		box = base.duplicate()
	else:
		box.content_margin_left = 6
		box.content_margin_right = 6
		box.content_margin_top = 4
		box.content_margin_bottom = 4
	box.bg_color = box.bg_color.lerp(tint, 0.28)
	box.border_color = tint
	box.set_border_width_all(2)
	box.set_corner_radius_all(3)
	return box
