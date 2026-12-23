extends GutTest
## Własne państwo: proklamacja, szlachta, werbunek, oblężenie, rozejm, przekonywanie, zapis.


func before_each():
	GameState.new_game()
	GameState.rng.seed = 7
	GameState.party = { "czeladz": 30 }
	GameState.gold = 20000
	GameState.fame = 60


func after_all():
	GameState.new_game()


func _found(loc := "lwow") -> void:
	assert_eq(Realm.found(GameState, loc, "Ruś Wolna"), "")


func _noble(cid := "ostroga") -> Dictionary:
	GameState.companions.append(cid)
	assert_eq(Realm.appoint(GameState, cid), "")
	return Realm.party_of(GameState, cid)


func _put(p: Dictionary, loc_id: String) -> void:
	var l := DataDB.get_location(loc_id)
	p.x = float(l.x)
	p.z = float(l.z)


func _enemy(f: String, loc_id: String) -> Dictionary:
	var l := DataDB.get_location(loc_id)
	var p := MapAI.make_party({ "name": "Test", "faction": f, "units": { "czern": [20, 20] } },
		GameState.next_party_id, Vector2(float(l.x), float(l.z)), GameState.rng)
	GameState.next_party_id += 1
	GameState.map_parties.append(p)
	return p


func test_companions_have_no_limit():
	for id in DataDB.companions.keys().slice(0, 5):
		GameState.companions.append(id)
	var last: String = DataDB.companions.keys().back()
	assert_eq(GameState.hire_companion(last), "")
	assert_eq(GameState.companions.size(), 6)


func test_found_and_faction_exists_only_then():
	assert_false(DataDB.factions.has(Realm.ID))
	var before := GameState.relation("rp")
	_found()
	assert_true(DataDB.factions.has(Realm.ID))
	assert_eq(GameState.location_faction("lwow"), Realm.ID)
	assert_eq(GameState.player_faction, Realm.ID)
	assert_lt(GameState.relation("rp"), before, "bunt przeciw dawnemu panu")
	assert_false(GameState.recruit_pool("lwow").is_empty(), "w stolicy są chętni")
	assert_ne(Career.enlist_error(GameState, "kozacy"), "")
	GameState.new_game()
	assert_false(DataDB.factions.has(Realm.ID))
	assert_false(DataDB.factions.rp.relations.has(Realm.ID))


func test_noble_recruits_and_pays():
	_found()
	var p := _noble()
	assert_false(GameState.companions.has("ostroga"))
	assert_true(GameState.companion_available("lwow").find("ostroga") < 0)
	var n := MapAI.size_of(p)
	var gold := GameState.gold
	_put(p, "lwow")
	Realm.on_new_day(GameState, GameState.rng)
	assert_gt(MapAI.size_of(p), n)
	assert_ne(GameState.gold, gold)


func test_noble_besieges_and_takes_town():
	_found()
	var p := _noble()
	p.units = { "czeladz": 60 }
	assert_eq(Realm.declare_war(GameState, "kozacy"), "")
	var target := ""
	for id in DataDB.locations:
		if Realm.attackable(GameState, id) and GameState.location_faction(id) == "kozacy":
			target = id
			break
	assert_ne(target, "")
	assert_eq(Realm.order(GameState, "ostroga", "attack", target), "")
	_put(p, target)
	GameState.war_step(1.0)
	assert_eq(String(p.state), "siege")
	GameState.war_step(1000.0)
	assert_eq(GameState.location_faction(target), Realm.ID)
	assert_true(GameState.map_parties.has(p), "chorągiew zostaje po zdobyciu")
	assert_lt(MapAI.size_of(p), 60, "szturm kosztuje ludzi")


func test_noble_guards_and_goes_to_relief():
	_found()
	var p := _noble()
	assert_eq(Realm.order(GameState, "ostroga", "guard", "lwow"), "")
	assert_eq(String(p.goal), "lwow")
	Realm.declare_war(GameState, "kozacy")
	var e := _enemy("kozacy", "lwow")
	e["army"] = true
	e["state"] = "siege"
	e["goal"] = "lwow"
	Realm.think(GameState)
	assert_eq(String(p.state), "relief")
	assert_eq(int(p.target_army), int(e.id))


func test_destroyed_noble_returns():
	_found()
	var p := _noble()
	GameState.map_parties.erase(p)
	Realm.think(GameState)
	assert_true(Realm.party_of(GameState, "ostroga").is_empty())
	GameState.day = int(GameState.realm.vassals.ostroga.down_until)
	Realm.on_new_day(GameState, GameState.rng)
	assert_false(Realm.party_of(GameState, "ostroga").is_empty())


func test_truce_stops_hostility_and_attack_breaks_it():
	_found()
	Realm.declare_war(GameState, "kozacy")
	assert_true(GameState.is_hostile("kozacy"))
	var gold := GameState.gold
	assert_eq(Realm.make_truce(GameState, "kozacy"), "")
	assert_lt(GameState.gold, gold)
	assert_false(GameState.is_hostile("kozacy"))
	assert_false(MapAI.are_enemies(Realm.ID, "kozacy", DataDB.factions))
	var fame := GameState.fame
	GameState._battle_politics("kozacy")
	assert_true(GameState.is_hostile("kozacy"))
	assert_lt(GameState.fame, fame)


func test_truce_without_state():
	GameState.faction_relations["kozacy"] = -50
	assert_eq(Realm.make_truce(GameState, "kozacy"), "")
	assert_false(GameState.is_hostile("kozacy"))
	assert_ne(Realm.truce_error(GameState, "bandy"), "")
	GameState.day += int(DataDB.realm.truce.days)
	Realm.on_new_day(GameState, GameState.rng)
	assert_false(Realm.truce_active(GameState, "kozacy"))


func test_persuaded_party_escorts_and_joins_battle():
	var p := _enemy("kozacy", "lwow")
	GameState.faction_relations["kozacy"] = 30
	for i in 40:
		p.erase("asked_until")
		if Realm.persuade(GameState, p, GameState.rng).ok:
			break
	assert_true(p.has("escort_until"))
	var foe := _enemy("bandy", "lwow")
	var j := BattleAllies.collect(foe, Vector2(p.x, p.z), GameState.map_parties, [], DataDB.battle.allies,
		func(_f): return false, func(_f): return false)
	assert_eq(j.allies.size(), 1)


func test_lord_defects_to_state():
	_found()
	var lid := ""
	for id in Lords.defs():
		if Lords.defs()[id].faction == "kozacy" and not bool(Lords.defs()[id].get("leader", false)):
			lid = id
			break
	var p := _enemy("kozacy", "lwow")
	p["lord_id"] = lid
	GameState.faction_relations["kozacy"] = 40
	for i in 60:
		p.erase("asked_until")
		if Realm.persuade(GameState, p, GameState.rng).ok:
			break
	assert_eq(String(p.faction), Realm.ID)
	assert_true(GameState.realm.vassals.has("lord:" + lid))


func test_save_roundtrip():
	_found()
	_noble()
	Realm.declare_war(GameState, "kozacy")
	Realm.make_truce(GameState, "kozacy")
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.new_game()
	GameState.from_dict(d)
	assert_true(Realm.founded(GameState))
	assert_eq(Realm.realm_name(GameState), "Ruś Wolna")
	assert_false(Realm.party_of(GameState, "ostroga").is_empty())
	assert_true(Realm.truce_active(GameState, "kozacy"))
	assert_true(DataDB.factions.has(Realm.ID))


func test_buildings_and_training():
	_found()
	assert_true(Realm.trainable(GameState, "lwow").is_empty(), "bez budynków nie ma szkolenia")
	assert_eq(Realm.build(GameState, "lwow", "jazda"), "")
	var ids: Array = Realm.trainable(GameState, "lwow").map(func(u): return u.id)
	assert_true(ids.has("pacholek"))
	assert_false(ids.has("husarz"))
	assert_false(ids.has("czeladz"), "koszar jeszcze nie ma")
	Realm.build(GameState, "lwow", "jazda")
	Realm.build(GameState, "lwow", "jazda")
	assert_true(Realm.trainable(GameState, "lwow").map(func(u): return u.id).has("husarz"))
	assert_eq(Realm.train(GameState, "lwow", "husarz", 5), "")
	GameState.party = { "pacholek": 6 }
	assert_eq(Realm.drill_men(GameState, "lwow", "pacholek", 5), "")
	assert_eq(int(GameState.party.pacholek), 1)
	GameState.day += 10
	Realm.on_new_day(GameState, GameState.rng)
	assert_eq(Realm.collect(GameState, "lwow"), 10)
	assert_eq(int(GameState.party.husarz), 5)
	assert_eq(int(GameState.party.pancerny), 5)
