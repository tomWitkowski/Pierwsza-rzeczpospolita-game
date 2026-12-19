extends GutTest
## Taktyki frakcji wroga w bitwie (BattleSim.apply_faction).

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle
	rng.seed = 11


func _sim(player: Dictionary, enemy: Dictionary, faction: String, obstacles: Array = []) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, true, obstacles)
	sim.apply_faction(faction)
	sim.start_battle()
	return sim


func _run(sim: BattleSim, secs: float) -> void:
	for i in int(secs / 0.1):
		sim.step(0.1)


func test_config_present():
	for f in ["tatarzy", "kozacy", "moskwa", "bandy"]:
		assert_true(b.faction_tactics.has(f), f)


func test_tatar_horse_archers_keep_distance():
	var sim := _sim({ "piechota_lanowa": 10 }, { "lucznik_konny": 10 }, "tatarzy")
	var hs: BattleSim.Squad = null
	for sq in sim.enemy_squads():
		if sq.kind == "ranged":
			hs = sq
	assert_true(hs != null)
	# gracz idzie na łuczników
	for sq in sim.player_squads():
		if sq.kind == "inf":
			sim.order_charge(sq)
	var min_d := INF
	var sum_d := 0.0
	var n_d := 0
	for i in 400:
		sim.step(0.1)
		if sim.result != "" or not hs.is_active():
			break
		if i > 60:
			var d := INF
			for p in sim.player_squads():
				if p.kind == "inf" and p.is_active():
					d = minf(d, hs.center().distance_to(p.center()))
			min_d = minf(min_d, d)
			sum_d += d
			n_d += 1
	assert_gt(sum_d / maxf(n_d, 1), 9.0, "łucznicy konni trzymają dystans (średnio)")
	assert_gt(min_d, 2.0)


func test_kozak_infantry_holds_while_player_far():
	var sim := _sim({ "piechota_lanowa": 8 }, { "molojec": 8 }, "kozacy")
	var inf: BattleSim.Squad = null
	for sq in sim.enemy_squads():
		if sq.kind == "inf":
			inf = sq
	assert_true(inf != null)
	var start := inf.center()
	_run(sim, 8.0)
	assert_lt(inf.center().distance_to(start), 3.0)
	assert_false(sim._counter)


func test_kozak_counter_charge_when_close():
	var sim := _sim({ "piechota_lanowa": 8 }, { "molojec": 8 }, "kozacy")
	for sq in sim.player_squads():
		if sq.kind == "inf":
			sim.order_charge(sq)
	_run(sim, 30.0)
	assert_true(sim._counter)


func test_bandy_ambush_in_forest():
	var forest := { "pos": Vector2(20, -25), "r": 10.0, "kind": "forest" }
	var sim := _sim({ "piechota_lanowa": 8 }, { "rozbojnik": 12, "hajdamaka": 12 }, "bandy", [forest])
	assert_gt(sim._ambush.size(), 0)
	for id in sim._ambush:
		assert_eq(sim.zone_at(sim.squads[id].center()), "forest")
	assert_true(sim.enemy_squads().all(func(s): return s.formation == "loose" or s.kind == "cav"))


func test_battles_end_for_each_faction():
	for f in ["tatarzy", "kozacy", "moskwa", "bandy"]:
		var units := { "tatarzy": { "ordyniec": 8, "lucznik_konny": 6 }, "kozacy": { "molojec": 10 },
			"moskwa": { "strzelec": 6, "bojar_konny": 4 }, "bandy": { "rozbojnik": 12 } }
		var sim := _sim({ "piechota_lanowa": 10, "pancerny": 4 }, units[f], f)
		for sq in sim.player_squads():
			if sq.kind != "hero":
				sim.order_charge(sq)
		for i in 6000:
			sim.step(0.1)
			if sim.result != "":
				break
		assert_ne(sim.result, "", "bitwa kończy się: " + f)
