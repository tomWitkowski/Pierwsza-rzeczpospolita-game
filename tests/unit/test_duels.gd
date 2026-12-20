extends GutTest
## Pojedynki honorowe w karczmie (logic/Duels.gd, data/duels.json).

var d: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	d = DataDB.duels
	rng.seed = 11


func test_data_valid():
	assert_eq(Duels.validate(d, DataDB.units).size(), 0)


func test_tier_scales_with_fame():
	assert_eq(Duels.tier_for(d, 0).id, "zawadiaka")
	assert_eq(Duels.tier_for(d, 60).id, "szlachcic")
	assert_eq(Duels.tier_for(d, 500).id, "rębajło")


func test_should_offer_respects_cooldown_and_chance():
	var day := 20
	assert_false(Duels.should_offer(d, 10, day, day - 1, 0.0))
	assert_true(Duels.should_offer(d, 10, day, -999, 0.0))
	assert_false(Duels.should_offer(d, 10, day, -999, 0.99))


func test_offer_has_name_and_insult():
	var o := Duels.make_offer(d, 10, "rp", rng)
	assert_false(String(o.name).is_empty())
	assert_true(String(o.insult).contains(String(o.name)))
	assert_true(DataDB.units.has(o.uid))


func test_famous_needs_fame():
	for i in 40:
		assert_false(bool(Duels.make_offer(d, 10, "rp", rng).famous))


func test_foe_stats_on_foot_and_scaled():
	var o := Duels.make_offer(d, 10, "rp", rng)
	var base: Dictionary = DataDB.units[o.uid]
	var s := Duels.foe_stats(d, o, base)
	assert_false(bool(s.mounted))
	assert_almost_eq(float(s.hp), float(base.hp) * 0.9, 0.01)


func test_outcomes():
	var o := Duels.make_offer(d, 60, "rp", rng)
	var w := Duels.outcome(d, "win", o)
	assert_gt(int(w.gold), 0)
	assert_gt(int(w.fame), 0)
	var l := Duels.outcome(d, "lose", o)
	assert_lt(int(l.gold), 0)
	assert_lt(int(l.fame), 0)
	assert_lt(int(Duels.outcome(d, "ignore", o).fame), 0)


func test_apply_updates_state():
	var gs := GameState
	var g0 := gs.gold
	var f0 := gs.fame
	var o := Duels.make_offer(d, 10, "rp", rng)
	Duels.apply(gs, d, "win", o, rng, DataDB.items)
	assert_gt(gs.gold, g0)
	assert_gt(gs.fame, f0)
	assert_eq(gs.duel_last_day, gs.day)
	gs.gold = g0
	gs.fame = f0
	gs.duel_last_day = -999


func test_ctx_is_duel_only():
	var o := Duels.make_offer(d, 10, "rp", rng)
	var ctx := Duels.make_ctx(d, o)
	assert_true(ctx.has("duel_only"))
	assert_eq(ctx.enemy_units.size(), 0)


func test_sim_duel_foe():
	var sim := BattleSim.new()
	sim.setup({}, {}, DataDB.units, DataDB.battle, rng, 70, true, [], { "mounted": false })
	var o := Duels.make_offer(d, 10, "rp", rng)
	assert_true(sim.prepare_duel_foe(Duels.foe_stats(d, o, DataDB.units[o.uid]), o.uid))
	assert_true(sim.accept_duel())
	assert_eq(sim.phase, "duel")
	for i in 3000:
		sim.step(0.05)
		if sim.duel_result != "":
			break
	assert_ne(sim.duel_result, "")
