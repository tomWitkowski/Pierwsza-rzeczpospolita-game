extends GutTest
## Wodzowie z imienia: wybór do oddziału, pamięć, okupy, ucieczki, niewola gracza, zapis.

var rng := RandomNumberGenerator.new()


func before_each():
	GameState.new_game()
	rng.seed = 11


func test_data_valid_and_enough_lords():
	assert_eq(Lords.validate(DataDB.lords_data, DataDB.factions, DataDB.locations), [])
	for f in ["rp", "kozacy", "tatarzy", "moskwa", "dania", "prusy", "bandy", "pomiot"]:
		var n := 0
		for id in Lords.defs():
			if Lords.defs()[id].faction == f and not ["wisniowiecki", "potocki", "kalinowski", "ossolinski", "firlej", "lanckoronski", "chmielnicki", "krzywonos", "nieczaj", "dzedzalij", "islam_girej", "tuhaj_bej"].has(id):
				n += 1
		assert_true(n >= 4, "min. 4 zmyślonych wodzów: " + f)
	for id in ["wisniowiecki", "potocki", "kalinowski", "ossolinski", "firlej", "lanckoronski", "chmielnicki", "krzywonos", "nieczaj", "dzedzalij", "islam_girej", "tuhaj_bej"]:
		assert_false(Lords.def(id).is_empty(), id)


func test_pick_for_party_respects_faction_and_field():
	GameState.day = 40
	var seen := {}
	for i in 60:
		var id := Lords.pick_for_party("kozacy", rng)
		assert_ne(id, "")
		assert_eq(Lords.defs()[id].faction, "kozacy")
		seen[id] = true
	assert_gt(seen.size(), 2)
	# wódz z oddziałem w polu nie dostaje drugiego
	var parties := [{ "lord_id": "kowalenko" }]
	for i in 60:
		assert_ne(Lords.pick_for_party("kozacy", rng, [], parties), "kowalenko")
	assert_eq(Lords.pick_for_party("nieistniejaca", rng), "")


func test_min_day_and_captive_excluded():
	GameState.day = 1
	for i in 40:
		assert_ne(Lords.pick_for_party("tatarzy", rng), "islam_girej")
	Lords.state("aslan").captive_of = "player"
	for i in 40:
		assert_ne(Lords.pick_for_party("tatarzy", rng), "aslan")


func test_memory_changes_relation_and_text():
	Lords.remember("wolski", "beaten", 41, "bialocerkiew")
	var st := Lords.state("wolski")
	assert_eq(st.memory.size(), 1)
	assert_lt(Lords.relation("wolski"), 0)
	assert_true(Lords.memory_lines("wolski")[0].contains("pod Białą Cerkwią"))
	assert_true(Lords.memory_lines("wolski")[0].contains("41"))
	for i in 20:
		Lords.remember("wolski", "beaten", 50 + i)
	assert_true(st.memory.size() <= int(Lords.cfg().memory_max))
	# wódz strony przyjaznej graczowi nie poluje na niego
	GameState.faction_relations["rp"] = 20
	assert_false(Lords.is_nemesis("wolski"))
	GameState.faction_relations["rp"] = -20
	assert_true(Lords.is_nemesis("wolski"))


func test_spare_bonus_depends_on_trait():
	Lords.remember("rudnicki", "spared", 5)   # honorowy
	Lords.remember("kolyczew", "spared", 5)   # okrutny
	assert_gt(Lords.relation("rudnicki"), Lords.relation("kolyczew"))


func test_ransom_by_trait():
	# ten sam poziom sławy, różne cechy
	Lords.state("rudnicki").renown = 30   # honorowy
	Lords.state("tkacz").renown = 30      # chciwy
	Lords.state("debowski").renown = 30   # okrutny
	assert_gt(Lords.ransom_amount("tkacz"), Lords.ransom_amount("debowski"))
	assert_lt(Lords.ransom_amount("rudnicki"), Lords.ransom_amount("debowski"))
	assert_gt(Lords.handover_amount("tkacz"), 0)
	assert_lt(Lords.handover_amount("tkacz"), Lords.ransom_amount("tkacz"))


func test_defeated_lord_becomes_captive_but_monsters_do_not():
	Lords.on_defeated("tkacz", 10, "czerkasy")
	assert_eq(Lords.state("tkacz").captive_of, "player")
	Lords.on_defeated("skorupa", 10, "gniazdo")
	assert_eq(Lords.state("skorupa").captive_of, "")
	assert_true(Lords.has_memory("skorupa", ["beaten"]))


func test_resolve_prisoner_choices():
	var st := { "gold": 100, "fame": 0, "faction_relations": { "kozacy": 0 }, "player_faction": "rp" }
	Lords.on_defeated("tkacz", 10, "czerkasy")
	var r := Lords.resolve_prisoner("tkacz", "ransom", st, 10)
	assert_eq(st.gold, 100 + int(r.gold))
	assert_eq(Lords.state("tkacz").captive_of, "")
	Lords.on_defeated("sawur", 11, "poltawa")
	var rel := Lords.relation("sawur")
	Lords.resolve_prisoner("sawur", "release", st, 11)
	assert_gt(Lords.relation("sawur"), rel)
	assert_gt(st.fame, 0)
	Lords.on_defeated("czereda", 12, "sicz")
	Lords.resolve_prisoner("czereda", "handover", st, 12)
	assert_eq(Lords.state("czereda").captive_of, "rp")


func test_escape_and_faction_ransom_over_time():
	var lords := {}
	for id in ["tkacz", "czereda", "sawur"]:
		lords[id] = Lords.default_state(id)
		lords[id].captive_of = "player"
		lords[id].since = 1
	lords["kolyczew"] = Lords.default_state("kolyczew")
	lords["kolyczew"].captive_of = "moskwa"
	lords["kolyczew"].since = 1
	var gold := 0
	var escaped := 0
	for day in range(2, 200):
		for ev in Lords.daily_step(lords, day, rng):
			if ev.kind == "ransomed":
				gold += int(ev.gold)
			elif ev.kind == "escaped":
				escaped += 1
	for id in lords:
		assert_eq(lords[id].captive_of, "", id + " w końcu wolny")
	assert_true(gold > 0 or escaped > 0)
	# nikt nie ucieka przed pierwszymi dniami
	var fresh := { "tkacz": Lords.default_state("tkacz") }
	fresh.tkacz.captive_of = "player"
	fresh.tkacz.since = 10
	for day in range(10, 12):
		assert_eq(Lords.daily_step(fresh, day, rng), [])


func test_player_capture_outcomes_by_trait():
	assert_eq(Lords.capture_outcome("rudnicki", 500).kind, "released")      # honorowy
	var greedy := Lords.capture_outcome("tkacz", 500)                       # chciwy
	assert_eq(greedy.kind, "ransom")
	var normal := Lords.capture_outcome("mienszow", 500)                    # ostrożny + chciwy -> okup
	assert_eq(normal.kind, "ransom")
	var cruel := Lords.capture_outcome("debowski", 500)                     # okrutny
	assert_eq(cruel.kind, "cruel")
	assert_gt(cruel.gold_lost, greedy.gold_lost)
	assert_gt(cruel.men_share, 0.0)
	var dung := Lords.capture_outcome("sawur", 500)                         # ostrożny + wielkoduszny
	assert_eq(dung.kind, "released")
	var plain := Lords.capture_outcome("rebacz", 500)                       # porywczy + chciwy
	assert_eq(plain.kind, "ransom")
	assert_gt(greedy.ransom, 0)
	assert_false(Lords.roll_player_capture("matka_roju", rng))


func test_resolve_capture_paths():
	GameState.gold = 1000
	var o := Lords.capture_outcome("debowski", 1000)
	var st := { "gold": 1000, "hero": { "attributes": { "zrecznosc": 3 }, "inventory": ["a", "b", "c"] }, "party": { "czeladz": 20 } }
	var r := Lords.resolve_capture(o, "accept", st, rng)
	assert_eq(st.gold, 1000 - int(o.gold_lost))
	assert_eq(r.items_lost.size(), 2)
	assert_lt(st.party.czeladz, 20)
	var st2 := { "gold": 1000, "hero": { "attributes": { "zrecznosc": 3 }, "inventory": ["a"] }, "party": {} }
	var pay := Lords.resolve_capture(o, "ransom", st2, rng)
	assert_eq(st2.gold, 1000 - int(o.ransom))
	assert_eq(pay.items_lost.size(), 0)
	var hon := Lords.resolve_capture(Lords.capture_outcome("rudnicki", 1000), "accept", { "gold": 1000, "hero": { "inventory": [] }, "party": {} }, rng)
	assert_eq(hon.days, 0)


func test_game_state_capture_flow():
	GameState.gold = 600
	GameState.lord_event = { "type": "captured", "lord_id": "debowski", "place": "tarnopol", "outcome": Lords.capture_outcome("debowski", 600) }
	var day0 := GameState.day
	var rep := GameState.resolve_capture("accept")
	assert_gt(GameState.day, day0)
	assert_lt(GameState.gold, 600)
	assert_eq(GameState.lord_event, {})
	assert_true(rep.has("text"))


func test_save_round_trip():
	Lords.remember("wolski", "beaten", 41, "bialocerkiew")
	Lords.state("tkacz").captive_of = "player"
	GameState.companion_injury = { "mirosz": 30 }
	GameState.lord_event = { "type": "prisoner", "lord_id": "tkacz", "place": "x" }
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	GameState.new_game()
	assert_true(GameState.lords.is_empty())
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.lords.wolski.memory[0].day, 41)
	assert_eq(GameState.lords.tkacz.captive_of, "player")
	assert_eq(GameState.companion_injury.mirosz, 30)
	assert_eq(GameState.lord_event.lord_id, "tkacz")
	# stary zapis bez pól
	var d := GameState.to_dict()
	d.erase("lords")
	d.erase("lord_event")
	d.erase("companion_injury")
	GameState.from_dict(d)
	assert_true(GameState.lords.is_empty())


func test_map_mods_and_ai():
	var rash := { "lord_id": "wolski", "x": 0.0, "z": 0.0 }                 # porywczy
	var careful := { "lord_id": "sawur", "x": 0.0, "z": 0.0 }               # ostrożny
	assert_lt(Lords.map_mods(rash).flee_mult, Lords.map_mods(careful).flee_mult)
	var nem := { "lord_id": "wolski", "nemesis": true, "x": 0.0, "z": 0.0 }
	assert_gt(Lords.map_mods(nem).aggro_mult, Lords.map_mods(rash).aggro_mult)
	var cfg: Dictionary = DataDB.battle.map_parties
	# porywczy nie ucieka przed silniejszym; zwykły oddział tak
	var player := Vector2(2, 0)
	assert_eq(MapAI.decide(rash, player, 10.0, 100.0, false, cfg, true), "chase")
	assert_eq(MapAI.decide({ "x": 0.0, "z": 0.0 }, player, 10.0, 100.0, false, cfg, true), "flee")
	# nemezis ściga gracza także jako "neutralny"
	assert_eq(MapAI.decide(nem, player, 100.0, 50.0, false, cfg, false), "chase")
	assert_eq(MapAI.decide(rash, player, 100.0, 50.0, false, cfg, false), "roam")


func test_assign_sets_lord_for_bandit_chief():
	GameState.day = 30
	var p := { "faction": "bandy", "units": { "watazka": 1, "rozbojnik": 5 } }
	var ok := false
	for i in 5:
		if Lords.assign(p, rng):
			ok = true
			break
	assert_true(ok)
	assert_eq(Lords.defs()[p.lord_id].faction, "bandy")


func test_encounter_lines_depend_on_memory():
	var neutral := Lords.encounter_line("wolski", false, rng)
	assert_ne(neutral, "")
	Lords.remember("wolski", "beaten", 41, "bialocerkiew")
	var found := false
	for i in 12:
		if Lords.encounter_line("wolski", true, rng).contains("pod Białą Cerkwią"):
			found = true
	assert_true(found)


func test_companion_injury_and_banter():
	var r := CompanionLife.apply_down(["Jakub Mirosz"], DataDB.companions, 10, Lords.cfg(), 0.0, false, rng)
	assert_true(r.injured.has("mirosz"))
	assert_true(int(r.injured.mirosz) >= 14)
	assert_eq(r.dead, [])
	var perm := { "ids": [] }
	for i in 30:
		var q := CompanionLife.apply_down(["Jakub Mirosz"], DataDB.companions, 10, Lords.cfg(), 0.0, true, rng)
		perm.ids.append_array(q.dead)
	assert_gt(perm.ids.size(), 0, "przy włączonej opcji śmierć jest możliwa")
	var b := CompanionLife.banter(["ostroga", "wilczur"], DataDB.companions, {}, rng)
	assert_ne(b, "")
	assert_eq(CompanionLife.banter(["ostroga", "wilczur"], DataDB.companions, { "wilczur": 20 }, rng), "")
