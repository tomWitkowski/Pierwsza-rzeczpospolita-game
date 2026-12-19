extends GutTest
## Daleka północ: Dania, Bałtyk, groble przez cieśniny, szlak lądem przez Pomorze, gniazdo.

const NEW_IDS := ["kopenhaga", "elsynor", "roskilde", "odense", "aarhus", "ribe", "aalborg", "skagen", "gniazdo"]

var geo: MapGeo


func before_each():
	geo = MapGeo.new(DataDB.map)


func test_new_locations_exist_and_on_land():
	for id in NEW_IDS:
		var l: Dictionary = DataDB.get_location(id)
		assert_false(l.is_empty(), "brak miejsca " + id)
		assert_true(geo.is_land(l.x, l.z), "miejsce w morzu: " + id)
	assert_eq(DataDB.get_location("gniazdo").type, "nest")


func test_seas_are_water():
	assert_false(geo.is_land(-30, -70), "Bałtyk na północ od Gdańska")
	assert_false(geo.is_land(-115, -60), "Morze Północne na zachód od Jutlandii")
	assert_false(geo.is_land(_ll(56.8, 11.5).x, _ll(56.8, 11.5).y), "Kattegat")
	assert_false(geo.is_land(_ll(54.35, 11.5).x, _ll(54.35, 11.5).y), "Zatoka Meklemburska")


func test_isles_are_land():
	assert_true(geo.is_land(DataDB.get_location("odense").x, DataDB.get_location("odense").z), "Fionia")
	assert_true(geo.is_land(DataDB.get_location("kopenhaga").x, DataDB.get_location("kopenhaga").z), "Zelandia")
	assert_true(geo.is_land(DataDB.get_location("aalborg").x, DataDB.get_location("aalborg").z), "Jutlandia")


func test_straits_have_causeways():
	var mid := _ll(55.52, 9.75)
	assert_true(geo.is_land(mid.x, mid.y), "Mały Bełt")
	var sea := _ll(55.75, 10.6)
	assert_false(geo.is_land(sea.x, sea.y), "poza groblą cieśnina to woda")
	mid = _ll(55.325, 11.0)
	assert_true(geo.is_land(mid.x, mid.y), "Wielki Bełt")
	var f := TerrainField.shared(geo, DataDB.locations.values())
	assert_gt(f.height_at(mid.x, mid.y), TerrainField.WATER_LEVEL, "grobla musi wystawać nad wodę")


func _ll(lat: float, lon: float) -> Vector2:
	return MapGeo.latlon_to_map(lat, lon)


func test_every_new_location_reachable_by_navmesh():
	var nm := NavMeshBuilder.build(geo)
	var map_rid := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map_rid, nm.cell_size)
	NavigationServer3D.map_set_active(map_rid, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map_rid)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var start: Dictionary = DataDB.get_location("lwow")
	var from := Vector3(start.x, 0, start.z)
	for i in 60:
		if NavigationServer3D.map_get_path(map_rid, from, from + Vector3(2, 0, 0), true).size() > 0:
			break
		await get_tree().physics_frame
	for id in NEW_IDS:
		var l: Dictionary = DataDB.get_location(id)
		var to := Vector3(l.x, 0, l.z)
		var path := NavigationServer3D.map_get_path(map_rid, from, to, true)
		assert_gt(path.size(), 1, "brak ścieżki do " + id)
		if path.size() > 0:
			assert_lt(path[path.size() - 1].distance_to(to), 1.0, "ścieżka nie dochodzi do " + id)
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map_rid)


func test_north_road_is_long_and_on_land():
	var roads := Roads.new(DataDB.map, DataDB.locations)
	var longest := 0
	for line in roads.lines:
		longest = maxi(longest, line.size())
		for p in line:
			assert_true(geo.is_land(p.x, p.y), "droga w wodzie: %s" % p)
	assert_gt(longest, 30)
