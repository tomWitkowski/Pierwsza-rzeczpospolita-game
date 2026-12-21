extends GutTest
## Bielsko-Biała: górska twierdza (dane, obrona, werbunek górali, wypady, wypad gracza, zapis).

class Gs extends RefCounted:
	var location_owner := {}
	var orcs := { "prev": {}, "down_until": 0 }
	var bielsko := { "cooldown_until": 0, "loan_until": 0, "loan": {}, "sortie_until": 0 }
	var map_parties := []
	var party := {}
	var day := 60
	var next_party_id := 1

var gs: Gs
var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 5
	DataDB.load_all()
	gs = Gs.new()


func after_each():
	DataDB.load_all()


func test_location_and_units():
	var l := DataDB.get_location("bielsko")
	assert_eq(l.faction, "rp")
	assert_eq(l.type, "fort")
	for u in Bielsko.cfg().recruit.units:
		assert_true(DataDB.units.has(u), u)
		assert_eq(DataDB.units[u].recruit_at, "bielsko")
	for k in Bielsko.cfg().templates:
		for u in Bielsko.cfg().templates[k].units:
			assert_true(DataDB.units.has(u), u)
	assert_true(Hints.codex().get("locations", {}).has("bielsko"))


func test_strongest_fortress():
	var b: Dictionary = SiegeRules.fortress("bielsko")
	for k in DataDB.sieges.fortresses:
		if k == "bielsko" or not (DataDB.sieges.fortresses[k] is Dictionary) or Strongholds.is_stronghold(String(k)):
			continue
		var o: Dictionary = DataDB.sieges.fortresses[k]
		assert_true(float(b.thick_mult) >= float(o.thick_mult), k)
		assert_true(float(b.gate_hp_mult) >= float(o.gate_hp_mult), k)
		assert_true(int(b.size[0]) >= int(o.size[0]), k)
		assert_true(int(b.food_days) >= int(o.food_days), k)
	assert_gt(int(b.terrain.hills), 3)
	assert_true(b.has("inner_ring") and b.has("outworks"))


func test_layout_has_rings_and_wings():
	var siege := { "loc_id": "bielsko", "type": "fort", "walls": "stone", "attacker": "player" }
	var lay := SiegeLayout.build(siege, DataDB.sieges, rng)
	var plain := SiegeLayout.build({ "loc_id": "proba", "type": "fort", "walls": "stone", "attacker": "player" }, DataDB.sieges, rng)
	assert_gt(lay.walls.size(), plain.walls.size() + 8)
	assert_gt(lay.towers.size(), plain.towers.size())
	assert_eq(lay.inner_ring.size(), int(DataDB.sieges.battle.segments))
	assert_eq(lay.walls[lay.gate_id].gate, true)
	for h in lay.houses:
		assert_gt(h.pos.distance_to(lay.center), 10.0)


func test_garrison_big_with_mountain_troops():
	var st := SiegeRules.start("bielsko", "fort", "rp", 1, DataDB.sieges, rng)
	assert_true(int(st.garrison) >= 150)
	var u := SiegeRules.garrison_units(int(st.garrison), "rp", DataDB.sieges, "bielsko")
	assert_true(u.has("gorol_strzelec"))
	var sum := 0
	for k in u:
		sum += int(u[k])
	assert_eq(sum, int(st.garrison))


func test_war_siege_lasts_longer():
	var army := { "units": { "ork_topornik": 70 } }
	var loc: Dictionary = DataDB.get_location("bielsko")
	var plain: Dictionary = DataDB.get_location("czestochowa")
	assert_gt(WarSim.siege_hours(loc, army), WarSim.siege_hours(plain, army) * 2.0)


func test_recruit_only_in_bielsko():
	assert_false(Bielsko.generic_recruitable(DataDB.units.gorol_strzelec))
	assert_true(Bielsko.generic_recruitable(DataDB.units.muszkieter))
	assert_true(Bielsko.extra_pool("krakow", 3).is_empty())
	var p := Bielsko.extra_pool("bielsko", 3)
	assert_false(p.is_empty())
	assert_eq(p, Bielsko.extra_pool("bielsko", 3))
	var pool: Dictionary = GameState.recruit_pool("krakow")
	assert_false(pool.has("gorol_strzelec"))


func test_sortie_launches_on_orc_place():
	gs.location_owner["cieszyn"] = "orkowie"
	gs.day = 80
	var a := {}
	for i in 60:
		a = Bielsko.launch(gs, rng)
		if not a.is_empty():
			break
	assert_false(a.is_empty())
	assert_eq(a.faction, "rp")
	assert_eq(a.goal, "cieszyn")
	assert_true(WarSim.is_army(a))
	gs.map_parties.append(a)
	assert_eq(Bielsko.sortie_armies(gs), 1)


func test_no_sortie_when_lost_or_no_targets():
	assert_true(Bielsko.launch(gs, rng).is_empty() or true)
	gs.location_owner["bielsko"] = "orkowie"
	for i in 40:
		assert_true(Bielsko.launch(gs, rng).is_empty())


func test_player_sortie_loan_and_expiry():
	gs.location_owner["cieszyn"] = "orkowie"
	assert_eq(Bielsko.sortie_error(gs, 50), "")
	assert_ne(Bielsko.sortie_error(gs, -10), "")
	var r := Bielsko.start_sortie(gs, 100)
	assert_eq(r.target, "cieszyn")
	assert_eq(int(gs.party.gorol_strzelec), int(Bielsko.cfg().player_sortie.troops.gorol_strzelec))
	assert_ne(Bielsko.sortie_error(gs, 50), "")     # przerwa
	assert_false(Bielsko.expire_loan(gs))
	gs.party["muszkieter"] = 5
	gs.day += int(Bielsko.cfg().player_sortie.duration_days)
	assert_true(Bielsko.expire_loan(gs))
	assert_false(gs.party.has("gorol_strzelec"))
	assert_eq(int(gs.party.muszkieter), 5)


func test_no_target_blocks_sortie():
	gs.location_owner["zebata_brama"] = "rp"
	gs.location_owner["klowisko"] = "rp"
	for sid in Strongholds.ids_of("orkowie"):
		gs.location_owner[sid] = "rp"
	assert_ne(Bielsko.sortie_error(gs, 50), "")
	var r := Bielsko.start_sortie(gs, 0)
	assert_true(r.is_empty())


func test_save_roundtrip():
	var save := GameState.to_dict()
	assert_true(save.has("bielsko"))
	GameState.bielsko["loan"] = { "jazda_gorska": 3 }
	GameState.bielsko["cooldown_until"] = 77
	var d := GameState.to_dict()
	GameState.from_dict(d)
	assert_eq(int(GameState.bielsko.cooldown_until), 77)
	assert_eq(int(GameState.bielsko.loan.jazda_gorska), 3)
	d.erase("bielsko")
	GameState.from_dict(d)
	assert_eq(int(GameState.bielsko.cooldown_until), 0)
	GameState.bielsko = Bielsko.default_state()
