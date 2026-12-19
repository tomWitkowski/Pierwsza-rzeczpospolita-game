class_name Icons
extends RefCounted
## Proste ikony wektorowe rysowane na CanvasItem (bez plików graficznych).
## Każda ikona mieści się w kwadracie o boku s wokół środka c.


static func draw(ci: CanvasItem, icon: String, c: Vector2, s: float, col: Color) -> void:
	match icon:
		"coin": _coin(ci, c, s, col)
		"bread": _bread(ci, c, s, col)
		"men": _men(ci, c, s, col)
		"sun": _sun(ci, c, s, col)
		"moon": _moon(ci, c, s, col)
		"menu": _menu(ci, c, s, col)
		"target": _target(ci, c, s, col)
		"helmet": _helmet(ci, c, s, col)
		"mug": _mug(ci, c, s, col)
		"scales": _scales(ci, c, s, col)
		"tent": _tent(ci, c, s, col)
		"march": _march(ci, c, s, col)
		"star": _star(ci, c, s, col)
		"flag": _flag(ci, c, s, col)
		"sword": _sword(ci, c, s, col)
		"pistol": _pistol(ci, c, s, col)
		"shield": _shield(ci, c, s, col)
		"horse": _horse(ci, c, s, col)
		"follow": _follow(ci, c, s, col)


static func _coin(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_circle(c + Vector2(s * 0.08, s * 0.08), s * 0.42, col.darkened(0.45))
	ci.draw_circle(c, s * 0.42, col)
	ci.draw_arc(c, s * 0.3, 0, TAU, 24, col.darkened(0.3), maxf(1.5, s * 0.06))
	ci.draw_rect(Rect2(c - Vector2(s * 0.05, s * 0.16), Vector2(s * 0.1, s * 0.32)), col.darkened(0.3))


static func _bread(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 21:
		var a := PI + PI * i / 20.0
		pts.append(c + Vector2(cos(a) * s * 0.46, sin(a) * s * 0.34 + s * 0.12))
	pts.append(c + Vector2(s * 0.46, s * 0.22))
	pts.append(c + Vector2(-s * 0.46, s * 0.22))
	ci.draw_colored_polygon(pts, col)
	for i in 3:
		var x := (i - 1) * s * 0.2
		ci.draw_line(c + Vector2(x - s * 0.06, -s * 0.12), c + Vector2(x + s * 0.06, s * 0.04), col.darkened(0.4), maxf(1.5, s * 0.06))


static func _men(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	for dx in [-0.22, 0.22]:
		var p := c + Vector2(dx * s, s * 0.02)
		ci.draw_circle(p + Vector2(0, -s * 0.2), s * 0.12, col.darkened(0.25))
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.18, s * 0.36), p + Vector2(0, -s * 0.06), p + Vector2(s * 0.18, s * 0.36)]), col.darkened(0.25))
	ci.draw_circle(c + Vector2(0, -s * 0.2), s * 0.14, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.22, s * 0.42), c + Vector2(0, -s * 0.04), c + Vector2(s * 0.22, s * 0.42)]), col)


static func _sun(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	for i in 8:
		var a := TAU * i / 8.0
		ci.draw_line(c + Vector2.from_angle(a) * s * 0.3, c + Vector2.from_angle(a) * s * 0.46, col, maxf(2.0, s * 0.07))
	ci.draw_circle(c, s * 0.22, col)


static func _moon(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	# sierp: lewa część koła o promieniu r, z której wycięto koło przesunięte o d w prawo
	var r := s * 0.4
	var d := r * 0.55
	var t0 := acos(d / (2.0 * r))
	var p0 := acos(-d / (2.0 * r))
	var pts := PackedVector2Array()
	for i in 21:
		var a := lerpf(t0, TAU - t0, i / 20.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	for i in 21:
		var a := lerpf(TAU - p0, p0, i / 20.0)
		pts.append(c + Vector2(d, 0) + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, col)


static func _menu(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	for i in 3:
		var y := (i - 1) * s * 0.24
		ci.draw_line(c + Vector2(-s * 0.32, y), c + Vector2(s * 0.32, y), col, maxf(2.5, s * 0.09))


static func _target(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.0, s * 0.07)
	ci.draw_arc(c, s * 0.3, 0, TAU, 28, col, w)
	ci.draw_circle(c, s * 0.08, col)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		ci.draw_line(c + d * s * 0.2, c + d * s * 0.46, col, w)


static func _helmet(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		pts.append(c + Vector2(cos(a) * s * 0.34, sin(a) * s * 0.34 + s * 0.08))
	ci.draw_colored_polygon(pts, col)
	ci.draw_rect(Rect2(c + Vector2(-s * 0.44, s * 0.06), Vector2(s * 0.88, s * 0.09)), col)
	ci.draw_line(c + Vector2(0, -s * 0.26), c + Vector2(0, -s * 0.46), col, maxf(2.0, s * 0.07))
	ci.draw_rect(Rect2(c + Vector2(-s * 0.04, s * 0.15), Vector2(s * 0.08, s * 0.24)), col)


static func _mug(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_rect(Rect2(c + Vector2(-s * 0.26, -s * 0.24), Vector2(s * 0.4, s * 0.6)), col)
	ci.draw_arc(c + Vector2(s * 0.17, s * 0.06), s * 0.14, -PI / 2, PI / 2, 12, col, maxf(2.0, s * 0.08))
	ci.draw_circle(c + Vector2(-s * 0.16, -s * 0.28), s * 0.1, col.lightened(0.5))
	ci.draw_circle(c + Vector2(0.0, -s * 0.3), s * 0.12, col.lightened(0.5))


static func _scales(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.0, s * 0.07)
	ci.draw_line(c + Vector2(0, -s * 0.4), c + Vector2(0, s * 0.38), col, w)
	ci.draw_line(c + Vector2(-s * 0.36, -s * 0.26), c + Vector2(s * 0.36, -s * 0.26), col, w)
	ci.draw_line(c + Vector2(-s * 0.2, s * 0.38), c + Vector2(s * 0.2, s * 0.38), col, w)
	for dx in [-0.36, 0.36]:
		var p := c + Vector2(dx * s, s * 0.04)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.14, 0), p + Vector2(s * 0.14, 0), p + Vector2(0, s * 0.1)]), col)
		ci.draw_line(p, c + Vector2(dx * s, -s * 0.26), col, maxf(1.0, s * 0.03))


static func _tent(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.36), c + Vector2(s * 0.44, s * 0.34), c + Vector2(-s * 0.44, s * 0.34)]), col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.05), c + Vector2(s * 0.12, s * 0.34), c + Vector2(-s * 0.12, s * 0.34)]), col.darkened(0.55))
	ci.draw_line(c + Vector2(0, -s * 0.36), c + Vector2(0, -s * 0.48), col, maxf(2.0, s * 0.06))


static func _march(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.5, s * 0.09)
	for i in 2:
		var x := (i - 0.5) * s * 0.32
		ci.draw_polyline(PackedVector2Array([c + Vector2(x - s * 0.12, -s * 0.3), c + Vector2(x + s * 0.12, 0), c + Vector2(x - s * 0.12, s * 0.3)]), col, w)


static func _star(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		pts.append(c + Vector2.from_angle(a) * s * (0.46 if i % 2 == 0 else 0.2))
	ci.draw_colored_polygon(pts, col)


## Chorągiew na drzewcu (morale).
static func _flag(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.0, s * 0.07)
	var pole_x := c.x - s * 0.3
	ci.draw_line(Vector2(pole_x, c.y - s * 0.45), Vector2(pole_x, c.y + s * 0.45), col.darkened(0.2), w)
	ci.draw_circle(Vector2(pole_x, c.y - s * 0.45), w * 0.9, col)
	var pts := PackedVector2Array([
		Vector2(pole_x + w * 0.5, c.y - s * 0.38),
		Vector2(c.x + s * 0.4, c.y - s * 0.3),
		Vector2(c.x + s * 0.18, c.y - s * 0.12),
		Vector2(c.x + s * 0.4, c.y + s * 0.06),
		Vector2(pole_x + w * 0.5, c.y + s * 0.04),
	])
	ci.draw_colored_polygon(pts, col)


## Szabla po skosie z jelcem.
static func _sword(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var d := Vector2(1, -1).normalized()
	var w := maxf(2.0, s * 0.09)
	var tip := c + d * s * 0.46
	var guard := c - d * s * 0.18
	var pts := PackedVector2Array([guard + Vector2(-d.y, d.x) * w * 0.6, tip, guard - Vector2(-d.y, d.x) * w * 0.6])
	ci.draw_colored_polygon(pts, col)
	ci.draw_line(guard + Vector2(-d.y, d.x) * s * 0.17, guard - Vector2(-d.y, d.x) * s * 0.17, col, w)
	ci.draw_line(guard, c - d * s * 0.42, col.darkened(0.25), w * 1.2)


static func _pistol(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var w := s * 0.12
	ci.draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.16), Vector2(s * 0.78, w)), col)
	var grip := PackedVector2Array([c + Vector2(-s * 0.36, -s * 0.06), c + Vector2(-s * 0.14, -s * 0.06),
		c + Vector2(-s * 0.2, s * 0.36), c + Vector2(-s * 0.44, s * 0.3)])
	ci.draw_colored_polygon(grip, col.darkened(0.15))
	ci.draw_arc(c + Vector2(-s * 0.06, 0.0), s * 0.1, 0, PI, 8, col, maxf(1.5, s * 0.05))


static func _shield(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(c + Vector2(cos(a) * s * 0.36, sin(a) * s * 0.12 - s * 0.24))
	pts.append(c + Vector2(s * 0.36, s * 0.05))
	pts.append(c + Vector2(0, s * 0.46))
	pts.append(c + Vector2(-s * 0.36, s * 0.05))
	ci.draw_colored_polygon(pts, col)
	ci.draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.38), col.darkened(0.35), maxf(1.5, s * 0.06))


## Głowa konia (szarża).
static func _horse(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array([
		c + Vector2(-s * 0.3, s * 0.44), c + Vector2(-s * 0.22, -s * 0.05), c + Vector2(-s * 0.05, -s * 0.36),
		c + Vector2(0.0, -s * 0.46), c + Vector2(s * 0.08, -s * 0.32), c + Vector2(s * 0.42, -s * 0.06),
		c + Vector2(s * 0.38, s * 0.08), c + Vector2(s * 0.1, s * 0.02), c + Vector2(s * 0.12, s * 0.44)])
	ci.draw_colored_polygon(pts, col)
	ci.draw_circle(c + Vector2(s * 0.06, -s * 0.18), s * 0.04, col.darkened(0.6))


## Strzałka "za mną".
static func _follow(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -s * 0.44), c + Vector2(s * 0.34, -s * 0.04), c + Vector2(s * 0.12, -s * 0.04),
		c + Vector2(s * 0.12, s * 0.42), c + Vector2(-s * 0.12, s * 0.42), c + Vector2(-s * 0.12, -s * 0.04), c + Vector2(-s * 0.34, -s * 0.04)])
	ci.draw_colored_polygon(pts, col)
