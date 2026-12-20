extends GutTest
## BattleAllies: dołączanie oddziałów z mapy do bitwy, posiłki, rozliczenie strat i łupów.

var b: Dictionary
var rng := RandomNumberGenerator.new()
var friend := func(f: String) -> bool: return f == "rp"
var foe := func(f: String) -> bool: return f == "szwedzi"


func before_each():
	b = DataDB.battle
	rng.seed = 5


func _party(id: int, fac: String, x: float, z: float, units := { "piechota_lanowa": 6 }) -> Dictionary:
	return { "id": id, "name": "Oddział %d" % id, "faction": fac, "units": units.duplicate(), "x": x, "z": z }


func _units() -> Dictionary:
	var u: Dictionary = b.test_battle.player
	return { u.keys()[0]: 8 }


func test_collect_radius_and_sides():
	var enemy := _party(1, "bandy", 20.0, 20.0)
	var parties := [enemy, _party(2, "rp", 2.0, 0.0), _party(3, "rp", 8.0, 0.0), _party(4, "rp", 40.0, 0.0),
		_party(5, "szwedzi", 21.0, 20.0), _party(6, "bandy", 60.0, 60.0)]
	var r := BattleAllies.collect(enemy, Vector2.ZERO, parties, [], b.allies, friend, foe)
	assert_eq(r.allies.size(), 2)
	assert_eq(r.allies[0].ref, 2)
	assert_eq(float(r.allies[0].delay), 0.0)
	assert_gt(float(r.allies[1].delay), 0.0)
	assert_eq(r.foes.size(), 1)
	assert_eq(r.foes[0].ref, 5)
	assert_ne(r.allies[0].tag, r.foes[0].tag)


func test_max_joined_and_detachment():
	var enemy := _party(1, "bandy", 30.0, 30.0)
	var parties := [enemy]
	for i in 6:
		parties.append(_party(10 + i, "rp", 1.0 + i * 0.3, 0.0))
	var det := { "id": 77, "name": "Oddział: Ostroga", "faction": "rp", "units": { "piechota_lanowa": 4 }, "x": 1.0, "z": 1.0 }
	var r := BattleAllies.collect(enemy, Vector2.ZERO, parties, [det], b.allies, friend, foe)
	assert_eq(r.allies.size(), int(b.allies.max_joined))
	var own: Array = r.allies.filter(func(e): return e.own)
	assert_eq(own.size(), 1)


func test_loot_factor():
	assert_eq(BattleAllies.loot_factor(10, [], 0.6), 1.0)
	var al := [{ "units": { "x": 10 }, "own": false }]
	assert_almost_eq(BattleAllies.loot_factor(10, al, 0.6), 0.8, 0.001)
	assert_eq(BattleAllies.loot_factor(10, [{ "units": { "x": 10 }, "own": true }], 0.6), 1.0)


func test_settle_applies_losses_and_loot():
	var ally := _party(2, "rp", 1.0, 0.0, { "piechota_lanowa": 6 })
	var foe_p := _party(5, "szwedzi", 21.0, 20.0, { "piechota_lanowa": 4 })
	var mp := [ally, foe_p]
	var ctx := { "allies": [
		{ "ref": 2, "source": "party", "label": "A", "units": ally.units, "side": 0, "tag": 0, "own": false },
		{ "ref": 5, "source": "party", "label": "F", "units": foe_p.units, "side": 1, "tag": 1, "own": false }] }
	var res := { "won": true, "tag_fallen": { 0: { "piechota_lanowa": 2 } } }
	var st := { "gold": 100, "fame": 10 }
	var rep := { "loot": 100, "fame": 10 }
	var lines := BattleAllies.settle(st, res, rep, ctx, mp, [], 6, 0.6)
	assert_eq(ally.units.piechota_lanowa, 4)
	assert_false(mp.has(foe_p))
	assert_lt(int(rep.loot), 100)
	assert_eq(int(st.gold), 100 - (100 - int(rep.loot)))
	assert_gt(lines.size(), 0)


func test_sim_allied_squads_fight_for_player():
	var sim := BattleSim.new()
	var pl: Dictionary = b.test_battle.player
	sim.setup(pl, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	var n := sim.add_party(BattleSim.PLAYER, { "units": _units(), "name": "Chorągiew pana Testa" }, 0, DataDB.units)
	assert_eq(n, 8)
	var found := false
	for sq in sim.squads:
		if sq.tag == 0:
			found = true
			assert_true(sq.ally_ai)
			assert_eq(sq.side, BattleSim.PLAYER)
			assert_true(sq.label.begins_with("Chorągiew"))
	assert_true(found)
	assert_false(sim.player_squads().any(func(s): return s.ally_ai))
	sim.start_battle()
	for i in 600:
		sim.step(0.1)
	var s := sim.summary()
	assert_true(s.has("tag_fallen"))
	assert_false(s.player_fallen.has("__none"))


func test_reinforcements_arrive():
	var sim := BattleSim.new()
	sim.setup(b.test_battle.player, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	sim.add_party(BattleSim.PLAYER, { "units": _units(), "name": "Posiłki", "delay": 3.0 }, 1, DataDB.units)
	sim.start_battle()
	var late := sim.squads.filter(func(s): return s.tag == 1)
	assert_gt(late.size(), 0)
	assert_eq(late[0].count_alive(), 0)
	for i in 40:
		sim.step(0.1)
	assert_gt(late[0].count_alive(), 0)
