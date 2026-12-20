extends GutTest
## Rozkazy dla sojuszników i wspólna szarża (logic/AllyOrders.gd).

var rng := RandomNumberGenerator.new()


func _sim_with_ally() -> BattleSim:
	rng.seed = 5
	var b: Dictionary = DataDB.battle
	var sim := BattleSim.new()
	sim.setup(b.test_battle.player, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	sim.add_party(BattleSim.PLAYER, { "units": { "pancerny": 6, "husarz": 4 }, "name": "Chorągiew testowa", "delay": 0.0 }, 0, DataDB.units)
	sim.start_battle()
	return sim


func test_chance_grows_with_relation():
	var a := AllyOrders.new(DataDB.battle.ally_orders)
	assert_true(a.chance(80) > a.chance(-50))
	assert_true(a.chance(100) <= 1.0)
	assert_true(a.chance(-100) >= float(DataDB.battle.ally_orders.min_chance))
	assert_true(a.chance(0, true) > a.chance(0))


func test_delay_in_range():
	var a := AllyOrders.new(DataDB.battle.ally_orders)
	for i in 20:
		var d := a.delay(0, rng)
		assert_true(d >= 1.5 and d <= 5.0)


func test_own_detachment_relation_is_max():
	assert_eq(AllyOrders.relation_of({ "own": true }, Callable()), 100)
	assert_eq(AllyOrders.relation_of({ "faction": "x" }, func(_f): return 33), 33)


func test_order_applied_after_delay():
	var sim := _sim_with_ally()
	var cfg: Dictionary = DataDB.battle.ally_orders.duplicate()
	cfg["base_chance"] = 1.0
	var a := AllyOrders.new(cfg)
	var allies := AllyOrders.ally_squads(sim)
	assert_true(allies.size() >= 1)
	var r := a.issue(sim, "charge", { 0: 100 }, rng)
	assert_eq(r.obey, allies.size())
	assert_eq(allies[0].order == "charge", false)
	a.tick(sim, 10.0)
	for sq in allies:
		assert_eq(sq.order, "charge")
		assert_eq(sq.ally_order, "charge")


func test_ignored_when_chance_zero():
	var sim := _sim_with_ally()
	var cfg: Dictionary = DataDB.battle.ally_orders.duplicate()
	cfg["base_chance"] = -5.0
	cfg["min_chance"] = 0.0
	cfg["charge_bonus"] = 0.0
	var a := AllyOrders.new(cfg)
	var r := a.issue(sim, "hold", { 0: -100 }, rng)
	assert_eq(r.obey, 0)
	assert_true(r.ignore > 0)


func test_combined_charge_marks_cavalry_and_shocks_once():
	var sim := _sim_with_ally()
	var cfg: Dictionary = DataDB.battle.ally_orders.duplicate()
	cfg["base_chance"] = 1.0
	var a := AllyOrders.new(cfg)
	sim.hero.pos = AllyOrders.ally_squads(sim)[0].center()
	var n := a.combined_charge(sim, { 0: 100 }, rng)
	assert_true(n >= 1)
	assert_true(a.wing_units_in_charge() > 0)
	var enemy: BattleSim.Squad = sim.enemy_squads()[0]
	var victim: BattleSim.Unit = enemy.units[0]
	var m0 := victim.morale
	var attacker: BattleSim.Unit = a.charging.keys()[0].units[0]
	var ev := [{ "type": "hit", "unit": victim, "by": attacker, "charge": true }]
	assert_true(a.on_events(sim, ev))
	assert_true(victim.morale < m0)
	assert_false(a.on_events(sim, ev))
