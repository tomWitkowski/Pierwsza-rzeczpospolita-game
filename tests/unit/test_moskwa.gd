extends GutTest
## Carstwo Moskiewskie: miasta na wschód od Smoleńska aż do Moskwy, gościńce i twierdza stołeczna.

const IDS := ["moskwa", "wiazma", "mozajsk", "rzew", "kaluga", "tula", "briansk", "orzel", "wielkie_luki", "rylsk"]

var geo: MapGeo


func before_each():
	geo = MapGeo.new(DataDB.map)


func test_locations_exist_on_land_in_bounds():
	for id in IDS:
		var l: Dictionary = DataDB.get_location(id)
		assert_false(l.is_empty(), "brak miejsca " + id)
		assert_eq(l.faction, "moskwa", id)
		assert_true(geo.in_bounds(l.x, l.z), "poza mapą: " + id)
		assert_true(geo.is_land(l.x, l.z), "w wodzie: " + id)
	assert_eq(DataDB.get_location("moskwa").type, "city")
	assert_eq(DataDB.get_location("smolensk").faction, "rp")


func test_moscow_position():
	var l: Dictionary = DataDB.get_location("moskwa")
	var real := MapGeo.latlon_to_map(55.75, 37.62)
	assert_lt(Vector2(l.x, l.z).distance_to(real), 1.5)


func _linked(a: String, b: String) -> bool:
	for link in DataDB.map.roads.links:
		var ids := []
		for e in link:
			if e is String:
				ids.append(e)
		for i in range(ids.size() - 1):
			if (ids[i] == a and ids[i + 1] == b) or (ids[i] == b and ids[i + 1] == a):
				return true
	return false


func test_roads_connect_to_network():
	for pair in [["smolensk", "wiazma"], ["wiazma", "mozajsk"], ["mozajsk", "moskwa"], ["siewsk", "briansk"],
			["briansk", "kaluga"], ["kaluga", "moskwa"], ["putywl", "rylsk"], ["witebsk", "wielkie_luki"]]:
		assert_true(_linked(pair[0], pair[1]), "brak drogi %s-%s" % pair)
	# graf połączony: z Lwowa można dojść do Moskwy
	var seen := {"lwow": true}
	var todo := ["lwow"]
	while not todo.is_empty():
		var cur: String = todo.pop_back()
		for link in DataDB.map.roads.links:
			var ids := []
			for e in link:
				if e is String:
					ids.append(e)
			for i in range(ids.size() - 1):
				for pr in [[ids[i], ids[i + 1]], [ids[i + 1], ids[i]]]:
					if pr[0] == cur and not seen.has(pr[1]):
						seen[pr[1]] = true
						todo.append(pr[1])
	for id in IDS:
		assert_true(seen.has(id), "niedostępne drogą: " + id)


func test_moscow_fortress_is_strong():
	var f: Dictionary = DataDB.sieges.fortresses.get("moskwa", {})
	assert_false(f.is_empty())
	assert_eq(int(f.level), 3)
	assert_true(f.units.has("moskwa"))
	for id in f.units.moskwa:
		assert_false(DataDB.get_unit(id).is_empty(), "brak jednostki " + id)


func test_moscow_lord_home():
	var found := false
	for l in DataDB.lords.values():
		if l.faction == "moskwa" and l.home == "moskwa":
			found = true
	assert_true(found)
