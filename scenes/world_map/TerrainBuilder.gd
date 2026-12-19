class_name TerrainBuilder
extends RefCounted
## Buduje stylizowany teren mapy z prostych siatek: ląd (kolory wierzchołków),
## morze, rzeki i lasy (MultiMesh). Wszystko generowane w kodzie, bez assetów.

const MARGIN := 40.0
const NORTH_GREEN := Color("6f8f4a")
const SOUTH_STEPPE := Color("b9a75e")
const OUTSIDE_TINT := Color(0.72, 0.68, 0.62)
const SEA := Color("2f5f7f")
const RIVER := Color("3f7fa6")
const FOREST := Color("2f5a2c")


static func build(geo: MapGeo, data: Dictionary, avoid: Array[Vector2]) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	root.add_child(_sea(geo))
	root.add_child(_land(geo))
	root.add_child(_rivers(geo))
	root.add_child(_forests(geo, data.get("forests", {}), avoid))
	return root


static func _unshaded_vertex_color() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	return m


static func _sea(geo: MapGeo) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(geo.max_x - geo.min_x + MARGIN * 2, geo.max_z - geo.min_z + MARGIN * 2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = SEA
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = mesh
	mi.position = Vector3((geo.min_x + geo.max_x) * 0.5, -0.05, (geo.min_z + geo.max_z) * 0.5)
	return mi


static func _land(geo: MapGeo) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.06
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := floorf(geo.min_x - MARGIN)
	var z0 := floorf(geo.min_z - MARGIN)
	var x1 := ceilf(geo.max_x + MARGIN)
	var z1 := ceilf(geo.max_z + MARGIN)
	var span := geo.max_z - geo.min_z
	var z := z0
	while z < z1:
		var x := x0
		while x < x1:
			var cx := x + 0.5
			var cz := z + 0.5
			if geo.is_land_geo(cx, cz):
				var t := clampf((cz - geo.min_z) / span, 0.0, 1.0)
				var c := NORTH_GREEN.lerp(SOUTH_STEPPE, smoothstep(0.15, 0.85, t))
				c = c.lightened(noise.get_noise_2d(cx, cz) * 0.12)
				if not geo.in_bounds(cx, cz):
					c *= OUTSIDE_TINT
				st.set_color(c)
				st.add_vertex(Vector3(x, 0, z))
				st.add_vertex(Vector3(x + 1, 0, z))
				st.add_vertex(Vector3(x + 1, 0, z + 1))
				st.add_vertex(Vector3(x, 0, z))
				st.add_vertex(Vector3(x + 1, 0, z + 1))
				st.add_vertex(Vector3(x, 0, z + 1))
			x += 1.0
		z += 1.0
	st.set_material(_unshaded_vertex_color())
	var mi := MeshInstance3D.new()
	mi.name = "Land"
	mi.mesh = st.commit()
	return mi


static func _rivers(geo: MapGeo) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in geo.rivers:
		var pts: PackedVector2Array = r.points
		var half: float = r.width * 0.5
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			# rzeka poszerza się ku ujściu
			var wa := half * lerpf(0.6, 1.4, float(i - 1) / pts.size())
			var wb := half * lerpf(0.6, 1.4, float(i) / pts.size())
			var n := (b - a).orthogonal().normalized()
			var quad := [a + n * wa, a - n * wa, b - n * wb, b + n * wb]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(RIVER)
				st.add_vertex(Vector3(quad[idx].x, 0.03, quad[idx].y))
			# okrągłe złącze, żeby nie było szczelin na zakrętach
			_disc(st, b, wb, 0.03)
	var mat := _unshaded_vertex_color()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Rivers"
	mi.mesh = st.commit()
	return mi


static func _disc(st: SurfaceTool, c: Vector2, r: float, y: float) -> void:
	var seg := 8
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		for p in [c, c + Vector2(cos(a1), sin(a1)) * r, c + Vector2(cos(a0), sin(a0)) * r]:
			st.set_color(RIVER)
			st.add_vertex(Vector3(p.x, y, p.y))


static func _forests(geo: MapGeo, cfg: Dictionary, avoid: Array[Vector2]) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))
	var clusters := int(cfg.get("clusters", 50))
	var per: Array = cfg.get("trees_per_cluster", [6, 14])
	var rad: Array = cfg.get("cluster_radius", [1.0, 3.0])
	var bias := float(cfg.get("north_bias", 0.5))
	var keep := float(cfg.get("keep_away_from_locations", 3.0))
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var attempts := 0
	var made := 0
	while made < clusters and attempts < clusters * 50:
		attempts += 1
		var c := Vector2(rng.randf_range(geo.min_x, geo.max_x), rng.randf_range(geo.min_z, geo.max_z))
		var south := (c.y - geo.min_z) / (geo.max_z - geo.min_z)
		if rng.randf() < south * bias * 1.4 or not geo.is_land(c.x, c.y) or _near(c, avoid, keep):
			continue
		made += 1
		var r := rng.randf_range(rad[0], rad[1])
		for i in rng.randi_range(per[0], per[1]):
			var p := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r
			if not geo.is_land(p.x, p.y) or _near(p, avoid, keep * 0.7):
				continue
			var s := rng.randf_range(0.7, 1.3)
			var basis := Basis.from_scale(Vector3(s, s * rng.randf_range(0.9, 1.4), s))
			transforms.append(Transform3D(basis, Vector3(p.x, 0.55 * basis.y.y, p.y)))
			colors.append(FOREST.lightened(rng.randf_range(-0.15, 0.15)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.4
	cone.height = 1.1
	cone.radial_segments = 6
	cone.rings = 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	cone.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Forests"
	mmi.multimesh = mm
	return mmi


static func _near(p: Vector2, pts: Array[Vector2], d: float) -> bool:
	for q in pts:
		if p.distance_to(q) < d:
			return true
	return false
