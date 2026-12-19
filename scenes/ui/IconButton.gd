class_name IconButton
extends BaseButton
## Okrągły przycisk z ikoną i złotym pierścieniem (min. 96 px = ok. 52 dp).

@export var icon_name := "menu"
var _hover := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(UiTheme.MIN_TOUCH, UiTheme.MIN_TOUCH)
	mouse_entered.connect(func(): _hover = 1.0; queue_redraw())
	mouse_exited.connect(func(): _hover = 0.0; queue_redraw())
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 4.0
	var pressed := is_pressed()
	draw_circle(c + Vector2(0, 4), r, Color(0, 0, 0, 0.4))
	draw_circle(c, r, UiTheme.INK.lerp(UiTheme.CRIMSON, 0.5 * _hover + (0.4 if pressed else 0.0)))
	draw_circle(c, r * 0.86, Color(UiTheme.INK_SOFT, 0.0 if pressed else 0.6))
	draw_arc(c, r, 0, TAU, 40, UiTheme.GOLD, 3.0, true)
	draw_arc(c, r - 6, 0, TAU, 40, Color(UiTheme.GOLD, 0.3), 1.0, true)
	Icons.draw(self, icon_name, c, r * 1.05, UiTheme.PARCHMENT if not disabled else UiTheme.PARCHMENT_DIM)
