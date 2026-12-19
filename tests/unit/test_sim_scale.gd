extends GutTest
## Duże bitwy: siatka przestrzenna, rozsuwanie, podział na oddziały, koniec walki.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle.duplicate(true)
	rng.seed = 5


func _sim(n: int, hero := false) -> BattleSim:
	var sim := BattleSim.new()
	var p := { "czeladz": n / 2, "pancerny": n / 4, "muszkieter": n - n / 2 - n / 4 }
	var e := { "czern": n / 2, "jezdziec_kozacki": n / 4, "kozak_rejestrowy": n - n / 2 - n / 4 }
	sim.setup(p, e, DataDB.units, b, rng, 70, hero)
	return sim


func test_grid_nearest_matches_brute_force():
	var sim := _sim(120)
	for u in sim.units:
		u.pos = Vector2(rng.randf_range(-40, 40), rng.randf_range(-30, 30))
	sim._build_grid()
	for i in 30:
		var u: BattleSim.Unit = sim.units[rng.randi() % sim.units.size()]
		var maxd := rng.randf_range(2.0, 30.0)
		var best: BattleSim.Unit = null
		var bd := maxd
		for e in sim.units:
			if e.side != u.side and e.alive():
				var d: float = u.pos.distance_to(e.pos)
				if d <= bd:
					bd = d
					best = e
		var got: BattleSim.Unit = sim._nearest_enemy(u, maxd)
		if best == null:
			assert_true(got == null)
		else:
			assert_true(got != null)
			assert_almost_eq(u.pos.distance_to(got.pos), bd, 0.001)


func test_grid_collect_matches_brute_force():
	var sim := _sim(100)
	for u in sim.units:
		u.pos = Vector2(rng.randf_range(-30, 30), rng.randf_range(-20, 20))
	sim._build_grid()
	var p := Vector2(3, -2)
	for side in 2:
		var got: Array = sim._collect(side, p, 9.0)
		var want := 0
		for u in sim.units:
			if u.side == side and u.pos.distance_to(p) <= 9.0:
				want += 1
		assert_eq(got.size(), want)


func test_large_army_splits_into_small_squads():
	var sim := _sim(250)
	var max_size := int(b.squad.max_size)
	for sq in sim.squads:
		assert_true(sq.units.size() <= max_size + 1, "oddział %s ma %d ludzi" % [sq.name, sq.units.size()])
	assert_true(sim.enemy_squads().size() >= 6)


func test_deploy_fits_field():
	var sim := _sim(250)
	for sq in sim.squads:
		assert_true(absf(sq.pos.x) <= sim.half_w, "oddział poza polem: %s" % sq.name)
		assert_true(absf(sq.pos.y) <= sim.half_d)


func test_separation_prevents_overlap():
	var sim := _sim(60)
	for u in sim.units:
		u.pos = Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		u.home = u.pos
	for i in 40:
		sim._separate()
	var worst := 0.0
	for i in sim.units.size():
		for j in range(i + 1, sim.units.size()):
			var a: BattleSim.Unit = sim.units[i]
			var c2: BattleSim.Unit = sim.units[j]
			worst = maxf(worst, (a.radius + c2.radius) - a.pos.distance_to(c2.pos))
	assert_true(worst < 0.15, "najgorsze nakładanie %.3f" % worst)


func test_big_battle_ends():
	var sim := _sim(300)
	sim.set_order("all", "charge")
	sim.start_battle()
	var t := 0
	while sim.result == "" and t < 30 * 600:
		sim.step(1.0 / 30.0)
		sim.events.clear()
		t += 1
	assert_ne(sim.result, "", "bitwa 150 na 150 nie skończyła się w 10 minut")
