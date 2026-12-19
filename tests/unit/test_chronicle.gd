extends GutTest
## Kronika 1648-49 i wojna armii: kalendarz, wydarzenia, oblężenie, odsiecz, zapis.


func before_each():
	GameState.new_game()


func _tick(hours: float) -> Array:
	var all: Array = []
	var left := hours
	while left > 0.0:
		var step := minf(left, 6.0)
		left -= step
		all.append_array(WarSim.tick(GameState.map_parties, step, Chronicle.war_ctx(GameState)))
	return all


func _army_at(loc_id: String, faction_template := "kozacy_wojsko") -> Dictionary:
	var loc := DataDB.get_location(loc_id)
	var a := WarSim.make_army(faction_template, GameState.next_party_id, loc, loc_id, GameState.rng)
	GameState.next_party_id += 1
	GameState.map_parties.append(a)
	return a


func test_date_mapping():
	assert_eq(Chronicle.date_of(1), { "year": 1648, "month": 4, "day": 1 })
	assert_eq(Chronicle.date_of(30), { "year": 1648, "month": 4, "day": 30 })
	assert_eq(Chronicle.date_of(31), { "year": 1648, "month": 5, "day": 1 })
	assert_eq(Chronicle.date_text(36), "6 maja 1648")
	# rok od 1 kwietnia 1648 do 1 kwietnia 1649 ma 365 dni (luty 1649 nie jest przestępny)
	assert_eq(Chronicle.date_of(366), { "year": 1649, "month": 4, "day": 1 })


func test_data_is_consistent():
	var c := DataDB.chronicle
	var ids := {}
	for ev in c.events:
		assert_false(ids.has(ev.id), "duplikat id " + ev.id)
		ids[ev.id] = true
		for f in ev.get("effects", {}).get("relations", {}):
			assert_true(DataDB.factions.has(f), ev.id)
		for id in ev.get("effects", {}).get("owners", {}):
			assert_true(DataDB.locations.has(id), ev.id)
		for a in ev.get("effects", {}).get("armies", []):
			assert_true(c.war.templates.has(a.template), ev.id)
			assert_true(DataDB.locations.has(a.from), ev.id)
			assert_true(a.goal == "" or DataDB.locations.has(a.goal), ev.id)
	for tid in c.war.templates:
		for uid in c.war.templates[tid].units:
			assert_true(DataDB.units.has(uid), tid + ":" + uid)
	# żadna wyprawa nie rusza w pierwszych dniach (test podróży odwiedza wszystkie miejsca)
	assert_true(int(c.war.auto_start_day) >= 30)
	assert_true(int(c.events[0].day) >= 7)


func test_event_fires_once_on_its_day():
	var ev: Dictionary = DataDB.chronicle.events[0]
	var rel0 := GameState.relation("kozacy")
	GameState.day = int(ev.day) - 1
	assert_eq(Chronicle.on_new_day(GameState).size(), 0)
	assert_false(GameState.chronicle_fired.has(ev.id))
	GameState.day = int(ev.day)
	var shown := Chronicle.on_new_day(GameState)
	assert_eq(shown.size(), 1)
	assert_eq(shown[0].id, ev.id)
	assert_true(GameState.chronicle_fired.has(ev.id))
	var rel1 := GameState.relation("kozacy")
	assert_lt(rel1, rel0)
	assert_eq(Chronicle.on_new_day(GameState).size(), 0)
	assert_eq(GameState.relation("kozacy"), rel1, "drugi raz bez skutków")
	assert_eq(GameState.chronicle_log.size(), 1)


func test_stale_events_only_logged():
	GameState.day = 300
	var rel0 := GameState.relation("kozacy")
	var shown := Chronicle.on_new_day(GameState)
	for e in shown:
		assert_true(int(e.day) >= 300 - int(DataDB.chronicle.stale_days))
	assert_gt(GameState.chronicle_log.size(), shown.size())
	assert_eq(GameState.map_parties.filter(func(p): return WarSim.is_army(p)).size() <= 4, true)
	assert_ne(GameState.relation("kozacy"), rel0 - 999)


func test_event_spawns_army_and_owner_change():
	GameState.day = 27
	Chronicle.on_new_day(GameState)
	var armies := WarSim.armies(GameState.map_parties)
	assert_eq(armies.size(), 1)
	assert_true(MapAI.size_of(armies[0]) >= 40)
	assert_true(GameState.parties_dirty)
	GameState.day = 268
	Chronicle.on_new_day(GameState)
	assert_eq(GameState.location_faction("kijow"), "kozacy")
	assert_eq(GameState.location_faction("lwow"), "rp")


func test_recruit_price_flag():
	GameState.gold = 5000
	var base := GameState.recruit_cost("lwow", "pacholek")
	GameState.chronicle_flags["panika"] = GameState.day + 10
	assert_gt(GameState.recruit_cost("lwow", "pacholek"), base)
	GameState.day += 11
	assert_eq(GameState.recruit_cost("lwow", "pacholek"), base)


func test_siege_progress_and_capture():
	var a := _army_at("zbaraz")
	a.x += 1.0
	var ev := _tick(1.0)
	assert_eq(a.state, "siege")
	assert_true(GameState.sieges.has("zbaraz"))
	assert_eq(ev[0].type, "siege_start")
	assert_eq(GameState.location_faction("zbaraz"), "rp")
	var hours := WarSim.siege_hours(DataDB.get_location("zbaraz"), a)
	_tick(hours * 0.5)
	assert_eq(GameState.location_faction("zbaraz"), "rp", "w połowie oblężenia jeszcze nie padło")
	var ev2 := _tick(hours)
	assert_eq(GameState.location_faction("zbaraz"), "kozacy")
	assert_false(GameState.sieges.has("zbaraz"))
	assert_eq(ev2.filter(func(e): return e.type == "captured").size(), 1)
	assert_false(GameState.map_parties.has(a))


func test_player_in_town_delays_fall():
	var a := _army_at("zbaraz")
	_tick(1.0)
	GameState.current_location = "zbaraz"
	_tick(WarSim.siege_hours(DataDB.get_location("zbaraz"), a) * 2.0)
	assert_eq(GameState.location_faction("zbaraz"), "rp")
	GameState.current_location = ""
	_tick(2.0)
	assert_eq(GameState.location_faction("zbaraz"), "kozacy")


func test_relief_cancels_siege():
	var a := _army_at("zbaraz")
	_tick(1.0)
	assert_true(GameState.sieges.has("zbaraz"))
	# oblegający rozbity (przez gracza albo odsiecz): oblężenie znika, miasto zostaje
	GameState.map_parties.erase(a)
	var ev := _tick(1.0)
	assert_eq(ev.filter(func(e): return e.type == "lifted").size(), 1)
	assert_false(GameState.sieges.has("zbaraz"))
	_tick(500.0)
	assert_eq(GameState.location_faction("zbaraz"), "rp")


func test_player_beating_besieger_rewards():
	var a := _army_at("zbaraz")
	_tick(1.0)
	var fame := GameState.fame
	var rel := GameState.relation("rp")
	assert_true(Chronicle.on_army_beaten(GameState, a))
	assert_gt(GameState.fame, fame)
	assert_gt(GameState.relation("rp"), rel)
	GameState.map_parties.erase(a)
	var ev := _tick(1.0)
	assert_eq(ev.filter(func(e): return e.type == "lifted").size(), 0, "bez drugiego komunikatu")
	assert_false(GameState.sieges.has("zbaraz"))
	assert_eq(GameState.chronicle_log.size(), 1)


func test_launch_respects_start_day_and_limit():
	var ctx := Chronicle.war_ctx(GameState)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 50:
		assert_true(WarSim.launch(5, ctx, rng).is_empty())
	var got := 0
	for i in 400:
		var a := WarSim.launch(100, ctx, rng)
		if not a.is_empty():
			got += 1
			assert_true(DataDB.locations.has(a.goal))
			assert_eq(a.state, "march")
	assert_gt(got, 0)
	for i in 6:
		_army_at("lwow")
	assert_true(WarSim.launch(100, Chronicle.war_ctx(GameState), rng).is_empty())


func test_target_is_enemy_town():
	var ctx := Chronicle.war_ctx(GameState)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var t := WarSim.pick_target("kozacy", Vector2(73, 32), false, ctx, rng)
	assert_eq(DataDB.get_location(t).faction, "rp")
	assert_ne(DataDB.get_location(t).type, "village")
	assert_eq(WarSim.pick_target("rp", Vector2(0, 0), true, ctx, rng), "", "nic do odbicia")
	GameState.location_owner["kijow"] = "kozacy"
	assert_eq(WarSim.pick_target("rp", Vector2(0, 0), true, Chronicle.war_ctx(GameState), rng), "kijow")


func test_save_roundtrip_and_old_save():
	GameState.location_owner["kijow"] = "kozacy"
	GameState.chronicle_fired.append("kozacy_ruszaja")
	GameState.chronicle_flags["panika"] = 90
	GameState.chronicle_log.append({ "day": 27, "id": "x", "title": "T", "text": "t", "kind": "event" })
	var a := _army_at("zbaraz")
	_tick(1.0)
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	GameState.new_game()
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.location_faction("kijow"), "kozacy")
	assert_true(GameState.chronicle_fired.has("kozacy_ruszaja"))
	assert_eq(GameState.chronicle_flags.panika, 90)
	assert_eq(GameState.chronicle_log.size(), 1)
	assert_true(GameState.sieges.has("zbaraz"))
	var back := GameState.find_map_party(int(a.id))
	assert_eq(back.state, "siege")
	assert_eq(int(back.target_army if back.has("target_army") else 0), 0)
	# stary zapis bez pól kroniki
	var d := GameState.to_dict()
	for k in ["location_owner", "chronicle_fired", "chronicle_log", "chronicle_flags", "sieges"]:
		d.erase(k)
	GameState.from_dict(d)
	assert_eq(GameState.location_faction("kijow"), "rp")
	assert_eq(GameState.chronicle_log.size(), 0)
	assert_eq(GameState.sieges.size(), 0)
