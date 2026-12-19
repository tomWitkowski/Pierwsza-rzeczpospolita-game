class_name Roads
extends RefCounted
## Gościńce mapy strategicznej: łamane między miejscowościami (map.json -> roads).
## Lekko wygięte, deterministycznie (zależnie od nazw końców). Czysta logika:
## kształt dróg i test "czy punkt leży przy drodze" (szybszy marsz, tańsza ścieżka).

var lines: Array = []          # [PackedVector2Array]
var near_dist := 0.9
var speed_mult := 1.35
var _grid := {}                # Vector2i -> [Vector4(ax, az, bx, bz)]
const CELL := 4.0


func _init(map_cfg: Dictionary, locations: Dictionary) -> void:
	var r: Dictionary = map_cfg.get("roads", {})
	near_dist = float(r.get("near", 0.9))
	speed_mult = float(r.get("speed_mult", 1.35))
	for link in r.get("links", []):
		# [a, b] albo dłuższa łamana: elementy to id miejsc lub punkty [x, z] (omijają morze i jeziora)
		var pts: Array[Vector2] = []
		var valid := true
		for e in link:
			if e is Array:
				pts.append(Vector2(float(e[0]), float(e[1])))
			else:
				var loc: Dictionary = locations.get(e, {})
				if loc.is_empty():
					valid = false
					break
				pts.append(Vector2(loc.x, loc.z))
		if not valid or pts.size() < 2:
			continue
		var line := PackedVector2Array()
		for i in pts.size() - 1:
			var seg := shape(pts[i], pts[i + 1], str(link[0]) + str(link[link.size() - 1]) + str(i))
			if i > 0:
				seg.remove_at(0)
			line.append_array(seg)
		lines.append(line)
		for i in line.size() - 1:
			_index(line[i], line[i + 1])


static func shape(a: Vector2, b: Vector2, key: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := b - a
	var n := Vector2(-d.y, d.x).normalized()
	var bend := (float(abs(key.hash()) % 1000) / 1000.0 - 0.5) * 0.18 * d.length()
	var steps := maxi(4, int(d.length() / 1.5))
	for i in steps + 1:
		var t := float(i) / steps
		out.append(a + d * t + n * sin(t * PI) * bend)
	return out


func _index(a: Vector2, b: Vector2) -> void:
	var lo := Vector2i(floori(minf(a.x, b.x) / CELL) - 1, floori(minf(a.y, b.y) / CELL) - 1)
	var hi := Vector2i(floori(maxf(a.x, b.x) / CELL) + 1, floori(maxf(a.y, b.y) / CELL) + 1)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(Vector4(a.x, a.y, b.x, b.y))


func distance(p: Vector2) -> float:
	var segs: Array = _grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), [])
	var best := INF
	for s in segs:
		var a := Vector2(s.x, s.y)
		var b := Vector2(s.z, s.w)
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


func is_near(p: Vector2, extra := 0.0) -> bool:
	return distance(p) <= near_dist + extra
