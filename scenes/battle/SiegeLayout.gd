class_name SiegeLayout
extends Node3D
## Plan i wystrój bitwy pod murami. build() (statyczne, czyste) liczy pierścień murów
## (palisada dla miasteczek, kamień dla miast i twierdz) z bramą od strony napastnika,
## punkty drabin, plac z chorągwią i domy w środku. Węzeł rysuje domy, wieże, drabiny,
## taran, kosze szańcowe i maszt z chorągwią; mury rysuje ogólny renderer pola
## (BattleField.add_walls), a gdy go brak, ten węzeł sam stawia proste mury.

var _gate_mesh: MeshInstance3D
var _flag: MeshInstance3D
var _flag_base_y := 0.0
var _hud: CanvasLayer
var _label: Label
var _bar_gate: ProgressBar
var _bar_flag: ProgressBar
var _layout: Dictionary = {}


## Plan oblężenia: { walls, gate_id, ladders, ladder_out, flag, defender_zone, attacker_zone,
## ring, center, gate_pos, gate_out, houses, kind, radii }. siege = ctx.siege, cfg = DataDB.sieges.
static func build(siege: Dictionary, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var bc: Dictionary = cfg.get("battle", {})
	var loc_type := String(siege.get("type", "town"))
	var kind := String(siege.get("walls", "palisade"))
	var radii: Array = bc.get("ring", {}).get(loc_type, [30, 18])
	var rx := float(radii[0])
	var ry := float(radii[1])
	var cy := float(bc.get("center_y_by_type", {}).get(loc_type, bc.get("center_y", 40)))
	# obrońca to strona z ujemnym y (wróg) albo dodatnim (gracz broni miasta)
	var player_defends := String(siege.get("attacker", "player")) != "player"
	var center := Vector2(0, cy if player_defends else -cy)
	var toward := Vector2(0, -1 if player_defends else 1)      # od miasta w stronę napastnika
	var n := int(bc.get("segments", 14))
	var ta := atan2(toward.y, toward.x)
	var pts := PackedVector2Array()
	for i in n:
		var t := ta + PI / n + TAU * i / n
		pts.append(center + Vector2(rx * cos(t), ry * sin(t)))
	var height := float(bc.get("wall_height", {}).get(kind, 3.5))
	var thick := float(bc.get("wall_thick", {}).get(kind, 0.8))
	var fort: Dictionary = cfg.get("fortresses", {}).get(String(siege.get("loc_id", "")), {})
	thick *= float(fort.get("thick_mult", 1.0))
	height *= float(fort.get("height_mult", 1.0))
	var walls: Array = []
	var gate_id := -1
	var mk := func(a: Vector2, b: Vector2, is_gate: bool, hp: float) -> Dictionary:
		var w := { "a": a, "b": b, "kind": kind, "height": height, "thick": thick, "gate": is_gate, "hp": hp, "id": walls.size(),
			"side": 0 if player_defends else 1 }
		walls.append(w)
		return w
	var gw := float(bc.get("gate_width", 6.0))
	var gate_pos := Vector2.ZERO
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		if i == n - 1:
			# odcinek zwrócony do napastnika: mur, brama, mur
			var mid := (a + b) * 0.5
			var d := (b - a).normalized()
			gate_pos = mid
			mk.call(a, mid - d * gw * 0.5, false, 0.0)
			gate_id = int(mk.call(mid - d * gw * 0.5, mid + d * gw * 0.5, true, float(bc.get("gate_hp", {}).get(kind, 1000)) * float(fort.get("gate_hp_mult", 1.0))).id)
			mk.call(mid + d * gw * 0.5, b, false, 0.0)
		else:
			mk.call(a, b, false, 0.0)
	# twierdze górskie: barbakan (skrzydła muru przed bramą) i wewnętrzny pierścień z otwartą furtą
	var extra_towers: Array = []
	var inner_poly := PackedVector2Array()
	var outworks: Dictionary = fort.get("outworks", {})
	if not outworks.is_empty():
		var gd0 := (pts[0] - pts[n - 1]).normalized()
		var wl := float(outworks.get("wing_len", 14.0))
		var wa := deg_to_rad(float(outworks.get("wing_angle", 35.0)))
		for s in [-1.0, 1.0]:
			var start: Vector2 = gate_pos + gd0 * s * (gw * 0.5 + 1.6)
			var dir := toward.rotated(wa * s)
			var tip: Vector2 = start + dir * wl
			walls.append({ "a": start, "b": tip, "kind": kind, "height": height, "thick": thick, "gate": false, "hp": 0.0, "id": walls.size(),
				"side": 0 if player_defends else 1 })
			if bool(outworks.get("towers_on_wings", true)):
				extra_towers.append(tip)
	var inner: Dictionary = fort.get("inner_ring", {})
	if not inner.is_empty():
		var sc := float(inner.get("scale", 0.5))
		for i in n:
			inner_poly.append(center + (pts[i] - center) * sc)
		var ih := height * float(inner.get("height_mult", 1.3))
		var it := thick * float(inner.get("thick_mult", 1.2))
		var gap_in := float(inner.get("gap", 7.0))
		for i in n:
			var a: Vector2 = inner_poly[i]
			var b: Vector2 = inner_poly[(i + 1) % n]
			var segs: Array = [[a, b]]
			if i == n - 1:
				var mid := (a + b) * 0.5
				var d := (b - a).normalized()
				segs = [[a, mid - d * gap_in * 0.5], [mid + d * gap_in * 0.5, b]]
			for sg in segs:
				walls.append({ "a": sg[0], "b": sg[1], "kind": kind, "height": ih, "thick": it, "gate": false, "hp": 0.0, "id": walls.size(),
					"side": 0 if player_defends else 1 })
			extra_towers.append(a)
	# drabiny na odcinkach od strony napastnika, z dala od bramy
	var ladders: Array = []
	var ladder_out: Array = []
	var order := [1, n - 3, 2, n - 4]
	for j in mini(int(bc.get("ladders", {}).get(loc_type, 2)), order.size()):
		var i: int = order[j]
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var mid := (a + b) * 0.5
		var nrm := Vector2(-(b - a).y, (b - a).x).normalized()
		if nrm.dot(mid - center) < 0.0:
			nrm = -nrm
		ladders.append(mid)
		ladder_out.append(nrm)
	# domy: losowo w środku, z dala od murów, placu i ulicy brama -> plac
	var houses: Array = []
	var hr := float(bc.get("house_r", 1.8))
	var flag_r := float(bc.get("flag_radius", 7.0))
	var want := int(bc.get("houses", {}).get(loc_type, 6))
	for attempt in want * 40:
		if houses.size() >= want:
			break
		var p := center + Vector2(rng.randf_range(-rx, rx) * 0.8, rng.randf_range(-ry, ry) * 0.8)
		if not Geometry2D.is_point_in_polygon(p, pts):
			continue
		var deep := thick * 0.5 + float(bc.get("walk", {}).get("width", 3.0)) + float(bc.get("walk", {}).get("stair_width", 2.4)) + hr
		var near_wall := false
		for i in n:
			if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % n]).distance_to(p) < deep:
				near_wall = true
		if near_wall:
			continue
		var e := Vector2((p.x - center.x) / (rx - 5.0), (p.y - center.y) / (ry - 5.0))
		if e.length() > 1.0 or p.distance_to(center) < flag_r + hr + 1.5:
			continue
		if not inner_poly.is_empty() and p.distance_to(center) < rx * float(inner.get("scale", 0.5)) + hr + 2.0:
			continue
		var on_street := Geometry2D.get_closest_point_to_segment(p, gate_pos, center).distance_to(p) < 4.5 + hr
		if on_street:
			continue
		var ok := true
		for h in houses:
			if p.distance_to(h.pos) < hr * 2.0 + 2.2:
				ok = false
		for lp in ladders:
			if p.distance_to(lp) < 9.0:
				ok = false
		if ok:
			houses.append({ "pos": p, "r": hr, "kind": "hut", "rot": snappedf(atan2(center.x - p.x, center.y - p.y), PI * 0.5) + rng.randf_range(-0.15, 0.15),
				"style": "barn" if rng.randf() < 0.25 else "hut", "siege": true })
	# baszty: narożniki pierścienia, a w twierdzach także środki odcinków i dwie przy bramie
	var towers: Array = []
	for pt in pts:
		towers.append(pt)
	if int(fort.get("extra_towers", 0)) > 0:
		for i in n:
			if i != n - 1 and i % maxi(1, 3 - int(fort.get("extra_towers", 0))) == 0:
				towers.append((pts[i] + pts[(i + 1) % n]) * 0.5)
	if bool(fort.get("bastion", false)):
		var gd := (pts[0] - pts[n - 1]).normalized()
		towers.append(gate_pos - gd * (gw * 0.5 + 1.6))
		towers.append(gate_pos + gd * (gw * 0.5 + 1.6))
	towers.append_array(extra_towers)
	var gap := float(bc.get("attacker_gap", 26))
	var a_center := center + toward * (ry + gap)
	return {
		"walls": walls, "gate_id": gate_id, "ladders": ladders, "ladder_out": ladder_out, "flag": center,
		"defender_zone": Rect2(center.x - rx, center.y - ry, rx * 2.0, ry * 2.0),
		"attacker_zone": Rect2(a_center.x - rx, a_center.y - 10.0, rx * 2.0, 20.0),
		"ring": pts, "center": center, "gate_pos": gate_pos, "gate_out": toward, "houses": houses,
		"kind": kind, "radii": Vector2(rx, ry), "type": loc_type, "towers": towers, "fortress": fort,
		"inner_ring": inner_poly,
	}


## Wystrój: domy, wieże, drabiny, taran, kosze; mury tylko wtedy, gdy pole nie ma własnego renderera.
func decorate(field: BattleField, layout: Dictionary, render_walls: bool) -> void:
	_layout = layout
	var b := MeshBuilder.new()
	var kind := String(layout.kind)
	var stone := kind == "stone"
	var hgt := func(p: Vector2) -> float: return field.height_at(p) if field != null else 0.0
	if render_walls:
		for w in layout.walls:
			if bool(w.gate):
				continue
			_wall(b, w, hgt, stone)
	# wieże w narożnikach pierścienia (kamień) albo czatownie (palisada)
	var ring: Array = layout.get("towers", layout.ring)
	for i in ring.size():
		var p: Vector2 = ring[i]
		p += (p - (layout.center as Vector2)).normalized() * 1.3
		var y: float = hgt.call(p)
		if stone:
			b.cylinder(2.0, float(layout.walls[0].height) + 2.4, Color("8d8676"), Vector3(p.x, y + (float(layout.walls[0].height) + 2.4) * 0.5 - 0.6, p.y), -1.0, 10)
			b.cone(2.3, 2.2, Color("7a3a2a"), Vector3(p.x, y + float(layout.walls[0].height) + 2.9, p.y), 10)
		elif i % 2 == 0:
			for k in 4:
				var o := Vector2(1.1 if k % 2 == 0 else -1.1, 1.1 if k < 2 else -1.1)
				b.box(Vector3(0.22, 5.2, 0.22), Color("5d4127"), Vector3(p.x + o.x, y + 2.4, p.y + o.y))
			b.box(Vector3(2.8, 0.2, 2.8), Color("6b4a2b"), Vector3(p.x, y + 4.2, p.y))
			b.prism(Vector3(3.0, 1.2, 3.0), Color("7a5a2e"), Vector3(p.x, y + 5.4, p.y))
	# brama: skrzydła na osobnym węźle (znika po wyważeniu) i bramny budynek nad nią
	var gw: Dictionary = {}
	for w in layout.walls:
		if bool(w.gate):
			gw = w
	if not gw.is_empty():
		var gb := MeshBuilder.new()
		var a: Vector2 = gw.a
		var e: Vector2 = gw.b
		var mid := (a + e) * 0.5
		var rot := atan2((e - a).x, (e - a).y)
		var y: float = hgt.call(mid)
		var gh := float(gw.height) * 0.85
		gb.box(Vector3(0.5, gh, (e - a).length()), Color("4e3520"), Vector3(mid.x, y + gh * 0.5, mid.y), rot)
		for k in 3:
			gb.box(Vector3(0.6, 0.25, (e - a).length() * 0.98), Color("2c2c2c"), Vector3(mid.x, y + 0.8 + k * gh * 0.35, mid.y), rot)
		if render_walls:      # z rendererem pola brama (też wyważona) jest po jego stronie
			_gate_mesh = gb.instance()
			add_child(_gate_mesh)
		for s in [a, e]:
			var sy: float = hgt.call(s)
			var th := float(gw.height) + (2.5 if stone else 1.8)
			b.box(Vector3(2.4, th, 2.4), Color("8d8676") if stone else Color("5d4127"), Vector3(s.x, sy + th * 0.5 - 0.5, s.y))
		var lintel_h := float(gw.height) + (1.6 if stone else 0.8)
		b.box(Vector3(2.0, 1.0, (e - a).length() + 2.4), Color("7f786a") if stone else Color("6b4a2b"), Vector3(mid.x, y + lintel_h, mid.y), rot)
	# domy miasta
	for h in layout.houses:
		_house(b, h, hgt)
	# plac: bruk i studnia
	var fc: Vector2 = layout.flag
	var fy: float = hgt.call(fc)
	b.cylinder(float(DataDB.sieges.get("battle", {}).get("flag_radius", 7.0)), 0.08, Color("9a8f78"), Vector3(fc.x, fy + 0.02, fc.y), -1.0, 20)
	b.cylinder(0.12, 7.0, Color("5a4630"), Vector3(fc.x, fy + 3.5, fc.y), -1.0, 6)
	# drabiny przystawione do muru od zewnątrz
	var lads: Array = layout.ladders
	var lout: Array = layout.ladder_out
	for i in lads.size():
		_ladder(b, lads[i], lout[i], float(layout.walls[0].height), hgt)
	# taran przed bramą i kosze szańcowe napastnika
	var gp: Vector2 = layout.gate_pos
	var go: Vector2 = layout.gate_out
	var rp := gp + go * 7.0
	var ryaw := atan2(go.x, go.y)
	var rb: float = hgt.call(rp)
	var side := Vector2(go.y, -go.x)
	for k in 4:
		var q := rp + side * (1.0 if k % 2 == 0 else -1.0) + go * (1.6 if k < 2 else -1.6)
		b.cylinder(0.45, 0.25, Color("3e2c1a"), Vector3(q.x, rb + 0.45, q.y), -1.0, 8)
	b.box(Vector3(1.8, 0.3, 4.2), Color("5d4127"), Vector3(rp.x, rb + 0.8, rp.y), ryaw)
	b.prism(Vector3(2.3, 1.5, 4.4), Color("6b5a3a"), Vector3(rp.x, rb + 1.75, rp.y), ryaw)
	b.add(_cyl(0.3, 5.2), Color("4a3420"), Transform3D(Basis(Vector3.UP, ryaw) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(rp.x, rb + 1.2, rp.y) - Vector3(go.x, 0, go.y) * 0.6))
	var gy: float = gp.y + go.y * (float(DataDB.sieges.get("battle", {}).get("attacker_gap", 26)) * 0.55)
	for k in 9:
		var gx := (k - 4) * 6.0 + (2.0 if k % 2 == 0 else -1.0)
		if absf(gx) < 4.0:
			continue
		var q := Vector2(gx, gy)
		var qy: float = hgt.call(q)
		b.cylinder(0.75, 1.5, Color("7d6a44"), Vector3(q.x, qy + 0.75, q.y), -1.0, 8)
		b.cylinder(0.78, 0.12, Color("5a4a30"), Vector3(q.x, qy + 1.2, q.y), -1.0, 8)
	add_child(b.instance())
	# chorągiew na placu (osobno: zmienia kolor i wysokość wraz z przejmowaniem placu)
	var fm := BoxMesh.new()
	fm.size = Vector3(0.05, 1.2, 1.9)
	_flag = MeshInstance3D.new()
	_flag.mesh = fm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c9b25a")
	_flag.material_override = mat
	_flag_base_y = fy
	_flag.position = Vector3(fc.x, fy + 6.2, fc.y + 0.95)
	add_child(_flag)


static func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	return m


## Pomost wzdłuż muru, barierka i schody (logic/SiegeWalk.gd).
func add_walk(field: BattleField, walk: SiegeWalk, stone: bool) -> void:
	var b := MeshBuilder.new()
	var wood := Color("6b4a2b")
	var deck := Color("8d8676") if stone else wood
	var step_col := Color("978f7c") if stone else Color("7a5a36")
	var hm := walk.height_m
	var g := func(p: Vector2) -> float: return field.ground_at(p)
	for c in walk.chains:
		var pts: PackedVector2Array = c.pts
		for i in pts.size() - 1:
			var d := pts[i + 1] - pts[i]
			var ln := d.length()
			var rot := atan2(d.x, d.y)
			var parts := maxi(1, int(ln / 3.0))
			for k in parts:
				var m := pts[i] + d * ((k + 0.5) / parts)
				b.box(Vector3(walk.width, 0.22, ln / parts + 0.15), deck.darkened(0.06 * (k % 2)), Vector3(m.x, g.call(m) + hm - 0.11, m.y), rot)
			# słupy pod pomostem i poręcz od strony miasta
			var ia: Vector2 = c.inner[i]
			var ib: Vector2 = c.inner[i + 1]
			var posts := maxi(1, int(ia.distance_to(ib) / 2.6))
			for k in posts + 1:
				var q := ia.lerp(ib, k / float(posts))
				var y: float = g.call(q)
				b.box(Vector3(0.22, hm, 0.22), wood.darkened(0.15), Vector3(q.x, y + hm * 0.5 - 0.15, q.y), rot)
	for bar in walk.barriers:
		if String(bar.kind) != "ledge":
			continue
		var d: Vector2 = bar.b - bar.a
		var m: Vector2 = (bar.a + bar.b) * 0.5
		if walk.height(m + (walk.center - m).normalized() * -0.4) < hm - 0.1:
			continue
		b.box(Vector3(0.1, 0.1, d.length()), wood, Vector3(m.x, g.call(m) + hm + 0.75, m.y), atan2(d.x, d.y))
	for i in walk.stairs.size():
		var st: Dictionary = walk.stairs[i]
		var rot := atan2(st.dir.x, st.dir.y)
		var total := walk.run + walk.landing
		var count := int(ceil(walk.run / 0.45))
		for k in count:
			var along := (k + 0.5) / count * walk.run
			var q := walk.stair_point(i, along)
			var h := hm * along / walk.run
			b.box(Vector3(walk.stair_w, h + 0.1, walk.run / count), step_col.darkened(0.08 * (k % 2)), Vector3(q.x, g.call(q) + (h + 0.1) * 0.5 - 0.1, q.y), rot)
		var t := walk.stair_point(i, walk.run + walk.landing * 0.5)
		b.box(Vector3(walk.stair_w, hm, total - walk.run), deck, Vector3(t.x, g.call(t) + hm * 0.5, t.y), rot)
	add_child(b.instance())


func _wall(b: MeshBuilder, w: Dictionary, hgt: Callable, stone: bool) -> void:
	var a: Vector2 = w.a
	var e: Vector2 = w.b
	var d := e - a
	var ln := d.length()
	if ln < 0.1:
		return
	var rot := atan2(d.x, d.y)
	var h := float(w.height)
	var th := float(w.thick)
	if stone:
		var steps := maxi(1, int(ln / 4.0))
		for i in steps:
			var p0 := a + d * (float(i) / steps)
			var p1 := a + d * (float(i + 1) / steps)
			var m := (p0 + p1) * 0.5
			var y: float = minf(hgt.call(p0), hgt.call(p1))
			b.box(Vector3(th, h + 1.0, ln / steps + 0.05), Color("a19a88") if i % 2 == 0 else Color("978f7c"), Vector3(m.x, y + (h + 1.0) * 0.5 - 1.0, m.y), rot)
			# blanki
			var cren := int(ln / steps / 1.4)
			for k in cren:
				var q := p0 + (p1 - p0) * ((k + 0.5) / cren)
				b.box(Vector3(th * 0.4, 0.7, 0.7), Color("8d8676"), Vector3(q.x, y + h + 0.35, q.y) + Vector3(sin(rot + PI * 0.5), 0, cos(rot + PI * 0.5)) * th * 0.3, rot)
	else:
		var n := maxi(2, int(ln / 0.55))
		for i in n:
			var q := a + d * ((i + 0.5) / n)
			var y: float = hgt.call(q)
			var sh := h + (0.25 if i % 3 == 0 else 0.0)
			b.cylinder(0.27, sh, Color("6b4a2b") if i % 2 == 0 else Color("5f4226"), Vector3(q.x, y + sh * 0.5 - 0.4, q.y), -1.0, 5)
			b.cone(0.27, 0.6, Color("7a5a36"), Vector3(q.x, y + sh - 0.1, q.y), 5)
		var m := (a + e) * 0.5
		var my: float = hgt.call(m)
		b.box(Vector3(0.12, 0.25, ln), Color("4e3520"), Vector3(m.x, my + h * 0.55, m.y), rot)
		# pomost dla obrońców od środka
		b.box(Vector3(1.0, 0.12, ln), Color("6b4a2b"), Vector3(m.x, my + h * 0.55, m.y), rot)


func _house(b: MeshBuilder, h: Dictionary, hgt: Callable) -> void:
	var p2: Vector2 = h.pos
	var p := Vector3(p2.x, hgt.call(p2), p2.y)
	var rot := float(h.get("rot", 0.0))
	var f := Vector3(sin(rot), 0, cos(rot))
	if String(h.get("style", "hut")) == "barn":
		b.box(Vector3(3.4, 2.6, 3.0), Color("8a6a46"), p + Vector3(0, 1.3, 0), rot)
		b.prism(Vector3(3.8, 1.8, 3.4), Color("6e4a2e"), p + Vector3(0, 3.5, 0), rot)
	else:
		b.box(Vector3(3.2, 2.8, 2.6), Color("e0d4b8"), p + Vector3(0, 1.4, 0), rot)
		b.box(Vector3(3.3, 0.25, 2.7), Color("6b4a2b"), p + Vector3(0, 2.8, 0), rot)
		b.prism(Vector3(3.6, 1.8, 3.0), Color("9a4a32"), p + Vector3(0, 3.8, 0), rot)
		b.box(Vector3(0.4, 1.0, 0.4), Color("8a7a6a"), p + Vector3(0.8, 4.6, 0).rotated(Vector3.UP, rot), rot)
	b.box(Vector3(0.8, 1.5, 0.1), Color("4e3520"), p + Vector3(0, 0.75, 0) + f * 1.32, rot)
	b.box(Vector3(0.5, 0.5, 0.1), Color("2a3a4a"), p + Vector3(0, 1.6, 0) + f * 1.32 + Vector3(cos(rot), 0, -sin(rot)) * 0.95, rot)


func _ladder(b: MeshBuilder, pos: Vector2, out: Vector2, wall_h: float, hgt: Callable) -> void:
	var base := pos + out * 1.9
	var y: float = hgt.call(base)
	var top := Vector3(pos.x, hgt.call(pos) + wall_h + 0.4, pos.y)
	var bot := Vector3(base.x, y, base.y)
	var axis := (top - bot)
	var ln := axis.length()
	var up := axis / ln
	var side := Vector3(out.y, 0, -out.x)
	var fwd := side.cross(up).normalized()
	var basis := Basis(side, up, fwd)
	for s in [-0.35, 0.35]:
		b.add(_box(Vector3(0.1, ln, 0.1)), Color("7a5a36"), Transform3D(basis, (bot + top) * 0.5 + side * s))
	var rungs := int(ln / 0.4)
	for k in rungs:
		b.add(_box(Vector3(0.7, 0.06, 0.06)), Color("8a6a46"), Transform3D(basis, bot + up * (0.3 + k * 0.4)))


static func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


## Pasek stanu oblężenia (brama, plac) nad HUD bitwy.
func make_hud() -> CanvasLayer:
	_hud = CanvasLayer.new()
	_hud.layer = 3
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.06, 0.72)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -160
	box.offset_right = 160
	box.offset_top = 84
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color("f2e6c8"))
	v.add_child(_label)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	_bar_gate = _bar(Color("b06a3a"))
	_bar_flag = _bar(Color("d9b44a"))
	h.add_child(_bar_gate)
	h.add_child(_bar_flag)
	_hud.add_child(box)
	return _hud


func _bar(col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(140, 10)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("fill", fg)
	pb.add_theme_stylebox_override("background", bg)
	return pb


## Odświeża brama/chorągiew/pasek wg stanu reguł (co klatkę).
func update_state(rules: SiegeRules, player_attacks: bool, colors: Array) -> void:
	if _gate_mesh != null and rules.gate_broken and _gate_mesh.visible:
		_gate_mesh.visible = false
	if _flag != null:
		var share := rules.flag_share()
		var att: Color = colors[0][0] if player_attacks else colors[1][0]
		var dfn: Color = colors[1][0] if player_attacks else colors[0][0]
		(_flag.material_override as StandardMaterial3D).albedo_color = dfn.lerp(att, share)
		_flag.position.y = _flag_base_y + 6.2 - share * 2.0 if share < 1.0 else _flag_base_y + 6.2
	if _label != null:
		_label.text = rules.status_text()
		_bar_gate.value = rules.gate_share()
		_bar_flag.value = rules.flag_share()
