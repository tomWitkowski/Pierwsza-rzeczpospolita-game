extends GutTest
## Geografia mapy, zegar i nawigacja.

var geo: MapGeo


func before_each():
	geo = MapGeo.new(DataDB.map)


func test_all_locations_on_land():
	for l in DataDB.locations.values():
		assert_true(geo.is_land(l.x, l.z), "miejsce w morzu: " + l.id)


func test_sea_south_of_odessa():
	var p := MapGeo.latlon_to_map(45.5, 31.0)
	assert_false(geo.is_land(p.x, p.y))


func test_crimea_is_land():
	var p := MapGeo.latlon_to_map(45.0, 34.2)
	assert_true(geo.is_land(p.x, p.y))


func test_clock_rolls_over_days():
	var r := MapClock.advance(1, 20.0, 10.0)
	assert_eq(r.day, 2)
	assert_almost_eq(r.hours, 6.0, 0.001)
	assert_eq(r.days_passed, 1)


func test_clock_ignores_negative_time():
	var r := MapClock.advance(3, 5.0, -4.0)
	assert_eq(r.day, 3)
	assert_almost_eq(r.hours, 5.0, 0.001)


func test_game_state_emits_day_passed():
	GameState.new_game()
	var days := []
	var cb := func(d): days.append(d)
	EventBus.day_passed.connect(cb)
	GameState.advance_time(50.0)
	EventBus.day_passed.disconnect(cb)
	assert_eq(days, [2, 3])
	assert_eq(GameState.day, 3)


func test_every_location_reachable_from_start():
	var nm := NavMeshBuilder.build(geo)
	var map_rid := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map_rid, nm.cell_size)
	NavigationServer3D.map_set_active(map_rid, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map_rid)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var start: Dictionary = DataDB.get_location("lwow")
	var from := Vector3(start.x, 0, start.z)
	# serwer nawigacji synchronizuje mapę w kolejnych klatkach fizyki
	for i in 60:
		if NavigationServer3D.map_get_path(map_rid, from, from + Vector3(2, 0, 0), true).size() > 0:
			break
		await get_tree().physics_frame
	for l in DataDB.locations.values():
		var to := Vector3(l.x, 0, l.z)
		var path := NavigationServer3D.map_get_path(map_rid, from, to, true)
		assert_gt(path.size(), 1, "brak ścieżki do " + l.id)
		if path.size() > 0:
			assert_lt(path[path.size() - 1].distance_to(to), 1.0, "ścieżka nie dochodzi do " + l.id)
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map_rid)
