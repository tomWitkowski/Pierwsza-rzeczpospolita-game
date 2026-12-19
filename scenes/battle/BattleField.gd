class_name BattleField
extends Node3D
## Pole bitwy: łagodnie pofałdowana ziemia, wzgórza (premia dla stojących wyżej),
## zagajniki (przechodnie, ale spowalniają jazdę i osłaniają przed kulami),
## chaty z płotami (przeszkody) i ściana lasu wokół pola. Kształt terenu
## podaje height_at(), żeby postacie stały na ziemi.

var obstacles: Array = []      # [{ pos: Vector2, r: float, kind: "forest"/"hill"/"hut" }]
var half_w := 55.0
var half_d := 40.0
var _noise := FastNoiseLite.new()
var _relief := 0.6
var _hill_h := 2.4


func build(cfg: Dictionary, variant: String, rng: RandomNumberGenerator) -> void:
	half_w = float(cfg.field.width) * 0.5
	half_d = float(cfg.field.depth) * 0.5
	var t: Dictionary = cfg.terrain.get(variant, cfg.terrain.steppe)
	_relief = float(t.get("relief", 0.6))
	_hill_h = float(cfg.terrain_mods.hill_height)
	_noise.seed = rng.randi()
	_noise.frequency = 0.03
	var g1 := Color(t.ground)
	var g2 := Color(t.ground_dark)
	_place_obstacles(cfg, t, rng)
	add_child(_ground(g1, g2, rng))
	var trees := MeshBuilder.new()
	var props := MeshBuilder.new()
	for o in obstacles:
		match o.kind:
			"forest": _forest(trees, o, rng)
			"hill": _hill_props(props, o, rng)
			"hut": _hut(props, o, rng)
	_tree_wall(trees, rng)
	add_child(trees.instance())
	if not props.is_empty():
		add_child(props.instance())
	add_child(_grass(g1, g2, rng))


func height_at(p: Vector2) -> float:
	var h := _noise.get_noise_2d(p.x, p.y) * _relief
	for o in obstacles:
		if o.kind == "hill":
			var d: float = p.distance_to(o.pos) / (o.r * 1.35)
			if d < 1.0:
				h += _hill_h * (0.5 + 0.5 * cos(d * PI))
	return h


func _place_obstacles(cfg: Dictionary, t: Dictionary, rng: RandomNumberGenerator) -> void:
	var gap := float(cfg.field.deploy_gap) * 0.5
	var depth := float(cfg.field.deploy_depth)
	var want := []
	for i in int(t.get("hills", 1)):
		want.append(["hill", rng.randf_range(4.5, 6.5)])
	for i in int(t.get("forests", 2)):
		want.append(["forest", rng.randf_range(4.0, 6.5)])
	for i in int(t.get("huts", 1)):
		want.append(["hut", 2.0])
	for w in want:
		for attempt in 60:
			var p := Vector2(rng.randf_range(-half_w + 7, half_w - 7), rng.randf_range(-half_d + 6, half_d - 6))
			# strefy rozstawienia zostają wolne (wzgórza mogą być między wojskami)
			var zone: bool = absf(p.x) < 30.0 and absf(absf(p.y) - gap - depth * 0.4) < depth * 0.6 + float(w[1]) * 0.5
			var ok: bool = not zone or (w[0] == "hill" and absf(p.y) < gap - 2.0)
			for o in obstacles:
				if p.distance_to(o.pos) < o.r + w[1] + 5.0:
					ok = false
			if ok:
				obstacles.append({ "pos": p, "r": w[1], "kind": w[0] })
				break


func _ground(g1: Color, g2: Color, rng: RandomNumberGenerator) -> MeshInstance3D:
	var detail := FastNoiseLite.new()
	detail.seed = rng.randi()
	detail.frequency = 0.16
	var w := half_w * 2.0 + 70.0
	var d := half_d * 2.0 + 70.0
	var nx := 90
	var nz := 70
	var road := Color("9a8358")
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var road_x := rng.randf_range(-20.0, 20.0)
	for iz in nz + 1:
		for ix in nx + 1:
			var x := -w * 0.5 + w * ix / nx
			var z := -d * 0.5 + d * iz / nz
			var p := Vector2(x, z)
			var h := height_at(p)
			var n := _noise.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5
			var col := g1.lerp(g2, clampf(n * 1.3 - 0.15, 0.0, 1.0))
			col = col.lerp(col.lightened(0.15), clampf(detail.get_noise_2d(x, z), 0.0, 1.0) * 0.6)
			# wyżej jaśniej (stoki w słońcu), w lasach ciemniej
			col = col.lightened(clampf(h * 0.05, 0.0, 0.15))
			for o in obstacles:
				if o.kind == "forest" and p.distance_to(o.pos) < o.r + 1.0:
					col = col.lerp(Color("3b4a26"), 0.45)
			var rx := road_x + sin(z * 0.05) * 6.0
			col = col.lerp(road, clampf(1.0 - absf(x - rx) / 2.2, 0.0, 1.0) * 0.5)
			var out := maxf(absf(x) - half_w, absf(z) - half_d)
			col = col.darkened(clampf(out / 25.0, 0.0, 0.35))
			verts.append(Vector3(x, h, z))
			cols.append(col)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in nz:
		for ix in nx:
			var i0 := iz * (nx + 1) + ix
			var quad := [i0, i0 + 1, i0 + nx + 1, i0 + nx + 2]
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(cols[quad[k]])
				st.add_vertex(verts[quad[k]])
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, MeshBuilder.vertex_color_material())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _tree(b: MeshBuilder, p: Vector3, hgt: float, rng: RandomNumberGenerator) -> void:
	b.cylinder(0.2, hgt * 0.45, Color("4e3520"), p + Vector3(0, hgt * 0.22, 0), 0.14, 5)
	if rng.randf() < 0.55:
		var green := Color("2c5229").lerp(Color("3d6b33"), rng.randf())
		b.cone(1.5, hgt * 0.5, green, p + Vector3(0, hgt * 0.5, 0), 7)
		b.cone(1.1, hgt * 0.42, green.lightened(0.07), p + Vector3(0, hgt * 0.75, 0), 7)
		b.cone(0.7, hgt * 0.3, green.lightened(0.12), p + Vector3(0, hgt * 0.95, 0), 6)
	else:
		var leaf := Color("4c7a36").lerp(Color("6f9440"), rng.randf())
		b.sphere(rng.randf_range(1.3, 1.9), leaf, p + Vector3(0, hgt * 0.62, 0), 7, 0.85)
		b.sphere(rng.randf_range(0.9, 1.2), leaf.lightened(0.08), p + Vector3(0.5, hgt * 0.78, 0.3), 6, 0.85)


## Zagajnik: drzewa rzadko, żeby było widać ludzi, którzy w nim stoją.
func _forest(b: MeshBuilder, o: Dictionary, rng: RandomNumberGenerator) -> void:
	var n := int(o.r * 1.6)
	for i in n:
		var a := rng.randf() * TAU
		var rr: float = sqrt(rng.randf()) * o.r
		var q: Vector2 = o.pos + Vector2(cos(a), sin(a)) * rr
		_tree(b, Vector3(q.x, height_at(q) - 0.1, q.y), rng.randf_range(4.5, 7.0), rng)
	for i in int(o.r):
		var a := rng.randf() * TAU
		var q: Vector2 = o.pos + Vector2(cos(a), sin(a)) * rng.randf_range(0.0, o.r)
		b.sphere(rng.randf_range(0.5, 0.9), Color("3f5f2a").lerp(Color("5a7a34"), rng.randf()), Vector3(q.x, height_at(q) + 0.2, q.y), 6, 0.6)


## Ściana lasu za polem bitwy (z trzech stron) i kilka drzew w oddali.
func _tree_wall(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var x := -half_w - 20.0
	while x < half_w + 20.0:
		for row in 2:
			var z := -half_d - 6.0 - row * 3.5 - rng.randf() * 3.0
			_tree(b, Vector3(x + rng.randf() * 2.0, height_at(Vector2(x, z)), z), rng.randf_range(6.0, 9.0), rng)
		x += rng.randf_range(2.6, 4.0)
	for side in [-1.0, 1.0]:
		var z := -half_d - 4.0
		while z < half_d + 14.0:
			var xx: float = side * (half_w + 6.0 + rng.randf() * 4.0)
			_tree(b, Vector3(xx, height_at(Vector2(xx, z)), z), rng.randf_range(5.5, 8.5), rng)
			z += rng.randf_range(3.0, 5.0)
	for i in 14:
		var q := Vector2(rng.randf_range(-half_w - 10, half_w + 10), half_d + rng.randf_range(8, 25))
		_tree(b, Vector3(q.x, height_at(q), q.y), rng.randf_range(5.0, 7.5), rng)


func _hill_props(b: MeshBuilder, o: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 4:
		var a := rng.randf() * TAU
		var q: Vector2 = o.pos + Vector2(cos(a), sin(a)) * o.r * rng.randf_range(0.6, 1.1)
		b.sphere(rng.randf_range(0.4, 0.8), Color("8a8579").lerp(Color("a39d8e"), rng.randf()), Vector3(q.x, height_at(q) + 0.1, q.y), 6, 0.7)
	# samotna grusza na szczycie
	var top: Vector2 = o.pos + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	_tree(b, Vector3(top.x, height_at(top), top.y), 5.0, rng)


func _hut(b: MeshBuilder, o: Dictionary, rng: RandomNumberGenerator) -> void:
	var p := Vector3(o.pos.x, height_at(o.pos), o.pos.y)
	var rot := rng.randf() * PI
	b.box(Vector3(3.2, 2.0, 2.4), Color("d8c9a6"), p + Vector3(0, 1.0, 0), rot)
	b.prism(Vector3(3.6, 1.6, 2.8), Color("8a6a3a"), p + Vector3(0, 2.8, 0), rot)
	b.box(Vector3(0.7, 1.3, 0.1), Color("4e3520"), p + Vector3(0, 0.65, 0) + Vector3(sin(rot), 0, cos(rot)) * 1.22, rot)
	b.box(Vector3(0.5, 0.5, 0.1), Color("2a3a4a"), p + Vector3(0, 1.2, 0) + Vector3(sin(rot), 0, cos(rot)) * 1.22 + Vector3(cos(rot), 0, -sin(rot)) * 0.9, rot)
	for i in 6:
		var q := p + Vector3(cos(rot), 0, -sin(rot)) * (2.4 + i * 0.6) + Vector3(sin(rot), 0, cos(rot)) * 1.6
		b.box(Vector3(0.08, 0.9, 0.08), Color("6b4a2b"), q + Vector3(0, 0.45, 0))
	b.box(Vector3(0.05, 0.06, 3.2), Color("6b4a2b"), p + Vector3(cos(rot), 0, -sin(rot)) * 3.9 + Vector3(sin(rot), 0, cos(rot)) * 1.6 + Vector3(0, 0.7, 0), rot + PI * 0.5)
	# stóg siana
	var hs := p + Vector3(-cos(rot), 0, sin(rot)) * 3.0
	b.cone(1.0, 1.8, Color("c8a85a"), hs + Vector3(0, 0.9, 0), 8)


## Kępki trawy i polne kwiaty: jedna MultiMesh dla całego pola.
func _grass(g1: Color, g2: Color, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var b := MeshBuilder.new()
	for i in 4:
		var a := i * TAU / 4.0
		b.cone(0.07, 0.5, Color.WHITE, Vector3(cos(a) * 0.1, 0.22, sin(a) * 0.1), 3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = b.commit()
	mm.instance_count = 1400 if Settings.get_value("quality", "high") == "high" else 500
	var flowers := [Color("d8c040"), Color("e8e4d8"), Color("b04a6a"), Color("5a6ec0")]
	for i in mm.instance_count:
		var p := Vector2(rng.randf_range(-half_w - 10, half_w + 10), rng.randf_range(-half_d - 6, half_d + 10))
		var s := rng.randf_range(0.7, 1.5)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p) - 0.02, p.y)))
		var c := g1.lerp(g2, rng.randf()).lightened(rng.randf_range(0.0, 0.2))
		if rng.randf() < 0.06:
			c = flowers[rng.randi() % flowers.size()]
		mm.set_instance_color(i, c)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
