class_name BattleTerrain
extends RefCounted
## Teren bitwy dla symulacji: mury, palisady, płoty, żywopłoty, szańce i wozy
## taboru (odcinki), przejścia przez mur (drabiny) i mapa wysokości.
## Odcinek muru: { a: Vector2, b: Vector2, kind, height, thick, gate: bool,
## hp: float (bramy i wozy; 0 = nie do rozbicia), id: int, side: int (opcjonalnie:
## strona, która mur broni i go nie rąbie; -1 = niczyj), broken: bool }.
## Statyczne pomocniki są czyste (testy). Instancja trzyma kubełki przestrzenne
## odcinków, żeby ruch 500 żołnierzy nie sprawdzał wszystkich murów naraz,
## oraz omija mury: prowadzi do najbliższej przerwy, bramy albo narożnika.

var walls: Array = []
var cfg: Dictionary = {}             # battle.json "walls"
var hg: Dictionary = {}              # battle.json "high_ground"
var any_walls := false
var any_breakable := false
var crossings: Array = []            # [{ pos, rate, side, tokens }]
var spots: Array = []                # dobre stanowiska: { pos, h, cover, n } (n: strona osłonięta)
var walk: SiegeWalk = null            # pomost i schody na murach (oblężenie)
var paths = null                     # BattlePaths: labirynt (kanion, miasto, góry) - droga po siatce zamiast omijania grup
var slow := 1.0                      # spowolnienie z ostatniego collide() (płot, żywopłot, szaniec)

var _bucket := 8.0
var _cells := {}                     # klucz komórki -> PackedInt32Array indeksów odcinków
var _gid := PackedInt32Array()       # indeks odcinka -> grupa (połączone końcami)
var _gpts := {}                      # grupa -> PackedVector2Array węzłów omijania (narożniki, obie strony przerw, końce)
var _gvis := {}                      # grupa -> PackedByteArray n*n: widoczność między węzłami
var _kind := []                      # indeks -> słownik rodzaju (cache)
var _stamp := PackedInt32Array()
var _qid := 0
var _passes := {}                    # id żołnierza -> [pozycja przejścia, do kiedy]
var _wp := {}                        # id żołnierza -> [punkt omijania, cel, do kiedy, punkt widoczności]

var _h := PackedFloat32Array()
var _hcell := 2.0
var _hx0 := 0.0
var _hy0 := 0.0
var _hnx := 0
var _hny := 0


func _init(p_cfg: Dictionary = {}, p_hg: Dictionary = {}) -> void:
	cfg = p_cfg
	hg = p_hg
	_bucket = float(cfg.get("bucket", 8.0))


# --- czyste pomocniki ---

static func kind_cfg(kind: String, p_cfg: Dictionary) -> Dictionary:
	return p_cfg.get("kinds", {}).get(kind, {})


## Czy odcinek zatrzymuje żołnierza. planning: jazda omija też płoty i żywopłoty
## (szarża w płot się łamie), choć fizycznie może je przeskoczyć wolno.
static func blocks(w: Dictionary, mounted: bool, p_cfg: Dictionary, planning := false) -> bool:
	if w.get("broken", false):
		return false
	var k := kind_cfg(str(w.get("kind", "stone")), p_cfg)
	if mounted:
		return bool(k.get("block_cav", true)) or (planning and bool(k.get("avoid_cav", false)))
	return bool(k.get("block_foot", true))


## Parametr t przecięcia odcinka p0→p1 z odcinkiem a–b (0..1) albo -1.
static func seg_t(p0: Vector2, p1: Vector2, a: Vector2, b: Vector2) -> float:
	var r := p1 - p0
	var s := b - a
	var den := r.cross(s)
	if absf(den) < 0.000001:
		return -1.0
	var q := a - p0
	var t := q.cross(s) / den
	var u := q.cross(r) / den
	if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
		return t
	return -1.0


## Pierwszy mur (najbliżej p0), który przecina drogę p0→p1 i zatrzymuje idącego; {} gdy wolno.
static func segment_blocks(p0: Vector2, p1: Vector2, p_walls: Array, mounted := false, p_cfg: Dictionary = {}) -> Dictionary:
	var best := {}
	var bt := INF
	for w in p_walls:
		if w.get("broken", false):
			continue
		if not p_cfg.is_empty() and not blocks(w, mounted, p_cfg):
			continue
		var t := seg_t(p0, p1, w.a, w.b)
		if t >= 0.0 and t < bt:
			bt = t
			best = w
	return best


## Osłona celu przed strzałem (0..1, ile obrażeń zabiera): liczy się mur przecięty
## przez tor kuli blisko celu (najwyżej cover_dist m). Mur tuż przed strzelcem nie przeszkadza.
static func cover_between(shooter: Vector2, target: Vector2, p_walls: Array, p_cfg: Dictionary = {}) -> float:
	var cd := float(p_cfg.get("cover_dist", 3.0))
	var best := 0.0
	for w in p_walls:
		if w.get("broken", false):
			continue
		var t := seg_t(shooter, target, w.a, w.b)
		if t < 0.0:
			continue
		if (1.0 - t) * shooter.distance_to(target) <= cd:
			best = maxf(best, float(kind_cfg(str(w.kind), p_cfg).get("cover", 0.5)))
	return best


## Mnożnik obrażeń od różnicy wysokości (dh = strzelec/atakujący minus cel, m).
static func height_bonus(dh: float, p_hg: Dictionary = {}) -> float:
	var mx := float(p_hg.get("max_dh", 6.0))
	return 1.0 + clampf(dh, -mx, mx) * float(p_hg.get("damage_per_m", 0.05))


static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


# --- budowa ---

func set_walls(p_walls: Array) -> void:
	walls = p_walls
	var nid := 0
	for w in walls:
		nid = maxi(nid, int(w.get("id", -1)) + 1)
	for w in walls:
		if int(w.get("id", -1)) < 0:
			w["id"] = nid
			nid += 1
		if not w.has("thick"):
			w["thick"] = float(kind_cfg(str(w.kind), cfg).get("thick", 0.6))
	any_walls = not walls.is_empty()
	_kind.clear()
	any_breakable = false
	for w in walls:
		_kind.append(kind_cfg(str(w.kind), cfg))
		if float(w.get("hp", 0.0)) > 0.0:
			any_breakable = true
	_stamp.resize(walls.size())
	_stamp.fill(0)
	_index()
	if paths != null:
		_groups_light()   # labirynt: drogi liczy BattlePaths, bez drogiego grafu widoczności
	else:
		_groups()
	_wp.clear()


## Grupy bez węzłów omijania (dla pól z BattlePaths).
func _groups_light() -> void:
	_gid.resize(walls.size())
	for i in walls.size():
		_gid[i] = i
	_gpts.clear()
	_gvis.clear()


## Kubełki: odcinek trafia do każdej komórki, którą zahacza jego obrys (z zapasem na promień żołnierza).
func _index() -> void:
	_cells.clear()
	var inv := 1.0 / _bucket
	for i in walls.size():
		var w: Dictionary = walls[i]
		var m: float = float(w.thick) * 0.5 + 1.0
		var lo := Vector2(minf(w.a.x, w.b.x), minf(w.a.y, w.b.y)) - Vector2(m, m)
		var hi := Vector2(maxf(w.a.x, w.b.x), maxf(w.a.y, w.b.y)) + Vector2(m, m)
		for ix in range(floori(lo.x * inv), floori(hi.x * inv) + 1):
			for iy in range(floori(lo.y * inv), floori(hi.y * inv) + 1):
				# komórka tylko gdy odcinek naprawdę przechodzi blisko (długie skośne mury)
				var c := Vector2((ix + 0.5) * _bucket, (iy + 0.5) * _bucket)
				if seg_dist(c, w.a, w.b) > _bucket * 0.71 + m:
					continue
				var k := _key(ix, iy)
				var arr: PackedInt32Array = _cells.get(k, PackedInt32Array())
				arr.append(i)
				_cells[k] = arr


static func _key(ix: int, iy: int) -> int:
	return ((ix + 512) << 11) | (iy + 512)


## Grupy połączonych odcinków (mur dworu, tabor) i ich punkty omijania:
## wolne końce (przerwy, bramy otwarte) oraz narożniki obrysu odsunięte na zewnątrz.
func _groups() -> void:
	var n := walls.size()
	_gid.resize(n)
	for i in n:
		_gid[i] = i
	var eps := float(cfg.get("join_eps", 0.35))
	for i in n:
		if walls[i].get("broken", false) or not walls[i].get("nav", true):
			continue
		for j in range(i + 1, n):
			if walls[j].get("broken", false) or not walls[j].get("nav", true):
				continue
			var wi: Dictionary = walls[i]
			var wj: Dictionary = walls[j]
			if wi.a.distance_to(wj.a) < eps or wi.a.distance_to(wj.b) < eps or wi.b.distance_to(wj.a) < eps or wi.b.distance_to(wj.b) < eps:
				_union(i, j)
	for i in n:
		_gid[i] = _find(i)
	_gpts.clear()
	_gvis.clear()
	var members := {}
	for i in n:
		if walls[i].get("broken", false) or not walls[i].get("nav", true):
			continue
		if not members.has(_gid[i]):
			members[_gid[i]] = []
		members[_gid[i]].append(i)
	var clr := float(cfg.get("detour_clearance", 2.2))
	for g in members:
		var idx: Array = members[g]
		var pts := []
		var ends := []
		var ctr := Vector2.ZERO
		for i in idx:
			var w: Dictionary = walls[i]
			ctr += (w.a + w.b) * 0.5
			for e in [[w.a, w.b], [w.b, w.a]]:
				var free := true
				for j in idx:
					if j != i and (walls[j].a.distance_to(e[0]) < eps or walls[j].b.distance_to(e[0]) < eps):
						free = false
						break
				if free:
					ends.append([e[0], (e[0] - e[1]).normalized(), float(w.thick)])
		ctr /= idx.size()
		# przerwy: pary wolnych końców blisko siebie -> środek przerwy
		var used := {}
		var gap_max := float(cfg.get("gap_max", 9.0))
		for a in ends.size():
			if used.has(a):
				continue
			var best := -1
			var bd := gap_max
			for b in ends.size():
				if b != a and not used.has(b) and ends[a][0].distance_to(ends[b][0]) < bd:
					bd = ends[a][0].distance_to(ends[b][0])
					best = b
			if best >= 0:
				used[a] = true
				used[best] = true
				# przerwa: widać ją ze środka, a cel leży po drugiej stronie muru
				var nrm: Vector2 = (ends[a][1] as Vector2).orthogonal()
				var mid: Vector2 = (ends[a][0] + ends[best][0]) * 0.5
				var off: float = ends[a][2] * 0.5 + clr
				pts.append(mid + nrm * off)
				pts.append(mid - nrm * off)
		for a in ends.size():
			if not used.has(a):
				pts.append(ends[a][0] + ends[a][1] * (ends[a][2] * 0.5 + clr))
		# narożniki obrysu (otoczka wypukła), odsunięte od środka grupy
		var all := []
		for i in idx:
			all.append(walls[i].a)
			all.append(walls[i].b)
		var hull := Geometry2D.convex_hull(PackedVector2Array(all))
		if hull.size() > 3:
			for k in hull.size() - 1:
				var p: Vector2 = hull[k]
				var out := p - ctr
				if out.length() > 0.5:
					pts.append(p + out.normalized() * (clr + 1.2))
		var nodes := PackedVector2Array(pts)
		var nn := nodes.size()
		var vis := PackedByteArray()
		vis.resize(nn * nn)
		for a in nn:
			for b in range(a + 1, nn):
				var ok := 1 if first_block(nodes[a], nodes[b], true, true, g) < 0 else 0
				vis[a * nn + b] = ok
				vis[b * nn + a] = ok
		_gpts[g] = nodes
		_gvis[g] = vis


func _find(i: int) -> int:
	while _gid[i] != i:
		_gid[i] = _gid[_gid[i]]
		i = _gid[i]
	return i


func _union(i: int, j: int) -> void:
	var a := _find(i)
	var b := _find(j)
	if a != b:
		_gid[a] = b


## Mapa wysokości z funkcji pola (Callable(Vector2) -> float), siatka co `cell` m.
func bake_heights(fn: Callable, half_w: float, half_d: float, cell := 2.0) -> void:
	_hcell = cell
	_hx0 = -half_w - cell
	_hy0 = -half_d - cell
	_hnx = ceili((half_w * 2.0 + cell * 2.0) / cell) + 1
	_hny = ceili((half_d * 2.0 + cell * 2.0) / cell) + 1
	_h.resize(_hnx * _hny)
	for iy in _hny:
		for ix in _hnx:
			_h[iy * _hnx + ix] = float(fn.call(Vector2(_hx0 + ix * cell, _hy0 + iy * cell)))


func has_heights() -> bool:
	return not _h.is_empty() or walk != null


func height(p: Vector2) -> float:
	var deck := walk.height(p) if walk != null else 0.0
	if _h.is_empty():
		return deck
	var fx := clampf((p.x - _hx0) / _hcell, 0.0, _hnx - 1.001)
	var fy := clampf((p.y - _hy0) / _hcell, 0.0, _hny - 1.001)
	var ix := int(fx)
	var iy := int(fy)
	var tx := fx - ix
	var ty := fy - iy
	var i := iy * _hnx + ix
	var h0 := lerpf(_h[i], _h[i + 1], tx)
	var h1 := lerpf(_h[i + _hnx], _h[i + _hnx + 1], tx)
	return lerpf(h0, h1, ty) + deck


## Stanowiska dla AI: szczyty wzgórz i miejsca tuż za murami dającymi osłonę.
func build_spots(obstacles: Array) -> void:
	spots.clear()
	for o in obstacles:
		if o.kind == "hill":
			spots.append({ "pos": o.pos, "h": height(o.pos), "cover": 0.0, "n": Vector2.ZERO })
	var step := float(cfg.get("spot_step", 6.0))
	var min_cover := float(cfg.get("spot_min_cover", 0.3))
	for i in walls.size():
		var w: Dictionary = walls[i]
		var cov := float(_kind[i].get("cover", 0.0))
		if cov < min_cover or w.get("broken", false):
			continue
		var d: Vector2 = w.b - w.a
		var len := d.length()
		var nrm := d.orthogonal().normalized()
		var off := float(w.thick) * 0.5 + 1.4
		var k := 0.5 * fmod(len, step)
		while k <= len:
			var q: Vector2 = w.a + d / len * k
			for s in [-1.0, 1.0]:
				var p: Vector2 = q + nrm * off * s
				spots.append({ "pos": p, "h": height(p), "cover": cov, "n": nrm * s })
			k += step


# --- zapytania dla symulacji ---

## Kandydaci z komórek pokrywających prostokąt (bez powtórzeń).
func _gather(lo: Vector2, hi: Vector2, out: PackedInt32Array) -> void:
	_qid += 1
	var inv := 1.0 / _bucket
	for ix in range(floori(lo.x * inv), floori(hi.x * inv) + 1):
		for iy in range(floori(lo.y * inv), floori(hi.y * inv) + 1):
			var arr = _cells.get(_key(ix, iy))
			if arr == null:
				continue
			for i in arr:
				if _stamp[i] != _qid:
					_stamp[i] = _qid
					out.append(i)


func _blocks_i(i: int, mounted: bool, planning: bool) -> bool:
	if walls[i].get("broken", false) or (planning and not walls[i].get("nav", true)):
		return false
	var k: Dictionary = _kind[i]
	if mounted:
		return bool(k.get("block_cav", true)) or (planning and bool(k.get("avoid_cav", false)))
	return bool(k.get("block_foot", true))


## Pierwszy odcinek na drodze p0→p1 (indeks albo -1). Końce muru wydłużone o grubość,
## żeby nie ścinać narożników. only_group: tylko ta grupa (-1 = każda).
func first_block(p0: Vector2, p1: Vector2, mounted: bool, planning := true, only_group := -1) -> int:
	if not any_walls:
		return -1
	var cand := PackedInt32Array()
	var lo := Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var hi := Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))
	_gather(lo, hi, cand)
	var best := -1
	var bt := INF
	for i in cand:
		if only_group >= 0 and _gid[i] != only_group:
			continue
		if not _blocks_i(i, mounted, planning):
			continue
		var w: Dictionary = walls[i]
		var dir: Vector2 = (w.b - w.a).normalized()
		var ext: float = float(w.thick) * 0.5 + 0.3
		var t := seg_t(p0, p1, w.a - dir * ext, w.b + dir * ext)
		if t >= 0.0 and t < bt:
			bt = t
			best = i
	return best


## Dokąd iść, żeby dojść do `goal` (omijanie murów). Zwraca goal albo punkt pośredni.
func steer(uid: int, from: Vector2, goal: Vector2, mounted: bool, side: int, now: float) -> Vector2:
	if not any_walls:
		return goal
	if walk != null:
		var r := walk.route(from, goal, mounted)
		if not r.is_empty():
			if r.direct:
				return r.pos
			goal = r.pos
	var to := goal - from
	var d := to.length()
	if d < float(cfg.get("press_dist", 3.0)):
		return goal
	if paths != null:
		return paths.steer(self, uid, from, goal, mounted, now)
	var c = _wp.get(uid)
	if c != null and now < c[2] and c[1].distance_to(goal) < 3.0 and from.distance_to(c[0]) > 1.0:
		return c[0]
	# trwające obejście sprawdza całą drogę (żeby nie zawrócić w połowie bramy)
	var look := d if c != null else minf(d, float(cfg.get("lookahead", 14.0)))
	var wi := first_block(from, from + to / d * look, mounted, true)
	if wi < 0:
		_wp.erase(uid)
		return goal
	var wp := _detour(wi, from, goal, mounted, side)
	var w2 := first_block(from, wp, mounted, true)
	if w2 >= 0 and _gid[w2] != _gid[wi]:
		wp = _detour(w2, from, wp, mounted, side)
	_wp[uid] = [wp, goal, now + float(cfg.get("detour_refresh", 1.0))]
	return wp


## Pierwszy krok najkrótszej drogi wokół grupy muru wi: Dijkstra po węzłach grupy
## (widoczność między nimi policzona przy budowie), start i meta sprawdzane teraz.
## Do tego wóz/brama do rozbicia (nie swoje) i drabiny strony, z karą kosztu.
## Brak drogi → goal (żołnierz napiera na mur).
func _detour(wi: int, from: Vector2, goal: Vector2, mounted: bool, side: int) -> Vector2:
	var g := _gid[wi]
	var best := goal
	var best_cost := INF
	var nodes: PackedVector2Array = _gpts.get(g, PackedVector2Array())
	var n := nodes.size()
	if n > 0:
		var vis: PackedByteArray = _gvis[g]
		var dist := PackedFloat32Array()
		dist.resize(n)
		var first := PackedInt32Array()
		first.resize(n)
		var done := PackedByteArray()
		done.resize(n)
		for i in n:
			dist[i] = INF
			if from.distance_to(nodes[i]) > 1.0 and first_block(from, nodes[i], mounted, true, g) < 0:
				dist[i] = from.distance_to(nodes[i])
				first[i] = i
		for it in n:
			var k := -1
			var kd := INF
			for i in n:
				if done[i] == 0 and dist[i] < kd:
					kd = dist[i]
					k = i
			if k < 0:
				break
			done[k] = 1
			for j in n:
				if done[j] == 0 and vis[k * n + j] == 1:
					var nd := kd + nodes[k].distance_to(nodes[j])
					if nd < dist[j]:
						dist[j] = nd
						first[j] = first[k]
		for i in n:
			if dist[i] == INF:
				continue
			var total := dist[i] + nodes[i].distance_to(goal)
			if total < best_cost and first_block(nodes[i], goal, mounted, true, g) < 0:
				best_cost = total
				best = nodes[first[i]]
	if any_breakable:
		var pen := float(cfg.get("break_cost", 30.0))
		for i in walls.size():
			var w: Dictionary = walls[i]
			if _gid[i] != g or w.get("broken", false) or float(w.get("hp", 0.0)) <= 0.0 or int(w.get("side", -1)) == side:
				continue
			var mid: Vector2 = (w.a + w.b) * 0.5
			var nrm: Vector2 = (w.b - w.a).orthogonal().normalized()
			if nrm.dot(from - mid) < 0.0:
				nrm = -nrm
			var p: Vector2 = mid + nrm * (float(w.thick) * 0.5 + 0.8)
			var cost := from.distance_to(p) + p.distance_to(goal) + pen
			if cost < best_cost:
				best_cost = cost
				best = p
	for cr in crossings:
		if int(cr.side) == side:
			var p: Vector2 = cr.pos
			var cost := from.distance_to(p) + p.distance_to(goal) + float(cfg.get("crossing_cost", 10.0))
			if cost < best_cost:
				best_cost = cost
				best = p
	return best


## Ruch żołnierza z old do new: zatrzymuje na murach (po starej stronie), ustawia `slow`
## (płoty, żywopłoty, szańce) i przepuszcza przy drabinach. Zwraca poprawioną pozycję.
## Normalna ostatniego zderzenia trafia do `hit_n` (Vector2.ZERO = bez zderzenia).
var hit_n := Vector2.ZERO


func collide(uid: int, side: int, old: Vector2, p: Vector2, radius: float, mounted: bool, now: float) -> Vector2:
	slow = 1.0
	hit_n = Vector2.ZERO
	var arr = _cells.get(_key(floori(p.x / _bucket), floori(p.y / _bucket)))
	if arr == null:
		return p
	var pass_pos := Vector2.INF
	var ps = _passes.get(uid)
	if ps != null:
		if now < ps[1]:
			pass_pos = ps[0]
		else:
			_passes.erase(uid)
	for i in arr:
		var w: Dictionary = walls[i]
		if w.get("broken", false):
			continue
		var a: Vector2 = w.a
		var ab: Vector2 = w.b - a
		var r: float = float(w.thick) * 0.5 + radius
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var q := a + ab * t
		var rel := p - q
		var crossed := signf(ab.cross(old - a)) != signf(ab.cross(p - a)) and seg_t(old, p, a, w.b) >= 0.0
		if rel.length_squared() >= r * r and not crossed:
			continue
		var k: Dictionary = _kind[i]
		if not (bool(k.get("block_cav", true)) if mounted else bool(k.get("block_foot", true))):
			slow = minf(slow, float(k.get("slow_cav", 1.0)) if mounted else float(k.get("slow_foot", 1.0)))
			continue
		if pass_pos != Vector2.INF and seg_dist(pass_pos, a, w.b) < 3.0:
			continue
		if not crossings.is_empty() and _try_cross(uid, side, p, a, w.b, now):
			continue
		var s := signf(ab.cross(old - a))
		if s == 0.0:
			s = signf(ab.cross(p - a))
		if s == 0.0:
			s = 1.0
		if t > 0.0 and t < 1.0 or crossed:
			# orthogonal() = (y, -x) leży po stronie ujemnego cross(ab, v)
			var nrm := ab.orthogonal().normalized() * -s
			p = q + nrm * r
			hit_n = nrm
		else:
			var n2 := rel.normalized() if rel.length() > 0.0001 else (old - q).normalized()
			p = q + n2 * r
			hit_n = n2
	return p


func _try_cross(uid: int, side: int, p: Vector2, a: Vector2, b: Vector2, now: float) -> bool:
	for cr in crossings:
		if int(cr.side) != side or p.distance_to(cr.pos) > float(cfg.get("crossing_radius", 2.2)):
			continue
		if seg_dist(cr.pos, a, b) > 3.0 or float(cr.tokens) < 1.0:
			continue
		cr.tokens = float(cr.tokens) - 1.0
		_passes[uid] = [cr.pos, now + float(cfg.get("crossing_time", 2.5))]
		return true
	return false


func add_crossing(pos: Vector2, rate_per_s: float, side: int) -> void:
	crossings.append({ "pos": pos, "rate": rate_per_s, "side": side, "tokens": 1.0 })


func tick(dt: float) -> void:
	for cr in crossings:
		cr.tokens = minf(float(cr.tokens) + float(cr.rate) * dt, maxf(1.0, float(cr.rate)))


## Osłona z kubełków (szybsza wersja cover_between): tylko mury przy celu.
func cover_at(shooter: Vector2, target: Vector2) -> float:
	var arr = _cells.get(_key(floori(target.x / _bucket), floori(target.y / _bucket)))
	if arr == null:
		return 0.0
	var cd := float(cfg.get("cover_dist", 3.0))
	var dist := shooter.distance_to(target)
	var best := 0.0
	for i in arr:
		var w: Dictionary = walls[i]
		if w.get("broken", false):
			continue
		var t := seg_t(shooter, target, w.a, w.b)
		if t >= 0.0 and (1.0 - t) * dist <= cd:
			best = maxf(best, float(_kind[i].get("cover", 0.5)))
	return best


## Mur między dwoma stykającymi się żołnierzami (do obrony w walce wręcz): słownik rodzaju albo {}.
func wall_between(a: Vector2, b: Vector2) -> Dictionary:
	var arr = _cells.get(_key(floori(b.x / _bucket), floori(b.y / _bucket)))
	if arr == null:
		return {}
	for i in arr:
		if not walls[i].get("broken", false) and seg_t(a, b, walls[i].a, walls[i].b) >= 0.0:
			return _kind[i]
	return {}


## Wóz/brama do rąbania: nierozbity odcinek z hp, w zasięgu, zasłaniający cel, nie swojej strony.
func breakable_in_reach(p: Vector2, goal: Vector2, reach: float, side: int) -> int:
	var arr = _cells.get(_key(floori(p.x / _bucket), floori(p.y / _bucket)))
	if arr == null:
		return -1
	for i in arr:
		var w: Dictionary = walls[i]
		if w.get("broken", false) or float(w.get("hp", 0.0)) <= 0.0 or int(w.get("side", -1)) == side:
			continue
		if seg_dist(p, w.a, w.b) > reach + float(w.thick) * 0.5:
			continue
		if seg_t(p, goal, w.a, w.b) >= 0.0:
			return i
	return -1


## Obrażenia odcinka; zwraca true, gdy właśnie padł (przebudowa grup i punktów omijania).
func damage(i: int, dmg: float) -> bool:
	var w: Dictionary = walls[i]
	if w.get("broken", false) or float(w.get("hp", 0.0)) <= 0.0:
		return false
	w.hp = float(w.hp) - dmg
	if float(w.hp) > 0.0:
		return false
	w.hp = 0.0
	w["broken"] = true
	_groups()
	_wp.clear()
	return true


## Po zmianie z zewnątrz (zniszczony odcinek): grupy i punkty omijania od nowa.
func rebuild() -> void:
	_groups()
	_wp.clear()


## Największa osłona murów przeciętych przez odcinek p0→p1 (0 = nic).
func cover_line(p0: Vector2, p1: Vector2) -> float:
	if not any_walls:
		return 0.0
	var cand := PackedInt32Array()
	_gather(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)), Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y)), cand)
	var best := 0.0
	for i in cand:
		if not walls[i].get("broken", false) and seg_t(p0, p1, walls[i].a, walls[i].b) >= 0.0:
			best = maxf(best, float(_kind[i].get("cover", 0.0)))
	return best


func index_of(id: int) -> int:
	for i in walls.size():
		if int(walls[i].id) == id:
			return i
	return -1


## Najlepsze stanowisko dla strzelców: w zasięgu wroga, wysoko albo za murem od jego strony.
func best_spot(from: Vector2, enemy: Vector2, rmin: float, rmax: float) -> Dictionary:
	var radius := float(cfg.get("spot_radius", 26.0))
	var wh := float(hg.get("ai_weight_height", 3.0))
	var wc := float(cfg.get("ai_weight_cover", 12.0))
	var wd := float(cfg.get("ai_weight_dist", 0.35))
	var base_h := height(from)
	var best := {}
	var bs := float(cfg.get("ai_min_score", 2.0))
	for s in spots:
		var p: Vector2 = s.pos
		var df := from.distance_to(p)
		if df > radius:
			continue
		var de := p.distance_to(enemy)
		if de > rmax or de < rmin:
			continue
		var cov: float = s.cover
		if cov > 0.0 and (s.n as Vector2).dot(enemy - p) > 0.0:
			continue   # mur nie stoi między stanowiskiem a wrogiem
		var sc: float = (float(s.h) - base_h) * wh + cov * wc - df * wd
		if sc > bs:
			bs = sc
			best = s
	return best
