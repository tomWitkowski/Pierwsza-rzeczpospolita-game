class_name OrnatePanel
extends PanelContainer
## Panel z podwójną złotą ramą i ornamentami w narożnikach.

@export var accent := Color(0, 0, 0, 0)  # opcjonalny pasek u góry (kolor frakcji)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var gold := UiTheme.GOLD
	if accent.a > 0.0:
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, 8)), accent)
	draw_rect(r.grow(-8), Color(gold, 0.3), false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var dir: Vector2 = (r.get_center() - c).sign()
		var p: Vector2 = c + dir * 8.0
		draw_line(p, p + Vector2(dir.x * 26, 0), gold, 2.0)
		draw_line(p, p + Vector2(0, dir.y * 26), gold, 2.0)
		var d: Vector2 = p + dir * 9.0
		draw_colored_polygon(PackedVector2Array([d + Vector2(0, -4), d + Vector2(4, 0), d + Vector2(0, 4), d + Vector2(-4, 0)]), gold)
