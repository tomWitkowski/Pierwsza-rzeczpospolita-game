extends GutTest
## Orkowie z Sudetów: dane, wyprawy, zdobycie i odbicie miejsc, zapis oraz modele i okrzyk szamana.

class Gs extends RefCounted:
	var location_owner := {}
	var orcs := { "prev": {}, "down_until": 0 }
	var map_parties := []
	var recruit_pools := {}
	var sieges := {}
	var day := 40
	var next_party_id := 1

var gs: Gs
var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 11
	DataDB.load_all()
	gs = Gs.new()


func after_each():
	DataDB.load_all()


func test_faction_units_places_exist():
	assert_true(DataDB.factions.has("orkowie"))
	assert_eq(DataDB.get_location("klowisko").faction, "orkowie")
	assert_eq(DataDB.get_location("zebata_brama").faction, "orkowie")
	var n := 0
	for u in DataDB.units.values():
		if u.faction == "orkowie":
			n += 1
			assert_true(OrcModels.is_orc(u.id), "model dla %s" % u.id)
	assert_gt(n, 5)
	assert_true(DataDB.units.has("ork_troll"))
	assert_gt(int(DataDB.units.ork_troll.hp), 1000)


func test_orcs_hate_everyone_and_are_hostile():
	for f in DataDB.factions.values():
		if f.id != "orkowie":
			assert_eq(int(DataDB.factions.orkowie.relations.get(f.id, 0)), -100, f.id)
			assert_eq(int(f.relations.get("orkowie", 0)), -100, f.id)
	assert_true(GameState.is_hostile("orkowie"))
	assert_true(MapAI.are_enemies("orkowie", "pomiot", DataDB.factions))
	assert_true(MapAI.are_enemies("orkowie", "rp", DataDB.factions))


func test_templates_use_known_units_and_horde_is_big():
	for key in Orcs.cfg().templates:
		for uid in Orcs.cfg().templates[key].units:
			assert_true(DataDB.units.has(uid), uid)
	var total := 0
	for uid in Orcs.cfg().templates.orkowie_horda.units:
		total += int(Orcs.cfg().templates.orkowie_horda.units[uid][0])
	assert_gt(total, 99)
	var big := Orcs.make_army("orkowie_horda", 5, DataDB.get_location("klowisko"), "cieszyn", rng)
	assert_true(WarSim.is_army(big))
	assert_eq(big.faction, "orkowie")
	assert_between(MapAI.size_of(big), 100, 210)


func test_no_launch_before_start_day_or_while_down():
	gs.day = Orcs.start_day() - 1
	DataDB.orcs_cfg.war["launch_chance_per_day"] = 1.0
	assert_true(Orcs.launch(gs, rng).is_empty())
	gs.day = Orcs.start_day() + 3
	assert_false(Orcs.launch(gs, rng).is_empty())
	gs.orcs["down_until"] = gs.day + 5
	assert_true(Orcs.launch(gs, rng).is_empty())


func test_launch_targets_are_near_and_not_orc_held():
	DataDB.orcs_cfg.war["launch_chance_per_day"] = 1.0
	var home := Vector2(float(DataDB.get_location("klowisko").x), float(DataDB.get_location("klowisko").z))
	for c in Orcs.candidates(gs):
		var l: Dictionary = DataDB.get_location(c.id)
		assert_lt(home.distance_to(Vector2(float(l.x), float(l.z))), float(Orcs.cfg().war.home_range) + 0.01)
		assert_ne(Orcs.owner_of(gs, c.id), "orkowie")
		assert_ne(l.type, "city")
	var a := Orcs.launch(gs, rng)
	assert_eq(a.state, "march")
	assert_ne(a.goal, "")


func test_army_cap_and_place_cap():
	DataDB.orcs_cfg.war["launch_chance_per_day"] = 1.0
	DataDB.orcs_cfg.war["max_armies"] = 1
	gs.map_parties.append({ "id": 1, "army": true, "faction": "orkowie", "goal": "cieszyn", "state": "march", "units": {}, "x": 0.0, "z": 0.0 })
	assert_true(Orcs.launch(gs, rng).is_empty())
	gs.map_parties.clear()
	DataDB.orcs_cfg.war["max_places"] = 1
	gs.location_owner["cieszyn"] = "orkowie"
	assert_true(Orcs.launch(gs, rng).is_empty())


func test_capture_and_retake_restore_previous_owner():
	gs.location_owner["cieszyn"] = "orkowie"
	Orcs.on_captured(gs, "cieszyn", "rp", "orkowie")
	assert_true(Orcs.is_held(gs, "cieszyn"))
	assert_eq(Orcs.conquered(gs), ["cieszyn"])
	gs.map_parties.append(Orcs.make_garrison("cieszyn", 9, Vector2.ZERO, rng))
	var r := Orcs.retake(gs, "cieszyn")
	assert_eq(r.to, "rp")
	assert_false(Orcs.is_held(gs, "cieszyn"))
	assert_true(gs.map_parties.is_empty())
	assert_true(Orcs.retake(gs, "cieszyn").is_empty())


func test_gate_retake_goes_to_defender_and_home_cannot_be_retaken():
	assert_true(Orcs.is_held(gs, Orcs.gate_id()))
	var r := Orcs.retake(gs, Orcs.gate_id())
	assert_eq(r.to, "rp")
	assert_false(Orcs.is_held(gs, Orcs.gate_id()))
	assert_true(Orcs.retake(gs, Orcs.home_id()).is_empty())


func test_stronghold_defeat_pauses_invasion():
	var r := Orcs.stronghold_defeated(gs)
	assert_eq(r.until, gs.day + int(Orcs.cfg().stronghold_defeat.down_days))
	assert_true(Orcs.is_down(gs))
	gs.day = r.until
	assert_false(Orcs.is_down(gs))


func test_third_party_capture_removes_orc_garrison():
	gs.location_owner["cieszyn"] = "orkowie"
	gs.map_parties.append(Orcs.make_garrison("cieszyn", 3, Vector2.ZERO, rng))
	gs.location_owner["cieszyn"] = "rp"
	Orcs.on_captured(gs, "cieszyn", "orkowie", "rp")
	assert_true(gs.map_parties.is_empty())


func test_garrisons_differ_by_place():
	var home := Orcs.make_garrison("klowisko", 1, Vector2(-40, 0), rng)
	var plain := Orcs.make_garrison("cieszyn", 2, Vector2(-40, 0), rng)
	assert_true(home.units.has("ork_wodz"))
	assert_gt(MapAI.size_of(home), MapAI.size_of(plain))
	assert_eq(home.garrison_of, "klowisko")


func test_orcs_state_survives_save():
	GameState.new_game()
	GameState.orcs.prev["cieszyn"] = "rp"
	GameState.orcs["down_until"] = 77
	var text := JSON.stringify(SaveFormat.wrap(GameState.to_dict(), 0))
	GameState.new_game()
	GameState.from_dict(SaveFormat.unwrap(JSON.parse_string(text)))
	assert_eq(GameState.orcs.prev.get("cieszyn"), "rp")
	assert_eq(int(GameState.orcs.down_until), 77)
	var d := GameState.to_dict()
	d.erase("orcs")
	GameState.from_dict(d)
	assert_eq(int(GameState.orcs.down_until), 0)


func test_models_have_both_lods_and_giants_are_scaled():
	for uid in ["ork_topornik", "ork_lucznik", "ork_tarczownik", "ork_wilczy_jezdziec", "ork_szaman", "ork_ogr", "ork_troll", "ork_wodz"]:
		var mounted: bool = DataDB.units[uid].mounted
		var near := UnitModels.body(uid, mounted, Color("4a6b2a"), Color("c9b27a"), 0, 0)
		var far := UnitModels.body(uid, mounted, Color("4a6b2a"), Color("c9b27a"), 0, 1)
		assert_gt(UnitLod.triangles(near), UnitLod.triangles(far), uid)
		assert_gt(UnitLod.triangles(far), 40, uid)
		assert_eq(UnitModels.look(uid)[1], OrcModels.weapon_kind(uid))
	assert_gt(OrcModels.scale_of("ork_troll"), OrcModels.scale_of("ork_ogr"))
	assert_eq(OrcModels.scale_of("czeladz"), 1.0)


func test_shaman_warcry_boosts_allies():
	var ab := MonsterAbilities.cfg_for("ork_szaman")
	assert_true(ab.has("warcry"))
	var m := MonsterAbilities.new()
	var u := { "ab": { "rage_mult": 1.25 } }
	assert_almost_eq(m.swarm_mult(u), 1.25, 0.001)
	assert_true(MonsterAbilities.cfg_for("ork_troll").has("stomp"))


func test_codex_and_chronicle_announce_orcs():
	assert_true(Hints.codex().get("factions", {}).has("orkowie"))
	var found := false
	for ev in DataDB.chronicle.get("events", []):
		if String(ev.id) == "orkowie_zeszli":
			found = true
			assert_eq(int(ev.day), Orcs.start_day())
	assert_true(found)
