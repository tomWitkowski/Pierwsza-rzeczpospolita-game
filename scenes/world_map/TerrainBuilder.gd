class_name TerrainBuilder
extends RefCounted
## Buduje stylizowany teren mapy: siatkę wzgórz z shaderem, animowaną wodę
## i lasy (sosny i drzewa liściaste przez MultiMesh). Bez zewnętrznych assetów.


static func build(field: TerrainField, data: Dictionary, avoid: Array[Vector2]) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	var noise := _noise_texture(false)
	var waves := _noise_texture(true)
	var bounds := Vector4(field.geo.min_x, field.geo.min_z, field.geo.max_x, field.geo.max_z)

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = field.build_mesh()
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/terrain.gdshader")
	gmat.set_shader_parameter("noise_tex", noise)
	gmat.set_shader_parameter("bounds", bounds)
	var tc: Dictionary = field.geo.terrain
	gmat.set_shader_parameter("cold_range", Vector2(float(tc.get("cold_from_z", -20.0)), float(tc.get("cold_to_z", -75.0))))
	gmat.set_shader_parameter("mask_tex", field.mask_texture)
	gmat.set_shader_parameter("mask_origin", field.origin)
	gmat.set_shader_parameter("mask_size", field.extent)
	ground.material_override = gmat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)

	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = field.extent
	water.mesh = plane
	water.position = Vector3(field.origin.x + field.extent.x * 0.5, TerrainField.WATER_LEVEL, field.origin.y + field.extent.y * 0.5)
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/water.gdshader")
	wmat.set_shader_parameter("mask_tex", field.mask_texture)
	wmat.set_shader_parameter("noise_tex", noise)
	wmat.set_shader_parameter("wave_normal", waves)
	wmat.set_shader_parameter("mask_origin", field.origin)
	wmat.set_shader_parameter("mask_size", field.extent)
	wmat.set_shader_parameter("bounds", bounds)
	water.material_override = wmat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)

	for f in _forests(field, data.get("forests", {}), avoid):
		root.add_child(f)
	var bridges := _bridges(field)
	if bridges != null:
		root.add_child(bridges)
	return root


static func _noise_texture(normal_map: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 31 if normal_map else 5
	n.frequency = 0.02 if normal_map else 0.012
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	t.as_normal_map = normal_map
	t.bump_strength = 4.0
	t.generate_mipmaps = true
	return t


# --- lasy ---

static func _pine_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.cylinder(0.06, 0.35, Color("5b3d24"), Vector3(0, 0.17, 0), -1.0, 5)
	b.cone(0.38, 0.65, Color("2c5a33"), Vector3(0, 0.6, 0), 7)
	b.cone(0.28, 0.55, Color("356a3a"), Vector3(0, 0.95, 0), 7)
	return b.commit()


static func _leafy_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.cylinder(0.07, 0.4, Color("5b3d24"), Vector3(0, 0.2, 0), -1.0, 5)
	b.sphere(0.36, Color("4f7a35"), Vector3(0, 0.62, 0), 7, 0.85)
	b.sphere(0.24, Color("5d8a3d"), Vector3(0.14, 0.82, 0.05), 6, 0.9)
	return b.commit()


static func _forests(field: TerrainField, cfg: Dictionary, avoid: Array[Vector2]) -> Array[MultiMeshInstance3D]:
	var geo := field.geo
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))
	var clusters := int(cfg.get("clusters", 50))
	var per: Array = cfg.get("trees_per_cluster", [6, 14])
	var rad: Array = cfg.get("cluster_radius", [1.0, 3.0])
	var bias := float(cfg.get("north_bias", 0.5))
	var keep := float(cfg.get("keep_away_from_locations", 3.0))
	var pines: Array[Transform3D] = []
	var leafy: Array[Transform3D] = []
	var pine_cols: Array[Color] = []
	var leafy_cols: Array[Color] = []
	var tc: Dictionary = geo.terrain
	var steppe_z := float(tc.get("steppe_from_z", TerrainField.STEPPE_FROM_Z))
	var north_z := float(tc.get("pine_north_z", -30.0))
	# kępy losowe + dodatkowe kępy w strefach leśnych (Polesie, puszcze): [x, z, promień, liczba kęp]
	var centers: Array[Vector2] = []
	var attempts := 0
	while centers.size() < clusters and attempts < clusters * 250:
		attempts += 1
		var c := Vector2(rng.randf_range(geo.min_x, geo.max_x), rng.randf_range(geo.min_z, geo.max_z))
		var south := clampf((c.y - steppe_z) / (geo.max_z - steppe_z), 0.0, 1.0)
		if rng.randf() < south * bias * 1.4 or not field.is_dry(c.x, c.y) or _near(c, avoid, keep):
			continue
		centers.append(c)
	for zn in cfg.get("zones", []):
		var placed := 0
		var tries := 0
		while placed < int(zn[3]) and tries < 400:
			tries += 1
			var c := Vector2(zn[0], zn[1]) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(zn[2])
			if not field.is_dry(c.x, c.y) or _near(c, avoid, keep):
				continue
			centers.append(c)
			placed += 1
	for c in centers:
		var south := clampf((c.y - steppe_z) / (geo.max_z - steppe_z), 0.0, 1.0)
		var r := rng.randf_range(rad[0], rad[1])
		# na północy więcej sosen, na południu drzew liściastych; bagna: olsy (liściaste)
		var pine_share := lerpf(0.75, 0.2, south)
		if c.y < north_z:
			pine_share = lerpf(0.75, 0.93, clampf((north_z - c.y) / 30.0, 0.0, 1.0))
		if field.marsh_at(c.x, c.y) > 0.4:
			pine_share *= 0.45
		for i in rng.randi_range(per[0], per[1]):
			var p := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r
			if not field.is_dry(p.x, p.y) or _near(p, avoid, keep * 0.7):
				continue
			var s := rng.randf_range(0.75, 1.35)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s))
			var xf := Transform3D(basis, Vector3(p.x, field.height_at(p.x, p.y) - 0.03, p.y))
			var tint := Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.25))
			if rng.randf() < pine_share:
				pines.append(xf)
				pine_cols.append(tint)
			else:
				leafy.append(xf)
				leafy_cols.append(tint)
	return [_multimesh(_pine_mesh(), pines, pine_cols, "Pines"), _multimesh(_leafy_mesh(), leafy, leafy_cols, "LeafyTrees")]


## Drewniane mosty na grobli: deski i pale wzdłuż każdego odcinka brodu.
static func _bridges(field: TerrainField) -> MeshInstance3D:
	var geo := field.geo
	if geo.causeways.is_empty():
		return null
	var b := MeshBuilder.new()
	var plank := Color("8a6a40")
	var post := Color("5b3d24")
	for c in geo.causeways:
		var pts: PackedVector2Array = c.points
		var hw: float = c.width * 0.5
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var d := pts[i] - a
			var len := d.length()
			var rot := -atan2(d.y, d.x)
			var mid := a + d * 0.5
			b.box(Vector3(len, 0.06, c.width * 0.55), plank, Vector3(mid.x, field.height_at(mid.x, mid.y) + 0.07, mid.y), rot)
			var n := int(len / 1.2)
			for k in n + 1:
				var q := a + d * (float(k) / maxf(n, 1))
				var side := Vector2(-d.y, d.x).normalized() * hw * 0.5
				for sgn in [-1.0, 1.0]:
					var pp: Vector2 = q + side * sgn
					b.cylinder(0.06, 0.55, post, Vector3(pp.x, field.height_at(pp.x, pp.y) + 0.2, pp.y), -1.0, 5)
	var inst := b.instance()
	inst.name = "Bridges"
	return inst


static func _multimesh(mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color], node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func _near(p: Vector2, pts: Array[Vector2], d: float) -> bool:
	for q in pts:
		if p.distance_to(q) < d:
			return true
	return false
