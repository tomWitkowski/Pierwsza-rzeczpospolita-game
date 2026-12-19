class_name Ornament
extends Control
## Ozdobny separator: linia - romb - linia, wygaszany na końcach.

@export var color := UiTheme.GOLD
@export var line_width := 2.0


func _init() -> void:
	custom_minimum_size = Vector2(200, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var half := size.x * 0.5
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		pts.append(Vector2(c.x + side * 14, c.y))
		pts.append(Vector2(c.x + side * half, c.y))
		cols.append(color)
		cols.append(Color(color, 0.0))
		draw_polyline_colors(pts, cols, line_width)
		_d(Vector2(c.x + side * 24, c.y), 3.0)
	_d(c, 8.0)
	_d(c, 4.0, UiTheme.INK)


func _d(p: Vector2, s: float, col := color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)
