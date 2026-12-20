class_name BattleMaps
extends RefCounted
## Pola bitwy z prawdziwym układem taktycznym: kanion (kręty wąwóz między skałami),
## góry (strome stoki, skalne ostańce, przełęcz) i miasto (uliczki, rynek, kościół).
## Czysta logika bez węzłów 3D: generator daje odcinki murów (kontrakt BattleTerrain),
## wzgórza (obstacles), bryły skał i budynki do narysowania (scenes/battle/MapProps.gd).
## Ten sam ziarnisty generator zawsze daje ten sam układ. Dane: battle.json "battle_maps".

const KINDS := ["kanion", "gory", "miasto"]


static func is_map(kind: String) -> bool:
	return KINDS.has(kind)


## Wybór typu pola dla bitwy na mapie świata: miasto/twierdza w pobliżu → "miasto",
## strefy górskie (Karpaty, Sudety, ziemie orków) → kanion albo góry, inaczej `base`.
## roll, roll2: losowe 0..1 (szansa i wybór wariantu), żeby funkcja była deterministyczna.
static func pick_terrain(base: String, p: Vector2, locations: Array, cfg: Dictionary, roll: float, roll2: float) -> String:
	var tt: Dictionary = cfg.get("terrain_types", {})
	if tt.is_empty():
		return base
	var w: Dictionary = tt.get("weights", {})
	var town_r := float(tt.get("town_radius", 3.5))
	for loc in locations:
		if (tt.get("town_types", []) as Array).has(str(loc.get("type", ""))) and p.distance_to(Vector2(float(loc.x), float(loc.z))) < town_r:
			if roll < float(tt.get("town_chance", 0.7)):
				return _weighted(w.get("town", {}), roll2, base)
			return base
	for z in tt.get("mountain_zones", []):
		if p.distance_to(Vector2(float(z.x), float(z.z))) < float(z.r):
			if roll < float(tt.get("mountain_chance", 0.6)):
				return _weighted(w.get("mountain", {}), roll2, base)
			return base
	return base


static func _weighted(weights: Dictionary, roll: float, fallback: String) -> String:
	var sum := 0.0
	for k in weights:
		sum += float(weights[k])
	if sum <= 0.0:
		return fallback
	var acc := 0.0
	for k in weights:
		acc += float(weights[k]) / sum
		if roll < acc:
			return String(k)
	return String(weights.keys().back())


## Układ pola. Zwraca { walls, hills, rocks, buildings, decor, plazas, band, kind }.
## walls: odcinki (nodraw: rysuje je MapProps), hills: obstacles typu "hill" z wysokością,
## rocks: [{ pts, h }] bryły skał, buildings: [{ c, size, h, style }].
static func generate(kind: String, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var f: Dictionary = cfg.field
	var ctx := {
		"hw": float(f.width) * 0.5, "hd": float(f.depth) * 0.5,
		"band": float(f.deploy_gap) * 0.5 - float(cfg.get("battle_maps", {}).get("band_margin", 6.0)),
		"cfg": cfg, "mc": cfg.get("battle_maps", {}).get(kind, {}),
	}
	var out := { "kind": kind, "walls": [], "hills": [], "rocks": [], "buildings": [], "decor": [], "plazas": [], "band": ctx.band }
	match kind:
		"kanion": _canyon(ctx, rng, out)
		"gory": _mountains(ctx, rng, out)
		"miasto": _town(ctx, rng, out)
	return out


static func _wall(ctx: Dictionary, a: Vector2, b: Vector2, kind: String) -> Dictionary:
	var k: Dictionary = ctx.cfg.get("walls", {}).get("kinds", {}).get(kind, {})
	return { "a": a, "b": b, "kind": kind, "height": float(k.get("height", 4.0)), "thick": float(k.get("thick", 1.0)),
		"gate": false, "hp": 0.0, "id": -1, "nodraw": true }


# --- kanion ---

## Kręty wąwóz A przez środek, węższy wąwóz B z boku, w ścianie skał wypełniającej
## pas między armiami. Wnęki w ścianach i półki (wzgórza) dla strzelców, głazy tworzą wąskie gardła.
static func _canyon(ctx: Dictionary, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var mc: Dictionary = ctx.mc
	var band: float = ctx.band
	var hw: float = ctx.hw
	var X := hw + 25.0
	var step := 4.0
	var n := int(ceil(band * 2.0 / step)) + 1
	var ys := PackedFloat32Array()
	for i in n:
		ys.append(band - i * band * 2.0 / (n - 1))
	var wa := float(mc.get("width_main", 12.0))
	var wb := float(mc.get("width_side", 8.0))
	var cx0 := rng.randf_range(-10.0, 10.0)
	var amp := rng.randf_range(float(mc.get("amp", [9.0, 15.0])[0]), float(mc.get("amp", [9.0, 15.0])[1]))
	var freq := rng.randf_range(0.10, 0.14)
	var ph := rng.randf() * TAU
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var bx0 := side * rng.randf_range(62.0, 72.0)
	var amp_b := rng.randf_range(3.0, 5.0)
	var ph_b := rng.randf() * TAU
	var cors := []
	for spec in [[cx0, amp, freq, ph, wa], [bx0, amp_b, 0.14, ph_b, wb]]:
		var left := []
		var right := []
		for i in n:
			var cx: float = spec[0] + spec[1] * sin(ys[i] * spec[2] + spec[3])
			# przy wylotach wąwóz się prostuje, żeby wlot był czytelny
			var ends := smoothstep(0.0, 1.0, minf(absf(ys[i] - band), absf(ys[i] + band)) / 6.0)
			cx = lerpf(spec[0], cx, ends)
			var half: float = spec[4] * 0.5 * (1.0 + 0.12 * sin(ys[i] * 0.7 + spec[3]))
			left.append(Vector2(cx - half, ys[i]))
			right.append(Vector2(cx + half, ys[i]))
		cors.append({ "cx": spec[0], "w": spec[4], "left": left, "right": right })
	cors.sort_custom(func(a, b): return a.cx < b.cx)
	# wnęki: boczne odnogi w ścianie wąwozu głównego (z półką na górze)
	var mi := 0 if absf(cors[0].cx - cx0) < absf(cors[1].cx - cx0) else 1
	var main: Dictionary = cors[mi]
	var other: Dictionary = cors[1 - mi]
	var toward := 1.0 if other.cx > main.cx else -1.0
	_notch(ctx, rng, out, main, "right" if toward > 0.0 else "left", 3, 5, float(mc.get("pocket_depth", 20.0)), toward)
	_notch(ctx, rng, out, main, "left" if toward > 0.0 else "right", 7, 9, float(mc.get("pocket_depth", 20.0)) * 0.7, -toward)
	# pasy skały między wąwozami
	var strips := []
	for ci in cors.size() + 1:
		var lo_chain: Array = [] if ci == 0 else cors[ci - 1].right
		var hi_chain: Array = [] if ci == cors.size() else cors[ci].left
		var poly := PackedVector2Array()
		# dolna krawędź: od y=+band w dół po lewym łańcuchu (lo), potem w górę po prawym (hi)
		if lo_chain.is_empty():
			poly.append(Vector2(-X, band))
			poly.append(Vector2(-X, -band))
		else:
			for p in lo_chain:
				poly.append(p)
		if hi_chain.is_empty():
			poly.append(Vector2(X, -band))
			poly.append(Vector2(X, band))
		else:
			for i in range(hi_chain.size() - 1, -1, -1):
				poly.append(hi_chain[i])
		var h := rng.randf_range(float(mc.get("rock_h", [8.0, 11.0])[0]), float(mc.get("rock_h", [8.0, 11.0])[1]))
		out.rocks.append({ "pts": poly, "h": h })
		strips.append(poly)
	# mury kolizji: obrys każdego pasa poza krawędziami x=±X (te są poza polem)
	var lim := hw + 6.0
	for poly: PackedVector2Array in strips:
		var m: int = poly.size()
		for i in m:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % m]
			if absf(a.x) >= X - 0.1 and absf(b.x) >= X - 0.1 and signf(a.x) == signf(b.x):
				continue
			a.x = clampf(a.x, -lim, lim)
			b.x = clampf(b.x, -lim, lim)
			if a.distance_to(b) < 0.05:
				continue
			out.walls.append(_wall(ctx, a, b, "rock"))
	# głazy w wąwozach: wąskie gardła
	for c in cors:
		var nb := int(mc.get("boulders", 2))
		for k in nb:
			var y := rng.randf_range(-band + 6.0, band - 6.0)
			var idx := clampi(int(round((band - y) / step)), 0, n - 1)
			var l: Vector2 = c.left[idx]
			var r: Vector2 = c.right[idx]
			var rad := rng.randf_range(1.3, 1.7)
			# głaz przy jednej ścianie: po drugiej stronie zostaje przejście ≥ ~3 m (z zapasem na szyk)
			var free_half := (r.x - l.x) * 0.5 - 1.7
			var off := free_half - (rad + 1.2)
			if free_half * 2.0 - 2.0 * (rad + 1.2) * 1.0 - 0.0 < 3.0 or off < 0.0:
				continue
			var pos := (l + r) * 0.5 + Vector2(off * (1.0 if rng.randf() < 0.5 else -1.0), 0)
			_boulder(ctx, out, pos, rad, rng)


## Wnęka w łańcuchu `side` ("left"/"right") korytarza: wycina prostokątną odnogę
## o głębokości depth w stronę `dir` (+1/-1), na odcinku łańcucha [i1, i2].
static func _notch(ctx: Dictionary, rng: RandomNumberGenerator, out: Dictionary, cor: Dictionary, side: String, i1: int, i2: int, depth: float, dir: float) -> void:
	var chain: Array = cor[side]
	var p1: Vector2 = chain[i1]
	var p2: Vector2 = chain[i2]
	var a := Vector2(p1.x + dir * depth, p1.y - 1.0)
	var b := Vector2(p2.x + dir * depth * 0.9, p2.y + 1.0)
	var rebuilt := []
	for i in chain.size():
		if i == i1:
			rebuilt.append(p1)
			rebuilt.append(a)
			rebuilt.append(b)
		elif i > i1 and i < i2:
			continue
		else:
			rebuilt.append(chain[i])
	cor[side] = rebuilt
	var mid := (a + b) * 0.5
	mid.x -= dir * 4.0
	out.hills.append({ "pos": mid, "r": absf(p1.y - p2.y) * 0.5 + 3.0, "kind": "hill", "h": float(ctx.mc.get("ledge_h", 3.4)), "ledge": true })


static func _boulder(ctx: Dictionary, out: Dictionary, pos: Vector2, rad: float, rng: RandomNumberGenerator) -> void:
	var sides := 7
	var rot := rng.randf() * TAU
	var pts := []
	for i in sides:
		var a := rot + TAU * i / sides
		pts.append(pos + Vector2(cos(a), sin(a)) * rad * rng.randf_range(0.85, 1.1))
	for i in sides:
		var bw := _wall(ctx, pts[i], pts[(i + 1) % sides], "rock")
		bw["thick"] = 0.6
		out.walls.append(bw)
	out.decor.append({ "kind": "boulder", "pos": pos, "r": rad })


# --- góry ---

static func _mountains(ctx: Dictionary, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var mc: Dictionary = ctx.mc
	var hw: float = ctx.hw
	var band: float = ctx.band
	var hh: Array = mc.get("hill_h", [9.0, 12.0])
	var r0: Array = mc.get("hill_r", [24.0, 30.0])
	# dwa masywy po bokach, przełęcz pośrodku, wyższa grań z tyłu wroga albo gracza
	var flip := 1.0 if rng.randf() < 0.5 else -1.0
	for s in [-1.0, 1.0]:
		var pos := Vector2(s * rng.randf_range(hw * 0.52, hw * 0.62), rng.randf_range(-9.0, 9.0))
		out.hills.append({ "pos": pos, "r": rng.randf_range(r0[0], r0[1]), "kind": "hill", "h": rng.randf_range(hh[0], hh[1]), "mountain": true })
	var knoll := Vector2(rng.randf_range(-8.0, 8.0), flip * rng.randf_range(4.0, 12.0))
	out.hills.append({ "pos": knoll, "r": rng.randf_range(10.0, 14.0), "kind": "hill", "h": float(mc.get("knoll_h", 5.5)), "kind2": "knoll" })
	# skalne ostańce: wielokąty nie do przejścia na stokach i przy przełęczy
	var placed := []
	var want := int(mc.get("outcrops", 10))
	for attempt in 300:
		if placed.size() >= want:
			break
		var p := Vector2(rng.randf_range(-hw + 8.0, hw - 8.0), rng.randf_range(-band + 3.0, band - 3.0))
		if absf(p.x) < float(mc.get("pass_half", 13.0)):
			if absf(p.y) < band - 8.0:
				continue   # przełęcz zostaje otwarta; ostańce tylko przy wlotach
		var rad := rng.randf_range(2.6, 5.0)
		var ok := true
		for q in placed:
			if p.distance_to(q[0]) < rad + q[1] + 6.5:
				ok = false
				break
		if ok:
			placed.append([p, rad])
	for q in placed:
		_outcrop(ctx, out, q[0], q[1], rng)


## Skalny ostaniec: nieregularny wielokąt, kolizja jak mur, bryła skały do narysowania.
static func _outcrop(ctx: Dictionary, out: Dictionary, pos: Vector2, rad: float, rng: RandomNumberGenerator) -> void:
	var sides := rng.randi_range(5, 7)
	var rot := rng.randf() * TAU
	var pts := PackedVector2Array()
	for i in sides:
		var a := rot + TAU * i / sides
		pts.append(pos + Vector2(cos(a), sin(a)) * rad * rng.randf_range(0.75, 1.15))
	for i in sides:
		out.walls.append(_wall(ctx, pts[i], pts[(i + 1) % sides], "rock"))
	out.rocks.append({ "pts": pts, "h": rng.randf_range(3.5, 6.5), "outcrop": true, "on_ground": true })


# --- miasto ---

## Siatka kwartałów z ulicami, rynek pośrodku (bez zabudowy) i kościół przy rynku.
## Domy to prostokąty murów (kolizja), uliczki szerokie na ~6–7 m.
static func _town(ctx: Dictionary, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var mc: Dictionary = ctx.mc
	var band: float = ctx.band
	var half: float = float(mc.get("half_width", 76.0))
	var street_w: Array = mc.get("street_w", [6.2, 7.6])
	var row_depth := (band * 2.0 - 2.0 * float(mc.get("cross_w", 6.2)) - 1.0) / 3.0
	var cross := float(mc.get("cross_w", 6.2))
	var rows := []
	var y := -band + 0.5
	for r in 3:
		rows.append(Vector2(y, y + row_depth))
		y += row_depth + cross
	# kolumny: bloki rozdzielone ulicami
	var cols := []
	var x := -half
	while x < half - 14.0:
		var w := rng.randf_range(float(mc.get("block_w", [13.0, 19.0])[0]), float(mc.get("block_w", [13.0, 19.0])[1]))
		w = minf(w, half - x)
		cols.append(Vector2(x, x + w))
		x += w + rng.randf_range(street_w[0], street_w[1])
	# środek miasta: rynek w kolumnach, których środek jest blisko x=0
	var mid_i := 0
	var best := INF
	for i in cols.size():
		var d := absf((cols[i].x + cols[i].y) * 0.5)
		if d < best:
			best = d
			mid_i = i
	var square_cols := [mid_i]
	if cols.size() > 4:
		square_cols = [mid_i - 1, mid_i, mid_i + 1] if mid_i > 0 and mid_i < cols.size() - 1 else [mid_i]
	var sq_x0: float = cols[square_cols[0]].x
	var sq_x1: float = cols[square_cols.back()].y
	var church_done := false
	for ri in rows.size():
		var ry: Vector2 = rows[ri]
		for ci in cols.size():
			var cxr: Vector2 = cols[ci]
			if ri == 1 and square_cols.has(ci):
				continue   # rynek
			if rng.randf() < float(mc.get("empty_block", 0.07)) and not (ri == 1):
				continue   # skwer, pusta działka
			_block(ctx, out, cxr, ry, rng)
	# rynek: studnia i kościół przy północnej pierzei (po stronie y<0), kramy
	var sq_c := Vector2((sq_x0 + sq_x1) * 0.5, (rows[1].x + rows[1].y) * 0.5)
	out.plazas.append({ "pos": sq_c, "size": Vector2(sq_x1 - sq_x0, rows[1].y - rows[1].x), "col": Color("a39a80") })
	out.decor.append({ "kind": "well", "pos": sq_c })
	var cpos := Vector2(sq_c.x + (sq_x1 - sq_x0) * 0.22, sq_c.y - 0.5)
	_building(ctx, out, cpos, Vector2(8.0, 12.0), "church", 6.0, rng)
	for i in 3:
		var sp := Vector2(sq_c.x - (sq_x1 - sq_x0) * 0.3 + i * 5.5, sq_c.y + rng.randf_range(-2.0, 2.0))
		out.decor.append({ "kind": "stall", "pos": sp })


static func _block(ctx: Dictionary, out: Dictionary, cx: Vector2, ry: Vector2, rng: RandomNumberGenerator) -> void:
	var mc: Dictionary = ctx.mc
	var w := cx.y - cx.x
	var d := ry.y - ry.x
	var split := w > 15.0 and rng.randf() < 0.55
	if split:
		var alley := float(mc.get("alley", 0.0))
		var cut := rng.randf_range(0.4, 0.6) * w
		_house(ctx, out, Vector2(cx.x + cut * 0.5, (ry.x + ry.y) * 0.5), Vector2(cut, d - rng.randf_range(0.0, 1.5)), rng)
		_house(ctx, out, Vector2(cx.x + cut + (w - cut) * 0.5 + alley * 0.5, (ry.x + ry.y) * 0.5), Vector2(w - cut - alley, d - rng.randf_range(0.0, 1.5)), rng)
	else:
		_house(ctx, out, Vector2((cx.x + cx.y) * 0.5, (ry.x + ry.y) * 0.5), Vector2(w, d - rng.randf_range(0.0, 1.5)), rng)


static func _house(ctx: Dictionary, out: Dictionary, c: Vector2, size: Vector2, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(3.6, 5.4)
	_building(ctx, out, c, size, "house", h, rng)


static func _building(ctx: Dictionary, out: Dictionary, c: Vector2, size: Vector2, style: String, h: float, rng: RandomNumberGenerator) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var cs := [Vector2(c.x - hx, c.y - hy), Vector2(c.x + hx, c.y - hy), Vector2(c.x + hx, c.y + hy), Vector2(c.x - hx, c.y + hy)]
	for i in 4:
		out.walls.append(_wall(ctx, cs[i], cs[(i + 1) % 4], "house"))
	out.buildings.append({ "c": c, "size": size, "h": h, "style": style, "seed": rng.randi() })


# --- sprawdzanie układu (testy, generator) ---

## Prostokąty rozstawienia obu armii: [Rect2, Rect2].
static func deploy_rects(cfg: Dictionary) -> Array:
	var f: Dictionary = cfg.field
	var hw := float(f.width) * 0.5
	var lo := float(f.deploy_gap) * 0.5
	var dp := float(f.deploy_depth)
	return [Rect2(-hw + 2.0, lo - 2.0, hw * 2.0 - 4.0, dp + 6.0), Rect2(-hw + 2.0, -lo - dp - 4.0, hw * 2.0 - 4.0, dp + 6.0)]


## Czy któryś mur wchodzi w strefy rozstawienia (zapas `margin` m).
static func deploy_blocked(walls: Array, cfg: Dictionary, margin := 0.5) -> bool:
	for r in deploy_rects(cfg):
		var g: Rect2 = (r as Rect2).grow(margin)
		for w in walls:
			var th := float(w.get("thick", 1.0)) * 0.5
			var lo := Vector2(minf(w.a.x, w.b.x), minf(w.a.y, w.b.y)) - Vector2(th, th)
			var hi := Vector2(maxf(w.a.x, w.b.x), maxf(w.a.y, w.b.y)) + Vector2(th, th)
			if g.intersects(Rect2(lo, hi - lo)):
				return true
	return false
