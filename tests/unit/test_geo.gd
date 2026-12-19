extends GutTest
## Geografia: rzut szerokości i długości na mapę, morza, miejsca na lądzie, Dania na północnym zachodzie.

var geo: MapGeo

# nazwa -> [szerokość, długość] rzeczywistych miast
const REAL := {
	"warszawa": [52.23, 21.01], "krakow": [50.06, 19.94], "gdansk": [54.35, 18.65],
	"kijow": [50.45, 30.52], "kopenhaga": [55.68, 12.57],
}


func before_each():
	geo = MapGeo.new(DataDB.map)


func test_projection_keeps_lwow_anchor():
	var p := MapGeo.latlon_to_map(49.84, 24.03)
	assert_almost_eq(p.x, 0.2, 0.01)
	assert_almost_eq(p.y, 7.3, 0.01)


func test_cities_within_15km_of_real_position():
	# odległość względem Lwowa: jedna jednostka mapy ~ 10 km, więc dopuszczamy 1.5 (wyjątek: miasta
	# przesunięte w głąb lądu, by nie stały w wodzie, do 2.5 jednostki)
	for id in REAL:
		var loc: Dictionary = DataDB.get_location(id)
		var real := MapGeo.latlon_to_map(REAL[id][0], REAL[id][1])
		var tol := 2.5 if id in ["kopenhaga", "gdansk"] else 1.5
		assert_lt(Vector2(loc.x, loc.z).distance_to(real), tol, "miasto za daleko od rzeczywistego położenia: " + id)


func test_bounds_cover_the_region():
	for id in ["gdansk", "krolewiec", "warszawa", "smolensk", "putywl", "siewsk", "kaffa", "skagen", "ribe", "polock"]:
		var l: Dictionary = DataDB.get_location(id)
		assert_true(geo.in_bounds(l.x, l.z), "poza granicami mapy: " + id)
	# Odra (zachodnia krawędź), Jutlandia i Półwysep Krymski w granicach
	var odra := MapGeo.latlon_to_map(53.43, 14.55)
	var jutland_w := MapGeo.latlon_to_map(56.0, 8.1)
	assert_true(geo.in_bounds(odra.x, odra.y))
	assert_true(geo.in_bounds(jutland_w.x, jutland_w.y))


func test_all_locations_on_land():
	for l in DataDB.locations.values():
		assert_true(geo.is_land(l.x, l.z), "miejsce w morzu: " + l.id)


func test_seas_are_water():
	var baltic := MapGeo.latlon_to_map(56.0, 19.0)
	var black := MapGeo.latlon_to_map(43.5, 34.0)
	var north_sea := MapGeo.latlon_to_map(56.0, 6.5)
	assert_false(geo.is_land(baltic.x, baltic.y), "środek Bałtyku")
	assert_false(geo.is_land(black.x, black.y), "Morze Czarne")
	assert_false(geo.is_land(north_sea.x, north_sea.y), "Morze Północne")


func test_denmark_is_north_west_of_gdansk():
	var gd: Dictionary = DataDB.get_location("gdansk")
	var kop: Dictionary = DataDB.get_location("kopenhaga")
	assert_lt(kop.x, gd.x - 25.0, "Kopenhaga leży na zachód od Gdańska")
	assert_lt(kop.z, gd.z - 5.0, "Kopenhaga leży na północ od Gdańska")
	var ki: Dictionary = DataDB.get_location("kijow")
	assert_gt(Vector2(kop.x, kop.z).distance_to(Vector2(ki.x, ki.z)), 100.0, "Dania daleko od Kijowa")


func test_marshes_exist_in_polesie():
	assert_gt(geo.marshes.size(), 0)
	var p := MapGeo.latlon_to_map(52.0, 27.0)
	assert_true(geo.is_marsh(p.x, p.y))
	var field := TerrainField.shared(geo, DataDB.locations.values())
	assert_gt(field.marsh_at(p.x, p.y), 0.5)
	var warsaw := MapGeo.latlon_to_map(52.23, 21.01)
	assert_false(geo.is_marsh(warsaw.x, warsaw.y))


func test_major_rivers_present():
	var names := []
	for r in geo.rivers:
		names.append(r.name)
	for n in ["Wisła", "Odra", "Warta", "Bug", "Narew", "Niemen", "Dźwina", "Dniepr", "Dniestr", "Prypeć", "Boh", "Desna"]:
		assert_true(n in names, "brak rzeki " + n)


func test_roads_stay_on_land_and_reach_denmark():
	var roads := Roads.new(DataDB.map, DataDB.locations)
	for line in roads.lines:
		for p in line:
			assert_true(geo.is_land(p.x, p.y), "droga w wodzie: %s" % p)
	var longest := 0
	for line in roads.lines:
		longest = maxi(longest, line.size())
	assert_gt(longest, 40, "długi szlak z Gdańska do Danii")


func test_every_location_has_a_road():
	var roads := Roads.new(DataDB.map, DataDB.locations)
	for l in DataDB.locations.values():
		assert_lt(roads.distance(Vector2(l.x, l.z)), 2.0, "miejsce bez drogi: " + l.id)


func test_old_save_relocates_to_new_map():
	GameState.new_game()
	var d: Dictionary = GameState.to_dict()
	d.erase("map_geo")
	d["current_location"] = "kijow"
	d["party_position"] = [999.0, 0.0, 999.0]
	d["map_parties"] = [{ "id": 1, "name": "Stara banda", "faction": "bandy", "units": {"rozbojnik": 3}, "x": 999.0, "z": 999.0 }]
	GameState.from_dict(d)
	var k: Dictionary = DataDB.get_location("kijow")
	assert_true(is_equal_approx(GameState.party_position.x, float(k.x)))
	assert_eq(GameState.map_parties.size(), 0)
	var d2: Dictionary = GameState.to_dict()
	assert_eq(int(d2.map_geo), GameState.MAP_GEO)
