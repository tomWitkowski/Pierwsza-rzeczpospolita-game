class_name UiTheme
extends RefCounted
## Wspólny motyw UI tworzony w kodzie (bez zewnętrznych assetów).
## Bazowa rozdzielczość to 1280x720; na typowym telefonie 1 px bazowy ~ 0.55 dp,
## więc 48 dp to ok. 88 px. Przyciski mają min. 96 px wysokości.

const MIN_TOUCH := 96
const FONT_SIZE := 30
const PARCHMENT := Color("f2ece0")
const INK := Color("2a1a12")
const CRIMSON := Color("8e1b26")
const CRIMSON_LIGHT := Color("b8202e")
const GOLD := Color("d9b45a")


static var _shared: Theme


## Wspólna instancja motywu. CanvasLayer przerywa dziedziczenie motywu,
## więc korzeń każdej warstwy UI musi go dostać jawnie.
static func shared() -> Theme:
	if _shared == null:
		_shared = build()
	return _shared


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE

	t.set_stylebox("normal", "Button", _box(CRIMSON, GOLD))
	t.set_stylebox("hover", "Button", _box(CRIMSON_LIGHT, GOLD))
	t.set_stylebox("pressed", "Button", _box(CRIMSON.darkened(0.3), GOLD))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), PARCHMENT))
	t.set_stylebox("disabled", "Button", _box(Color("4a3a34"), Color("6a5a50")))
	t.set_color("font_color", "Button", PARCHMENT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color("9a8a80"))

	t.set_color("font_color", "Label", PARCHMENT)
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.1, 0.06, 0.05, 0.88), GOLD))
	return t


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


static func make_button(text: String, min_width: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, MIN_TOUCH)
	return b
