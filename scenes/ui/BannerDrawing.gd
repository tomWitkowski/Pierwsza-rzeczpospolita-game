class_name BannerDrawing
extends Control
## Prosta chorągiew rysowana wektorowo w tle menu (biało-czerwona, z jaskółczym ogonem).

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s := size
	var pole_x := s.x * 0.18
	var top := s.y * 0.12
	draw_line(Vector2(pole_x, top - 20), Vector2(pole_x, s.y * 0.95), Color("6b4a2b"), 10)
	draw_circle(Vector2(pole_x, top - 26), 12, UiTheme.GOLD)
	var w := s.x * 0.30
	var h := s.y * 0.30
	var steps := 24
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in steps + 1:
		var f := float(i) / steps
		var x := pole_x + f * w
		var wave := sin(_t * 2.2 + f * 5.0) * 14.0 * f
		upper.append(Vector2(x, top + wave))
		lower.append(Vector2(x, top + h + wave))
	# biało-czerwona, z jaskółczym ogonem na końcu
	var mid0 := (upper[0] + lower[0]) * 0.5
	var notch := (upper[steps] + lower[steps]) * 0.5 - Vector2(w * 0.18, 0)
	var white := PackedVector2Array(upper)
	white.append(notch)
	white.append(mid0)
	var red := PackedVector2Array([mid0, notch])
	for i in range(steps, -1, -1):
		red.append(lower[i])
	draw_colored_polygon(white, UiTheme.PARCHMENT)
	draw_colored_polygon(red, UiTheme.CRIMSON_LIGHT)
