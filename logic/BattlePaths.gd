class_name BattlePaths
extends RefCounted
## Wyszukiwanie dróg na polach z labiryntem (kaniony, miasto, góry): siatka przejezdności
## zbudowana z murów BattleTerrain i pola odległości od celu (Dijkstra) liczone leniwie
## dla celu zaokrąglonego do kilku metrów. BattleTerrain.steer() pyta o kolejny punkt drogi,
## gdy wprost na cel stoi skała albo dom. Komórki nieosiągalne z pól rozstawienia są zablokowane.
## Dane: battle.json "battle_maps" (cell, clearance, budget, cache).

var cell := 2.5
var clearance := 0.9
var _x0 := 0.0
var _y0 := 0.0
var _nx := 0
var _ny := 0
var _free := PackedByteArray()           # 1 = można stać
var _fields := {}                        # klucz celu -> PackedFloat32Array odległości
var _order: Array = []                   # kolejność dodania (wyrzucanie najstarszych)
var _max_fields := 24
var _builds_frame := -1
var _builds_left := 0
var _budget := 1
var _wp := {}                            # id żołnierza -> [punkt, cel, do kiedy]
var main_seed := Vector2.ZERO


func _init(p_cfg: Dictionary = {}) -> void:
	cell = float(p_cfg.get("cell", 2.5))
	clearance = float(p_cfg.get("clearance", 0.9))
	_max_fields = int(p_cfg.get("cache", 24))
	_budget = int(p_cfg.get("budget", 1))


## Buduje siatkę z odcinków muru. seed_pos: punkt na pewno osiągalny (strefa rozstawienia).
func build(walls: Array, half_w: float, half_d: float, seed_pos: Vector2) -> void:
	_x0 = -half_w - cell
	_y0 = -half_d - cell
	_nx = ceili((half_w * 2.0 + cell * 2.0) / cell) + 1
	_ny = ceili((half_d * 2.0 + cell * 2.0) / cell) + 1
	_free.resize(_nx * _ny)
	_free.fill(1)
	for w in walls:
		if w.get("broken", false):
			continue
		var r := float(w.thick) * 0.5 + clearance
		var lo: Vector2 = Vector2(minf(w.a.x, w.b.x), minf(w.a.y, w.b.y)) - Vector2(r, r)
		var hi: Vector2 = Vector2(maxf(w.a.x, w.b.x), maxf(w.a.y, w.b.y)) + Vector2(r, r)
		var ix0 := clampi(floori((lo.x - _x0) / cell), 0, _nx - 1)
		var ix1 := clampi(ceili((hi.x - _x0) / cell), 0, _nx - 1)
		var iy0 := clampi(floori((lo.y - _y0) / cell), 0, _ny - 1)
		var iy1 := clampi(ceili((hi.y - _y0) / cell), 0, _ny - 1)
		for iy in range(iy0, iy1 + 1):
			for ix in range(ix0, ix1 + 1):
				if _free[iy * _nx + ix] == 0:
					continue
				if BattleTerrain.seg_dist(_center(ix, iy), w.a, w.b) < r:
					_free[iy * _nx + ix] = 0
	# tylko składowa osiągalna z punktu startowego (wnętrza skał i domów odpadają)
	main_seed = seed_pos
	var s := nearest_free(seed_pos)
	var seen := PackedByteArray()
	seen.resize(_nx * _ny)
	if s >= 0:
		var stack := [s]
		seen[s] = 1
		while not stack.is_empty():
			var c: int = stack.pop_back()
			var cx := c % _nx
			var cy := c / _nx
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = cx + d[0]
				var ny: int = cy + d[1]
				if nx < 0 or ny < 0 or nx >= _nx or ny >= _ny:
					continue
				var ni: int = ny * _nx + nx
				if seen[ni] == 0 and _free[ni] == 1:
					seen[ni] = 1
					stack.append(ni)
	_free = seen
	_fields.clear()
	_order.clear()
	_wp.clear()


func _center(ix: int, iy: int) -> Vector2:
	return Vector2(_x0 + (ix + 0.5) * cell, _y0 + (iy + 0.5) * cell)


func _cell_of(p: Vector2) -> int:
	var ix := clampi(floori((p.x - _x0) / cell), 0, _nx - 1)
	var iy := clampi(floori((p.y - _y0) / cell), 0, _ny - 1)
	return iy * _nx + ix


func is_free(p: Vector2) -> bool:
	return _free.size() > 0 and _free[_cell_of(p)] == 1


## Najbliższa wolna komórka (pierścieniami); -1, gdy nie ma żadnej w pobliżu.
func nearest_free(p: Vector2, max_ring := 12) -> int:
	var c := _cell_of(p)
	if _free[c] == 1:
		return c
	var cx := c % _nx
	var cy := c / _nx
	for ring in range(1, max_ring + 1):
		var best := -1
		var bd := INF
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var ix := cx + dx
				var iy := cy + dy
				if ix < 0 or iy < 0 or ix >= _nx or iy >= _ny:
					continue
				var i := iy * _nx + ix
				if _free[i] == 1:
					var d := _center(ix, iy).distance_squared_to(p)
					if d < bd:
						bd = d
						best = i
		if best >= 0:
			return best
	return -1


## Czy istnieje droga między dwoma punktami (testy, generator).
func connected(a: Vector2, b: Vector2) -> bool:
	var ca := nearest_free(a)
	var cb := nearest_free(b)
	if ca < 0 or cb < 0:
		return false
	return _dijkstra(cb)[ca] < INF


## Długość drogi po siatce (m) albo INF.
func path_length(a: Vector2, b: Vector2) -> float:
	var ca := nearest_free(a)
	var cb := nearest_free(b)
	if ca < 0 or cb < 0:
		return INF
	return _dijkstra(cb)[ca] * cell


func _dijkstra(goal: int) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(_nx * _ny)
	dist.fill(INF)
	var heap_k := PackedFloat32Array()
	var heap_v := PackedInt32Array()
	dist[goal] = 0.0
	heap_k.append(0.0)
	heap_v.append(goal)
	var diag := 1.4142
	while not heap_k.is_empty():
		# pop min
		var k0: float = heap_k[0]
		var v0: int = heap_v[0]
		var lk: float = heap_k[heap_k.size() - 1]
		var lv: int = heap_v[heap_v.size() - 1]
		heap_k.resize(heap_k.size() - 1)
		heap_v.resize(heap_v.size() - 1)
		var n := heap_k.size()
		if n > 0:
			var i := 0
			while true:
				var l := i * 2 + 1
				if l >= n:
					break
				var r := l + 1
				var m := l
				if r < n and heap_k[r] < heap_k[l]:
					m = r
				if heap_k[m] >= lk:
					break
				heap_k[i] = heap_k[m]
				heap_v[i] = heap_v[m]
				i = m
			heap_k[i] = lk
			heap_v[i] = lv
		if k0 > dist[v0]:
			continue
		var cx := v0 % _nx
		var cy := v0 / _nx
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var ix := cx + dx
				var iy := cy + dy
				if ix < 0 or iy < 0 or ix >= _nx or iy >= _ny:
					continue
				var ni := iy * _nx + ix
				if _free[ni] == 0:
					continue
				var step := 1.0
				if dx != 0 and dy != 0:
					if _free[cy * _nx + ix] == 0 or _free[iy * _nx + cx] == 0:
						continue   # bez ścinania narożników
					step = diag
				var nd := k0 + step
				if nd < dist[ni]:
					dist[ni] = nd
					# push
					var j := heap_k.size()
					heap_k.append(nd)
					heap_v.append(ni)
					while j > 0:
						var p := (j - 1) / 2
						if heap_k[p] <= nd:
							break
						heap_k[j] = heap_k[p]
						heap_v[j] = heap_v[p]
						j = p
					heap_k[j] = nd
					heap_v[j] = ni
	return dist


func _field_for(goal: Vector2) -> Variant:
	var gc := nearest_free(goal)
	if gc < 0:
		return null
	# klucz: cel zaokrąglony do 2 komórek
	var key := ((gc % _nx) / 2) * 4096 + (gc / _nx) / 2
	var f = _fields.get(key)
	if f != null:
		return [f, key]
	var fr := Engine.get_process_frames()
	if fr != _builds_frame:
		_builds_frame = fr
		_builds_left = _budget
	if _builds_left <= 0:
		return null
	_builds_left -= 1
	var gx := ((gc % _nx) / 2) * 2 + 1
	var gy := ((gc / _nx) / 2) * 2 + 1
	var seed_c := gc
	var snapped := clampi(gy, 0, _ny - 1) * _nx + clampi(gx, 0, _nx - 1)
	if _free[snapped] == 1:
		seed_c = snapped
	var d := _dijkstra(seed_c)
	_fields[key] = d
	_order.append(key)
	if _order.size() > _max_fields:
		_fields.erase(_order.pop_front())
	return [d, key]


## Kolejny punkt na drodze do celu: pierwszy z komórek wzdłuż spadku pola, do którego
## jest czysta linia (terrain.first_block). Zwraca goal, gdy nie ma przeszkody albo drogi.
func steer(terrain, uid: int, from: Vector2, goal: Vector2, mounted: bool, now: float) -> Vector2:
	var c = _wp.get(uid)
	if c != null and now < c[2] and c[1].distance_to(goal) < 3.0 and from.distance_to(c[0]) > 1.2:
		return c[0]
	if terrain.first_block(from, goal, mounted, true) < 0:
		_wp.erase(uid)
		return goal
	var fr = _field_for(goal)
	if fr == null:
		return c[0] if c != null and from.distance_to(c[0]) > 1.2 else goal
	var f: PackedFloat32Array = fr[0]
	var cur := nearest_free(from, 4)
	if cur < 0 or f[cur] == INF:
		return goal
	var best_pt := _center(cur % _nx, cur / _nx)
	var look := 14
	var i := cur
	for s in look:
		var cx := i % _nx
		var cy := i / _nx
		var bi := -1
		var bd: float = f[i]
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var ix := cx + dx
				var iy := cy + dy
				if ix < 0 or iy < 0 or ix >= _nx or iy >= _ny:
					continue
				var ni := iy * _nx + ix
				if f[ni] < bd:
					if dx != 0 and dy != 0 and (_free[cy * _nx + ix] == 0 or _free[iy * _nx + cx] == 0):
						continue
					bd = f[ni]
					bi = ni
		if bi < 0:
			break
		i = bi
		var pt := _center(i % _nx, i / _nx)
		if terrain.first_block(from, pt, mounted, true) >= 0:
			break
		best_pt = pt
		if f[i] <= 0.5:
			break
	if best_pt.distance_to(from) < 0.6:
		best_pt = _center(i % _nx, i / _nx)
	_wp[uid] = [best_pt, goal, now + 0.8]
	return best_pt
