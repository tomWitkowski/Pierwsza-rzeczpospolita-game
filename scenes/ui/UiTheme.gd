class_name UiTheme
extends RefCounted
## Wspólny styl UI: fonty (Cinzel na tytuły, Alegreya Sans na tekst), kolory
## i motyw. Bazowa rozdzielczość to 1280x720; na typowym telefonie 1 px bazowy
## ~ 0.55 dp, więc 48 dp to ok. 88 px. Elementy dotykowe mają min. 92-96 px.

const MIN_TOUCH := 96
const FONT_SIZE := 30

const INK := Color("120c0a")
const INK_SOFT := Color("221713")
const PARCHMENT := Color("f3e9d2")
const PARCHMENT_DIM := Color("bfb29a")
const GOLD := Color("e2b863")
const GOLD_DEEP := Color("a8792f")
const CRIMSON := Color("9b1c28")
const CRIMSON_DEEP := Color("4c0d14")
const CRIMSON_LIGHT := Color("c8303c")

const TITLE_FONT_PATH := "res://assets/fonts/Cinzel-Bold.ttf"
const BODY_FONT_PATH := "res://assets/fonts/AlegreyaSans-Medium.ttf"
const BOLD_FONT_PATH := "res://assets/fonts/AlegreyaSans-Bold.ttf"

static var _shared: Theme
static var _fonts := {}


static func title_font() -> Font:
	return _font(TITLE_FONT_PATH)


static func body_font() -> Font:
	return _font(BODY_FONT_PATH)


static func bold_font() -> Font:
	return _font(BOLD_FONT_PATH)


static func _font(path: String) -> Font:
	if not _fonts.has(path):
		var f: Font = load(path)
		if f == null:
			f = ThemeDB.fallback_font
		_fonts[path] = f
	return _fonts[path]


## Wspólna instancja motywu. CanvasLayer przerywa dziedziczenie motywu,
## więc korzeń każdej warstwy UI musi go dostać jawnie.
static func shared() -> Theme:
	if _shared == null:
		_shared = build()
	return _shared


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = FONT_SIZE

	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)

	t.set_font("font", "EpicButton", bold_font())
	t.set_font_size("font_size", "EpicButton", 30)

	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(INK, 0.9)
	panel.border_color = Color(GOLD, 0.85)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(6)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 18
	panel.shadow_offset = Vector2(0, 6)
	panel.set_content_margin_all(26)
	t.set_stylebox("panel", "PanelContainer", panel)
	return t


## Etykieta tytułowa (Cinzel) ze złotym kolorem i cieniem.
static func title_label(text: String, size: int, color: Color = GOLD) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


static func label(text: String, size: int = FONT_SIZE, color: Color = PARCHMENT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func make_button(text: String, min_width: int = 0, primary := false) -> EpicButton:
	var b := EpicButton.new()
	b.text = text
	b.primary = primary
	b.custom_minimum_size = Vector2(min_width, MIN_TOUCH)
	return b


## Gradient pionowy jako tekstura (do winiet i tła).
static func gradient_texture(colors: Array, offsets: Array, horizontal := false, w := 4, h := 256) -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = w if not horizontal else h
	tex.height = h if not horizontal else w
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	return tex


## Przewijany kontener przyjazny dotykowi (strefa martwa, bezwładność, bez poziomego przewijania).
static func make_scroll(height := 0.0) -> TouchScroll:
	var sc := TouchScroll.new()
	if height > 0.0:
		sc.custom_minimum_size = Vector2(0, height)
	return sc
