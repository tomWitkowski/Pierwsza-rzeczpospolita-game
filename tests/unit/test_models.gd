extends GutTest
## Każda jednostka z data/units.json ma niepustą siatkę ciała i broni.


func _unit_ids() -> Array:
	var f := FileAccess.open("res://data/units.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var ids := []
	for u in d.units:
		ids.append(str(u.id))
	return ids


func test_every_unit_has_body_mesh() -> void:
	var ids := _unit_ids()
	assert_gt(ids.size(), 10)
	for uid in ids:
		for mounted in [false, true]:
			var m := UnitModels.body(uid, mounted, Color.RED, Color.WHITE, 0)
			assert_gt(m.get_surface_count(), 0, "ciało %s" % uid)
			assert_gt(m.surface_get_array_len(0), 0, "wierzchołki %s" % uid)


func test_every_unit_has_weapon_mesh() -> void:
	for uid in _unit_ids():
		var kind: String = UnitModels.look(uid)[1]
		var m := UnitModels.weapon(kind)
		assert_gt(m.surface_get_array_len(0), 0, "broń %s" % uid)


func test_variants_and_coats() -> void:
	assert_eq(UnitModels.variant_count("kozak_rejestrowy"), 2)
	assert_eq(UnitModels.variant_count("husarz"), 1)
	assert_lt(UnitModels.coat_for(13), 1.0)


func _human_ids() -> Array:
	var out := []
	for uid in _unit_ids():
		if not MonsterModels.is_monster(uid):
			out.append(uid)
	return out


func test_near_and_far_meshes_exist_and_far_is_lighter() -> void:
	var f := FileAccess.open("res://data/units.json", FileAccess.READ)
	var rides := {}
	for u in JSON.parse_string(f.get_as_text()).units:
		rides[str(u.id)] = bool(u.get("mounted", false))
	for uid in _human_ids():
		for mounted in [rides.get(uid, false)]:
			var near := UnitModels.body(uid, mounted, Color.RED, Color.WHITE, 0, 0)
			var far := UnitModels.body(uid, mounted, Color.RED, Color.WHITE, 0, 1)
			assert_gt(far.surface_get_array_len(0), 0, "daleka %s" % uid)
			var tn := UnitLod.triangles(near)
			var tf := UnitLod.triangles(far)
			assert_lt(tf, tn, "daleka lżejsza %s" % uid)
			assert_lt(tn, 2100 if mounted else 1100, "budżet bliskiej %s" % uid)
			assert_lt(tf, 850 if mounted else 400, "budżet dalekiej %s" % uid)


func test_unknown_unit_ids_fall_back_gracefully() -> void:
	for uid in ["nieznany_wojak", "kozak_cos", "tatar_x", "zbojnik_y", "pikinier_z", ""]:
		var lk := UnitModels.look(uid)
		assert_eq(lk.size(), 4, uid)
		for mounted in [false, true]:
			var m := UnitModels.body(uid, mounted, Color.BLUE, Color.WHITE, 0, 0)
			assert_gt(m.surface_get_array_len(0), 0, uid)
	assert_eq(UnitModels.look("kozak_nowy")[3], "sharo")
	assert_eq(UnitModels.look("bej_jakis")[3], "tatar")


func test_lod_hysteresis() -> void:
	var d := UnitLod.NEAR_DIST
	var h := UnitLod.HYSTERESIS
	# daleka wraca do bliskiej dopiero poniżej D, bliska zostaje do D + h
	assert_true(UnitLod.wants_near(d - 0.1, false))
	assert_false(UnitLod.wants_near(d + 0.1, false))
	assert_true(UnitLod.wants_near(d + h - 0.1, true))
	assert_false(UnitLod.wants_near(d + h + 0.1, true))
	# w pasmie histerezy stan się nie zmienia
	var s := true
	for dist in [d - 1.0, d + 1.0, d + 2.5, d + 1.0, d - 0.5]:
		s = UnitLod.wants_near(dist, s)
		assert_true(s, "stan w pasmie %f" % dist)
	s = false
	for dist in [d + 5.0, d + 1.0, d + 0.2, d + 2.0]:
		s = UnitLod.wants_near(dist, s)
		assert_false(s, "stan w pasmie %f" % dist)


func test_lod_fade_is_gradual_and_complementary() -> void:
	var f := 1.0
	var steps := 0
	while f > 0.0 and steps < 100:
		f = UnitLod.step_fade(f, false, 1.0 / 60.0)
		steps += 1
		assert_lt(steps, 30, "przenikanie trwa ok. 0,3 s")
	assert_between(steps, 17, 20)
	assert_almost_eq(UnitLod.cover(0.3, false) + UnitLod.cover(0.3, true), 1.0, 0.0001)
	assert_eq(UnitLod.step_fade(0.0, true, 10.0), 1.0)


func test_view_culling_margin() -> void:
	var th := tan(deg_to_rad(25.0))
	# prosto przed kamerą: w widoku; za plecami: nie
	assert_true(UnitLod.in_view(Vector3(0, 0, -20), th, 1.78))
	assert_false(UnitLod.in_view(Vector3(0, 0, 30), th, 1.78))
	# tuż za krawędzią ekranu (w zapasie 25%) jeszcze rysowany, daleko poza nie
	var half_w := 20.0 * th * 1.78
	assert_true(UnitLod.in_view(Vector3(half_w * 1.15, 0, -20), th, 1.78))
	assert_false(UnitLod.in_view(Vector3(half_w * 1.6 + 5.0, 0, -20), th, 1.78))
	assert_false(UnitLod.in_view(Vector3(0, 0, -900), th, 1.78))


func test_instance_data_roundtrip() -> void:
	var c := UnitLod.custom(1.5, 0.6, 0.5, 1.2, 0.3, 5, 0.75, true)
	for v in [c.r, c.g, c.b, c.a]:
		assert_lt(absf(v), 2048.0, "dokładne także jako float16")
	var d := UnitLod.decode(c)
	assert_almost_eq(float(d[0]), 1.5, 0.001)
	assert_almost_eq(float(d[1]), 0.6, 0.02)
	assert_almost_eq(float(d[2]), 0.5, 0.02)
	assert_almost_eq(float(d[3]), 1.2, 0.05)
	assert_almost_eq(float(d[4]), 0.3, 0.06)
	assert_eq(int(d[5]), 5)
	assert_true(bool(d[6]))
	assert_almost_eq(float(d[7]), 0.75, 0.001)
	var z := UnitLod.decode(UnitLod.custom(0.0, 0.0, 0.0, 0.0, 0.0, 0, 1.0, false))
	assert_almost_eq(float(z[3]), 0.0, 0.001, "kąt zero dokładnie")
	assert_almost_eq(float(z[7]), 1.0, 0.001)


func test_body_vertex_tags_are_known() -> void:
	# alfa wierzchołka musi dawać znaczniki z umowy shadera
	var known := [20, 19, 17, 16, 14, 12, 10, 8, 6, 4, 3, 2, 8]
	for uid in ["husarz", "kozak_rejestrowy", "lucznik_konny", "czeladz"]:
		var mesh := UnitModels.body(uid, UnitModels.look(uid)[2] or uid == "lucznik_konny", Color.RED, Color.WHITE, 0, 0)
		var cols: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var seen := {}
		for c in cols:
			seen[int(floor(c.a * 20.0 + 0.5))] = true
		for t in seen:
			assert_true(t in known or t == 1, "%s: nieznany znacznik %d" % [uid, t])
