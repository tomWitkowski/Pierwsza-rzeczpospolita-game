class_name MapGeo
extends RefCounted
## Geografia mapy strategicznej: granice, linia brzegowa, półwyspy, rzeki.
## Czysta logika na danych z data/map.json.

var min_x: float
var max_x: float
var min_z: float
var max_z: float
var coastline: PackedVector2Array  # (x, z), rosnąco po x; morze leży na południe (większe z)
var peninsulas: Array[PackedVector2Array] = []
var rivers: Array = []             # [{ name, width, points: PackedVector2Array }]
var seas: Array[PackedVector2Array] = []   # morza i jeziora wycięte z lądu (woda w granicach mapy)
var isles: Array[PackedVector2Array] = []  # wyspy: ląd dodany z powrotem na morzu
var causeways: Array = []          # [{ name, width, points }] brody i groble przez cieśniny (ląd)
var camera_notch := Rect2()        # pusty obszar (morze), w który nie wjeżdża kamera
var terrain: Dictionary = {}       # strojenie terenu ("terrain" z map.json)


func _init(data: Dictionary) -> void:
	var b: Dictionary = data.get("bounds", {})
	min_x = b.get("min_x", 0.0)
	max_x = b.get("max_x", 100.0)
	min_z = b.get("min_z", 0.0)
	max_z = b.get("max_z", 100.0)
	coastline = _points(data.get("coastline", []))
	for p in data.get("peninsulas", []):
		peninsulas.append(_points(p))
	for p in data.get("seas", []) + data.get("lakes", []):
		seas.append(_points(p))
	for p in data.get("isles", []):
		isles.append(_points(p))
	for c in data.get("causeways", []):
		causeways.append({ "name": c.get("name", ""), "width": float(c.width), "points": _points(c.points) })
	var n: Array = data.get("camera_notch", [])
	if n.size() == 4:
		camera_notch = Rect2(n[0], n[1], n[2] - n[0], n[3] - n[1])
	terrain = data.get("terrain", {})
	for r in data.get("rivers", []):
		rivers.append({ "name": r.name, "width": float(r.width), "points": _points(r.points) })


func in_bounds(x: float, z: float) -> bool:
	return x >= min_x and x <= max_x and z >= min_z and z <= max_z


## Głębokość brzegu (z) dla danego x; na południe od niej jest morze.
func coast_z(x: float) -> float:
	if coastline.is_empty():
		return INF
	if x <= coastline[0].x:
		return coastline[0].y
	for i in range(1, coastline.size()):
		var a := coastline[i - 1]
		var c := coastline[i]
		if x <= c.x:
			return lerpf(a.y, c.y, (x - a.x) / maxf(c.x - a.x, 0.0001))
	return coastline[coastline.size() - 1].y


func is_land(x: float, z: float) -> bool:
	return in_bounds(x, z) and is_land_geo(x, z)


## Ląd w sensie geograficznym, także poza grywalnym obszarem (do rysowania tła).
## Kolejność: ląd bazowy (brzeg + półwyspy) bez mórz i jezior, potem wyspy i groble.
func is_land_geo(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if on_causeway(p):
		return true
	for poly in isles:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	var base := z <= coast_z(x)
	if not base:
		for poly in peninsulas:
			if Geometry2D.is_point_in_polygon(p, poly):
				base = true
				break
	if not base:
		return false
	for poly in seas:
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	return true


## Czy punkt leży na grobli/brodzie (pas o zadanej szerokości wokół łamanej).
func on_causeway(p: Vector2) -> bool:
	for c in causeways:
		var pts: PackedVector2Array = c.points
		var hw: float = c.width * 0.5
		for i in range(1, pts.size()):
			if Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]).distance_to(p) <= hw:
				return true
	return false


## Najbliższy dopuszczalny punkt kamery: wypycha z pustego obszaru morza.
func clamp_camera(p: Vector2) -> Vector2:
	var n := camera_notch
	if n.size == Vector2.ZERO or not n.has_point(p):
		return p
	# wypchnij najkrótszą drogą przez krawędź zachodnią albo południową
	if p.x - n.position.x < n.end.y - p.y:
		return Vector2(n.position.x - 0.01, p.y)
	return Vector2(p.x, n.end.y + 0.01)


func clamp_to_bounds(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, min_x, max_x), p.y, clampf(p.z, min_z, max_z))


static func _points(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out
