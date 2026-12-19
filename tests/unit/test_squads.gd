extends GutTest
## Oddziały w bitwie, bohater (atrybuty, ekwipunek) i zadania.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle
	rng.seed = 7


func _sim(player: Dictionary, enemy: Dictionary, hero := true) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, hero)
	return sim


func test_squads_by_kind():
	var sim := _sim(b.test_battle.player, b.test_battle.enemy)
	var kinds := {}
	for sq in sim.player_squads():
		kinds[sq.kind] = true
		for u in sq.units:
			assert_eq(u.squad, sq)
	assert_true(kinds.has("inf") and kinds.has("cav") and kinds.has("ranged") and kinds.has("hero"))
	var bearers := 0
	for sq in sim.enemy_squads():
		for u in sq.units:
			if u.is_bearer:
				bearers += 1
	assert_eq(bearers, sim.enemy_squads().size())


func test_deploy_move_stays_in_zone():
	var sim := _sim({ "piechota_lanowa": 8 }, { "rozbojnik": 4 })
	sim.phase = "deploy"
	var sq: BattleSim.Squad = sim.player_squads()[0]
	sim.order_move(sq, Vector2(5, -30))
	assert_true(sq.pos.y > 0.0, "strefa gracza jest na +z")
	for u in sq.units:
		assert_true(u.pos.distance_to(sq.pos) < 12.0)


func test_formation_slots_distinct():
	var sim := _sim({ "pancerny": 10 }, { "rozbojnik": 4 })
	var sq: BattleSim.Squad = sim.player_squads()[0]
	for f in ["line", "wedge", "loose"]:
		sim.set_formation(sq, f)
		var seen := {}
		for i in 10:
			var o := sim._slot_offset(sq, i, 10)
			var key := "%d,%d" % [roundi(o.x * 10), roundi(o.y * 10)]
			assert_false(seen.has(key), "zdublowane miejsce w szyku " + f)
			seen[key] = true


func test_move_order_marches_squad():
	var sim := _sim({ "piechota_lanowa": 8 }, { "rozbojnik": 2 })
	sim.start_battle()
	var sq: BattleSim.Squad = sim.player_squads()[0]
	var goal := sq.pos + Vector2(10, -6)
	sim.order_move(sq, goal)
	for i in 300:
		sim.step(1.0 / 30.0)
	assert_true(sq.pos.distance_to(goal) < 1.0)
	assert_true(sq.center().distance_to(goal) < 4.0)


func test_flank_detection():
	var sim := _sim({ "pancerny": 1 }, { "rozbojnik": 1 }, false)
	var a: BattleSim.Unit = sim.units[0]
	var t: BattleSim.Unit = sim.units[1]
	t.pos = Vector2.ZERO
	t.facing = 0.0   # patrzy na +z
	a.pos = Vector2(0, -2)
	assert_true(sim._is_flank(a, t))
	a.pos = Vector2(0, 2)
	assert_false(sim._is_flank(a, t))


func test_volley_fires_together():
	var sim := _sim({ "muszkieter": 6 }, { "rozbojnik": 6 }, false)
	sim.start_battle()
	var sq: BattleSim.Squad = sim.player_squads()[0]
	sim.set_fire(sq, "volley")
	for u in sq.units:
		u.cooldown = 0.0
	for e in sim.units:
		if e.side == BattleSim.ENEMY:
			e.pos = sq.pos + Vector2(rng.randf_range(-3, 3), -12)
	sim.step(1.0 / 30.0)
	var volley := sim.events.filter(func(e): return e.type == "volley")
	assert_eq(volley.size(), 1)
	assert_true(volley[0].count >= 5)


func test_hero_power_strike_hits_cone():
	var sim := _sim({}, { "rozbojnik": 3 })
	sim.start_battle()
	sim.hero.facing = 0.0
	var i := 0
	for e in sim.units:
		if e.side == BattleSim.ENEMY:
			e.pos = sim.hero.pos + Vector2(-0.8 + i * 0.8, 1.6)
			i += 1
	var before := 0.0
	for e in sim.units:
		if e.side == BattleSim.ENEMY:
			before += e.hp
	assert_true(sim.hero_power_strike())
	var after := 0.0
	for e in sim.units:
		if e.side == BattleSim.ENEMY:
			after += e.hp
	assert_true(after < before)
	assert_false(sim.hero_power_strike(), "odnowienie")


func test_companions_join_hero_squad():
	var sim := BattleSim.new()
	sim.setup({ "czeladz": 4 }, { "rozbojnik": 4 }, DataDB.units, b, rng, 70, true, [], {}, [DataDB.companions.ostroga])
	assert_eq(sim.hero_squad.units.size(), 2)
	assert_eq(sim.counts(BattleSim.PLAYER), Vector2i(4, 4), "towarzysze nie liczą się do strat")


func test_hero_stats_from_items_and_attributes():
	var hc := DataDB.hero
	var h := Hero.new_hero(hc)
	var s0 := Hero.battle_stats(h, b.hero, hc, DataDB.items)
	h.inventory.append("szabla_3")
	assert_true(Hero.equip(h, "szabla_3", DataDB.items))
	assert_true(h.inventory.has("szabla_1"))
	h.attributes.sila = 6
	var s1 := Hero.battle_stats(h, b.hero, hc, DataDB.items)
	assert_true(float(s1.attack) > float(s0.attack) + 8.0)
	assert_true(float(s1.hp) > float(s0.hp))


func test_hero_levels_and_points():
	var hc := DataDB.hero
	var h := Hero.new_hero(hc)
	assert_eq(Hero.add_xp(h, 310, hc), 2)
	assert_eq(int(h.level), 3)
	assert_eq(int(h.points), 4)
	assert_true(Hero.raise(h, "dowodzenie", hc))
	assert_eq(Hero.attr(h, "dowodzenie"), 4)
	assert_true(Hero.party_limit_bonus(h, hc) > 0)


func test_trade_discount_capped():
	var hc := DataDB.hero
	var h := Hero.new_hero(hc)
	h.attributes.handel = 10
	assert_true(Hero.trade_discount(h, hc, 0.5) <= float(hc.attributes.handel.price_max))
	var it: Dictionary = DataDB.items.kon_3
	assert_true(Hero.buy_price(it, 0.2) < int(it.price))
	assert_true(Hero.sell_price(it, 0.0, hc) < Hero.buy_price(it, 0.2))


func test_quest_generation_and_completion():
	var locs := DataDB.locations
	var giver: Dictionary = locs.lwow
	for t in DataDB.quest_templates.values():
		var q := QuestGen.make(t, giver, locs, 10, 1, rng)
		assert_true(int(q.deadline) > 10)
		assert_true(int(q.reward_gold) > 0)
		q.state = "active"
		match q.type:
			"deliver_letter", "escort_merchant":
				assert_ne(q.target, "lwow")
				assert_true(QuestGen.can_complete(q, q.target, 0))
				assert_false(QuestGen.can_complete(q, "lwow", 0))
			"recruit_men":
				assert_false(QuestGen.can_complete(q, "lwow", int(q.men) - 1))
				assert_true(QuestGen.can_complete(q, "lwow", int(q.men)))
			"destroy_band":
				assert_false(QuestGen.can_complete(q, "lwow", 0))
				q.band_done = true
				assert_true(QuestGen.can_complete(q, "lwow", 0))
		assert_true(QuestGen.expired(q, int(q.deadline) + 1))


func test_save_migrates_to_v4():
	var st := SaveFormat.unwrap({ "format_version": 3, "state": { "day": 4 } })
	assert_eq(st.get("companions"), [])
	assert_true(st.has("hero"))


func test_companion_commands_squad():
	var cd: Dictionary = DataDB.companions.ostroga.duplicate()
	cd["role"] = "inf"
	var sim := BattleSim.new()
	sim.setup({ "piechota_lanowa": 6 }, { "rozbojnik": 4 }, DataDB.units, b, rng, 70, true, [], {}, [cd])
	var inf: BattleSim.Squad = null
	for sq in sim.player_squads():
		if sq.kind == "inf":
			inf = sq
	assert_eq(inf.units.size(), 7)
	assert_true(inf.name.contains("Ostroga"))
	assert_true(inf.units[0].morale_max > 70.0)
	assert_eq(sim.hero_squad.units.size(), 1)


func test_detachment_split_and_merge():
	var party := { "czeladz": 6, "pacholek": 2 }
	var taken := Detachments.split(party, { "czeladz": 4, "pacholek": 5 })
	assert_eq(taken, { "czeladz": 4, "pacholek": 2 })
	assert_eq(party, { "czeladz": 2 })
	Detachments.merge(party, taken)
	assert_eq(party, { "czeladz": 6, "pacholek": 2 })


func test_detachment_goals():
	var d := Detachments.make(1, DataDB.companions.wilczur, { "czeladz": 3 }, Vector2(0, 0), "rp")
	d.order = "go"
	d.target = "lwow"
	var lw: Dictionary = DataDB.locations.lwow
	assert_eq(Detachments.goal(d, Vector2(5, 5), DataDB.locations, [], 30.0), Vector2(lw.x, lw.z))
	d.order = "return"
	assert_eq(Detachments.goal(d, Vector2(5, 5), DataDB.locations, [], 30.0), Vector2(5, 5))
	d.order = "hunt"
	assert_eq(Detachments.goal(d, Vector2(5, 5), DataDB.locations, [{ "x": 3.0, "z": 1.0 }, { "x": 20.0, "z": 0.0 }], 30.0), Vector2(3, 1))


func test_gamestate_detachment_fight_and_rejoin():
	GameState.new_game()
	GameState.party = { "pancerny": 8, "czeladz": 4 }
	GameState.companions = ["ostroga"]
	assert_eq(GameState.create_detachment("ostroga", { "pancerny": 8 }), "")
	assert_false(GameState.party.has("pancerny"))
	assert_true(GameState.is_detached("ostroga"))
	assert_eq(GameState.battle_companions().size(), 0)
	var det: Dictionary = GameState.detachments[0]
	GameState.map_parties = [MapAI.make_party({ "name": "Banda", "units": { "rozbojnik": [3, 3] } }, 99, Vector2.ZERO, rng)]
	var gold := GameState.gold
	var msg := GameState.detachment_fight(int(det.id), 99)
	assert_true(msg.contains("rozbił"), msg)
	assert_true(GameState.gold > gold)
	assert_true(GameState.map_parties.is_empty())
	GameState.rejoin_detachment(int(det.id))
	assert_true(int(GameState.party.get("pancerny", 0)) > 5)
	assert_true(GameState.detachments.is_empty())
	var saved := GameState.to_dict()
	assert_true(saved.has("detachments"))


func test_split_and_assign_commander():
	var comps := [DataDB.companions.ostroga, DataDB.companions.wilczur]
	var sim := BattleSim.new()
	sim.setup({ "piechota_lanowa": 10 }, { "rozbojnik": 6 }, DataDB.units, b, rng, 70, true, [], {}, comps)
	sim.phase = "deploy"
	assert_eq(sim.player_companions().size(), 2)
	var inf: BattleSim.Squad = sim.player_squads()[0]
	var ns := sim.split_squad(inf)
	assert_true(ns != null)
	assert_eq(inf.count_alive() + ns.count_alive(), 10)
	var bearers := ns.units.filter(func(u): return u.is_bearer)
	assert_eq(bearers.size(), 1)
	var c: BattleSim.Unit = sim.player_companions()[0]
	var m0: float = ns.units[0].morale_max
	sim.assign_commander(ns, c)
	assert_eq(ns.commander, c)
	assert_true(ns.name.contains(String(c.name).get_slice(" ", 1)))
	assert_true(ns.units[0].morale_max > m0)
	assert_false(sim.hero_squad.units.has(c))
	# drugi towarzysz przejmuje oddział; pierwszy wraca do pocztu
	var c2: BattleSim.Unit = sim.player_companions()[1]
	sim.assign_commander(ns, c2)
	assert_eq(ns.commander, c2)
	assert_true(sim.hero_squad.units.has(c))
	assert_true(is_equal_approx(ns.units[0].morale_max, m0 + float(b.squad.commander_morale)))


func test_auto_squad_attacks_on_its_own():
	var sim := BattleSim.new()
	sim.setup({ "pancerny": 6 }, { "rozbojnik": 6 }, DataDB.units, b, rng, 70, true, [], {}, [DataDB.companions.kulesza])
	var cav: BattleSim.Squad = sim.player_squads()[0]
	sim.assign_commander(cav, sim.player_companions()[0])
	cav.auto = true
	sim.start_battle()
	for i in 90:
		sim.step(1.0 / 30.0)
	assert_eq(cav.order, "attack")
	assert_true(cav.target_squad != null and cav.target_squad.side == BattleSim.ENEMY)


func test_neutral_parties_do_not_chase():
	var cfg: Dictionary = b.map_parties
	var p := { "x": 1.0, "z": 0.0, "home_x": 1.0, "home_z": 0.0, "mode": "roam", "tx": 1.0, "tz": 0.0 }
	assert_eq(MapAI.decide(p, Vector2.ZERO, 50.0, 10.0, false, cfg, false), "roam")
	assert_eq(MapAI.decide(p, Vector2.ZERO, 50.0, 10.0, false, cfg, true), "chase")


func test_faction_hostility_and_politics():
	GameState.new_game()
	assert_true(GameState.is_hostile("bandy"))
	assert_false(GameState.is_hostile("kozacy"))
	GameState.faction_relations["kozacy"] = -20
	assert_true(GameState.is_hostile("kozacy"))
	GameState.faction_relations["tatarzy"] = 0
	var tat_before := GameState.relation("tatarzy")
	var moskwa_before := GameState.relation("moskwa")
	GameState._battle_politics("tatarzy")
	assert_lt(GameState.relation("tatarzy"), tat_before)
	assert_gt(GameState.relation("moskwa"), moskwa_before)   # wróg Tatarów jest wdzięczny


func test_weighted_template_pick():
	var t := MapAI.pick_template(b.map_parties.templates, rng)
	assert_true(t.has("units"))


func test_river_slows_and_fords_help():
	var sim := BattleSim.new()
	var pts := [Vector2(-80, 0), Vector2(80, 0)]
	var obs := [{ "pos": Vector2(0, 0), "r": 2.6, "kind": "river", "pts": pts }, { "pos": Vector2(20, 0), "r": 3.6, "kind": "ford" }]
	sim.setup({ "czeladz": 4 }, { "rozbojnik": 4 }, DataDB.units, b, rng, 70, false, obs)
	assert_eq(sim.zone_at(Vector2(0, 1)), "river")
	assert_eq(sim.zone_at(Vector2(20, 1)), "ford")
	assert_eq(sim.zone_at(Vector2(0, 8)), "")
	var u: BattleSim.Unit = sim.player_squads()[0].units[0]
	u.zone = ""
	var dry: float = sim._unit_speed(u)
	u.zone = "river"
	var wet: float = sim._unit_speed(u)
	u.zone = "ford"
	var ford: float = sim._unit_speed(u)
	assert_lt(wet, ford)
	assert_lt(ford, dry)
