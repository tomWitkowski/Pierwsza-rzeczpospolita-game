extends GutTest
## Anioły: dane, sanktuarium, zstąpienie w bitwie, armie królewskie, aury i model.

var rng := RandomNumberGenerator.new()


func before_each():
	rng.seed = 11
	DataDB.load_all()


func _cfg() -> Dictionary:
	return DataDB.angels


func test_data_valid():
	assert_eq(Angels.validate(_cfg(), DataDB.units, DataDB.locations).size(), 0)
	for uid in AngelModels.IDS:
		assert_true(DataDB.units.has(uid), uid)
		assert_eq(DataDB.units[uid].faction, "rp")
		assert_eq(int(DataDB.units[uid].weekly_wage), 0)
		assert_false(MonsterAbilities.cfg_for(uid).is_empty())
		assert_true(AngelModels.BAR_HEIGHT.has(uid) and AngelModels.SHADOW.has(uid))
		assert_true(Hints.codex().get("units", {}).has(uid), "kodeks " + uid)
	assert_gt(float(DataDB.units.archaniol.hp), float(DataDB.units.aniol_straznik.hp))
	assert_gt(float(DataDB.units.aniol_straznik.hp), float(DataDB.units.kolos.hp) * 0.3)


func test_model_builds_and_is_light():
	for uid in AngelModels.IDS:
		var n := AngelModels.tri_count(AngelModels.body(uid))
		assert_true(n > 200 and n < 4000, "%s: %d trójkątów" % [uid, n])
	assert_gt(AngelModels.scale_of("archaniol"), AngelModels.scale_of("aniol_straznik"))
	assert_true(AngelModels.is_angel("archaniol"))
	assert_false(AngelModels.is_angel("kolos"))


func test_sanctuary_flow():
	var st := Angels.default_state()
	var s: Dictionary = _cfg().sanctuary
	var loc := String(s.location)
	assert_eq(Angels.sanctuary_status(_cfg(), st, "krakow", 9999, 100, 50, {}), "")
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, int(s.min_fame) - 1, 100, 50, {}), "locked")
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, int(s.min_fame), int(s.min_relation) - 1, 50, {}), "locked")
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, int(s.min_fame), 50, 50, {}), "offer")
	st.vigil_day = 50
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, 9999, 50, 51, {}), "vigil")
	assert_eq(Angels.vigil_days_left(_cfg(), st, 51), int(s.vigil_days) - 1)
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, 9999, 50, 50 + int(s.vigil_days), {}), "ready")
	var full := { "aniol_straznik": int(s.max_in_party) }
	assert_eq(Angels.sanctuary_status(_cfg(), st, loc, 9999, 50, 99, full), "full")


func test_gamestate_pilgrimage():
	var gs = GameState
	var saved := [gs.gold, gs.fame, gs.day, gs.party.duplicate(), gs.angel_state.duplicate()]
	gs.angel_state = Angels.default_state()
	gs.party = {}
	var s: Dictionary = _cfg().sanctuary
	var loc := String(s.location)
	gs.fame = int(s.min_fame) + 10
	gs.gold = int(s.donation) + 5
	gs.day = 40
	gs.faction_relations[gs.location_faction(loc)] = 80
	assert_eq(gs.sanctuary_status(loc), "offer")
	assert_eq(gs.sanctuary_donate(), "")
	assert_eq(gs.gold, 5)
	assert_ne(gs.sanctuary_claim(), "")   # czuwanie jeszcze trwa
	gs.day = 40 + int(s.vigil_days)
	assert_eq(gs.sanctuary_claim(), "")
	assert_eq(int(gs.party.get("aniol_straznik", 0)), 1)
	assert_eq(int(gs.angel_state.grants), 1)
	var d: Dictionary = gs.to_dict()
	assert_true(d.has("angel_state"))
	gs.gold = saved[0]
	gs.fame = saved[1]
	gs.day = saved[2]
	gs.party = saved[3]
	gs.angel_state = saved[4]


func test_old_save_tolerated():
	var gs = GameState
	var d: Dictionary = gs.to_dict()
	d.erase("angel_state")
	var keep: Dictionary = gs.angel_state.duplicate()
	gs.from_dict(d)
	assert_eq(int(gs.angel_state.vigil_day), -1)
	gs.angel_state = keep


func _field(mine: int, theirs: int, fac: String) -> Array:
	var out := []
	for i in mine:
		out.append({ "side": 0, "faction": "rp", "hp": 100.0 })
	for i in theirs:
		out.append({ "side": 1, "faction": fac, "hp": 100.0 })
	return out


func test_descent_rules():
	var c := _cfg()
	var t := float(c.descent.min_time_s) + 1.0
	# przegrywamy z Pomiotem: zstępuje (rzut niski)
	assert_ne(Angels.descent_pick(c, t, _field(20, 80, "pomiot"), 0, 0.0, 1.0), "")
	# rzut wysoki: nie
	assert_eq(Angels.descent_pick(c, t, _field(20, 80, "pomiot"), 0, 0.99, 1.0), "")
	# za wcześnie
	assert_eq(Angels.descent_pick(c, 1.0, _field(20, 80, "pomiot"), 0, 0.0, 1.0), "")
	# wygrywamy
	assert_eq(Angels.descent_pick(c, t, _field(80, 20, "pomiot"), 0, 0.0, 1.0), "")
	# zwykły wróg
	assert_eq(Angels.descent_pick(c, t, _field(20, 80, "kozacy"), 0, 0.0, 1.0), "")
	# orkowie
	assert_ne(Angels.descent_pick(c, t, _field(20, 80, "orkowie"), 0, 0.0, 1.0), "")
	# już raz zstąpił
	assert_eq(Angels.descent_pick(c, t, _field(20, 80, "pomiot"), 1, 0.0, 1.0), "")
	# mała bitwa
	assert_eq(Angels.descent_pick(c, t, _field(5, 20, "pomiot"), 0, 0.0, 1.0), "")
	# archanioł przy niskim drugim rzucie
	assert_eq(Angels.descent_pick(c, t, _field(20, 80, "pomiot"), 0, 0.0, 0.0), "archaniol")


func test_map_army_rare():
	var c := _cfg()
	var d := { "faction": "rp", "units": { "husarz": 70 } }
	assert_false(Angels.maybe_join_army(c, d, 5, 0.0), "za wcześnie")
	assert_false(Angels.maybe_join_army(c, d, 300, 0.99), "rzut")
	assert_true(Angels.maybe_join_army(c, d, 300, 0.0))
	assert_eq(int(d.units.aniol_straznik), 1)
	assert_false(Angels.maybe_join_army(c, d, 300, 0.0), "tylko jeden")
	assert_false(Angels.maybe_join_army(c, { "faction": "kozacy", "units": { "x": 99 } }, 300, 0.0))
	assert_false(Angels.maybe_join_army(c, { "faction": "rp", "units": { "x": 5 } }, 300, 0.0), "mała armia")


func _sim(player: Dictionary, enemy: Dictionary) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, DataDB.battle, rng, 70, false)
	sim.phase = "battle"
	return sim


func _first(sim: BattleSim, uid: String) -> BattleSim.Unit:
	for u in sim.units:
		if u.uid == uid:
			return u
	return null


func test_angel_no_banner_and_fear_immune():
	var sim := _sim({ "aniol_straznik": 1, "piechota_lanowa": 5 }, { "kolos": 1 })
	var a := _first(sim, "aniol_straznik")
	assert_false(a.is_bearer)
	var kolos := _first(sim, "kolos")
	kolos.pos = a.pos + Vector2(3, 0)
	var m0 := a.morale
	for i in 40:
		sim.step(0.1)
	assert_true(a.morale >= m0 - 0.01, "anioł nie traci morale od trwogi")


func test_holy_damage_and_aura():
	var sim := _sim({ "aniol_straznik": 1, "piechota_lanowa": 3 }, { "zebacz": 2, "piechota_lanowa": 1 })
	var a := _first(sim, "aniol_straznik")
	var zeb := _first(sim, "zebacz")
	var man := _first(sim, "piechota_lanowa")
	for u in sim.units:
		if u.side == 1 and u.uid == "piechota_lanowa":
			man = u
	assert_almost_eq(sim._abil.holy_mult(a, zeb), float(MonsterAbilities.cfg_for("aniol_straznik").holy.damage_mult_vs_foes), 0.001)
	assert_eq(sim._abil.holy_mult(a, man), 1.0)
	assert_eq(sim._abil.holy_mult(man, zeb), 1.0)
	# aura: swoi odzyskują morale, potwory je tracą
	var ally: BattleSim.Unit = null
	for u in sim.units:
		if u.side == 0 and u.uid == "piechota_lanowa":
			ally = u
	ally.pos = a.pos + Vector2(2, 0)
	zeb.pos = a.pos + Vector2(4, 0)
	ally.morale = 10.0
	zeb.morale = zeb.morale_max
	for i in 30:
		sim._abil.tick(sim, 0.25)
	assert_gt(ally.morale, 10.0)
	assert_lt(zeb.morale, zeb.morale_max)


func test_descent_in_sim():
	var sim := _sim({ "piechota_lanowa": 30 }, { "larwa": 120 })
	assert_true(sim.prepare_angel_descent(_cfg(), DataDB.units))
	var angel: BattleSim.Unit = sim.angel_squad.units[0]
	assert_false(angel.alive())
	var live := sim.units.size()
	assert_gt(live, 0)
	var c: Dictionary = _cfg().duplicate(true)
	c.descent.chance = 1.0
	c.descent.min_time_s = 0.0
	c.descent.losing_ratio = 99.0
	c.descent.min_fighters = 10
	sim.angel_cfg = c
	sim.time = 10.0
	sim.events.clear()
	var got := false
	for i in 30:
		sim.step(0.5)
		for e in sim.events:
			if e.type == "angel_descend":
				got = true
		if got:
			break
	assert_true(got, "anioł zstąpił")
	assert_true(angel.alive())
	assert_eq(sim.angels_descended, 1)
	assert_eq(angel.side, 0)


func test_no_descent_without_foes():
	var sim := _sim({ "piechota_lanowa": 10 }, { "piechota_lanowa": 10 })
	assert_false(sim.prepare_angel_descent(_cfg(), DataDB.units))
