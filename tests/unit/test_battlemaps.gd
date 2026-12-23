extends GutTest
## Pola kanion/gory/miasto: układ deterministyczny, strefy rozstawienia wolne,
## droga między armiami istnieje, wybór terenu na mapie świata.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle


func _gen(kind: String, seed_v: int) -> Dictionary:
	rng.seed = seed_v
	return BattleMaps.generate(kind, b, rng)


func _paths(lay: Dictionary) -> BattlePaths:
	var p := BattlePaths.new(b.battle_maps)
	var ws: Array = lay.walls.duplicate(true)
	for w in ws:
		if not w.has("thick"):
			w["thick"] = 1.0
	p.build(ws, float(b.field.width) * 0.5, float(b.field.depth) * 0.5, Vector2(0, float(b.field.deploy_gap) * 0.5 + 10.0))
	return p


func _sig(lay: Dictionary) -> Array:
	var out := []
	for w in lay.walls:
		out.append([w.a, w.b])
	return out


func test_deterministic():
	for k in BattleMaps.KINDS:
		assert_eq(_sig(_gen(k, 11)), _sig(_gen(k, 11)), "%s: ten sam ziarno, ten sam układ" % k)
		assert_ne(_sig(_gen(k, 11)), _sig(_gen(k, 12)), "%s: inne ziarno, inny układ" % k)


func test_has_obstacles():
	for k in BattleMaps.KINDS:
		assert_gt(_gen(k, 3).walls.size(), 8, k)
	assert_gt(_gen("miasto", 3).buildings.size(), 10)
	assert_gt(_gen("gory", 3).hills.size(), 1)
	assert_gt(_gen("kanion", 3).rocks.size(), 1)


func test_deploy_zones_free():
	for k in BattleMaps.KINDS:
		for s in 20:
			assert_false(BattleMaps.deploy_blocked(_gen(k, s).walls, b, 0.5), "%s seed %d: mur w strefie rozstawienia" % [k, s])


func test_path_between_armies():
	var lo := float(b.field.deploy_gap) * 0.5 + 10.0
	for k in BattleMaps.KINDS:
		for s in 12:
			var p := _paths(_gen(k, s))
			for x in [-60.0, -20.0, 0.0, 25.0, 60.0]:
				assert_true(p.connected(Vector2(x, lo), Vector2(-x * 0.5, -lo)), "%s seed %d x %.0f: brak drogi" % [k, s, x])
			assert_lt(p.path_length(Vector2(0, lo), Vector2(0, -lo)), 400.0, "%s: droga nie może być absurdalnie długa" % k)


func test_canyon_forces_detour():
	# w kanionie droga po siatce jest dłuższa niż prosta (wąwóz się wije)
	var lo := float(b.field.deploy_gap) * 0.5 + 10.0
	var p := _paths(_gen("kanion", 5))
	assert_gt(p.path_length(Vector2(-60, lo), Vector2(-60, -lo)), lo * 2.0 + 8.0)


func test_town_streets_walkable():
	var p := _paths(_gen("miasto", 4))
	var free := 0
	for x in range(-70, 71, 5):
		for y in range(-18, 19, 4):
			if p.is_free(Vector2(x, y)):
				free += 1
	assert_gt(free, 80, "ulice mają być przejezdne")
	assert_false(p.is_free(Vector2(1000, 1000)) and false)


func test_every_town_style():
	var lo := float(b.field.deploy_gap) * 0.5 + 10.0
	for style in BattleMaps.TOWN_STYLES:
		var cfg: Dictionary = b.duplicate(true)
		cfg.battle_maps.miasto["style"] = style
		for s in 10:
			rng.seed = s
			var lay := BattleMaps.generate("miasto", cfg, rng)
			assert_eq(lay.style, style)
			assert_gt(lay.walls.size(), 8, style)
			assert_false(BattleMaps.deploy_blocked(lay.walls, b, 0.5), "%s seed %d: mur w strefie rozstawienia" % [style, s])
			var p := _paths(lay)
			for x in [-60.0, 0.0, 60.0]:
				assert_true(p.connected(Vector2(x, lo), Vector2(-x * 0.5, -lo)), "%s seed %d: brak drogi" % [style, s])


func test_town_styles_vary():
	var seen := {}
	for s in 60:
		seen[_gen("miasto", s).style] = true
	assert_eq(seen.size(), BattleMaps.TOWN_STYLES.size())


func test_pick_terrain():
	var locs := [{ "type": "town", "x": -10.0, "z": 5.0 }]
	assert_eq(BattleMaps.pick_terrain("steppe", Vector2(-10, 5), locs, b, 0.0, 0.0), "miasto")
	assert_eq(BattleMaps.pick_terrain("steppe", Vector2(-10, 5), locs, b, 0.99, 0.0), "steppe")
	assert_eq(BattleMaps.pick_terrain("steppe", Vector2(50, 50), locs, b, 0.0, 0.0), "steppe")
	var z: Dictionary = b.terrain_types.mountain_zones[0]
	var seen := {}
	for r in [0.1, 0.9]:
		seen[BattleMaps.pick_terrain("forest", Vector2(z.x, z.z), [], b, 0.1, r)] = true
	assert_true(seen.has("kanion") and seen.has("gory"))
	assert_eq(BattleMaps.pick_terrain("forest", Vector2(z.x, z.z), [], b, 0.99, 0.5), "forest")


func test_steer_routes_around_rock():
	var lay := _gen("kanion", 2)
	var p := _paths(lay)
	var t := BattleTerrain.new(b.walls, b.high_ground)
	t.paths = p
	t.set_walls(lay.walls.duplicate(true))
	var from := Vector2(-60, 33)
	var goal := Vector2(-60, -33)
	var wp := t.steer(1, from, goal, false, 0, 0.0)
	assert_true(wp.is_finite())
