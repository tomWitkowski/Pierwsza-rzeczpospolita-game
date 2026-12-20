extends GutTest
## Teren bitwy: mury, osłona, przewaga wzniesień, omijanie murów, wozy taboru.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle.duplicate(true)
	b.enemy_ai.advance_delay = 9999.0   # wróg stoi, sprawdzamy ruch gracza
	rng.seed = 5


func _w(a: Vector2, bb: Vector2, kind := "stone", extra := {}) -> Dictionary:
	var k: Dictionary = b.walls.kinds[kind]
	var w := { "a": a, "b": bb, "kind": kind, "height": float(k.height), "thick": float(k.thick), "gate": false, "hp": 0.0, "id": -1 }
	w.merge(extra, true)
	return w


func _sim(player: Dictionary, enemy: Dictionary) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, false)
	sim.start_battle()
	return sim


func _run(sim: BattleSim, seconds: float) -> void:
	for i in int(seconds * 30.0):
		sim.step(1.0 / 30.0)
		sim.events.clear()


func test_segment_blocks():
	var walls := [_w(Vector2(0, -5), Vector2(0, 5))]
	assert_false(BattleTerrain.segment_blocks(Vector2(-3, 0), Vector2(3, 0), walls).is_empty())
	assert_true(BattleTerrain.segment_blocks(Vector2(-3, 8), Vector2(3, 8), walls).is_empty())
	# płot nie zatrzymuje piechoty, zatrzymuje (w planowaniu) jazdę
	var fence := [_w(Vector2(0, -5), Vector2(0, 5), "fence")]
	assert_true(BattleTerrain.segment_blocks(Vector2(-3, 0), Vector2(3, 0), fence, false, b.walls).is_empty())
	assert_true(BattleTerrain.blocks(fence[0], true, b.walls, true))
	# rozbity wóz nie zatrzymuje
	var wagon := _w(Vector2(0, -5), Vector2(0, 5), "wagon", { "broken": true })
	assert_true(BattleTerrain.segment_blocks(Vector2(-3, 0), Vector2(3, 0), [wagon]).is_empty())


func test_cover_only_near_target():
	var walls := [_w(Vector2(0, -5), Vector2(0, 5))]
	var cov := float(b.walls.kinds.stone.cover)
	assert_almost_eq(BattleTerrain.cover_between(Vector2(-30, 0), Vector2(1, 0), walls, b.walls), cov, 0.001)
	assert_eq(BattleTerrain.cover_between(Vector2(-30, 0), Vector2(12, 0), walls, b.walls), 0.0, "cel daleko za murem")
	assert_eq(BattleTerrain.cover_between(Vector2(-1, 0), Vector2(30, 0), walls, b.walls), 0.0, "mur przy strzelcu")
	assert_lt(float(b.walls.kinds.fence.cover), cov, "płot słabiej osłania niż mur")


func test_height_bonus():
	assert_almost_eq(BattleTerrain.height_bonus(0.0, b.high_ground), 1.0, 0.0001)
	assert_gt(BattleTerrain.height_bonus(4.0, b.high_ground), 1.1)
	assert_lt(BattleTerrain.height_bonus(-4.0, b.high_ground), 0.9)
	assert_almost_eq(BattleTerrain.height_bonus(50.0, b.high_ground), BattleTerrain.height_bonus(float(b.high_ground.max_dh), b.high_ground), 0.0001)


func test_high_ground_in_sim():
	var sim := _sim({ "muszkieter": 4 }, { "rozbojnik": 4 })
	sim.set_heights(func(p: Vector2) -> float: return 6.0 if p.y > 10.0 else 0.0)
	var u: BattleSim.Unit = sim.player_squads()[0].units[0]
	assert_gt(sim._range_of(u), u.reach * 1.1, "wyżej dalej się strzela")
	assert_gt(sim._terrain_ranged(Vector2(0, 30), Vector2(0, 0)), 1.2)
	assert_lt(sim._terrain_ranged(Vector2(0, 0), Vector2(0, 30)), 0.8)
	var e: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	e.pos = Vector2(0, 0)
	u.pos = Vector2(0, 30)
	var tm := sim._terrain_melee(e, u)
	assert_lt(tm.y, 1.0, "pod górę słabszy impet")


func test_unit_does_not_pass_wall():
	var sim := _sim({ "piechota_lanowa": 12, "pancerny": 6 }, { "rozbojnik": 3 })
	sim.set_walls([_w(Vector2(-120, 10), Vector2(120, 10))])
	for sq in sim.player_squads():
		sim.order_move(sq, Vector2(0, -15))
	_run(sim, 25.0)
	for u in sim.units:
		if u.side == BattleSim.PLAYER and u.alive():
			assert_gt(u.pos.y, 10.0, "żołnierz przeszedł przez mur: %s" % u.pos)


func test_gap_crossing_no_stuck_squads():
	var sim := _sim({ "piechota_lanowa": 12, "pancerny": 6 }, { "rozbojnik": 3 })
	sim.set_walls([_w(Vector2(-120, 10), Vector2(-3, 10)), _w(Vector2(3, 10), Vector2(120, 10))])
	for sq in sim.player_squads():
		sim.order_move(sq, Vector2(25, 0))
	_run(sim, 45.0)
	var total := 0
	var through := 0
	for u in sim.units:
		if u.side == BattleSim.PLAYER and u.alive():
			total += 1
			if u.pos.y < 8.0:
				through += 1
	assert_eq(through, total, "przez przerwę przeszli wszyscy (%d/%d)" % [through, total])


func test_detour_around_wall_end():
	var sim := _sim({ "piechota_lanowa": 10 }, { "rozbojnik": 3 })
	sim.set_walls([_w(Vector2(-18, 14), Vector2(18, 14))])
	var sq: BattleSim.Squad = sim.player_squads()[0]
	sim.order_move(sq, Vector2(0, 2))
	_run(sim, 40.0)
	for u in sq.units:
		assert_lt(u.pos.y, 12.0, "obszedł mur: %s" % u.pos)


func test_leave_walled_yard_through_gate():
	var sim := _sim({ "piechota_lanowa": 8 }, { "rozbojnik": 3 })
	# dziedziniec 20 x 16 wokół oddziału, brama od północy (-y)
	var sq: BattleSim.Squad = sim.player_squads()[0]
	var c := sq.pos
	var walls := [
		_w(c + Vector2(-10, -8), c + Vector2(-2.5, -8)), _w(c + Vector2(2.5, -8), c + Vector2(10, -8)),
		_w(c + Vector2(10, -8), c + Vector2(10, 8)), _w(c + Vector2(10, 8), c + Vector2(-10, 8)),
		_w(c + Vector2(-10, 8), c + Vector2(-10, -8))]
	sim.set_walls(walls)
	sim.order_move(sq, c + Vector2(0, 25))   # za tylnym murem: trzeba wyjść bramą i obejść
	_run(sim, 60.0)
	var out := 0
	for u in sq.units:
		if u.pos.y > c.y + 9.0:
			out += 1
	assert_eq(out, sq.units.size(), "wszyscy wyszli i obeszli dziedziniec")


func test_wagon_hp_and_breaking():
	var sim := _sim({ "piechota_lanowa": 10 }, { "rozbojnik": 4 })
	var e: BattleSim.Squad = sim.enemy_squads()[0]
	var c := e.center()
	var ring := []
	var pts := [c + Vector2(-9, -6), c + Vector2(9, -6), c + Vector2(9, 6), c + Vector2(-9, 6)]
	for i in 4:
		var a: Vector2 = pts[i]
		var bb: Vector2 = pts[(i + 1) % 4]
		var n := 4
		for k in n:
			ring.append(_w(a.lerp(bb, float(k) / n), a.lerp(bb, float(k + 1) / n), "wagon", { "hp": 40.0, "side": BattleSim.ENEMY }))
	sim.set_walls(ring)
	assert_true(sim.terrain.any_breakable)
	# rozbity wóz przestaje zatrzymywać
	var id := int(ring[0].id)
	assert_false(sim.damage_wall(id, 10.0))
	assert_almost_eq(float(ring[0].hp), 30.0, 0.001)
	assert_true(sim.damage_wall(id, 100.0))
	assert_true(ring[0].broken)
	assert_eq(sim.terrain.first_block(ring[0].a.lerp(ring[0].b, 0.5) + Vector2(0, -2), ring[0].a.lerp(ring[0].b, 0.5) + Vector2(0, 2), false, false), -1)
	# piechota gracza rąbie wozy, żeby dojść do wroga
	ring[0].broken = false
	ring[0].hp = 40.0
	sim.set_walls(ring)
	sim.order_attack(sim.player_squads()[0], e)
	_run(sim, 60.0)
	var broken := ring.filter(func(w): return w.get("broken", false)).size()
	assert_gt(broken, 0, "żaden wóz nie padł")


func test_fence_slows_cavalry():
	var sim := _sim({ "pancerny": 4 }, { "rozbojnik": 3 })
	sim.set_walls([_w(Vector2(-120, 10), Vector2(120, 10), "fence")])
	var u: BattleSim.Unit = sim.player_squads()[0].units[0]
	u.pos = Vector2(0, 10.3)
	u.vel = Vector2(0, -u.speed)
	sim._move(u, Vector2(0, -u.speed), 1.0 / 30.0)
	assert_lt(u.vel.length(), u.speed * 0.5, "koń przez płot zwalnia")


func test_field_layouts_generate_walls():
	var kinds := {}
	for variant in ["steppe", "village", "forest"]:
		for s in 4:
			var r := RandomNumberGenerator.new()
			r.seed = 100 + s
			var f := BattleField.new()
			f.build(b, variant, r)
			for w in f.walls:
				kinds[w.kind] = true
				assert_lt(absf(w.a.x), f.half_w + 1.0)
				assert_lt(absf(w.a.y), f.half_d + 1.0)
			f.free()
	assert_true(kinds.has("stone"), "dwory i cmentarze")
	assert_true(kinds.has("fence"), "płoty")
	assert_true(kinds.has("earthwork") or kinds.has("hedge"), "szańce albo żywopłoty")


func test_tabor_for_cossacks():
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var bc := b.duplicate(true)
	bc.terrain_layouts.tabor.chance = 1.0
	var f := BattleField.new()
	f.build(bc, "steppe", r)
	var sim := BattleSim.new()
	sim.setup({ "piechota_lanowa": 10 }, { "molojec": 12, "jezdziec_kozacki": 6 }, DataDB.units, bc, r, 70, false, f.obstacles)
	f.attach_sim(sim, "kozacy", r)
	var wagons := f.walls.filter(func(w): return w.kind == "wagon")
	assert_gt(wagons.size(), 8)
	assert_true(wagons.all(func(w): return float(w.hp) > 0.0 and int(w.side) == BattleSim.ENEMY))
	# wszyscy kozacy w środku taboru: z każdego do daleka na wprost trafia się na wóz albo przerwę
	var blocked := 0
	for u in sim.units:
		if u.side == BattleSim.ENEMY:
			if sim.terrain.first_block(u.pos, u.pos + Vector2(0, 60), false, false) >= 0 or sim.terrain.first_block(u.pos, u.pos + Vector2(0, -60), false, false) >= 0:
				blocked += 1
	assert_gt(blocked, 0)
	assert_eq(sim.walls, f.walls)
	f.free()


func test_enemy_shooters_take_the_hill():
	b.enemy_ai.advance_delay = 0.0
	var sim := _sim({ "piechota_lanowa": 10 }, { "strzelec": 8 })
	var hill := Vector2(9, 12)
	sim.obstacles = [{ "pos": hill, "r": 8.0, "kind": "hill" }]
	sim.set_heights(func(p: Vector2) -> float: return 6.0 * exp(-p.distance_squared_to(hill) / 60.0))
	sim.set_walls([])
	var sq: BattleSim.Squad = sim.enemy_squads()[0]
	var best := INF
	for i in 40 * 30:
		sim.step(1.0 / 30.0)
		sim.events.clear()
		best = minf(best, sq.center().distance_to(hill))
	assert_lt(best, 4.0, "strzelcy wroga weszli na wzgórze")


func test_defenders_hold_behind_wall():
	b.enemy_ai.advance_delay = 0.0
	var sim := _sim({ "piechota_lanowa": 10 }, { "rozbojnik": 8 })
	var sq: BattleSim.Squad = sim.enemy_squads()[0]
	var c := sq.center()
	sim.set_walls([_w(c + Vector2(-25, 3), c + Vector2(25, 3))])   # mur tuż przed wrogiem, od strony gracza
	_run(sim, 6.0)
	assert_eq(sq.order, "hold", "obrońcy zostają za murem")
	assert_lt(sq.center().distance_to(c), 3.0)
