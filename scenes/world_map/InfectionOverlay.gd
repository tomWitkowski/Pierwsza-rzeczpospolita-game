class_name InfectionOverlay
extends Node3D
## Zakażona ziemia Pomiotu: organiczne fioletowo-zielone plamy, kolce i żyły wokół miejsc,
## w których GameState.infection > 0. Trzy MultiMeshe (plamy, kolce, żyły); odświeżane,
## gdy zmieni się poziom zakażenia (WorldMap woła refresh() po upływie dnia i kroku wojny).

var field: TerrainField
var _discs: MultiMeshInstance3D
var _spikes: MultiMeshInstance3D
var _veins: MultiMeshInstance3D
var _signature := ""
var instance_count := 0


func setup(p_field: TerrainField) -> void:
	field = p_field
	name = "InfectionOverlay"
	_discs = _make_mm(_disc_mesh())
	_spikes = _make_mm(_spike_mesh())
	_veins = _make_mm(_vein_mesh())
	refresh()


func _make_mm(mesh: Mesh) -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.emission_enabled = true
	mat.emission = Color("9bd13a")
	mat.emission_energy_multiplier = 0.12
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _disc_mesh() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = 0.05
	m.radial_segments = 9
	m.rings = 1
	return m


func _spike_mesh() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = 0.16
	m.height = 1.0
	m.radial_segments = 5
	m.rings = 1
	return m


func _vein_mesh() -> Mesh:
	var m := BoxMesh.new()
	m.size = Vector3(1.0, 0.05, 0.16)
	return m


## Odbudowuje plamy, jeśli poziomy zakażenia się zmieniły. Zwraca true, gdy przebudowano.
func refresh() -> bool:
	var sig := _make_signature()
	if sig == _signature:
		return false
	_signature = sig
	_rebuild()
	return true


func _make_signature() -> String:
	var parts: Array = []
	var keys: Array = GameState.infection.keys()
	keys.sort()
	for id in keys:
		var lv := float(GameState.infection[id])
		if lv >= float(DataDB.infection_cfg.get("visual", {}).get("min_level", 0.04)) and DataDB.locations.has(id):
			parts.append("%s:%d" % [id, int(round(lv * 20.0))])
	return ",".join(parts)


func _rebuild() -> void:
	var v: Dictionary = DataDB.infection_cfg.get("visual", {})
	var min_lv := float(v.get("min_level", 0.04))
	var col_a := Color.from_string(String(v.get("color_a", "#6b3a7a")), Color("6b3a7a"))
	var col_b := Color.from_string(String(v.get("color_b", "#9bd13a")), Color("9bd13a"))
	var col_d := Color.from_string(String(v.get("color_dark", "#2c1a38")), Color("2c1a38"))
	var discs: Array = []
	var spikes: Array = []
	var veins: Array = []
	for id in GameState.infection:
		var lv := float(GameState.infection[id])
		var loc: Dictionary = DataDB.get_location(String(id))
		if lv < min_lv or loc.is_empty():
			continue
		var c := Vector2(float(loc.x), float(loc.z))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(id))
		var radius := float(v.get("radius_base", 2.2)) + lv * float(v.get("radius_per_level", 6.5))
		var n_blobs := int(v.get("blobs_base", 6)) + int(lv * float(v.get("blobs_per_level", 34)))
		for i in n_blobs:
			var a := rng.randf() * TAU
			var r := radius * pow(rng.randf(), 0.7)
			var p := c + Vector2(cos(a), sin(a)) * r
			if not field.is_dry(p.x, p.y):
				continue
			var s := rng.randf_range(0.45, 1.5) * (0.55 + lv * 0.6) * (1.0 - 0.45 * r / radius)
			var col := col_a.lerp(col_b, rng.randf() * 0.7 * lv).lerp(col_d, rng.randf() * 0.35)
			discs.append([Vector3(p.x, field.height_at(p.x, p.y) + 0.035 + rng.randf() * 0.03, p.y), s, rng.randf() * TAU, col])
		var n_spikes := int(lv * float(v.get("spikes_per_level", 16)))
		for i in n_spikes:
			var a := rng.randf() * TAU
			var r := radius * (0.25 + 0.7 * sqrt(rng.randf())) * 0.9
			var p := c + Vector2(cos(a), sin(a)) * r
			if not field.is_dry(p.x, p.y) or r < 1.1:
				continue
			var h := rng.randf_range(0.5, 1.7) * (0.5 + lv)
			var col := col_a.lerp(col_d, rng.randf() * 0.5).lerp(col_b, rng.randf() * 0.18)
			spikes.append([Vector3(p.x, field.height_at(p.x, p.y) + h * 0.5, p.y), h, Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25)), col])
		var n_veins := int(v.get("veins", 7))
		for i in n_veins:
			var a := TAU * float(i) / float(n_veins) + rng.randf() * 0.4
			var ln := radius * (0.3 + rng.randf() * 0.35) * minf(1.0, 0.3 + lv)
			var mid := c + Vector2(cos(a), sin(a)) * (1.0 + ln * 0.5)
			if not field.is_dry(mid.x, mid.y):
				continue
			var col := col_a.lerp(col_d, 0.3 + rng.randf() * 0.3)
			veins.append([Vector3(mid.x, field.height_at(mid.x, mid.y) + 0.09, mid.y), ln, -a, col])
	_fill(_discs.multimesh, discs, func(e): return Transform3D(Basis.from_euler(Vector3(0, e[2], 0)).scaled(Vector3(e[1], 1.0, e[1] * 0.8)), e[0]))
	_fill(_spikes.multimesh, spikes, func(e): return Transform3D(Basis.from_euler(e[2]).scaled(Vector3(1.0, e[1], 1.0)), e[0]))
	_fill(_veins.multimesh, veins, func(e): return Transform3D(Basis.from_euler(Vector3(0, e[2], 0)).scaled(Vector3(e[1], 1.0, 1.0)), e[0]))
	instance_count = discs.size() + spikes.size() + veins.size()


func _fill(mm: MultiMesh, items: Array, make_xf: Callable) -> void:
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, make_xf.call(items[i]))
		mm.set_instance_color(i, items[i][3])
