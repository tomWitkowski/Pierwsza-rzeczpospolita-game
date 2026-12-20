extends GutTest
## Szwedzi: frakcja, jednostki, modele, armie na mapie, desant, teren w bitwie, zapis.

class Gs extends RefCounted:
	var location_owner := {}
	var map_parties := []
	var sieges := {}
	var day := 210
	var next_party_id := 1
	var current_location := ""
	var recruit_pools := {}

const OWN_UNITS := ["szwedzki_pikinier", "szwedzki_muszkieter", "szwedzki_dragon", "szwedzki_rajtar", "szwedzka_artyleria", "gwardia_szwedzka"]
var gs: Gs
var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 5
	DataDB.load_all()
	gs = Gs.new()


func after_each():
	DataDB.load_all()


func test_faction_places_units():
	assert_true(DataDB.factions.has("szwecja"))
	assert_eq(DataDB.get_location("szczecin").faction, "szwecja")
	assert_eq(DataDB.get_location("stralsund").faction, "szwecja")
	assert_eq(DataDB.get_location("wolgast").faction, "szwecja")
	for id in OWN_UNITS:
		var u: Dictionary = DataDB.units[id]
		assert_eq(u.faction, "szwecja")
		assert_gt(float(u.get("morale_bonus", 0.0)), 0.0, id)
		assert_true(Hints.codex().get("units", {}).has(id), "kodeks: %s" % id)
	assert_gt(float(DataDB.units.szwedzka_artyleria.range), 30.0)
	assert_gt(float(DataDB.units.szwedzka_artyleria.splash), 1.0)


func test_swedes_are_hostile_to_player_and_rp():
	assert_true(int(DataDB.get_faction("szwecja").player_relation) <= -15)
	assert_true(MapAI.are_enemies("szwecja", "rp", DataDB.factions))
	assert_true(MapAI.are_enemies("szwecja", "dania", DataDB.factions))


func test_templates_use_known_units():
	for key in Swedes.cfg().templates:
		for uid in Swedes.cfg().templates[key].units:
			assert_true(DataDB.units.has(uid), uid)
			assert_eq(DataDB.units[uid].faction, "szwecja")
	for t in Swedes.cfg().war.templates:
		assert_true(Swedes.cfg().templates.has(t.id))


func test_models_have_blue_yellow_look():
	for id in OWN_UNITS:
		var u: Dictionary = DataDB.units[id]
		if true:
			var lk := UnitModels.look(String(u.id))
			assert_true(String(lk[3]).begins_with("swede"), u.id)
			var m: ArrayMesh = UnitModels.body(String(u.id), bool(u.mounted), Color("1f5fa8"), Color("f2c230"), 0, 0)
			assert_gt(m.get_surface_count(), 0)
			var far: ArrayMesh = UnitModels.body(String(u.id), bool(u.mounted), Color("1f5fa8"), Color("f2c230"), 0, 1)
			assert_gt(far.get_surface_count(), 0)


func test_inactive_before_start_day():
	gs.day = 100
	assert_false(Swedes.active(gs))
	for i in 200:
		assert_true(Swedes.launch(gs, rng).is_empty())


func test_launch_creates_army_after_start():
	var found := false
	for i in 300:
		var r := Swedes.launch(gs, rng)
		if not r.is_empty():
			found = true
			assert_true(WarSim.is_army(r.army))
			assert_eq(r.army.faction, "szwecja")
			assert_ne(String(r.army.goal), "")
			break
	assert_true(found)


func test_launch_respects_max_armies():
	var cap := int(Swedes.cfg().war.max_armies)
	for i in cap:
		gs.map_parties.append(Swedes.make_army("szwecja_pulk", i + 1, Vector2(-64.8, -32.7), "poznan", rng))
	assert_eq(Swedes.armies_of(gs), cap)
	for i in 100:
		assert_true(Swedes.launch(gs, rng).is_empty())


func test_landing_goals_skip_held_places():
	gs.location_owner["gdansk"] = "szwecja"
	assert_false(Swedes.landing_goals(gs).has("gdansk"))
	assert_true(Swedes.landing_goals(gs).has("elblag"))


func test_template_gating_by_day():
	for i in 40:
		assert_eq(Swedes.pick_template(201, rng), "szwecja_pulk")


func test_apply_terrain_weakens_in_canyon():
	var sim := BattleSim.new()
	var u := BattleSim.Unit.new()
	u.faction = "szwecja"
	u.morale = 70.0
	u.morale_max = 70.0
	u.speed = 4.0
	var o := BattleSim.Unit.new()
	o.faction = "rp"
	o.morale = 70.0
	o.morale_max = 70.0
	o.speed = 4.0
	sim.units = [u, o]
	Swedes.apply_terrain(sim, "kanion")
	assert_lt(u.morale, 70.0)
	assert_lt(u.speed, 4.0)
	assert_eq(o.morale, 70.0)
	Swedes.apply_terrain(sim, "steppe")
	assert_gt(u.morale_max, 0.0)


func test_swedish_unit_has_morale_bonus_in_sim():
	var u: Dictionary = DataDB.units.gwardia_szwedzka
	assert_gt(float(u.morale_bonus), 20.0)


func test_save_roundtrip_keeps_swedes_and_fills_relations():
	GameState.new_game()
	GameState.swedes = { "landings": 2, "started": true }
	var d: Dictionary = GameState.to_dict()
	d["faction_relations"].erase("szwecja")
	GameState.new_game()
	GameState.from_dict(d)
	assert_eq(int(GameState.swedes.landings), 2)
	assert_true(GameState.swedes.started)
	assert_true(GameState.faction_relations.has("szwecja"))
	assert_true(GameState.is_hostile("szwecja"))
	d.erase("swedes")
	GameState.from_dict(d)
	assert_eq(int(GameState.swedes.landings), 0)
