class_name BattleField
extends Node3D
## Płaska plansza bitwy z kilkoma przeszkodami (kępy drzew, pagórki, chaty),
## dobranymi do wariantu terenu z battle.json. Przeszkody to koła, które
## symulacja omija; tu powstaje też ich wygląd (jedna siatka na przeszkodę).

var obstacles: Array = []      # [{ pos: Vector2, r: float, kind: String }]
var half_w := 45.0
var half_d := 35.0


func build(cfg: Dictionary, variant: String, rng: RandomNumberGenerator) -> void:
	half_w = float(cfg.field.width) * 0.5
	half_d = float(cfg.field.depth) * 0.5
	var t: Dictionary = cfg.terrain.get(variant, cfg.terrain.steppe)
	var g1 := Color(t.ground)
	var g2 := Color(t.ground_dark)
	_place_obstacles(cfg, t, rng)
	add_child(_ground(g1, g2, rng))
	for o in obstacles:
		match o.kind:
			"trees": add_child(_trees(o, rng))
			"hill": add_child(_hill(o, g1, rng))
			"hut": add_child(_hut(o, rng))
	add_child(_grass(g1, g2, rng))


func _place_obstacles(cfg: Dictionary, t: Dictionary, rng: RandomNumberGenerator) -> void:
	var gap := float(cfg.field.deploy_gap) * 0.5
	var want := []
	for i in int(t.tree_clusters):
		want.append(["trees", rng.randf_range(2.6, 4.2)])
	for i in int(t.hills):
		want.append(["hill", rng.randf_range(3.0, 4.6)])
	for i in int(t.huts):
		want.append(["hut", 2.0])
	for w in want:
		for attempt in 40:
			var p := Vector2(rng.randf_range(-half_w + 6, half_w - 6), rng.randf_range(-half_d + 4, half_d - 4))
			# z dala od miejsc rozstawienia obu wojsk
			var in_deploy := absf(p.x) < 26.0 and (absf(p.y - gap) < 9.0 or absf(p.y + gap) < 9.0)
			var ok := not in_deploy
			for o in obstacles:
				if p.distance_to(o.pos) < o.r + w[1] + 4.0:
					ok = false
			if ok:
				obstacles.append({ "pos": p, "r": w[1], "kind": w[0] })
				break


func _ground(g1: Color, g2: Color, rng: RandomNumberGenerator) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.035
	var detail := FastNoiseLite.new()
	detail.seed = rng.randi()
	detail.frequency = 0.16
	var w := half_w * 2.0 + 60.0
	var d := half_d * 2.0 + 60.0
	var nx := 72
	var nz := 60
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road := Color("9a8358")
	var pts := []
	for iz in nz + 1:
		for ix in nx + 1:
			var x := -w * 0.5 + w * ix / nx
			var z := -d * 0.5 + d * iz / nz
			var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
			var col := g1.lerp(g2, clampf(n * 1.3 - 0.15, 0.0, 1.0))
			col = col.lerp(col.lightened(0.15), clampf(detail.get_noise_2d(x, z), 0.0, 1.0) * 0.6)
			# wydeptany szlak w poprzek pola
			var road_x := sin(z * 0.05) * 6.0 + 10.0
			col = col.lerp(road, clampf(1.0 - absf(x - road_x) / 2.2, 0.0, 1.0) * 0.55)
			# poza polem bitwy ciemniej
			var out := maxf(absf(x) - half_w, absf(z) - half_d)
			col = col.darkened(clampf(out / 25.0, 0.0, 0.35))
			pts.append([Vector3(x, 0.0, z), col])
	for iz in nz:
		for ix in nx:
			var i0 := iz * (nx + 1) + ix
			var quad := [i0, i0 + 1, i0 + nx + 1, i0 + nx + 2]
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(pts[quad[k]][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(pts[quad[k]][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, MeshBuilder.vertex_color_material())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _trees(o: Dictionary, rng: RandomNumberGenerator) -> MeshInstance3D:
	var b := MeshBuilder.new()
	var n := int(o.r * 2.2)
	for i in n:
		var a := rng.randf() * TAU
		var rr: float = sqrt(rng.randf()) * o.r * 0.95
		var p := Vector3(o.pos.x + cos(a) * rr, 0, o.pos.y + sin(a) * rr)
		var hgt := rng.randf_range(4.0, 6.5)
		b.cylinder(0.18, hgt * 0.4, Color("4e3520"), p + Vector3(0, hgt * 0.2, 0), -1.0, 6)
		if rng.randf() < 0.6:
			var green := Color("2f5a2c").lerp(Color("3d6b33"), rng.randf())
			b.cone(1.3, hgt * 0.55, green, p + Vector3(0, hgt * 0.55, 0), 7)
			b.cone(1.0, hgt * 0.45, green.lightened(0.06), p + Vector3(0, hgt * 0.8, 0), 7)
		else:
			var leaf := Color("4c7a36").lerp(Color("6b8f3a"), rng.randf())
			b.sphere(rng.randf_range(1.2, 1.7), leaf, p + Vector3(0, hgt * 0.62, 0), 8, 0.85)
	return b.instance()


func _hill(o: Dictionary, g1: Color, rng: RandomNumberGenerator) -> MeshInstance3D:
	var b := MeshBuilder.new()
	var p := Vector3(o.pos.x, 0, o.pos.y)
	b.sphere(o.r * 1.15, g1.darkened(0.08), p + Vector3(0, -o.r * 0.55, 0), 14, 0.55)
	for i in 5:
		var a := rng.randf() * TAU
		var q := p + Vector3(cos(a) * o.r * 0.5, 0.6, sin(a) * o.r * 0.5)
		b.sphere(rng.randf_range(0.4, 0.8), Color("8a8579").lerp(Color("a39d8e"), rng.randf()), q, 6, 0.7)
	return b.instance()


func _hut(o: Dictionary, rng: RandomNumberGenerator) -> MeshInstance3D:
	var b := MeshBuilder.new()
	var p := Vector3(o.pos.x, 0, o.pos.y)
	var rot := rng.randf() * PI
	b.box(Vector3(3.2, 2.0, 2.4), Color("d8c9a6"), p + Vector3(0, 1.0, 0), rot)
	b.prism(Vector3(3.6, 1.6, 2.8), Color("8a6a3a"), p + Vector3(0, 2.8, 0), rot)
	b.box(Vector3(0.7, 1.3, 0.1), Color("4e3520"), p + Vector3(0, 0.65, 0) + Vector3(sin(rot), 0, cos(rot)) * 1.22, rot)
	# płot obok chaty
	for i in 5:
		var q := p + Vector3(cos(rot), 0, -sin(rot)) * (2.4 + i * 0.6) + Vector3(sin(rot), 0, cos(rot)) * 1.6
		b.box(Vector3(0.08, 0.9, 0.08), Color("6b4a2b"), q + Vector3(0, 0.45, 0))
	return b.instance()


## Kępki trawy: jedna MultiMesh dla całego pola (jedno wywołanie rysowania).
func _grass(g1: Color, g2: Color, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var b := MeshBuilder.new()
	for i in 3:
		var a := i * TAU / 3.0
		b.cone(0.07, 0.45, Color.WHITE, Vector3(cos(a) * 0.08, 0.2, sin(a) * 0.08), 4)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = b.commit()
	mm.instance_count = 700
	for i in mm.instance_count:
		var p := Vector2(rng.randf_range(-half_w - 8, half_w + 8), rng.randf_range(-half_d - 8, half_d + 8))
		var s := rng.randf_range(0.7, 1.4)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y)))
		mm.set_instance_color(i, g1.lerp(g2, rng.randf()).lightened(rng.randf_range(0.0, 0.2)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
