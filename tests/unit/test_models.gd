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
