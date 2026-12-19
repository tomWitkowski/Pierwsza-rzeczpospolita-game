extends GutTest
## Bitwa: wzory, symulacja 3D bez sceny, auto-resolve i skutki bitwy.

var b: Dictionary
var c: Dictionary
var rng: RandomNumberGenerator


func before_each():
	b = DataDB.battle
	c = b.combat
	rng = RandomNumberGenerator.new()
	rng.seed = 7
	GameState.new_game()


func _run(sim: BattleSim, max_seconds := 400.0) -> void:
	var t := 0.0
	while sim.result == "" and t < max_seconds:
		sim.step(1.0 / 30.0)
		t += 1.0 / 30.0


func test_data_valid():
	assert_true(DataDB.errors.is_empty(), str(DataDB.errors))


func test_hit_chance_clamped():
	assert_between(BattleRules.hit_chance(100, 0, c), 0.0, float(c.hit_max))
	assert_between(BattleRules.hit_chance(0, 100, c), float(c.hit_min), 1.0)
	assert_gt(BattleRules.hit_chance(10, 2, c), BattleRules.hit_chance(5, 8, c))


func test_charge_bonus_needs_speed():
	assert_eq(BattleRules.charge_bonus(0.2, c), 0.0)
	assert_almost_eq(BattleRules.charge_bonus(1.0, c), float(c.charge_bonus_max), 0.001)
	var slow := BattleRules.melee_damage(15, 5, 0.0, 1.0, c)
	var fast := BattleRules.melee_damage(15, 5, BattleRules.charge_bonus(1.0, c), 1.0, c)
	assert_gt(fast, slow * 1.5)


func test_ranged_accuracy_falls_with_distance():
	var near := BattleRules.ranged_accuracy(2, 20, c)
	var far := BattleRules.ranged_accuracy(19, 20, c)
	assert_gt(near, far)
	assert_eq(BattleRules.ranged_accuracy(25, 20, c), 0.0)


func test_pick_fighters_caps_and_prefers_tier():
	var picked := BattleRules.pick_fighters({ "czeladz": 15, "husarz": 3, "pancerny": 5 }, DataDB.units, 20)
	assert_eq(picked.get("husarz", 0), 3)
	assert_eq(picked.get("pancerny", 0), 5)
	assert_eq(picked.get("czeladz", 0), 12)


func test_sim_deploys_twenty_per_side():
	var sim := BattleSim.new()
	var tb: Dictionary = b.test_battle
	sim.setup(tb.player, tb.enemy, DataDB.units, b, rng, 70)
	assert_eq(sim.counts(BattleSim.PLAYER), Vector2i(20, 20))
	assert_eq(sim.counts(BattleSim.ENEMY), Vector2i(20, 20))
	assert_true(sim.hero != null)


func test_sim_strong_army_beats_bandits():
	# bez bohatera: czysta walka armii, jazda szarżuje
	var wins := 0
	for i in 3:
		rng.seed = 100 + i
		var sim := BattleSim.new()
		sim.setup({ "pancerny": 6, "piechota_lanowa": 8 }, { "rozbojnik": 8 }, DataDB.units, b, rng, 70, false)
		sim.set_order("all", "charge")
		_run(sim)
		if sim.result == "win":
			wins += 1
	assert_eq(wins, 3)


func test_sim_weak_army_loses():
	var sim := BattleSim.new()
	sim.setup({ "czeladz": 3 }, { "hajdamaka": 10 }, DataDB.units, b, rng, 70, false)
	_run(sim)
	assert_eq(sim.result, "loss")


func test_hero_down_means_defeat():
	var sim := BattleSim.new()
	sim.setup({}, { "hajdamaka": 12 }, DataDB.units, b, rng, 70)
	_run(sim)
	assert_eq(sim.result, "loss")
	assert_true(sim.summary().hero_down)


func test_hero_can_win_alone_against_few():
	# bohater z przytrzymanym atakiem i szarżą sam rozbija dwóch rozbójników
	var sim := BattleSim.new()
	sim.setup({}, { "rozbojnik": 2 }, DataDB.units, b, rng, 70)
	var t := 0.0
	while sim.result == "" and t < 200.0:
		var e := sim._nearest_enemy(sim.hero, 999.0)
		if e:
			var to: Vector2 = e.pos - sim.hero.pos
			sim.hero_input = to.normalized() if to.length() > 1.6 else Vector2.ZERO
		sim.hero_attack_held = true
		sim.step(1.0 / 30.0)
		t += 1.0 / 30.0
	assert_eq(sim.result, "win")


func test_test_battle_20v20_finishes():
	var sim := BattleSim.new()
	var tb: Dictionary = b.test_battle
	sim.setup(tb.player, tb.enemy, DataDB.units, b, rng, 70)
	sim.set_order("all", "charge")
	sim.hero_input = Vector2.ZERO
	_run(sim, 600.0)
	assert_ne(sim.result, "")
	var s := sim.summary()
	assert_true(s.has("player_fallen") and s.has("enemy_defeated"))


func test_routed_units_flee_off_field():
	var sim := BattleSim.new()
	sim.setup({ "pancerny": 10 }, { "rozbojnik": 6 }, DataDB.units, b, rng, 70, false)
	sim.set_order("all", "charge")
	for u in sim.units:
		if u.side == BattleSim.ENEMY:
			u.morale = 0.0
	_run(sim, 120.0)
	assert_eq(sim.result, "win")
	var fled := 0
	for u in sim.units:
		if u.state == "fled":
			fled += 1
	assert_gt(fled, 0)


func test_auto_resolve_favours_stronger():
	var wins := 0
	for i in 20:
		rng.seed = i
		var r := AutoResolve.resolve({ "pancerny": 6, "piechota_lanowa": 6 }, { "rozbojnik": 7 }, DataDB.units, true, b, rng)
		if r.won:
			wins += 1
	assert_gt(wins, 17)
	var losses := 0
	for i in 20:
		rng.seed = 50 + i
		var r := AutoResolve.resolve({ "czeladz": 2 }, { "hajdamaka": 10, "rozbojnik": 6 }, DataDB.units, true, b, rng)
		if not r.won:
			losses += 1
	assert_gt(losses, 17)


func test_auto_resolve_consistent_with_manual():
	# ta sama walka w symulacji i w auto-resolve kończy się tym samym zwycięzcą
	var player := { "pancerny": 5, "czeladz": 6 }
	var enemy := { "rozbojnik": 6 }
	var manual := 0
	var auto := 0
	for i in 6:
		rng.seed = 300 + i
		var sim := BattleSim.new()
		sim.setup(player, enemy, DataDB.units, b, rng, 70, false)
		sim.set_order("all", "charge")
		_run(sim)
		if sim.result == "win":
			manual += 1
		if AutoResolve.resolve(player, enemy, DataDB.units, false, b, rng).won:
			auto += 1
	assert_gt(manual, 3)
	assert_gt(auto, 3)


func test_outcome_victory_loot_xp_promotion():
	var st := { "party": { "czeladz": 5 }, "wounded": {}, "unit_xp": { "czeladz": 55.0 }, "gold": 100, "morale": 50, "fame": 0 }
	var res := { "won": true, "player_fallen": { "czeladz": 2 }, "enemy_defeated": { "rozbojnik": 6 } }
	var rep := BattleOutcome.apply(st, res, { "czeladz": 5 }, DataDB.units, b.result, rng)
	assert_eq(int(rep.dead.get("czeladz", 0)) + int(rep.wounded.get("czeladz", 0)), 2)
	assert_gt(rep.loot, 0)
	assert_eq(st.gold, 100 + rep.loot)
	assert_gt(st.fame, 0)
	# 6 rozbójników (poziom 1) = 6 * xp_per_enemy_tier; awans co xp_to_upgrade (60)
	var expected := int((55.0 + 6 * int(b.result.xp_per_enemy_tier)) / 60.0)
	assert_eq(rep.promotions.size(), expected)
	assert_eq(st.party.get("piechota_lanowa", 0), expected)
	assert_eq(int(st.party.get("czeladz", 0)) + expected + int(rep.wounded.get("czeladz", 0)) + int(rep.dead.get("czeladz", 0)), 5)


func test_outcome_defeat_costs_gold():
	var st := { "party": { "czeladz": 3 }, "wounded": {}, "unit_xp": {}, "gold": 100, "morale": 50, "fame": 0 }
	var rep := BattleOutcome.apply(st, { "won": false, "player_fallen": {} }, { "czeladz": 3 }, DataDB.units, b.result, rng)
	assert_eq(rep.gold_lost, 30)
	assert_eq(st.gold, 70)
	assert_lt(st.morale, 50)


func test_wounded_heal_back():
	var party := {}
	var wounded := { "czeladz": 10 }
	var back := 0
	for d in 40:
		back += BattleOutcome.heal_wounded(party, wounded, 0.25, rng)
	assert_eq(back, 10)
	assert_eq(party.czeladz, 10)
	assert_true(wounded.is_empty())


func test_map_ai_modes():
	var mp: Dictionary = b.map_parties
	var p := MapAI.make_party(mp.templates[0], 1, Vector2(10, 10), rng)
	assert_gt(MapAI.size_of(p), 0)
	# słabszy gracz w zasięgu -> pościg
	assert_eq(MapAI.decide(p, Vector2(12, 10), 10.0, 5.0, false, mp), "chase")
	# gracz dużo silniejszy -> ucieczka
	assert_eq(MapAI.decide(p, Vector2(12, 10), 2.0, 50.0, false, mp), "flee")
	# daleko -> patrol
	assert_eq(MapAI.decide(p, Vector2(60, 60), 10.0, 5.0, false, mp), "roam")
	# gracz przy mieście -> nie gonią
	assert_eq(MapAI.decide(p, Vector2(12, 10), 10.0, 5.0, true, mp), "roam")
	var g := MapAI.goal(p, "flee", Vector2(12, 10), mp, rng)
	assert_lt(g.x, 10.0)


func test_map_ai_spawn_far_from_player():
	var mp: Dictionary = b.map_parties
	var locs := DataDB.locations.values()
	for i in 10:
		var p = MapAI.pick_spawn(locs, Vector2(10, 10), mp, rng, func(_x, _z): return true)
		assert_true(p != null)
		assert_gt((p as Vector2).distance_to(Vector2(10, 10)), float(mp.spawn_min_player_distance) - 0.01)


func test_finish_battle_removes_beaten_party():
	GameState.map_parties = [MapAI.make_party(b.map_parties.templates[0], 7, Vector2(5, 5), rng)]
	GameState.party = { "pancerny": 8, "piechota_lanowa": 8 }
	var rep := GameState.auto_battle(7)
	assert_true(rep.has("won"))
	if rep.won:
		assert_true(GameState.map_parties.is_empty())
	assert_gt(GameState.immune_until, GameState.now_hours())


func test_save_roundtrip_battle_state():
	GameState.map_parties = [MapAI.make_party(b.map_parties.templates[1], 3, Vector2(5, 6), rng)]
	GameState.wounded = { "czeladz": 2 }
	GameState.unit_xp = { "czeladz": 12.5 }
	var d: Dictionary = JSON.parse_string(JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0)))
	GameState.new_game()
	GameState.from_dict(SaveFormat.unwrap(d))
	assert_eq(GameState.map_parties.size(), 1)
	assert_eq(int(GameState.map_parties[0].id), 3)
	assert_eq(GameState.wounded.czeladz, 2)
	assert_almost_eq(float(GameState.unit_xp.czeladz), 12.5, 0.001)
