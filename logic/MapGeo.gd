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


func _init(data: Dictionary) -> void:
	var b: Dictionary = data.get("bounds", {})
	min_x = b.get("min_x", 0.0)
	max_x = b.get("max_x", 100.0)
	min_z = b.get("min_z", 0.0)
	max_z = b.get("max_z", 100.0)
	coastline = _points(data.get("coastline", []))
	for p in data.get("peninsulas", []):
		peninsulas.append(_points(p))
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
func is_land_geo(x: float, z: float) -> bool:
	if z <= coast_z(x):
		return true
	var p := Vector2(x, z)
	for poly in peninsulas:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


func clamp_to_bounds(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, min_x, max_x), p.y, clampf(p.z, min_z, max_z))


static func _points(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out
