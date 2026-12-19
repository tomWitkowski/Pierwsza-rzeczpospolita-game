extends GutTest
## Pole terenu: wysokości, maska, położenie miejsc.

var field: TerrainField


func before_each():
	field = TerrainField.shared(MapGeo.new(DataDB.map), DataDB.locations.values())


func test_locations_on_dry_land_above_water():
	for l in DataDB.locations.values():
		assert_gt(field.height_at(l.x, l.z), TerrainField.WATER_LEVEL, "miejsce pod wodą: " + l.id)


func test_open_sea_is_deep():
	var p := MapGeo.latlon_to_map(45.5, 31.0)
	assert_lt(field.height_at(p.x, p.y), TerrainField.WATER_LEVEL - 0.5)
	p = MapGeo.latlon_to_map(56.0, 19.0)   # środek Bałtyku
	assert_lt(field.height_at(p.x, p.y), TerrainField.WATER_LEVEL - 0.5)


func test_river_bed_below_water():
	# Dniepr między Kijowem a Kaniowem (z dala od miast)
	var p := MapGeo.latlon_to_map(50.1, 31.0)
	assert_lt(field.height_at(p.x, p.y), TerrainField.WATER_LEVEL)


func test_height_matches_mesh_vertices():
	var mesh := field.build_mesh()
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in [0, 777, 12345, verts.size() - 1]:
		var v := verts[i]
		assert_almost_eq(field.height_at(v.x, v.z), v.y, 0.001)


func test_height_interpolates_inside_cells():
	# środek komórki leży na odcinku między dwoma narożnikami przekątnej
	var x := 10.5
	var z := 12.5
	var h := field.height_at(x, z)
	var lo := minf(minf(field.height_at(10, 12), field.height_at(11, 12)), minf(field.height_at(10, 13), field.height_at(11, 13)))
	var hi := maxf(maxf(field.height_at(10, 12), field.height_at(11, 12)), maxf(field.height_at(10, 13), field.height_at(11, 13)))
	assert_between(h, lo - 0.001, hi + 0.001)


func test_mask_texture_matches_extent():
	assert_eq(field.mask.get_width(), int(field.extent.x * TerrainField.MASK_RES))
