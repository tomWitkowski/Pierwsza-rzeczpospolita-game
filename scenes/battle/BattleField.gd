class_name BattleField
extends Node3D
## Pole bitwy: pofałdowana ziemia, wzgórza (premia dla stojących wyżej),
## zagajniki (przechodnie, ale spowalniają jazdę i osłaniają przed kulami),
## rzeka z brodami (w nurcie wolno i łatwo oberwać), wsie z chatami i kościółkiem
## (chaty to przeszkody, wieś osłania przed kulami) i ściana lasu wokół pola.
## Kształt terenu podaje height_at(), żeby postacie stały na ziemi.
## Do tego budowle, o które opiera się taktyka: grzbiety i górujące wzgórze,
## dwór i cmentarz przykościelny w kamiennym murze, zagrody w płotach, żywopłoty,
## szaniec, most na rzece, a gdy wróg to kozacy – tabor z wozów wokół ich wojska.
## Mury (kontrakt BattleTerrain) rysuje jeden wspólny renderer: add_walls().

## [{ pos: Vector2, r: float, kind: "forest"/"hill"/"hut"/"village"/"ford"/"river" }]
## rzeka ma dodatkowo pts (łamana nurtu), chata ma style (hut/barn/church).
var obstacles: Array = []
var river: Dictionary = {}     # obstacle rzeki albo pusty
var road_x := 0.0
var _depth := 1.1
var half_w := 55.0
var half_d := 40.0
var _noise := FastNoiseLite.new()
var _relief := 0.6
var _hill_h := 2.4
var _river_y := Vector2.ZERO   # przedział y nurtu (szybkie odrzucanie punktów z dala od rzeki)
var walls: Array = []          # mury, płoty, wozy... (kontrakt BattleTerrain), add_walls()
var layout_features := true    # false przed build(): bez dworów, szańców i taboru (np. oblężenie)
var _cfg: Dictionary = {}
var walk: SiegeWalk = null    # pomost i schody na murach (oblężenie)
var _sim = null                # BattleSim po attach_sim() (add_walls odświeża jego mury)
var _breakables: Array = []    # [[mur, węzeł cały, węzeł rozbity]]
var _patches: Array = []       # plamy koloru ziemi: { pos, r, col, k }
var _break_t := 0.0
var _next_wall_id := 1000
var _bmap: Dictionary = {}     # układ kanionu/gór/miasta (BattleMaps.generate) albo pusty
var paths: BattlePaths = null  # siatka dróg dla pól z labiryntem


func build(cfg: Dictionary, variant: String, rng: RandomNumberGenerator) -> void:
	_cfg = cfg
	half_w = float(cfg.field.width) * 0.5
	half_d = float(cfg.field.depth) * 0.5
	var t: Dictionary = cfg.terrain.get(variant, cfg.terrain.steppe)
	_relief = float(t.get("relief", 0.6))
	_hill_h = float(cfg.get("high_ground", {}).get("hill_height", cfg.terrain_mods.hill_height))
	var lay: Dictionary = cfg.get("terrain_layouts", {}).get(variant, {}) if layout_features else {}
	_noise.seed = rng.randi()
	_noise.frequency = 0.03
	var g1 := Color(t.ground)
	var g2 := Color(t.ground_dark)
	_depth = float(cfg.terrain_mods.get("river_depth", 1.1))
	road_x = rng.randf_range(-half_w * 0.2, half_w * 0.2)
	if rng.randf() < float(t.get("river_chance", 0.0)):
		_place_river(cfg, rng)
	var new_walls := []
	_bmap = {}
	if BattleMaps.is_map(variant) and layout_features:
		# kanion / góry / miasto: układ z logic/BattleMaps.gd (skały, domy, wzgórza, mury kolizji)
		_bmap = BattleMaps.generate(variant, cfg, rng)
		obstacles.append_array(_bmap.hills)
		new_walls.append_array(_bmap.walls)
	if not lay.is_empty():
		_place_high_ground(lay, rng)
		new_walls = _place_sites(lay, rng)
	_place_obstacles(cfg, t, rng)
	obstacles = obstacles.filter(func(o): return o.kind != "site")
	if not lay.is_empty():
		new_walls.append_array(_village_fences(lay, rng))
		if not river.is_empty() and rng.randf() < float(lay.get("bridge", 0.0)):
			_make_bridge()
	add_child(_ground(g1, g2, rng))
	if not river.is_empty():
		add_child(_water())
	var trees := MeshBuilder.new()
	var props := MeshBuilder.new()
	for o in obstacles:
		match o.kind:
			"forest": _forest(trees, o, rng)
			"hill":
				if not o.get("ridge", false) or rng.randf() < 0.3:
					_hill_props(props, o, rng)
			"hut": _hut(props, o, rng)
			"village": _village_props(props, o, rng)
			"ford": _ford_props(props, o, rng)
			"bridge": _bridge_props(props, o)
	_decor_props(props, trees, rng)
	_tree_wall(trees, rng)
	add_child(trees.instance())
	if not props.is_empty():
		add_child(props.instance())
	if not _bmap.is_empty():
		add_child(MapProps.build(_bmap, self, rng))
	add_child(_grass(g1, g2, rng))
	if not new_walls.is_empty():
		add_walls(new_walls)


func height_at(p: Vector2) -> float:
	return ground_at(p) + (walk.height(p) if walk != null else 0.0)


## Sama ziemia (bez pomostu na murze).
func ground_at(p: Vector2) -> float:
	var h := _noise.get_noise_2d(p.x, p.y) * _relief
	# wzgórza łączą się maksimum, nie sumą: grzbiet z kilku wzgórz ma równą grań
	var hill := 0.0
	var on_bridge := false
	for o in obstacles:
		if o.kind == "hill":
			var d: float = p.distance_to(o.pos) / (o.r * 1.35)
			if d < 1.0:
				hill = maxf(hill, float(o.get("h", _hill_h)) * (0.5 + 0.5 * cos(d * PI)))
		elif o.kind == "bridge" and absf(p.x - o.pos.x) < float(o.hw) + 0.6 and absf(p.y - o.pos.y) < o.r:
			on_bridge = true
	h += hill
	if on_bridge:
		return h   # most: bez koryta pod pomostem
	if not river.is_empty():
		var rd := _river_dist(p, river.r + 2.0)
		var bank: float = river.r + 1.8
		if rd < bank:
			var cut := _depth * smoothstep(bank, river.r * 0.4, rd)
			for o in obstacles:
				if o.kind == "ford" and p.distance_to(o.pos) < o.r + 1.0:
					cut *= lerpf(0.45, 1.0, clampf((p.distance_to(o.pos) - o.r + 1.0) / 2.0, 0.0, 1.0))
			h -= cut
	return h


## Poziom wody w danym miejscu nurtu (brzegi minus część głębokości).
func water_level(p: Vector2) -> float:
	return _noise.get_noise_2d(p.x, p.y) * _relief - _depth * 0.5


## Rzeka płynie w poprzek pola między wojskami; brody rozkłada się wzdłuż nurtu,
## jeden zawsze tam, gdzie przecina ją polna droga.
func _place_river(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var tm: Dictionary = cfg.terrain_mods
	var rz := rng.randf_range(-6.0, 6.0)
	var amp := rng.randf_range(1.5, 3.5)
	var ph := rng.randf() * TAU
	var freq := rng.randf_range(0.04, 0.08)
	var pts := []
	var x := -half_w - 40.0
	while x <= half_w + 40.0:
		pts.append(Vector2(x, rz + sin(x * freq + ph) * amp))
		x += 3.0
	river = { "pos": Vector2(0, rz), "r": float(tm.get("river_half_width", 2.6)), "kind": "river", "pts": pts }
	_river_y = Vector2(rz - amp, rz + amp)
	obstacles.append(river)
	var fr: Array = tm.get("fords", [2, 3])
	var n := rng.randi_range(int(fr[0]), int(fr[1]))
	var xs := [road_x + sin(rz * 0.05) * 6.0]
	for attempt in 40:
		if xs.size() >= n:
			break
		var fx := rng.randf_range(-half_w + 10.0, half_w - 10.0)
		if xs.all(func(o): return absf(o - fx) > 18.0):
			xs.append(fx)
	for fx in xs:
		obstacles.append({ "pos": Vector2(fx, rz + sin(fx * freq + ph) * amp), "r": float(tm.get("ford_radius", 3.6)), "kind": "ford" })


## Odległość od nurtu; punkty dalej niż `cut` od pasa rzeki dostają zawyżoną wartość bez liczenia łamanej.
func _river_dist(p: Vector2, cut: float) -> float:
	if p.y < _river_y.x - cut or p.y > _river_y.y + cut:
		return cut + 100.0
	return BattleSim.polyline_distance(p, river.pts)


func _near_river(p: Vector2, r: float) -> bool:
	return not river.is_empty() and BattleSim.polyline_distance(p, river.pts) < r + river.r + 2.5


func _place_obstacles(cfg: Dictionary, t: Dictionary, rng: RandomNumberGenerator) -> void:
	var gap := float(cfg.field.deploy_gap) * 0.5
	var depth := float(cfg.field.deploy_depth)
	var want := []
	var hr: Array = cfg.terrain_mods.get("hill_radius", [4.5, 6.5])
	for i in int(t.get("villages", 0)):
		want.append(["village", 9.0])
	for i in int(t.get("hills", 1)):
		want.append(["hill", rng.randf_range(float(hr[0]), float(hr[1]))])
	for i in int(t.get("forests", 2)):
		want.append(["forest", rng.randf_range(5.0, 9.0)])
	for i in int(t.get("huts", 1)):
		want.append(["hut", 2.0])
	for w in want:
		for attempt in 60:
			var p := Vector2(rng.randf_range(-half_w + 7, half_w - 7), rng.randf_range(-half_d + 6, half_d - 6))
			# strefy rozstawienia zostają wolne (wzgórza mogą być między wojskami)
			var zone: bool = absf(p.x) < half_w * 0.5 and absf(absf(p.y) - gap - depth * 0.4) < depth * 0.6 + float(w[1]) * 0.5
			var ok: bool = not zone or ((w[0] == "hill" or w[0] == "village") and absf(p.y) < gap - 2.0)
			if _near_river(p, float(w[1]) * (1.35 if w[0] == "hill" else 1.0)):
				ok = false
			for o in obstacles:
				if o.kind != "river" and p.distance_to(o.pos) < o.r + w[1] + 5.0:
					ok = false
			if ok:
				obstacles.append({ "pos": p, "r": w[1], "kind": w[0] })
				if w[0] == "village":
					_village_huts(obstacles.back(), cfg, rng)
				break


func _ground(g1: Color, g2: Color, rng: RandomNumberGenerator) -> MeshInstance3D:
	var detail := FastNoiseLite.new()
	detail.seed = rng.randi()
	detail.frequency = 0.16
	var w := half_w * 2.0 + 70.0
	var d := half_d * 2.0 + 70.0
	var nx := ceili(w / 2.1)   # ok. 13 tys. wierzchołków przy polu 200 x 140
	var nz := ceili(d / 2.1)
	var road := Color("9a8358")
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var mud := Color("6e5a3a")
	var sand := Color("b8a676")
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
			col = col.lightened(clampf(h * 0.045, 0.0, 0.2))
			col = col.lerp(Color("b5ad6a"), clampf((h - 2.0) * 0.06, 0.0, 0.3))
			for o in obstacles:
				if o.kind == "forest" and p.distance_to(o.pos) < o.r + 1.0:
					col = col.lerp(Color("3b4a26"), 0.45)
			var rx := road_x + sin(z * 0.05) * 6.0
			col = col.lerp(road, clampf(1.0 - absf(x - rx) / 2.2, 0.0, 1.0) * 0.5)
			if not river.is_empty():
				var rd := _river_dist(p, river.r + 3.0)
				col = col.lerp(mud, clampf(1.0 - (rd - river.r) / 2.5, 0.0, 1.0) * 0.7)
			for o in obstacles:
				if o.kind == "ford" and p.distance_to(o.pos) < o.r + 0.5:
					col = col.lerp(sand, 0.6)
				elif o.kind == "village" and p.distance_to(o.pos) < o.r:
					col = col.lerp(Color("8f7d55"), 0.35 * (1.0 - p.distance_to(o.pos) / o.r))
			for pt in _patches:
				var pd: float = p.distance_to(pt.pos)
				if pd < pt.r:
					col = col.lerp(pt.col, float(pt.k) * clampf((pt.r - pd) / 2.5, 0.0, 1.0))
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
	var rot: float = o.get("rot", rng.randf() * PI)
	match o.get("style", "hut"):
		"church":
			_church(b, p, rot)
			return
		"manor":
			_manor_house(b, p, rot)
			return
		"stone_church":
			_stone_church(b, p, rot)
			return
		"granary":
			_granary(b, p, rot)
			return
		"barn":
			b.box(Vector3(3.6, 2.4, 2.8), Color("7a5a36"), p + Vector3(0, 1.2, 0), rot)
			b.prism(Vector3(4.0, 1.9, 3.2), Color("9a7a3e"), p + Vector3(0, 3.35, 0), rot)
			b.box(Vector3(1.4, 1.8, 0.1), Color("4e3520"), p + Vector3(0, 0.9, 0) + Vector3(sin(rot), 0, cos(rot)) * 1.42, rot)
			return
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
	mm.instance_count = 3200 if Settings.get_value("quality", "high") == "high" else 1100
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



## Lustro wody: wstęga wzdłuż nurtu, półprzezroczysta, żeby było widać brodzących.
func _water() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = river.pts
	var w: float = river.r + 1.2
	var deep := Color(0.17, 0.33, 0.42, 0.82)
	var edge := Color(0.32, 0.48, 0.5, 0.55)
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n := (b - a).normalized().orthogonal()
		var ya := water_level(a)
		var yb := water_level(b)
		var ring := [
			[Vector3(a.x + n.x * w, ya, a.y + n.y * w), edge], [Vector3(a.x, ya, a.y), deep], [Vector3(a.x - n.x * w, ya, a.y - n.y * w), edge],
			[Vector3(b.x + n.x * w, yb, b.y + n.y * w), edge], [Vector3(b.x, yb, b.y), deep], [Vector3(b.x - n.x * w, yb, b.y - n.y * w), edge]]
		for tri in [[0, 3, 1], [1, 3, 4], [1, 4, 2], [2, 4, 5]]:
			for k in tri:
				st.set_color(ring[k][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(ring[k][0])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic_specular = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Bród: kamienie w płyciźnie i tyczki znaczące przejście.
func _ford_props(b: MeshBuilder, o: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 10:
		var q: Vector2 = o.pos + Vector2(rng.randf_range(-o.r, o.r), rng.randf_range(-o.r, o.r) * 0.6)
		b.sphere(rng.randf_range(0.25, 0.5), Color("8d877a").lerp(Color("aaa290"), rng.randf()), Vector3(q.x, height_at(q) + 0.05, q.y), 6, 0.5)
	for side in [-1.0, 1.0]:
		var q: Vector2 = o.pos + Vector2(o.r * 0.9 * side, 0)
		b.box(Vector3(0.12, 2.0, 0.12), Color("6b4a2b"), Vector3(q.x, height_at(q) + 0.8, q.y))
		b.box(Vector3(0.5, 0.25, 0.04), Color("c9b48a"), Vector3(q.x, height_at(q) + 1.75, q.y))


## Chaty wsi rozstawione wokół placu, jedna z nich to kościółek.
func _village_huts(v: Dictionary, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var nr: Array = cfg.terrain_mods.get("village_huts", [5, 7])
	var n := rng.randi_range(int(nr[0]), int(nr[1]))
	var placed := 0
	var a0 := rng.randf() * TAU
	for i in n * 3:
		if placed >= n:
			break
		var a := a0 + placed * TAU / n + rng.randf_range(-0.25, 0.25)
		var q: Vector2 = v.pos + Vector2(cos(a), sin(a)) * rng.randf_range(4.5, 7.5)
		var style := "church" if placed == 0 else ("barn" if rng.randf() < 0.25 else "hut")
		var r := 2.6 if style == "church" else 2.0
		var ok := true
		for o in obstacles:
			if o.kind == "hut" and q.distance_to(o.pos) < o.r + r + 1.6:
				ok = false
		if ok:
			obstacles.append({ "pos": q, "r": r, "kind": "hut", "style": style, "rot": a + PI * 0.5 })
			placed += 1


## Plac wsi: studnia z żurawiem, płoty między zagrodami, drzewa owocowe.
func _village_props(b: MeshBuilder, o: Dictionary, rng: RandomNumberGenerator) -> void:
	var c := Vector3(o.pos.x, height_at(o.pos), o.pos.y)
	b.cylinder(0.7, 0.8, Color("8a8579"), c + Vector3(0, 0.4, 0), -1.0, 10)
	b.box(Vector3(0.14, 3.2, 0.14), UnitModels.WOOD, c + Vector3(1.0, 1.6, 0))
	b.box(Vector3(4.0, 0.1, 0.1), UnitModels.WOOD, c + Vector3(0.6, 3.0, 0), 0.0)
	for i in 10:
		var a := rng.randf() * TAU
		var q: Vector2 = o.pos + Vector2(cos(a), sin(a)) * rng.randf_range(8.0, 9.5)
		var rot := a + PI * 0.5
		for k in 4:
			var fq := q + Vector2(cos(rot), -sin(rot)) * (k - 1.5) * 0.7
			b.box(Vector3(0.08, 0.9, 0.08), Color("6b4a2b"), Vector3(fq.x, height_at(fq) + 0.45, fq.y))
		b.box(Vector3(2.4, 0.06, 0.05), Color("6b4a2b"), Vector3(q.x, height_at(q) + 0.7, q.y), rot)
	for i in 4:
		var a := rng.randf() * TAU
		var q: Vector2 = o.pos + Vector2(cos(a), sin(a)) * rng.randf_range(2.5, 3.5)
		_tree(b, Vector3(q.x, height_at(q), q.y), rng.randf_range(3.5, 4.5), rng)


## Drewniany kościółek: nawa, prezbiterium i wieżyczka z krzyżem.
func _church(b: MeshBuilder, p: Vector3, rot: float) -> void:
	var f := Vector3(sin(rot), 0, cos(rot))
	b.box(Vector3(3.0, 2.8, 4.2), Color("7d5a38"), p + Vector3(0, 1.4, 0), rot)
	b.prism(Vector3(3.4, 2.0, 4.6), Color("4a3a2a"), p + Vector3(0, 3.8, 0), rot + PI * 0.5)
	b.box(Vector3(2.2, 2.2, 1.6), Color("7d5a38"), p + Vector3(0, 1.1, 0) - f * 2.8, rot)
	b.box(Vector3(1.4, 3.0, 1.4), Color("6e4e30"), p + Vector3(0, 4.3, 0) + f * 1.4, rot)
	b.cone(1.1, 2.0, Color("3a4a3a"), p + Vector3(0, 6.8, 0) + f * 1.4, 4)
	b.box(Vector3(0.08, 0.9, 0.08), Color("d9c27a"), p + Vector3(0, 8.1, 0) + f * 1.4)
	b.box(Vector3(0.5, 0.08, 0.08), Color("d9c27a"), p + Vector3(0, 8.25, 0) + f * 1.4, rot)
	b.box(Vector3(0.9, 1.6, 0.1), Color("3a2a1a"), p + Vector3(0, 0.8, 0) + f * 2.12, rot)


# --- budowle i rzeźba pod taktykę (dane: battle.json terrain_layouts, walls, high_ground) ---

var _decor: Array = []         # drobiazgi do dorysowania: { kind, pos, ... }


static func _rand_count(v, rng: RandomNumberGenerator) -> int:
	if v is Array:
		return rng.randi_range(int(v[0]), int(v[1]))
	return int(v)


## Wolne miejsce na budowlę o promieniu r. hill: wzgórze może wejść na pas między
## wojskami (i zahaczyć o strefę rozstawienia); reszta stoi między wojskami albo na skrzydłach.
## ignore_hills: dwór czy szaniec mogą stać na wzgórzu.
func _site_spot(r: float, rng: RandomNumberGenerator, hill := false, y_range := Vector2(-INF, INF)) -> Vector2:
	var gap := float(_cfg.field.deploy_gap) * 0.5
	for attempt in 90:
		var p := Vector2(rng.randf_range(-half_w + r + 4.0, half_w - r - 4.0),
			rng.randf_range(maxf(-half_d + r + 4.0, y_range.x), minf(half_d - r - 4.0, y_range.y)))
		if hill:
			if absf(p.y) > gap - 4.0 and absf(p.x) < half_w * 0.62:
				continue
		elif absf(p.y) + r * 0.8 > gap - 4.0 and absf(p.x) - r * 0.4 < half_w * 0.5:
			continue   # ani między wojskami, ani na skrzydle
		if _near_river(p, r):
			continue
		var ok := true
		for o in obstacles:
			if o.kind == "river" or (o.kind == "hill" and not hill):
				continue
			if p.distance_to(o.pos) < o.r + r + 3.0:
				ok = false
				break
		if ok:
			return p
	return Vector2.INF


## Grzbiety (łańcuch wzgórz wzdłuż linii wojsk, z siodłami) i jedno górujące wzgórze.
func _place_high_ground(lay: Dictionary, rng: RandomNumberGenerator) -> void:
	var hgc: Dictionary = _cfg.get("high_ground", {})
	if rng.randf() < float(lay.get("dominant", 0.0)):
		var r := float(hgc.get("dominant_radius", 17.0))
		var p := _site_spot(r * 0.75, rng, true)
		if p != Vector2.INF:
			obstacles.append({ "pos": p, "r": r, "kind": "hill", "h": float(hgc.get("dominant_height", 7.5)), "dominant": true })
	var rr: Array = hgc.get("ridge_radius", [7.0, 9.5])
	for i in _rand_count(lay.get("ridges", 0), rng):
		var r := rng.randf_range(float(rr[0]), float(rr[1]))
		var n := rng.randi_range(3, 5)
		var p := _site_spot(r * 0.55 * n, rng, true)
		if p == Vector2.INF:
			continue
		var ang := rng.randf_range(-0.45, 0.45)
		var dir := Vector2(cos(ang), sin(ang))
		for k in n:
			var q := p + dir * (k - (n - 1) * 0.5) * r * 1.1 + dir.orthogonal() * rng.randf_range(-1.5, 1.5)
			obstacles.append({ "pos": q, "r": r * rng.randf_range(0.85, 1.1), "kind": "hill",
				"h": float(hgc.get("ridge_height", 4.8)) * rng.randf_range(0.8, 1.1), "ridge": true })


func _place_sites(lay: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out := []
	if rng.randf() < float(lay.get("manor", 0.0)):
		out.append_array(_manor(rng))
	if rng.randf() < float(lay.get("churchyard", 0.0)):
		out.append_array(_churchyard(rng))
	if rng.randf() < float(lay.get("redoubt", 0.0)):
		out.append_array(_redoubt(rng))
	for i in _rand_count(lay.get("pasture", 0), rng):
		out.append_array(_pasture(rng))
	for i in _rand_count(lay.get("hedges", 0), rng):
		out.append_array(_hedge(rng))
	return out


func _wall(a: Vector2, b: Vector2, kind: String, extra := {}) -> Dictionary:
	var k: Dictionary = _cfg.get("walls", {}).get("kinds", {}).get(kind, {})
	var w := { "a": a, "b": b, "kind": kind, "height": float(k.get("height", 2.0)), "thick": float(k.get("thick", 0.6)),
		"gate": false, "hp": 0.0, "id": -1 }
	w.merge(extra, true)
	return w


## Prostokąt murów (środek c, wymiary, obrót th) z bramą (przerwą) na boku gate_side
## i furtką na boku przeciwnym (gdy wicket > 0).
func _rect_walls(c: Vector2, size: Vector2, th: float, kind: String, gate_side: int, gate_w: float, wicket: float, extra := {}) -> Array:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var corners := [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
	var out := []
	for e in 4:
		var a: Vector2 = c + (corners[e] as Vector2).rotated(th)
		var b: Vector2 = c + (corners[(e + 1) % 4] as Vector2).rotated(th)
		var gw := gate_w if e == gate_side else (wicket if e == (gate_side + 2) % 4 else 0.0)
		if gw <= 0.0:
			out.append(_wall(a, b, kind, extra))
			continue
		var at := 0.5 if e == gate_side else 0.3
		var len := a.distance_to(b)
		var d := (b - a) / len
		var m := a + d * len * at
		out.append(_wall(a, m - d * gw * 0.5, kind, extra))
		out.append(_wall(m + d * gw * 0.5, b, kind, extra))
	return out


## Dwór w kamiennym murze: dom z gankiem, spichlerz, lipy na dziedzińcu.
func _manor(rng: RandomNumberGenerator) -> Array:
	var size := Vector2(rng.randf_range(24.0, 29.0), rng.randf_range(17.0, 21.0))
	var r := size.length() * 0.5 + 1.5
	var c := _site_spot(r, rng)
	if c == Vector2.INF:
		return []
	var th := rng.randf_range(-0.3, 0.3)
	obstacles.append({ "pos": c, "r": r, "kind": "site" })
	_patches.append({ "pos": c, "r": minf(size.x, size.y) * 0.5, "col": Color("8f7d55"), "k": 0.5 })
	var gate_side := 0 if c.y > 0.0 else 2   # brama od strony środka pola
	if absf(c.y) < 6.0:
		gate_side = 1 if c.x < 0.0 else 3
	var house_y := size.y * 0.18 * (1.0 if gate_side == 0 else -1.0)
	var hl := Vector2(0, house_y) if gate_side % 2 == 0 else Vector2(size.x * 0.17 * (1.0 if gate_side == 3 else -1.0), 0)
	var hrot := -th + (0.0 if gate_side % 2 == 0 else PI * 0.5)
	obstacles.append({ "pos": c + hl.rotated(th), "r": 4.6, "kind": "hut", "style": "manor", "rot": hrot + (PI if gate_side == 2 or gate_side == 1 else 0.0) })
	var gl := Vector2(size.x * 0.3, -house_y * 0.9) if gate_side % 2 == 0 else Vector2(-hl.x * 0.9, size.y * 0.28)
	obstacles.append({ "pos": c + gl.rotated(th), "r": 2.4, "kind": "hut", "style": "granary", "rot": hrot })
	for i in 3:
		var q := c + Vector2(rng.randf_range(-0.4, 0.4) * size.x, rng.randf_range(-0.35, 0.35) * size.y).rotated(th)
		if q.distance_to(c + hl.rotated(th)) > 6.5 and q.distance_to(c + gl.rotated(th)) > 3.5:
			_decor.append({ "kind": "lime", "pos": q })
	_decor.append({ "kind": "well", "pos": c + (Vector2(-size.x * 0.25, 0) if gate_side % 2 == 0 else Vector2(0, -size.y * 0.25)).rotated(th) })
	return _rect_walls(c, size, th, "stone", gate_side, 4.5, 2.6)


## Cmentarz przykościelny: niższy kamienny mur, murowany kościół, lipy i krzyże.
func _churchyard(rng: RandomNumberGenerator) -> Array:
	var size := Vector2(rng.randf_range(19.0, 23.0), rng.randf_range(17.0, 20.0))
	var r := size.length() * 0.5 + 1.5
	var c := _site_spot(r, rng)
	if c == Vector2.INF:
		return []
	var th := rng.randf_range(-0.4, 0.4)
	obstacles.append({ "pos": c, "r": r, "kind": "site" })
	_patches.append({ "pos": c, "r": minf(size.x, size.y) * 0.45, "col": Color("6f7a40"), "k": 0.35 })
	obstacles.append({ "pos": c + Vector2(0, -1.0).rotated(th), "r": 4.4, "kind": "hut", "style": "stone_church", "rot": -th })
	for k in 4:
		var q := c + Vector2((size.x * 0.5 - 2.2) * (1.0 if k % 2 == 0 else -1.0), (size.y * 0.5 - 2.2) * (1.0 if k < 2 else -1.0)).rotated(th)
		_decor.append({ "kind": "lime", "pos": q })
	for i in 7:
		var q := c + Vector2(rng.randf_range(-0.38, 0.38) * size.x, rng.randf_range(0.22, 0.4) * size.y * (1.0 if i % 2 == 0 else -1.0)).rotated(th)
		_decor.append({ "kind": "cross", "pos": q, "rot": -th })
	var gate_side := 2 if c.y < 0.0 else 0
	var extra := { "height": float(_cfg.get("walls", {}).get("kinds", {}).get("stone", {}).get("height", 2.1)) * 0.75 }
	return _rect_walls(c, size, th, "stone", gate_side, 3.6, 0.0, extra)


## Szaniec (luneta): wał ziemny z rowem i częstokołem, ostrzem do wroga, otwarty od tyłu.
func _redoubt(rng: RandomNumberGenerator) -> Array:
	var s := -1.0 if rng.randf() < 0.55 else 1.0     # -1: po stronie wroga
	var r := 11.0
	var c := _site_spot(r, rng, false, Vector2(-INF, -4.0) if s < 0.0 else Vector2(4.0, INF))
	if c == Vector2.INF:
		return []
	obstacles.append({ "pos": c, "r": r, "kind": "site" })
	_patches.append({ "pos": c, "r": 8.0, "col": Color("8a7650"), "k": 0.55 })
	var th := rng.randf_range(-0.2, 0.2)
	var loc := [Vector2(-9, -5), Vector2(-9, 3), Vector2(0, 8.5), Vector2(9, 3), Vector2(9, -5)]
	var pts := []
	for q in loc:
		pts.append(c + Vector2(q.x, q.y * -s).rotated(th))
	var out := []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n := (b - a).orthogonal().normalized()
		if n.dot((a + b) * 0.5 - c) < 0.0:
			n = -n
		out.append(_wall(a, b, "earthwork", { "out": n }))
	_decor.append({ "kind": "flag", "pos": c + Vector2(0, 2.0 * -s).rotated(th) })
	for k in [-1.0, 1.0]:
		_decor.append({ "kind": "gabions", "pos": c + Vector2(4.5 * k, 4.6 * -s).rotated(th) })
	return out


## Zagroda: pastwisko w płocie z bramą, stóg siana i szopa.
func _pasture(rng: RandomNumberGenerator) -> Array:
	var size := Vector2(rng.randf_range(13.0, 22.0), rng.randf_range(9.0, 15.0))
	var r := size.length() * 0.5 + 1.0
	var c := _site_spot(r, rng)
	if c == Vector2.INF:
		return []
	var th := rng.randf_range(-0.6, 0.6)
	obstacles.append({ "pos": c, "r": r, "kind": "site" })
	_patches.append({ "pos": c, "r": minf(size.x, size.y) * 0.5, "col": Color("97a050"), "k": 0.3 })
	for i in rng.randi_range(1, 3):
		_decor.append({ "kind": "hay", "pos": c + Vector2(rng.randf_range(-0.3, 0.3) * size.x, rng.randf_range(-0.3, 0.3) * size.y).rotated(th) })
	return _rect_walls(c, size, th, "fence", rng.randi() % 4, 3.5, 3.0, { "style": "rails" })


## Żywopłot: kręta linia krzaków, czasem z przerwą.
func _hedge(rng: RandomNumberGenerator) -> Array:
	var len := rng.randf_range(24.0, 42.0)
	var c := _site_spot(len * 0.5, rng)
	if c == Vector2.INF:
		return []
	obstacles.append({ "pos": c, "r": len * 0.5, "kind": "site" })
	var ang := rng.randf_range(-0.6, 0.6) + (PI * 0.5 if rng.randf() < 0.3 else 0.0)
	var dir := Vector2(cos(ang), sin(ang))
	var n := int(len / 4.0)
	var pts := []
	for k in n + 1:
		pts.append(c + dir * (k * 4.0 - len * 0.5) + dir.orthogonal() * rng.randf_range(-1.0, 1.0))
	var gap := rng.randi_range(1, n - 2) if rng.randf() < 0.6 and n >= 4 else -1
	var out := []
	for k in n:
		if k != gap:
			out.append(_wall(pts[k], pts[k + 1], "hedge"))
	return out


## Płoty (plecionki) wokół zagród we wsiach: łuki z przerwami.
func _village_fences(lay: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out := []
	for v in obstacles.filter(func(o): return o.kind == "village"):
		var n := _rand_count(lay.get("village_fences", 0), rng)
		var a0 := rng.randf() * TAU
		for i in n:
			var a := a0 + i * TAU / maxf(n, 1) + rng.randf_range(-0.2, 0.2)
			var span := rng.randf_range(0.6, 1.0)
			var rad := rng.randf_range(10.5, 12.0)
			var steps := 4
			var prev: Vector2 = v.pos + Vector2(cos(a), sin(a)) * rad
			for k in range(1, steps + 1):
				var aa := a + span * k / steps
				var q: Vector2 = v.pos + Vector2(cos(aa), sin(aa)) * rad
				var bad := _near_river(q, 1.0) or absf(q.x) > half_w - 1.0 or absf(q.y) > half_d - 1.0
				for o in obstacles:
					if (o.kind == "hut" or o.kind == "forest") and q.distance_to(o.pos) < o.r + 1.5:
						bad = true
				if not bad:
					out.append(_wall(prev, q, "fence", { "style": "wattle" }))
				prev = q
	return out


## Bród przy drodze zamienia się w drewniany most (pełny krok, wąskie przejście).
func _make_bridge() -> void:
	for o in obstacles:
		if o.kind == "ford" and absf(o.pos.x - (road_x + sin(o.pos.y * 0.05) * 6.0)) < 8.0:
			o.kind = "bridge"
			o["hw"] = 2.2
			o.r = float(river.r) + 3.4
			return


func _bridge_props(b: MeshBuilder, o: Dictionary) -> void:
	var wood := Color("6b4a2b")
	var plank := Color("8a6a44")
	var hw: float = o.hw
	var y := -float(o.r)
	while y < float(o.r):
		var q: Vector2 = o.pos + Vector2(0, y + 0.25)
		b.box(Vector3(hw * 2.0, 0.14, 0.46), plank.lerp(Color("74583a"), fmod(y * 7.3, 1.0)), Vector3(q.x, height_at(q) - 0.06, q.y))
		y += 0.5
	for side in [-1.0, 1.0]:
		var yy := -float(o.r) + 0.3
		while yy <= float(o.r):
			var q: Vector2 = o.pos + Vector2(side * hw, yy)
			var h := height_at(q)
			b.box(Vector3(0.14, 1.0, 0.14), wood, Vector3(q.x, h + 0.45, q.y))
			yy += 1.6
		var m: Vector2 = o.pos + Vector2(side * hw, 0)
		b.box(Vector3(0.1, 0.1, float(o.r) * 2.0), wood, Vector3(m.x, height_at(m) + 0.9, m.y))
		for k in [-0.45, 0.45]:
			var pq: Vector2 = o.pos + Vector2(side * (hw - 0.3), float(river.r) * k * 2.0)
			var top := height_at(pq)
			b.cylinder(0.2, 2.4, Color("4e3520"), Vector3(pq.x, top - 1.2, pq.y), -1.0, 6)


# --- mury: wspólny renderer (pole, tabor, oblężenie) ---

## Dodaje mury do pola i je rysuje. Wpisy bez id dostają własne (od 1000, żeby nie
## gryzły się z id nadanymi przez oblężenie). Gdy symulacja jest już podpięta, dostaje nowy zestaw.
func add_walls(new_walls: Array) -> void:
	var kinds: Dictionary = _cfg.get("walls", {}).get("kinds", {})
	var b := MeshBuilder.new()
	for w in new_walls:
		if int(w.get("id", -1)) < 0:
			w["id"] = _next_wall_id
			_next_wall_id += 1
		var k: Dictionary = kinds.get(str(w.get("kind", "stone")), {})
		if not w.has("thick"):
			w["thick"] = float(k.get("thick", 0.6))
		if not w.has("height"):
			w["height"] = float(k.get("height", 2.0))
		walls.append(w)
		if float(w.get("hp", 0.0)) > 0.0 and not w.get("broken", false):
			var bi := MeshBuilder.new()
			_wall_mesh(bi, w, false)
			var wr := MeshBuilder.new()
			_wall_mesh(wr, w, true)
			var n1 := bi.instance()
			add_child(n1)
			var n2 := wr.instance()
			n2.visible = false
			add_child(n2)
			_breakables.append([w, n1, n2])
		else:
			_wall_mesh(b, w, w.get("broken", false))
	if not b.is_empty():
		add_child(b.instance())
	if _sim != null:
		_sim.set_walls(walls)


## Podpina symulację: rzeźba terenu (przewaga wzniesień), mury, a przy kozakach tabor wokół ich wojska.
func attach_sim(p_sim, enemy_faction: String, rng: RandomNumberGenerator) -> void:
	var tl: Dictionary = _cfg.get("terrain_layouts", {}).get("tabor", {})
	var has_gate := walls.any(func(w): return w.get("gate", false))
	if layout_features and _bmap.is_empty() and not has_gate and (tl.get("factions", []) as Array).has(enemy_faction) and rng.randf() < float(tl.get("chance", 0.0)):
		add_walls(_tabor(p_sim))
	_sim = p_sim
	p_sim.set_heights(height_at)
	if not _bmap.is_empty():
		var bm: Dictionary = _cfg.get("battle_maps", {})
		var mc: Dictionary = bm.get(_bmap.kind, {})
		p_sim.cav_mult = float(mc.get("cav_mult", 1.0))
		p_sim.slope_k = float(mc.get("slope_k", 0.0))
		paths = BattlePaths.new(bm)
		paths.build(walls, half_w, half_d, Vector2(0, float(_cfg.field.deploy_gap) * 0.5 + 10.0))
		p_sim.terrain.paths = paths
	p_sim.set_walls(walls)


## Tabor: wozy spięte w ośmiobok wokół żołnierzy wroga, z przerwami na wypady.
func _tabor(p_sim) -> Array:
	var tc: Dictionary = _cfg.get("walls", {}).get("tabor", {})
	var bb := Rect2()
	var first := true
	for u in p_sim.units:
		if u.side != 1 or not u.alive():
			continue
		if first:
			bb = Rect2(u.pos, Vector2.ZERO)
			first = false
		else:
			bb = bb.expand(u.pos)
	if first:
		return []
	bb = bb.grow(float(tc.get("margin", 5.0)))
	bb = bb.intersection(Rect2(Vector2(-half_w + 3.0, -half_d + 3.0), Vector2(half_w * 2.0 - 6.0, half_d * 2.0 - 6.0)))
	var ch := minf(float(tc.get("chamfer", 7.0)), minf(bb.size.x, bb.size.y) * 0.3)
	var x0 := bb.position.x
	var x1 := bb.end.x
	var y0 := bb.position.y
	var y1 := bb.end.y
	# od frontu (y1, strona gracza) w prawo, dookoła
	var poly := [Vector2(x0 + ch, y1), Vector2(x1 - ch, y1), Vector2(x1, y1 - ch), Vector2(x1, y0 + ch),
		Vector2(x1 - ch, y0), Vector2(x0 + ch, y0), Vector2(x0, y0 + ch), Vector2(x0, y1 - ch)]
	var gap := float(tc.get("gap", 5.0))
	var wl := float(tc.get("wagon_len", 4.2))
	var hp := float(_cfg.get("walls", {}).get("kinds", {}).get("wagon", {}).get("hp", 150.0))
	var out := []
	for e in poly.size():
		var a: Vector2 = poly[e]
		var b: Vector2 = poly[(e + 1) % poly.size()]
		var len := a.distance_to(b)
		var gaps := []
		if e == 0:
			var ng := maxi(1, int(len / float(tc.get("gap_every", 40.0))))
			for g in ng:
				gaps.append((g + 0.5) / ng)
		elif e == 2 or e == 6:
			gaps.append(0.5)
		# odcinki między przerwami, każdy pocięty na wozy
		var cuts := [0.0]
		for g in gaps:
			cuts.append(g * len - gap * 0.5)
			cuts.append(g * len + gap * 0.5)
		cuts.append(len)
		var d := (b - a) / len
		for k in range(0, cuts.size(), 2):
			var s0: float = cuts[k]
			var s1: float = cuts[k + 1]
			if s1 - s0 < 1.5:
				continue
			var n := maxi(1, roundi((s1 - s0) / wl))
			for i in n:
				var p0 := a + d * lerpf(s0, s1, float(i) / n)
				var p1 := a + d * lerpf(s0, s1, float(i + 1) / n)
				if _tabor_free(p0, p1):
					out.append(_wall(p0, p1, "wagon", { "hp": hp, "side": 1 }))
	return out


## Wóz nie staje w murze dworu ani w chacie: tam tabor opiera się o zabudowę.
func _tabor_free(p0: Vector2, p1: Vector2) -> bool:
	var m := (p0 + p1) * 0.5
	for w in walls:
		if BattleTerrain.seg_t(p0, p1, w.a, w.b) >= 0.0 or BattleTerrain.seg_dist(m, w.a, w.b) < 2.0:
			return false
	for o in obstacles:
		if o.kind == "hut" and m.distance_to(o.pos) < o.r + 2.0:
			return false
		if o.kind == "river" and BattleSim.polyline_distance(m, o.pts) < o.r + 1.5:
			return false
	return true


func _process(delta: float) -> void:
	if _breakables.is_empty():
		return
	_break_t -= delta
	if _break_t > 0.0:
		return
	_break_t = 0.2
	for e in _breakables:
		if e[0].get("broken", false) and e[1].visible:
			e[1].visible = false
			e[2].visible = true


## Kawałki odcinka co najwyżej `step` m (mur idzie po pochyłości schodkami).
func _pieces(w: Dictionary, step: float) -> Array:
	var a: Vector2 = w.a
	var b: Vector2 = w.b
	var len := a.distance_to(b)
	var n := maxi(1, ceili(len / step))
	var out := []
	for i in n:
		out.append([a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n)])
	return out


static func _yaw_of(d: Vector2) -> float:
	return atan2(d.x, d.y)


func _wall_mesh(b: MeshBuilder, w: Dictionary, wreck: bool) -> void:
	if w.get("nodraw", false):
		return   # rysuje je MapProps
	if w.get("gate", false):
		_gate_mesh(b, w, wreck)
		return
	match str(w.get("kind", "stone")):
		"stone": _stone_mesh(b, w)
		"palisade": _palisade_mesh(b, w)
		"fence": _fence_mesh(b, w)
		"hedge": _hedge_mesh(b, w)
		"earthwork": _earth_mesh(b, w)
		"wagon": _wagon_mesh(b, w, wreck)
		_: _stone_mesh(b, w)


func _stone_mesh(b: MeshBuilder, w: Dictionary) -> void:
	var H: float = w.height
	var th: float = w.thick
	var yaw := _yaw_of(w.b - w.a)
	var crenel := H >= 3.0
	var seed := int(absf(w.a.x * 13.0 + w.a.y * 7.0))
	for pc in _pieces(w, 2.4):
		var m: Vector2 = (pc[0] + pc[1]) * 0.5
		var pl: float = pc[0].distance_to(pc[1]) + 0.04
		var h := height_at(m)
		seed += 1
		var plaster := Color("d6cfbd").lerp(Color("c4bba6"), float(seed % 5) / 5.0)
		b.box(Vector3(th + 0.14, 0.6, pl), Color("8d8676"), Vector3(m.x, h - 0.05, m.y), yaw)
		b.box(Vector3(th, H + 0.5, pl), plaster, Vector3(m.x, h + (H + 0.5) * 0.5 - 0.5, m.y), yaw)
		if crenel:
			b.box(Vector3(th + 0.2, 0.25, pl), Color("a39b88"), Vector3(m.x, h + H + 0.12, m.y), yaw)
			var dir: Vector2 = (pc[1] - pc[0]).normalized()
			b.box(Vector3(th + 0.2, 0.7, pl * 0.45), Color("b8af9a"), Vector3(m.x - dir.x * pl * 0.22, h + H + 0.6, m.y - dir.y * pl * 0.22), yaw)
		else:
			b.prism(Vector3(th + 0.3, 0.38, pl), Color("8c4a34"), Vector3(m.x, h + H + 0.19, m.y), yaw)
	for e in [w.a, w.b]:
		var h := height_at(e)
		b.box(Vector3(th + 0.35, H + 0.85, th + 0.35), Color("cbc3ae"), Vector3(e.x, h + (H + 0.85) * 0.5 - 0.5, e.y), yaw)
		b.cone((th + 0.4) * 0.72, 0.5, Color("7a4030"), Vector3(e.x, h + H + 0.6, e.y), 4)


func _palisade_mesh(b: MeshBuilder, w: Dictionary) -> void:
	var H: float = w.height
	var a: Vector2 = w.a
	var d: Vector2 = w.b - w.a
	var len := d.length()
	var n := maxi(2, int(len / 0.38))
	for i in n + 1:
		var q := a + d * (float(i) / n)
		var h := height_at(q)
		var hh := H * (0.92 + 0.12 * sin(i * 2.3))
		var col := Color("6e5233").lerp(Color("8a6a44"), 0.5 + 0.5 * sin(i * 1.7))
		b.cylinder(0.18, hh + 0.4, col, Vector3(q.x, h + hh * 0.5 - 0.2, q.y), -1.0, 5)
		b.cone(0.18, 0.45, col.darkened(0.1), Vector3(q.x, h + hh + 0.2, q.y), 5)
	var yaw := _yaw_of(d)
	for pc in _pieces(w, 3.0):
		var m: Vector2 = (pc[0] + pc[1]) * 0.5
		b.box(Vector3(0.5, 0.18, pc[0].distance_to(pc[1])), Color("5a4128"), Vector3(m.x, height_at(m) + H * 0.65, m.y), yaw)


func _fence_mesh(b: MeshBuilder, w: Dictionary) -> void:
	var yaw := _yaw_of(w.b - w.a)
	var wattle: bool = w.get("style", "") == "wattle"
	for pc in _pieces(w, 1.7):
		var m: Vector2 = (pc[0] + pc[1]) * 0.5
		var pl: float = pc[0].distance_to(pc[1])
		var h := height_at(m)
		var p0: Vector2 = pc[0]
		b.box(Vector3(0.1, 1.25, 0.1), Color("5e4228"), Vector3(p0.x, height_at(p0) + 0.5, p0.y))
		if wattle:
			b.box(Vector3(0.12, 0.85, pl), Color("7a6038"), Vector3(m.x, h + 0.45, m.y), yaw)
			b.box(Vector3(0.16, 0.08, pl), Color("5e4a2c"), Vector3(m.x, h + 0.88, m.y), yaw)
		else:
			for y in [0.45, 0.9]:
				b.box(Vector3(0.07, 0.09, pl + 0.1), Color("7a5a36"), Vector3(m.x, h + y, m.y), yaw)
	var e: Vector2 = w.b
	b.box(Vector3(0.1, 1.25, 0.1), Color("5e4228"), Vector3(e.x, height_at(e) + 0.5, e.y))


func _hedge_mesh(b: MeshBuilder, w: Dictionary) -> void:
	var a: Vector2 = w.a
	var d: Vector2 = w.b - w.a
	var len := d.length()
	var n := maxi(2, int(len / 0.85))
	var H: float = w.height
	for i in n + 1:
		var q := a + d * (float(i) / n)
		var h := height_at(q)
		var k := 0.5 + 0.5 * sin(i * 2.1 + a.x)
		var g := Color("2f5226").lerp(Color("47702f"), k)
		b.sphere(0.72 + 0.18 * k, g, Vector3(q.x, h + H * 0.42, q.y), 7, 0.95)
		if i % 2 == 0:
			var top := g.lightened(0.08)
			if i % 18 == 6:
				top = Color("c9cdb0")   # kwitnący głóg
			b.sphere(0.5, top, Vector3(q.x, h + H * 0.8, q.y), 6, 0.85)


func _earth_mesh(b: MeshBuilder, w: Dictionary) -> void:
	var H: float = w.height
	var th: float = w.thick
	var d: Vector2 = w.b - w.a
	var yaw := _yaw_of(d)
	var out: Vector2 = w.get("out", d.orthogonal().normalized())
	var lx := Vector2(cos(yaw), -sin(yaw))
	var sgn := signf(out.dot(lx))
	for pc in _pieces(w, 2.6):
		var m: Vector2 = (pc[0] + pc[1]) * 0.5
		var pl: float = pc[0].distance_to(pc[1]) + 0.5
		var h := height_at(m)
		# wał: szeroka podstawa, pochyłe stoki, wąska korona
		b.prism(Vector3(th * 1.5, H + 0.4, pl), Color("7d6c44"), Vector3(m.x, h + (H + 0.4) * 0.5 - 0.4, m.y), yaw)
		b.box(Vector3(th * 0.35, 0.12, pl), Color("6f7a3e"), Vector3(m.x, h + H - 0.25, m.y), yaw)
		var dq: Vector2 = m + out * (th * 0.75 + 0.7)
		b.box(Vector3(0.9, 0.05, pl), Color("66573a"), Vector3(dq.x, height_at(dq) + 0.01, dq.y), yaw)
	# częstokół wbity w zewnętrzny stok
	var len := d.length()
	var n := int(len / 0.9)
	for i in n:
		var q: Vector2 = w.a + d * ((i + 0.5) / n) + out * th * 0.4
		var stake := BoxMesh.new()
		stake.size = Vector3(0.08, 1.4, 0.08)
		b.add(stake, Color("6b4a2b"), Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -0.9 * sgn), Vector3(q.x, height_at(q) + H * 0.45, q.y)))


var _wheel_mesh: CylinderMesh


func _wheel(b: MeshBuilder, pos: Vector3, yaw: float, flat := false) -> void:
	if _wheel_mesh == null:
		_wheel_mesh = CylinderMesh.new()
		_wheel_mesh.top_radius = 0.55
		_wheel_mesh.bottom_radius = 0.55
		_wheel_mesh.height = 0.12
		_wheel_mesh.radial_segments = 10
		_wheel_mesh.rings = 1
	var basis := Basis(Vector3.UP, yaw) if flat else Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5)
	b.add(_wheel_mesh, Color("4a3420"), Transform3D(basis, pos))


## Wóz taboru (rozbity: przewrócona skrzynia i koła w trawie).
func _wagon_mesh(b: MeshBuilder, w: Dictionary, wreck: bool) -> void:
	var d: Vector2 = w.b - w.a
	var L := d.length()
	var dir := d / maxf(L, 0.01)
	var yaw := _yaw_of(d)
	var m: Vector2 = (w.a + w.b) * 0.5
	var h := height_at(m)
	var across := Vector2(dir.y, -dir.x)
	var body := Color("7a5a36").lerp(Color("5e4630"), float(int(w.id) % 3) / 3.0)
	if wreck:
		var box := BoxMesh.new()
		box.size = Vector3(1.25, 0.55, L - 0.6)
		b.add(box, body.darkened(0.3), Transform3D(Basis(Vector3.UP, yaw + 0.25) * Basis(Vector3.BACK, 1.1), Vector3(m.x, h + 0.45, m.y)))
		for k in [-1.0, 1.0]:
			var q: Vector2 = m + dir * k * (L * 0.3) + across * 1.3
			_wheel(b, Vector3(q.x, height_at(q) + 0.06, q.y), yaw, true)
		b.box(Vector3(0.12, 0.08, 2.2), body.darkened(0.2), Vector3(m.x - across.x, h + 0.05, m.y - across.y), yaw + 0.7)
		return
	b.box(Vector3(1.25, 0.18, L - 0.5), body, Vector3(m.x, h + 0.85, m.y), yaw)
	for k in [-1.0, 1.0]:
		var sq: Vector2 = m + across * 0.62 * k
		b.box(Vector3(0.07, 0.55, L - 0.5), body.lightened(0.08), Vector3(sq.x, h + 1.2, sq.y), yaw)
		for e in [-1.0, 1.0]:
			var wq: Vector2 = m + dir * e * (L * 0.5 - 0.95) + across * 0.74 * k
			_wheel(b, Vector3(wq.x, h + 0.55, wq.y), yaw)
	match int(w.id) % 3:
		0:
			b.sphere(1.0, Color("c8a85a"), Vector3(m.x, h + 1.4, m.y), 7, 0.55)   # siano
		1:
			for e in [-0.25, 0.25]:
				var q: Vector2 = m + dir * e * L
				b.cylinder(0.35, 0.75, Color("6e4e30"), Vector3(q.x, h + 1.33, q.y), -1.0, 8)   # beczki
		_:
			b.box(Vector3(1.1, 0.5, L * 0.55), Color("b8a888"), Vector3(m.x, h + 1.2, m.y), yaw)   # wory pod płótnem
	# dyszel podparty o następny wóz
	var sh := m + dir * (L * 0.5 + 0.2)
	b.box(Vector3(0.09, 0.09, 1.4), Color("4e3520"), Vector3(sh.x, h + 0.55, sh.y), yaw)


## Brama w murze/palisadzie: dwa skrzydła na słupach (rozbita: deski na ziemi).
func _gate_mesh(b: MeshBuilder, w: Dictionary, wreck: bool) -> void:
	var H: float = w.height
	var d: Vector2 = w.b - w.a
	var L := d.length()
	var yaw := _yaw_of(d)
	var stone: bool = str(w.get("kind", "")) == "stone"
	for e in [w.a, w.b]:
		var h := height_at(e)
		if stone:
			b.box(Vector3(1.3, H + 1.6, 1.3), Color("cbc3ae"), Vector3(e.x, h + (H + 1.6) * 0.5 - 0.4, e.y), yaw)
			b.cone(1.0, 0.9, Color("7a4030"), Vector3(e.x, h + H + 1.65, e.y), 4)
		else:
			b.cylinder(0.3, H + 1.4, Color("5a4128"), Vector3(e.x, h + (H + 1.4) * 0.5 - 0.3, e.y), -1.0, 6)
	var m: Vector2 = (w.a + w.b) * 0.5
	var h := height_at(m)
	if wreck:
		for k in [-1.0, 1.0]:
			var q: Vector2 = m + d.normalized() * k * L * 0.22 + d.orthogonal().normalized() * 1.2 * k
			var leaf := BoxMesh.new()
			leaf.size = Vector3(0.18, L * 0.45, H * 0.8)
			b.add(leaf, Color("4e3520"), Transform3D(Basis(Vector3.UP, yaw + 0.3 * k) * Basis(Vector3.BACK, PI * 0.5), Vector3(q.x, h + 0.12, q.y)))
		return
	for k in [-1.0, 1.0]:
		var q: Vector2 = m + d.normalized() * k * L * 0.25
		b.box(Vector3(0.22, H * 0.9, L * 0.48), Color("6b4a2b"), Vector3(q.x, h + H * 0.45, q.y), yaw)
		for y in [0.25, 0.7]:
			b.box(Vector3(0.26, 0.12, L * 0.48), Color("2e2a26"), Vector3(q.x, h + H * y, q.y), yaw)
	if stone:
		b.box(Vector3(1.0, 0.6, L + 1.2), Color("cbc3ae"), Vector3(m.x, h + H + 0.9, m.y), yaw)


# --- budynki i drobiazgi budowli ---

## Dwór szlachecki: bielone ściany, wysoki łamany dach, ganek z kolumnami.
func _manor_house(b: MeshBuilder, p: Vector3, rot: float) -> void:
	var f := Vector3(sin(rot), 0, cos(rot))
	var r := Vector3(cos(rot), 0, -sin(rot))
	b.box(Vector3(9.0, 0.5, 5.6), Color("8d8676"), p + Vector3(0, 0.15, 0), rot)
	b.box(Vector3(8.6, 3.0, 5.2), Color("e8e2d2"), p + Vector3(0, 1.8, 0), rot)
	b.box(Vector3(9.3, 0.2, 5.9), Color("4e4036"), p + Vector3(0, 3.35, 0), rot)
	b.prism(Vector3(6.4, 3.6, 9.6), Color("5a4636"), p + Vector3(0, 5.25, 0), rot + PI * 0.5)
	for k in [-2.4, 2.4]:
		b.box(Vector3(0.6, 1.6, 0.6), Color("b0a898"), p + r * k + Vector3(0, 6.3, 0), rot)
	# ganek: dwie pary kolumn i trójkątny szczyt
	for k in [-1.2, -0.6, 0.6, 1.2]:
		b.cylinder(0.16, 2.9, Color("f0ece0"), p + f * 3.6 + r * k + Vector3(0, 1.75, 0), -1.0, 8)
	b.box(Vector3(3.2, 0.25, 1.6), Color("e0d8c6"), p + f * 3.3 + Vector3(0, 3.3, 0), rot)
	b.prism(Vector3(3.2, 1.1, 1.8), Color("5a4a3c"), p + f * 3.3 + Vector3(0, 3.95, 0), rot)
	b.box(Vector3(1.0, 1.9, 0.1), Color("4e3520"), p + f * 2.62 + Vector3(0, 1.25, 0), rot)
	for k in [-3.2, -1.9, 1.9, 3.2]:
		b.box(Vector3(0.75, 1.0, 0.08), Color("2a3a4a"), p + f * 2.62 + r * k + Vector3(0, 2.0, 0), rot)
	b.box(Vector3(2.4, 0.3, 1.2), Color("8d8676"), p + f * 3.8 + Vector3(0, 0.15, 0), rot)


## Spichlerz: drewniany, na podmurówce, z podcieniem.
func _granary(b: MeshBuilder, p: Vector3, rot: float) -> void:
	b.box(Vector3(3.6, 0.6, 3.0), Color("8d8676"), p + Vector3(0, 0.3, 0), rot)
	b.box(Vector3(3.4, 2.2, 2.8), Color("8a6440"), p + Vector3(0, 1.7, 0), rot)
	b.prism(Vector3(4.2, 1.8, 3.6), Color("5a4a3c"), p + Vector3(0, 3.7, 0), rot)


## Murowany kościół: nawa, prezbiterium i wieża z hełmem.
func _stone_church(b: MeshBuilder, p: Vector3, rot: float) -> void:
	var f := Vector3(sin(rot), 0, cos(rot))
	b.box(Vector3(5.2, 5.0, 8.4), Color("e4dccb"), p + Vector3(0, 2.5, 0), rot)
	b.prism(Vector3(5.8, 2.8, 8.8), Color("8c4a34"), p + Vector3(0, 6.4, 0), rot + PI * 0.5)
	b.box(Vector3(3.6, 4.2, 3.0), Color("e4dccb"), p + Vector3(0, 2.1, 0) - f * 5.4, rot)
	b.prism(Vector3(4.0, 2.0, 3.4), Color("8c4a34"), p + Vector3(0, 5.2, 0) - f * 5.4, rot + PI * 0.5)
	b.box(Vector3(3.0, 9.0, 3.0), Color("ddd4c2"), p + Vector3(0, 4.5, 0) + f * 5.0, rot)
	b.sphere(1.4, Color("3d5a4a"), p + Vector3(0, 9.9, 0) + f * 5.0, 8, 0.9)
	b.cone(0.7, 2.4, Color("3d5a4a"), p + Vector3(0, 11.6, 0) + f * 5.0, 8)
	b.box(Vector3(0.1, 1.2, 0.1), Color("d9c27a"), p + Vector3(0, 13.2, 0) + f * 5.0)
	b.box(Vector3(0.6, 0.1, 0.1), Color("d9c27a"), p + Vector3(0, 13.4, 0) + f * 5.0, rot)
	b.box(Vector3(1.3, 2.4, 0.1), Color("4e3520"), p + Vector3(0, 1.2, 0) + f * 6.52, rot)
	for k in [-1.6, 1.6]:
		b.box(Vector3(0.1, 1.8, 0.8), Color("2a3a4a"), p + Vector3(cos(rot), 0, -sin(rot)) * (2.62 * signf(k)) + Vector3(0, 3.0, 0) + f * k, rot)


## Drobiazgi budowli (lipy, krzyże, studnia, siano, kosze szańcowe, chorągiewka).
func _decor_props(b: MeshBuilder, trees: MeshBuilder, rng: RandomNumberGenerator) -> void:
	for dd in _decor:
		var q: Vector2 = dd.pos
		var h := height_at(q)
		var p := Vector3(q.x, h, q.y)
		match dd.kind:
			"lime":
				trees.cylinder(0.3, 3.2, Color("4e3520"), p + Vector3(0, 1.5, 0), 0.2, 6)
				var leaf := Color("4f7a34").lerp(Color("6a8f3c"), rng.randf())
				trees.sphere(2.4, leaf, p + Vector3(0, 4.6, 0), 8, 0.9)
				trees.sphere(1.6, leaf.lightened(0.07), p + Vector3(0.7, 5.8, 0.4), 7, 0.85)
			"cross":
				var rot: float = dd.get("rot", 0.0)
				b.box(Vector3(0.1, 1.2, 0.1), Color("4e3520"), p + Vector3(0, 0.6, 0))
				b.box(Vector3(0.6, 0.1, 0.1), Color("4e3520"), p + Vector3(0, 0.9, 0), rot)
				b.box(Vector3(0.6, 0.12, 1.4), Color("6f7a40").darkened(0.15), p + Vector3(0, 0.04, 0), rot)
			"well":
				b.cylinder(0.7, 0.8, Color("8a8579"), p + Vector3(0, 0.4, 0), -1.0, 10)
				b.box(Vector3(0.14, 3.2, 0.14), Color("6b4a2b"), p + Vector3(1.0, 1.6, 0))
				b.box(Vector3(4.0, 0.1, 0.1), Color("6b4a2b"), p + Vector3(0.6, 3.0, 0))
			"hay":
				b.cone(1.3, 2.4, Color("c8a85a"), p + Vector3(0, 1.2, 0), 9)
				b.box(Vector3(0.08, 2.9, 0.08), Color("6b4a2b"), p + Vector3(0, 1.45, 0))
			"gabions":
				for k in 3:
					b.cylinder(0.55, 1.2, Color("7a6a45"), p + Vector3(k * 1.15 - 1.15, 0.6, 0), -1.0, 8)
					b.cylinder(0.58, 0.12, Color("5e4a2c"), p + Vector3(k * 1.15 - 1.15, 1.15, 0), -1.0, 8)
			"flag":
				b.box(Vector3(0.1, 5.0, 0.1), Color("5a4128"), p + Vector3(0, 2.5, 0))
				b.box(Vector3(1.6, 0.9, 0.04), Color("d8d0b8"), p + Vector3(0.85, 4.4, 0))
