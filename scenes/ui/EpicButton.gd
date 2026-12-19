class_name EpicButton
extends BaseButton
## Przycisk w stylu "chorągwianym": ciemny gradient, złota rama z rombami
## w narożnikach, poświata i lekki ruch przy dotyku. Rysowany w całości w kodzie.

@export var text := "":
	set(v):
		text = v
		update_minimum_size()
		queue_redraw()
@export var primary := false:
	set(v):
		primary = v
		queue_redraw()
@export var align_left := false
@export var icon_name := ""
@export var subtitle := ""

## Ile pikseli może przesunąć się palec, zanim uznamy to za przewijanie, a nie kliknięcie.
const CANCEL_PX := 14.0

var _hover := 0.0
var _press := 0.0
var _tween: Tween
var _down_pos := Vector2.ZERO
var _tracking := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	# PASS: zdarzenia dochodzą także do przewijanej listy, więc przeciągnięcie palcem
	# po przycisku przewija, a nie jest połykane przez przycisk
	mouse_filter = Control.MOUSE_FILTER_PASS
	gui_input.connect(_track_drag)
	mouse_entered.connect(_anim.bind(true))
	mouse_exited.connect(_anim.bind(false))
	focus_entered.connect(_anim.bind(true))
	focus_exited.connect(_anim.bind(false))
	button_down.connect(func(): _press = 1.0; queue_redraw())
	button_up.connect(func(): _press = 0.0; queue_redraw())


## Palec przesunięty dalej niż CANCEL_PX po przycisku: anuluje kliknięcie (to przewijanie).
func _track_drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_tracking = event.pressed
		_down_pos = event.position
	elif event is InputEventMouseMotion and _tracking:
		if BattleTiming.drag_cancels_press(event.position.distance_to(_down_pos), CANCEL_PX):
			_tracking = false
			_cancel_press()


func _cancel_press() -> void:
	if disabled:
		return
	# przełączenie disabled zrywa trwające naciśnięcie bez wywołania sygnału pressed
	disabled = true
	disabled = false
	_press = 0.0
	_anim(false)
	queue_redraw()


func _anim(on: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v): _hover = v; queue_redraw(), _hover, 1.0 if on else 0.0, 0.18)


func _get_minimum_size() -> Vector2:
	var font := _font()
	var s := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size())
	var icon_w := 56.0 if icon_name != "" else 0.0
	return Vector2(s.x + 80 + icon_w, maxf(s.y + 28 + (26 if subtitle != "" else 0), UiTheme.MIN_TOUCH))


func _font() -> Font:
	return get_theme_font("font", "EpicButton") if has_theme_font("font", "EpicButton") else UiTheme.bold_font()


func _font_size() -> int:
	return get_theme_font_size("font_size", "EpicButton") if has_theme_font_size("font_size", "EpicButton") else 30


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var gold := UiTheme.GOLD
	var top: Color
	var bottom: Color
	if disabled:
		top = Color("2a2420")
		bottom = Color("1a1512")
		gold = Color(UiTheme.PARCHMENT_DIM, 0.35)
	elif primary:
		top = UiTheme.CRIMSON.lerp(UiTheme.CRIMSON_LIGHT, _hover * 0.6)
		bottom = UiTheme.CRIMSON_DEEP
	else:
		top = UiTheme.INK_SOFT.lerp(UiTheme.CRIMSON, _hover * 0.75)
		bottom = UiTheme.INK.lerp(UiTheme.CRIMSON_DEEP, _hover * 0.75)
	if _press > 0.0:
		top = top.darkened(0.25)
		bottom = bottom.darkened(0.25)
	var alpha := 0.55 if disabled else 0.94

	# poświata
	if _hover > 0.0 and not disabled:
		for i in 3:
			var g := r.grow(2 + i * 3)
			draw_rect(g, Color(gold, 0.10 * _hover * (3 - i) / 3.0), false, 3.0)

	# tło: gradient pionowy
	draw_polygon(
		PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(top, alpha), Color(top, alpha), Color(bottom, alpha), Color(bottom, alpha)]))
	# połysk u góry
	draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, r.size.y * 0.42)), Color(1, 1, 1, 0.035 + 0.03 * _hover))

	# rama zewnętrzna i wewnętrzna
	draw_rect(r.grow(-1), Color(gold, 0.9), false, 2.0)
	draw_rect(r.grow(-6), Color(gold, 0.28 + 0.2 * _hover), false, 1.0)

	# romby w narożnikach i na bokach
	for p in [r.position + Vector2(6, 6), Vector2(r.end.x - 6, r.position.y + 6),
			r.end - Vector2(6, 6), Vector2(r.position.x + 6, r.end.y - 6)]:
		_diamond(p, 5.0, gold)
	_diamond(Vector2(r.position.x + 1, r.get_center().y), 6.0, gold)
	_diamond(Vector2(r.end.x - 1, r.get_center().y), 6.0, gold)

	# ikona i tekst
	var font := _font()
	var fs := _font_size()
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var icon_w := 56.0 if icon_name != "" else 0.0
	var block := ts.x + icon_w
	var x := 36.0 if align_left else (size.x - block) * 0.5
	var col := UiTheme.PARCHMENT_DIM if disabled else UiTheme.PARCHMENT.lerp(Color.WHITE, _hover)
	var sub_h := 26.0 if subtitle != "" else 0.0
	var y := (size.y - ts.y - sub_h) * 0.5 + font.get_ascent(fs) + _press * 2.0
	if icon_name != "":
		var ic := UiTheme.GOLD if not disabled else UiTheme.PARCHMENT_DIM
		Icons.draw(self, icon_name, Vector2(x + 20, size.y * 0.5 + _press * 2.0), 40, ic)
	x += icon_w
	draw_string(font, Vector2(x, y + 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if subtitle != "":
		var sf := UiTheme.body_font()
		draw_string(sf, Vector2(x, y + 28), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(UiTheme.PARCHMENT_DIM, 0.85))


func _diamond(c: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)]), col)
