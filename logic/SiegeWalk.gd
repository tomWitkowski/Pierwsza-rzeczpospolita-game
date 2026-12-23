class_name SiegeWalk
extends RefCounted
## Pomost na murze i schody od strony miasta (czysta logika). Pomost to pas wzdłuż
## muru pierścienia (od bramy do bramy; wyłom go przerywa), schody biegną wzdłuż
## jego wewnętrznej krawędzi. Krawędzie pilnują niewidzialne „mury” (barriers), więc
## wejść i zejść można tylko schodami; konie na schody nie wchodzą. Wysokość liczy
## height(), drogę przez schody route(). Liczby: data/sieges.json -> battle.walk.

const GROUND := 0
const WALK := 1
const STAIR := 2

var width := 3.0
var stair_w := 2.4
var run := 6.0                    # długość biegu schodów w rzucie
var landing := 2.4                # podest u szczytu, otwarty na pomost
var height_m := 4.0
var chains: Array = []            # [{ pts (środek pomostu), inner, outer, len: PackedFloat32Array, total }]
var stairs: Array = []            # [{ chain, a, dir, inw, s_top }]  a: stopa na krawędzi pomostu
var barriers: Array = []          # wpisy ścian dla BattleSim (kind "ledge"/"stairfoot")
var ring := PackedVector2Array()
var center := Vector2.ZERO


func _init(layout: Dictionary, bc: Dictionary, breach_id := -1) -> void:
	var w: Dictionary = bc.get("walk", {})
	width = float(w.get("width", width))
	stair_w = float(w.get("stair_width", stair_w))
	landing = float(w.get("landing", landing))
	ring = layout.ring
	center = layout.center
	var walls: Array = layout.walls
	var wall_h := float(walls[0].height)
	var th := float(walls[0].thick) * 0.5
	height_m = maxf(1.8, wall_h - float(w.get("parapet", {}).get(String(layout.kind), 1.0)))
	run = height_m * float(w.get("run_per_m", 1.5))
	for line in _lines(layout, breach_id):
		_add_chain(line, th)
	for c in chains.size():
		_add_stairs(c, float(w.get("stair_every", 45.0)))
	for c in chains.size():
		_add_barriers(c)


## Łamane osi muru, po których biegnie pomost: od prawej krawędzi bramy dookoła do lewej.
func _lines(layout: Dictionary, breach_id: int) -> Array:
	var n := ring.size()
	var gate: Dictionary = {}
	var broken: Dictionary = {}
	for w in layout.walls:
		if int(w.id) == int(layout.gate_id):
			gate = w
		if int(w.id) == breach_id:
			broken = w
	if gate.is_empty():
		return []
	var d: Vector2 = (gate.b - gate.a).normalized()
	var line: Array = [gate.b + d * 1.4]
	for p in ring:
		line.append(p)
	line.append(gate.a - d * 1.4)
	if broken.is_empty():
		return [line]
	for i in n - 1:
		if ring[i].distance_to(broken.a) < 0.1 and ring[i + 1].distance_to(broken.b) < 0.1:
			return [line.slice(0, i + 2), line.slice(i + 2)].filter(func(l): return l.size() >= 2)
	return [line]


func _inward(a: Vector2, b: Vector2) -> Vector2:
	var n := (b - a).orthogonal().normalized()
	return n if n.dot(center - (a + b) * 0.5) > 0.0 else -n


func _offset(line: Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var n0 := _inward(line[maxi(i - 1, 0)], line[maxi(i - 1, 0) + 1])
		var j := mini(i, line.size() - 2)
		var n1 := _inward(line[j], line[j + 1])
		out.append(line[i] + (n0 + n1) / maxf(1.0 + n0.dot(n1), 0.3) * d)
	return out


func _add_chain(line: Array, th: float) -> void:
	var mid := _offset(line, th + width * 0.5)
	var lens := PackedFloat32Array([0.0])
	for i in mid.size() - 1:
		lens.append(lens[i] + mid[i].distance_to(mid[i + 1]))
	chains.append({ "pts": mid, "inner": _offset(line, th + width), "outer": _offset(line, 0.0),
		"len": lens, "total": lens[lens.size() - 1] })


func _add_stairs(c: int, every: float) -> void:
	var pts: PackedVector2Array = chains[c].pts
	var need := run + landing
	var count := maxi(1, int(round(float(chains[c].total) / every)))
	var used := {}
	for k in count:
		var want := (k + 0.5) / count * float(chains[c].total)
		var best := -1
		var bd := INF
		for i in pts.size() - 1:
			if used.has(i):
				continue
			var mid := (float(chains[c].len[i]) + float(chains[c].len[i + 1])) * 0.5
			# krótki odcinek też się nada, ale długi ma pierwszeństwo
			var short := maxf(0.0, need + 1.0 - pts[i].distance_to(pts[i + 1]))
			var score := absf(mid - want) + short * 20.0
			if score < bd:
				bd = score
				best = i
		if best < 0:
			continue
		used[best] = true
		var p0 := pts[best]
		var p1 := pts[best + 1]
		var dir := (p1 - p0).normalized()
		var inw := _inward(p0, p1)
		var start := (p0.distance_to(p1) - need) * 0.5
		stairs.append({ "chain": c, "a": p0 + dir * start + inw * width * 0.5, "dir": dir, "inw": inw,
			"s_top": float(chains[c].len[best]) + start + run + landing * 0.5 })


func _bar(a: Vector2, b: Vector2, kind := "ledge") -> void:
	if a.distance_to(b) < 0.15:
		return
	barriers.append({ "a": a, "b": b, "kind": kind, "height": 0.0, "thick": 0.2, "gate": false, "hp": 0.0,
		"id": 5000 + barriers.size(), "side": -1, "nodraw": true, "nav": false })


func _add_barriers(c: int) -> void:
	var inner: PackedVector2Array = chains[c].inner
	var outer: PackedVector2Array = chains[c].outer
	for i in inner.size() - 1:
		# wewnętrzna krawędź z otworami przy podestach schodów
		var a := inner[i]
		var b := inner[i + 1]
		var gaps: Array = []
		for st in stairs:
			if int(st.chain) != c:
				continue
			var d: Vector2 = (b - a).normalized()
			var p0: Vector2 = st.a + st.dir * run
			if d.dot(st.dir) > 0.99 and absf((p0 - a).cross(d)) < 0.2:
				var t0 := clampf((p0 - a).dot(d), 0.0, a.distance_to(b))
				var t1 := clampf(t0 + landing, 0.0, a.distance_to(b))
				gaps.append([t0, t1])
		if gaps.is_empty():
			_bar(a, b)
		else:
			var d := (b - a).normalized()
			_bar(a, a + d * float(gaps[0][0]))
			_bar(a + d * float(gaps[0][1]), b)
	_bar(outer[0], inner[0])
	_bar(outer[outer.size() - 1], inner[inner.size() - 1])
	for st in stairs:
		if int(st.chain) != c:
			continue
		var a: Vector2 = st.a
		var top: Vector2 = a + st.dir * (run + landing)
		var side: Vector2 = st.inw * stair_w
		_bar(a + side, top + side)
		_bar(top, top + side)
		_bar(a, a + side, "stairfoot")


# ---------------------------------------------------------------- zapytania

## Punkt na schodach: along od stopy w górę (ujemne = przed schodami), środek biegu.
func stair_point(i: int, along: float) -> Vector2:
	var st: Dictionary = stairs[i]
	return st.a + st.dir * along + st.inw * stair_w * 0.5


## Punkt na środku pomostu w odległości s wzdłuż łańcucha; off > 0 w stronę miasta.
func walk_point(c: int, s: float, off := 0.0) -> Vector2:
	var pts: PackedVector2Array = chains[c].pts
	var lens: PackedFloat32Array = chains[c].len
	s = clampf(s, 0.0, float(chains[c].total))
	var i := 0
	while i < pts.size() - 2 and lens[i + 1] < s:
		i += 1
	var d := (pts[i + 1] - pts[i]).normalized()
	return pts[i] + d * (s - lens[i]) + _inward(pts[i], pts[i + 1]) * off


## Gdzie jest punkt: { type: GROUND } | { type: WALK, chain, s } | { type: STAIR, stair, along }.
func area(p: Vector2) -> Dictionary:
	for i in stairs.size():
		var st: Dictionary = stairs[i]
		var r: Vector2 = p - st.a
		var along := r.dot(st.dir)
		var lat := r.dot(st.inw)
		if along >= 0.0 and along <= run + landing and lat > 0.05 and lat <= stair_w:
			return { "type": STAIR, "stair": i, "along": along }
	for c in chains.size():
		var pts: PackedVector2Array = chains[c].pts
		var best := width * 0.5 + 0.06
		var bs := -1.0
		for i in pts.size() - 1:
			var ab := pts[i + 1] - pts[i]
			var ln := ab.length()
			var t := (p - pts[i]).dot(ab) / maxf(ln * ln, 0.0001)
			if (i == 0 and t < -0.02) or (i == pts.size() - 2 and t > 1.02):
				continue
			t = clampf(t, 0.0, 1.0)
			var d := p.distance_to(pts[i] + ab * t)
			if d <= best:
				best = d
				bs = float(chains[c].len[i]) + t * ln
		if bs >= 0.0:
			return { "type": WALK, "chain": c, "s": bs }
	return { "type": GROUND }


## Wysokość pomostu/schodów ponad ziemią (0 poza nimi).
func height(p: Vector2) -> float:
	if ring.size() >= 3 and not Geometry2D.is_point_in_polygon(p, ring):
		return 0.0
	var a := area(p)
	match int(a.type):
		WALK:
			return height_m
		STAIR:
			return height_m * clampf(float(a.along) / run, 0.0, 1.0)
	return 0.0


## Czy z p da się sięgnąć bronią białą do q (podobna wysokość).
func same_level(p: Vector2, q: Vector2) -> bool:
	return absf(height(p) - height(q)) < 1.5


## Najlepsze schody łańcucha c dla drogi z p (ziemia) na pozycję s (albo odwrotnie).
func _pick_stair(c: int, s: float, p: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in stairs.size():
		if int(stairs[i].chain) != c:
			continue
		var d := absf(float(stairs[i].s_top) - s) + stair_point(i, -1.0).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _along_walk(c: int, s: float, to_s: float) -> Vector2:
	return walk_point(c, s + clampf(to_s - s, -3.5, 3.5))


## Następny punkt drogi, gdy start albo cel leży na pomoście/schodach:
## { pos, direct } (direct = iść prosto; inaczej jeszcze omijać mury). {} = nie dotyczy.
func route(from: Vector2, goal: Vector2, mounted := false) -> Dictionary:
	var a := area(from)
	var b := area(goal)
	var at := int(a.type)
	var bt := int(b.type)
	if at == GROUND and bt == GROUND:
		return _around(from, goal)
	if mounted:
		return {}
	var bc := int(b.get("chain", -1))
	var bs := float(b.get("s", 0.0))
	if bt == STAIR:
		bc = int(stairs[int(b.stair)].chain)
		bs = float(stairs[int(b.stair)].s_top)
	if at == STAIR:
		var i := int(a.stair)
		var along := float(a.along)
		if bt == STAIR and int(b.stair) == i:
			return { "pos": goal, "direct": true }
		var mid := run + landing * 0.5
		if bt == WALK and bc == int(stairs[i].chain):
			if along < mid - 0.6:
				return { "pos": stair_point(i, mid), "direct": true }
			return { "pos": walk_point(bc, float(stairs[i].s_top)), "direct": true }
		return { "pos": stair_point(i, -1.2), "direct": true }
	if at == WALK:
		var c := int(a.chain)
		var s := float(a.s)
		if bt == WALK and bc == c:
			return { "pos": goal if absf(bs - s) < 3.5 else _along_walk(c, s, bs), "direct": true }
		var i := int(b.stair) if bt == STAIR and bc == c else _pick_stair(c, s, goal)
		if i < 0:
			return {}
		var top := float(stairs[i].s_top)
		if absf(s - top) > landing * 0.35:
			return { "pos": _along_walk(c, s, top), "direct": true }
		return { "pos": stair_point(i, run + landing * 0.3), "direct": true }
	# z ziemi na górę: najpierw do stopy schodów (spoza murów prowadzą drabiny i brama)
	if not Geometry2D.is_point_in_polygon(from, ring):
		return {}
	var i := int(b.stair) if bt == STAIR else _pick_stair(bc, bs, from)
	if i < 0:
		return {}
	var foot := stair_point(i, -1.2)
	var rel: Vector2 = from - stairs[i].a
	if from.distance_to(foot) < 1.3 or (rel.dot(stairs[i].dir) > -1.5 and rel.dot(stairs[i].dir) <= 0.3 and rel.dot(stairs[i].inw) > 0.0 and rel.dot(stairs[i].inw) < stair_w):
		return { "pos": stair_point(i, 1.5), "direct": true }
	return { "pos": foot, "direct": false }


## Ziemią do ziemi, ale w poprzek schodów: obejście przez narożnik u stopy albo u szczytu.
func _around(from: Vector2, goal: Vector2) -> Dictionary:
	for st in stairs:
		var a: Vector2 = st.a
		var top: Vector2 = a + st.dir * (run + landing)
		var side: Vector2 = st.inw * stair_w
		if not _crosses(from, goal, a, top, side):
			continue
		var best := Vector2.ZERO
		var bd := INF
		for c in [a - st.dir * 1.2 + st.inw * (stair_w + 1.0), top + st.dir * 1.2 + st.inw * (stair_w + 1.0)]:
			if from.distance_to(c) < 0.7:
				continue
			var d: float = from.distance_to(c) + c.distance_to(goal)
			if _crosses(c, goal, a, top, side):
				d += 100.0
			if _crosses(from, c, a, top, side):
				d += 1000.0
			if d < bd:
				bd = d
				best = c
		if bd < INF:
			return { "pos": best, "direct": false }
	return {}


static func _crosses(p: Vector2, q: Vector2, a: Vector2, top: Vector2, side: Vector2) -> bool:
	for e in [[a + side, top + side], [a, a + side], [top, top + side]]:
		if BattleTerrain.seg_t(p, q, e[0], e[1]) >= 0.0:
			return true
	return false


## Miejsce w szyku oddziału stojącego na pomoście: dwa rzędy wzdłuż muru.
func slot(anchor: Vector2, i: int, n: int, step: float) -> Vector2:
	var a := area(anchor)
	if int(a.type) != WALK:
		return anchor
	var c := int(a.chain)
	var lanes := 2 if n <= int(float(chains[c].total) / step) * 2 else 3
	var cols := ceili(n / float(lanes))
	var span := (cols - 1) * step
	var s0 := clampf(float(a.s) - span * 0.5, 0.6, maxf(0.6, float(chains[c].total) - span - 0.6))
	var off := ((i % lanes) / float(lanes - 1) - 0.5) * (width - 1.2)
	return walk_point(c, s0 + (i / lanes) * step, off)
