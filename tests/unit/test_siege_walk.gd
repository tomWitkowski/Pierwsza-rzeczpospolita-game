extends GutTest
## Pomost na murze i schody: wysokość, wejście tylko schodami, walka na górze.


func _layout(type: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return SiegeLayout.build({ "loc_id": "x", "attacker": "player", "walls": SiegeRules.walls_of(type, DataDB.sieges), "garrison": 40, "type": type }, DataDB.sieges, rng)


func _terrain(l: Dictionary, walk: SiegeWalk) -> BattleTerrain:
	var t := BattleTerrain.new(DataDB.battle.walls, DataDB.battle.get("high_ground", {}))
	var all: Array = l.walls.duplicate(true)
	all.append_array(walk.barriers)
	t.set_walls(all)
	t.walk = walk
	return t


## Pieszy idzie za steer() jak w symulacji; zwraca, gdzie doszedł.
func _go(t: BattleTerrain, from: Vector2, goal: Vector2, mounted := false) -> Vector2:
	var p := from
	for k in 900:
		var wp := t.steer(1, p, goal, mounted, 0, k * 0.1)
		if p.distance_to(goal) < 0.5:
			break
		var n := p + (wp - p).limit_length(0.25)
		p = t.collide(1, 0, p, n, 0.4, mounted, k * 0.1)
	return p


func test_walk_has_stairs_and_height() -> void:
	for type in ["town", "city", "fort"]:
		var w := SiegeWalk.new(_layout(type), DataDB.sieges.battle)
		assert_gt(w.stairs.size(), 0, type)
		for i in w.stairs.size():
			assert_eq(w.height(w.stair_point(i, -1.2)), 0.0, "stopa na ziemi " + type)
			assert_almost_eq(w.height(w.stair_point(i, w.run + 0.5)), w.height_m, 0.01, "szczyt " + type)
		assert_almost_eq(w.height(w.walk_point(0, 10.0)), w.height_m, 0.01)


func test_foot_goes_up_and_down_by_stairs() -> void:
	for type in ["town", "city", "fort"]:
		var l := _layout(type)
		var w := SiegeWalk.new(l, DataDB.sieges.battle)
		var t := _terrain(l, w)
		for f in [0.02, 0.25, 0.5, 0.7, 0.98]:
			var s: float = float(w.chains[0].total) * f
			var top := w.walk_point(0, s)
			var up := _go(t, l.center, top)
			assert_lt(up.distance_to(top), 0.8, "%s: wejście na mur s=%d" % [type, int(s)])
			var down := _go(t, top, l.center)
			assert_lt(down.distance_to(l.center), 0.8, "%s: zejście z muru s=%d" % [type, int(s)])


func test_horse_cannot_climb() -> void:
	var l := _layout("city")
	var w := SiegeWalk.new(l, DataDB.sieges.battle)
	var t := _terrain(l, w)
	var p := _go(t, l.center, w.walk_point(0, 20.0), true)
	assert_eq(w.height(p), 0.0)
	var q := _go(t, w.stair_point(0, -2.0), w.stair_point(0, 4.0), true)
	assert_eq(w.height(q), 0.0, "koń nie wchodzi na schody")


func test_no_melee_between_ground_and_wall() -> void:
	var w := SiegeWalk.new(_layout("city"), DataDB.sieges.battle)
	var top := w.walk_point(0, 40.0)
	var below := w.walk_point(0, 40.0, w.width * 0.5 + 0.6)
	assert_false(w.same_level(top, below))
	assert_true(w.same_level(top, w.walk_point(0, 41.0)))


func test_breach_splits_walk() -> void:
	var l := _layout("city")
	var w := SiegeWalk.new(l, DataDB.sieges.battle, SiegeInside.breach_wall_id(l))
	assert_eq(w.chains.size(), 2)
	for c in 2:
		assert_true(w.stairs.any(func(s): return int(s.chain) == c), "schody po obu stronach wyłomu")
