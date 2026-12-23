class_name MapProps
extends RefCounted
## Rysuje układ z BattleMaps (kanion, góry, miasto) jako jedną siatkę z kolorami
## wierzchołków: bryły skał ze ścianami urwisk, ostańce, domy z dachami, kościół, studnia, kramy.
## Jeden obiekt = jedno wywołanie rysowania (oszczędność baterii).

static var _mat: StandardMaterial3D


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.95
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


## layout: wynik BattleMaps.generate; field: BattleField (height_at).
static func build(layout: Dictionary, field: Node3D, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var tris := _Tris.new()
	var mb := MeshBuilder.new()
	for r in layout.get("rocks", []):
		_rock(tris, mb, r, field, rng, float(layout.get("band", 20.0)))
	for pl in layout.get("plazas", []):
		_plaza(mb, pl, field)
	for b in layout.get("buildings", []):
		_building(mb, b, field)
	for d in layout.get("decor", []):
		_decor(mb, d, field, rng)
	if not tris.verts.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = tris.verts
		arrays[Mesh.ARRAY_NORMAL] = tris.norms
		arrays[Mesh.ARRAY_COLOR] = tris.cols
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _material())
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	if not mb.is_empty():
		root.add_child(mb.instance())
	return root


class _Tris:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a)
		n = n.normalized() if n.length() > 0.00001 else Vector3.UP
		for v in [a, b, c]:
			verts.append(v)
			norms.append(n)
			cols.append(col)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col_lo: Color, col_hi: Color) -> void:
		# a,b dolne, c,d górne
		var n := (b - a).cross(d - a)
		n = n.normalized() if n.length() > 0.00001 else Vector3.UP
		var cs := [col_lo, col_lo, col_hi, col_lo, col_hi, col_hi]
		var vs := [a, b, c, a, c, d]
		for i in 6:
			verts.append(vs[i])
			norms.append(n)
			cols.append(cs[i])


static func _hash(p: Vector2) -> float:
	return fposmod(sin(p.x * 12.9898 + p.y * 78.233) * 43758.5453, 1.0)


static func _rock(t: _Tris, mb: MeshBuilder, r: Dictionary, field: Node3D, rng: RandomNumberGenerator, band: float) -> void:
	var pts: PackedVector2Array = r.pts
	var n := pts.size()
	var h: float = r.h
	var on_ground: bool = r.get("on_ground", false)
	var base_c := Vector2.ZERO
	for p in pts:
		base_c += p
	base_c /= n
	var tops := PackedFloat32Array()
	for p in pts:
		var gh: float = field.height_at(p) if on_ground else 0.0
		tops.append(gh + h * (0.85 + 0.3 * _hash(p)) + (0.0 if on_ground else field.height_at(p)))
	var top_col := Color("9a9183")
	var lo_col := Color("5e564b")
	var hi_col := Color("8b8071")
	if on_ground:
		top_col = Color("a49b8c")
	# ściany urwisk
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		if absf(a.x) > 140.0 and absf(b.x) > 140.0:
			continue
		var ga: float = field.height_at(a) - 1.0
		var gb: float = field.height_at(b) - 1.0
		var tint := 0.9 + 0.18 * _hash(a)
		var cmid := Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)
		var nrm := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon(cmid + nrm * 0.6, pts):
			nrm = -nrm   # na zewnątrz bryły
		# ściana warstwami (uskoki): każda wyżej cofa się lub wystaje, co daje strome progi
		var levels := [0.0, 0.3, 0.62, 1.0]
		var outs := [0.0, 0.9 + 0.7 * _hash(a), 0.2 + 0.6 * _hash(b), -0.3]
		var strata := [Color("6f6252"), Color("8a7d6a"), Color("7a7a78"), Color("9a9283")]
		for k in 3:
			var t0: float = levels[k]
			var t1: float = levels[k + 1]
			var o0: Vector2 = nrm * float(outs[k])
			var o1: Vector2 = nrm * float(outs[k + 1])
			var y0a := lerpf(ga, tops[i], t0)
			var y0b := lerpf(gb, tops[(i + 1) % n], t0)
			var y1a := lerpf(ga, tops[i], t1)
			var y1b := lerpf(gb, tops[(i + 1) % n], t1)
			var sh := Color(tint, tint, tint)
			var col: Color = strata[k] * sh
			var col2: Color = strata[k + 1] * sh
			t.quad(Vector3(a.x + o0.x, y0a, a.y + o0.y), Vector3(b.x + o0.x, y0b, b.y + o0.y),
				Vector3(b.x + o1.x, y1b, b.y + o1.y), Vector3(a.x + o1.x, y1a, a.y + o1.y), col, col2)
		# złamanie ściany: głazy u podstawy
		if _hash(cmid) < 0.6 and a.distance_to(b) > 2.0:
			var gp: float = field.height_at(cmid)
			mb.sphere(1.5 + 1.5 * _hash(cmid + Vector2(1, 1)), Color("857b6c").lerp(Color("6f675a"), _hash(cmid)), Vector3(cmid.x + nrm.x * 1.6, gp + 0.4, cmid.y + nrm.y * 1.6), 6, 0.75)
	# wierzch: trójkąty z wielokąta (przy złej orientacji triangulate i tak daje indeksy)
	var idx := Geometry2D.triangulate_polygon(pts)
	for k in range(0, idx.size(), 3):
		var i0: int = idx[k]
		var i1: int = idx[k + 1]
		var i2: int = idx[k + 2]
		var c := (pts[i0] + pts[i1] + pts[i2]) / 3.0
		var col := top_col.lerp(Color("867d6f"), _hash(c) * 0.7)
		var v0 := Vector3(pts[i0].x, tops[i0], pts[i0].y)
		var v1 := Vector3(pts[i1].x, tops[i1], pts[i1].y)
		var v2 := Vector3(pts[i2].x, tops[i2], pts[i2].y)
		t.tri(v0, v2, v1, col)
	# iglice i kamienie na wierzchu
	if not on_ground:
		var area := 0.0
		for i in n:
			area += absf(pts[i].cross(pts[(i + 1) % n]))
		var cnt := clampi(int(area * 0.0008), 3, 26)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		hi.x = minf(hi.x, 110.0)
		lo.x = maxf(lo.x, -110.0)
		for k in cnt * 3:
			var q := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
			if not Geometry2D.is_point_in_polygon(q, pts):
				continue
			var gh := _top_at(q, pts, tops, h)
			mb.cone(rng.randf_range(1.2, 2.6), rng.randf_range(2.5, 5.5), Color("8f8678").lerp(Color("6b6357"), rng.randf()), Vector3(q.x, gh + 1.2, q.y), 5)
	else:
		mb.cone(1.3, 2.2, Color("8f8678"), Vector3(base_c.x, tops[0] + 0.8, base_c.y), 5)


static func _top_at(q: Vector2, pts: PackedVector2Array, tops: PackedFloat32Array, h: float) -> float:
	var s := 0.0
	for t in tops:
		s += t
	return s / tops.size() - 0.3 * h * 0.0


## Bruk, woda kanału albo pomost mostu: płaskie kafle po rzeźbie.
static func _plaza(mb: MeshBuilder, pl: Dictionary, field: Node3D) -> void:
	var c: Vector2 = pl.pos
	var sz: Vector2 = pl.size
	var nx := ceili(sz.x / 6.0)
	var ny := ceili(sz.y / 6.0)
	var tile := Vector2(sz.x / nx, sz.y / ny)
	var lift := float(pl.get("lift", 0.0))
	for ix in nx:
		for iy in ny:
			var p := c - sz * 0.5 + Vector2((ix + 0.5) * tile.x, (iy + 0.5) * tile.y)
			var col: Color = pl.col
			mb.box(Vector3(tile.x, 0.3, tile.y), col.darkened(0.05 * ((ix + iy) % 2)), Vector3(p.x, field.height_at(p) - 0.09 + lift, p.y))


static func _building(mb: MeshBuilder, b: Dictionary, field: Node3D) -> void:
	var c: Vector2 = b.c
	var sz: Vector2 = b.size
	var gh: float = field.height_at(c)
	var h: float = b.h
	var seed: int = b.seed
	var rs := RandomNumberGenerator.new()
	rs.seed = seed
	var plaster := [Color("d9ceb0"), Color("cdbf9c"), Color("c9b48c"), Color("bda583"), Color("d6d0c2"), Color("b9a07a")]
	var roofs := [Color("8c4a34"), Color("7a4030"), Color("a2623e"), Color("6a5a48"), Color("8a6a3a")]
	var wall_col: Color = plaster[rs.randi() % plaster.size()]
	var roof_col: Color = roofs[rs.randi() % roofs.size()]
	if b.style == "church":
		wall_col = Color("e4dccb")
		roof_col = Color("6c4636")
	elif b.style == "cottage":
		roof_col = Color("9a8248")          # strzecha
	elif b.style == "barn":
		wall_col = Color("7a5a38")
		roof_col = Color("8a7440")
	elif b.style == "hall":
		wall_col = Color("c98a6a")
		roof_col = Color("5a5f62")
	mb.box(Vector3(sz.x, 0.5, sz.y), Color("86806f"), Vector3(c.x, gh + 0.0, c.y))
	mb.box(Vector3(sz.x - 0.1, h, sz.y - 0.1), wall_col, Vector3(c.x, gh + h * 0.5, c.y))
	# dach: kalenica wzdłuż dłuższego boku
	var along_x := sz.x >= sz.y
	var rw := sz.y if along_x else sz.x
	var rl := sz.x if along_x else sz.y
	var rh := minf(rw * 0.42, 3.2) if b.style != "church" else 3.6
	mb.prism(Vector3(rw + 0.9, rh, rl + 0.9), roof_col, Vector3(c.x, gh + h + rh * 0.5, c.y), PI * 0.5 if along_x else 0.0)
	# drzwi i okna od strony dłuższych boków
	var door_dark := Color("4e3520")
	var win := Color("2f3d4a")
	var nwin := clampi(int(rl / 4.5), 1, 4)
	for side in [-1.0, 1.0]:
		for k in nwin:
			var f := (float(k) + 0.5) / nwin - 0.5
			var off_l := f * rl * 0.85
			var p := Vector3(c.x + (off_l if along_x else side * (sz.x * 0.5 + 0.02)), gh + h * 0.55, c.y + (side * (sz.y * 0.5 + 0.02) if along_x else off_l))
			var bs := Vector3(0.9, 1.0, 0.08) if along_x else Vector3(0.08, 1.0, 0.9)
			mb.box(bs, win if k != nwin / 2 else door_dark, p if k != nwin / 2 else p - Vector3(0, h * 0.2, 0))
	if b.style == "church":
		var tw := 3.2
		var tp := Vector3(c.x, gh, c.y + sz.y * 0.5 + tw * 0.2)
		mb.box(Vector3(tw, h + 6.0, tw), Color("e0d6c2"), Vector3(tp.x, gh + (h + 6.0) * 0.5, tp.z))
		mb.cone(tw * 0.85, 4.8, Color("5a3a30"), Vector3(tp.x, gh + h + 6.0 + 2.4, tp.z), 4)
		mb.box(Vector3(0.12, 1.2, 0.12), Color("c9a64a"), Vector3(tp.x, gh + h + 11.4, tp.z))
		mb.box(Vector3(0.7, 0.12, 0.12), Color("c9a64a"), Vector3(tp.x, gh + h + 11.5, tp.z))
	elif b.style == "hall":
		# wieża ratuszowa z zegarem
		mb.box(Vector3(3.0, h + 8.0, 3.0), Color("d9ceb0"), Vector3(c.x, gh + (h + 8.0) * 0.5, c.y))
		mb.cone(2.6, 3.6, Color("4f6a5a"), Vector3(c.x, gh + h + 9.8, c.y), 4)
		for side in [-1.0, 1.0]:
			mb.box(Vector3(1.2, 1.2, 0.08), Color("f0e8d0"), Vector3(c.x, gh + h + 6.6, c.y + side * 1.54))
	elif rs.randf() < 0.45:
		# komin
		mb.box(Vector3(0.7, 1.6, 0.7), Color("8a7a6a"), Vector3(c.x + rl * 0.25 * (1.0 if along_x else 0.0), gh + h + rh * 0.8 + 0.6, c.y + rl * 0.25 * (0.0 if along_x else 1.0)))


static func _decor(mb: MeshBuilder, d: Dictionary, field: Node3D, rng: RandomNumberGenerator) -> void:
	var p: Vector2 = d.pos
	var gh: float = field.height_at(p)
	match d.kind:
		"rail":
			var ln := float(d.len)
			mb.box(Vector3(0.25, 0.15, ln), Color("5d4127"), Vector3(p.x, gh + 1.0, p.y))
			for k in 5:
				mb.box(Vector3(0.2, 1.0, 0.2), Color("4e3520"), Vector3(p.x, gh + 0.5, p.y + (k / 4.0 - 0.5) * (ln - 0.3)))
		"cwall":
			var v: Vector2 = d.b - d.a
			var rot := atan2(v.x, v.y)
			mb.box(Vector3(0.9, 3.6, v.length()), Color("b3a48a"), Vector3(p.x, gh + 1.6, p.y), rot)
			mb.box(Vector3(1.2, 0.3, v.length() + 0.2), Color("8c4a34"), Vector3(p.x, gh + 3.55, p.y), rot)
		"barricade":
			var v: Vector2 = d.b - d.a
			var n := maxi(2, int(v.length() / 1.3))
			for k in n:
				var q: Vector2 = d.a + v * ((k + 0.5) / n)
				var y: float = field.height_at(q)
				if k % 3 == 1:
					mb.box(Vector3(1.4, 0.8, 0.9), Color("6b4a2b"), Vector3(q.x, y + 0.55, q.y), rng.randf_range(-0.4, 0.4))
					mb.cylinder(0.45, 0.15, Color("3e2c1a"), Vector3(q.x, y + 1.05, q.y), -1.0, 8)
				else:
					mb.cylinder(0.45, 1.0, Color("7d5a34"), Vector3(q.x, y + 0.5, q.y + rng.randf_range(-0.3, 0.3)), -1.0, 8)
		"fence":
			var v: Vector2 = d.b - d.a
			var rot := atan2(v.x, v.y)
			for k in int(v.length() / 1.5) + 1:
				var q: Vector2 = d.a + v.normalized() * minf(k * 1.5, v.length())
				mb.box(Vector3(0.15, 1.1, 0.15), Color("5d4127"), Vector3(q.x, field.height_at(q) + 0.55, q.y))
			for hh in [0.5, 0.9]:
				mb.box(Vector3(0.08, 0.1, v.length()), Color("7a5a36"), Vector3(p.x, gh + hh, p.y), rot)
		"hay":
			mb.cylinder(1.1, 1.0, Color("c2a24e"), Vector3(p.x, gh + 0.5, p.y), -1.0, 8)
			mb.cone(1.3, 1.5, Color("b8963f"), Vector3(p.x, gh + 1.7, p.y), 8)
		"boulder":
			mb.sphere(float(d.r) * 1.05, Color("8a8071"), Vector3(p.x, gh + float(d.r) * 0.35, p.y), 6, 0.8)
			mb.sphere(float(d.r) * 0.6, Color("756c5f"), Vector3(p.x + 0.8, gh + float(d.r) * 0.8, p.y - 0.4), 5, 0.8)
		"well":
			mb.cylinder(1.0, 0.9, Color("8d8676"), Vector3(p.x, gh + 0.45, p.y), -1.0, 8)
			mb.box(Vector3(0.12, 1.9, 0.12), Color("6b4a2b"), Vector3(p.x - 0.9, gh + 1.5, p.y))
			mb.box(Vector3(0.12, 1.9, 0.12), Color("6b4a2b"), Vector3(p.x + 0.9, gh + 1.5, p.y))
			mb.prism(Vector3(2.6, 0.9, 1.6), Color("7a4a30"), Vector3(p.x, gh + 2.7, p.y), PI * 0.5)
		"stall":
			mb.box(Vector3(2.6, 0.9, 1.4), Color("7a5a36"), Vector3(p.x, gh + 0.45, p.y))
			mb.prism(Vector3(3.0, 0.8, 2.0), Color("b0452e") if rng.randf() < 0.5 else Color("c9a24a"), Vector3(p.x, gh + 2.2, p.y), PI * 0.5)
			for sx in [-1.2, 1.2]:
				mb.box(Vector3(0.1, 1.6, 0.1), Color("6b4a2b"), Vector3(p.x + sx, gh + 1.5, p.y))
