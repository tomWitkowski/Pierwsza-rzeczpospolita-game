extends GutTest
## Pomiot: zakażenie, upadek grodów, odbijanie, gniazdo, zapis i werbunek.

class Gs extends RefCounted:
	var location_owner := {}
	var infection := {}
	var infection_prev := {}
	var infection_shield := {}
	var nest_down_until := 0
	var infection_started := false
	var map_parties := []
	var recruit_pools := {}
	var sieges := {}
	var day := 1
	var next_party_id := 1

var _added: Array = []
var gs: Gs
var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 5
	_added.clear()
	DataDB.load_all()
	var spots := { "aalborg": ["town", "dania", 0.0, 0.0], "aarhus": ["town", "dania", 12.0, 8.0], "ribe": ["village", "dania", 20.0, 15.0],
		"skagen": ["village", "dania", -6.0, -9.0], "gniazdo": ["nest", "pomiot", -10.0, -14.0], "kopenhaga": ["city", "dania", 150.0, 0.0] }
	for id in spots:
		var s: Array = spots[id]
		DataDB.locations[id] = { "id": id, "name": id, "type": s[0], "faction": s[1], "x": s[2], "z": s[3] }
	gs = Gs.new()
	DataDB.infection_cfg["start_owned"] = { "aalborg": "dania" }


func _restore():
	DataDB.load_all()


func after_each():
	_restore()


func test_start_owned_and_nest_is_infected():
	Infection.ensure_start(gs)
	assert_eq(gs.location_owner.get("aalborg"), "pomiot")
	assert_eq(gs.infection_prev.get("aalborg"), "dania")
	Infection.step_day(gs)
	assert_eq(Infection.level(gs, "aalborg"), 1.0)
	_restore()


func test_spread_over_days_is_gradual():
	Infection.step_day(gs)
	var l1 := Infection.level(gs, "aarhus")
	assert_gt(l1, 0.0)
	assert_lt(l1, 1.0)
	for i in 3:
		gs.day += 1
		Infection.step_day(gs)
	assert_gt(Infection.level(gs, "aarhus"), l1)
	assert_eq(Infection.level(gs, "kopenhaga"), 0.0, "poza promieniem zaraza nie sięga")
	_restore()


func test_full_infection_next_to_pomiot_falls():
	for i in 60:
		gs.day += 1
		Infection.step_day(gs)
	assert_eq(gs.location_owner.get("aarhus"), "pomiot")
	assert_eq(gs.infection_prev.get("aarhus"), "dania")
	assert_ne(gs.location_owner.get("kopenhaga", ""), "pomiot")
	_restore()


func test_no_capture_when_not_adjacent_and_no_army():
	DataDB.infection_cfg.capture["adjacent_radius"] = 1.0
	Infection.step_day(gs)
	gs.infection["aarhus"] = 1.0
	gs.day += 1
	Infection.step_day(gs)
	assert_ne(gs.location_owner.get("aarhus", ""), "pomiot")
	gs.map_parties.append({ "faction": "pomiot", "x": 12.0, "z": 8.0, "units": {} })
	gs.infection["aarhus"] = 1.0
	gs.day += 1
	Infection.step_day(gs)
	assert_eq(gs.location_owner.get("aarhus"), "pomiot")
	_restore()


func test_retake_restores_previous_owner_and_recedes():
	Infection.ensure_start(gs)
	var r := Infection.retake(gs, "aalborg")
	assert_eq(r.to, "dania")
	assert_ne(Infection.owner_of(gs, "aalborg"), "pomiot")
	var l0 := Infection.level(gs, "aalborg")
	assert_lt(l0, 1.0)
	gs.day += 1
	Infection.step_day(gs)
	assert_lt(Infection.level(gs, "aalborg"), l0)
	assert_true(Infection.retake(gs, "gniazdo").is_empty(), "gniazda nie da się odbić")
	_restore()


func test_nest_defeat_recedes_and_stops_armies():
	Infection.step_day(gs)
	gs.infection["aarhus"] = 0.6
	gs.day = 40
	var rr := RandomNumberGenerator.new()
	DataDB.infection_cfg.war["launch_chance_per_day"] = 1.0
	assert_false(Infection.launch(gs, rr).is_empty(), "przed porażką rój rusza")
	var r := Infection.nest_defeated(gs)
	assert_gt(r.until, gs.day)
	assert_lt(Infection.level(gs, "aarhus"), 0.6)
	assert_true(Infection.launch(gs, rr).is_empty())
	var before := Infection.level(gs, "aarhus")
	gs.day += 1
	Infection.step_day(gs)
	assert_lt(Infection.level(gs, "aarhus"), before)
	_restore()


func test_launch_targets_nearest_free_place():
	Infection.ensure_start(gs)
	gs.day = 40
	DataDB.infection_cfg.war["launch_chance_per_day"] = 1.0
	var a := Infection.launch(gs, rng)
	assert_false(a.is_empty())
	assert_eq(a.faction, "pomiot")
	assert_true(WarSim.is_army(a))
	assert_ne(a.goal, "gniazdo")
	_restore()


func test_garrison_has_matka_only_in_nest():
	var g := Infection.make_garrison("aalborg", 1, Vector2(5, 5), rng)
	assert_eq(g.garrison_of, "aalborg")
	assert_false(g.units.has("matka"))
	var n := Infection.make_garrison("gniazdo", 2, Vector2(5, 5), rng)
	assert_eq(int(n.units.get("matka", 0)), 1)
	_restore()


func test_pomiot_hostile_and_never_recruitable():
	assert_true(GameState.is_hostile("pomiot"))
	assert_true(MapAI.are_enemies("pomiot", "kozacy", DataDB.factions))
	for id in ["larwa", "zebacz", "plwacz", "mackowiec", "drazyciel", "matka"]:
		assert_true(DataDB.units.has(id), id)
		assert_false(Infection.recruitable(DataDB.units[id]))
	assert_true(Infection.recruitable(DataDB.units["czeladz"]))
	GameState.new_game()
	GameState.location_owner["lwow"] = "pomiot"
	assert_true(GameState.recruit_pool("lwow").is_empty())
	assert_ne(GameState.recruit("lwow", "larwa"), "")
	GameState.location_owner.erase("lwow")
	for f in DataDB.factions:
		if f != "pomiot":
			assert_eq(int(DataDB.factions[f].relations.get("pomiot", 0)), -100)
	_restore()


func test_save_roundtrip_and_old_save():
	GameState.new_game()
	GameState.infection["aarhus"] = 0.5
	GameState.infection_prev["aalborg"] = "dania"
	GameState.nest_down_until = 99
	var d := GameState.to_dict()
	GameState.new_game()
	GameState.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(float(GameState.infection.get("aarhus")), 0.5)
	assert_eq(GameState.nest_down_until, 99)
	for k in ["infection", "infection_prev", "infection_shield", "nest_down_until", "infection_started"]:
		d.erase(k)
	GameState.from_dict(d)
	assert_true(GameState.infection.is_empty())
	assert_eq(GameState.nest_down_until, 0)
	GameState.new_game()
	_restore()
