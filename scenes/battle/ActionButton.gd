class_name ActionButton
extends Control
## Okrągły przycisk akcji bitewnej (atak, strzał, szarża) z łukiem odliczania.
## Dotyk obsługuje BattleHUD (wiele palców naraz), więc tu tylko rysowanie.

var icon_name := "sword"
var caption := ""
var radius := 60.0
var cooldown := 0.0          # 0 = gotowy, 1 = dopiero użyty
var held := false
var disabled := false
var active := false          # zaznaczony rozkaz


func _init(p_icon := "sword", p_caption := "", p_radius := 60.0) -> void:
	icon_name = p_icon
	caption = p_caption
	radius = p_radius
	custom_minimum_size = Vector2(p_radius * 2.0, p_radius * 2.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func hit(p: Vector2) -> bool:
	return visible and not disabled and (p - (global_position + size * 0.5)).length() <= radius + 10.0


func set_active(on: bool) -> void:
	if on != active:
		active = on
		queue_redraw()


func set_caption(t: String) -> void:
	if t != caption:
		caption = t
		queue_redraw()


func set_state(p_cooldown: float, p_held: bool, p_disabled := false) -> void:
	if not is_equal_approx(p_cooldown, cooldown) or p_held != held or p_disabled != disabled:
		cooldown = p_cooldown
		held = p_held
		disabled = p_disabled
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := radius - 3.0
	var ready := cooldown <= 0.0 and not disabled
	draw_circle(c + Vector2(0, 5), r, Color(0, 0, 0, 0.35))
	var fill := UiTheme.INK.lerp(UiTheme.CRIMSON, 0.85 if active else (0.55 if held else (0.25 if ready else 0.0)))
	draw_circle(c, r, Color(fill, 0.85))
	draw_arc(c, r, 0, TAU, 48, Color(UiTheme.GOLD, 1.0 if ready else 0.4), 3.0, true)
	draw_arc(c, r - 7, 0, TAU, 48, Color(UiTheme.GOLD, 0.25), 1.0, true)
	if cooldown > 0.0:
		draw_arc(c, r - 3.5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cooldown), 48, UiTheme.GOLD, 6.0, true)
	var col := UiTheme.PARCHMENT if ready else Color(UiTheme.PARCHMENT_DIM, 0.6)
	Icons.draw(self, icon_name, c - Vector2(0, 8 if caption != "" else 0), r * 0.95, col)
	if caption != "":
		var f := UiTheme.bold_font()
		var fs := int(maxf(17.0, r * 0.3))
		var w := f.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(f, c + Vector2(-w * 0.5, r * 0.62), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
