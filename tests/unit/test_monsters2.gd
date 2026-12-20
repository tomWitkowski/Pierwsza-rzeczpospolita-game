extends GutTest
## Nowe potwory Pomiotu: larwa kwasowa, skoczek, pancerna oraz giganci (pożeracz, kolos).

var rng := RandomNumberGenerator.new()
const NEW := ["larwa_kwasna", "larwa_skoczek", "larwa_pancerna", "pozeracz", "kolos"]


func before_each():
	rng.seed = 7
	DataDB.load_all()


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


func test_data_complete():
	var codex: Dictionary = Hints.codex().get("units", {})
	for uid in NEW:
		assert_true(DataDB.units.has(uid), uid)
		assert_eq(DataDB.units[uid].faction, "pomiot")
		assert_true(MonsterModels.is_monster(uid))
		assert_false(MonsterAbilities.cfg_for(uid).is_empty(), uid)
		assert_true(MonsterModels.PARAMS.has(uid) and MonsterModels.BAR_HEIGHT.has(uid) and MonsterModels.SHADOW.has(uid), uid)
		assert_true(MonsterModels.tri_count(MonsterModels.body(uid)) > 100, uid)
		assert_true(codex.has(uid), "kodeks: " + uid)
	assert_true(MonsterModels.tri_count(MonsterModels.body("kolos")) <= 3500)
	assert_gt(float(MonsterAbilities.cfg_for("kolos").radius), 3.0)
	assert_gt(float(DataDB.units.kolos.tier), 4.0)


func test_giant_caps_in_armies():
	var giants: Array = MonsterAbilities.load_data().get("giants", [])
	var cap := int(MonsterAbilities.load_data().get("giant_cap", 2))
	var inf := Infection.cfg()
	var sets := []
	sets.append_array(inf.templates.values())
	sets.append_array(inf.garrisons.values().filter(func(x): return x is Dictionary))
	for t in sets:
		var mx := 0
		for uid in t.units:
			assert_true(DataDB.units.has(uid), uid)
			if uid in giants or uid == "matka":
				mx += int(t.units[uid][1])
		assert_true(mx <= cap + 1, "za dużo gigantów w " + str(t.name))
		for uid in giants:
			if t.units.has(uid):
				assert_true(int(t.units[uid][1]) <= 1)
	assert_true(inf.garrisons.nest.units.has("kolos"))


func test_acid_burst_on_death():
	var sim := _sim({ "piechota_lanowa": 6 }, { "larwa_kwasna": 1 })
	var l := _first(sim, "larwa_kwasna")
	var hurt: Array = []
	for u in sim.units:
		if u.side == 0 and not u.is_hero:
			u.pos = l.pos + Vector2(1.0, 0)
			hurt.append(u)
	var before := 0.0
	for u in hurt:
		before += u.hp
	sim._damage(l, 9999.0, hurt[0], false)
	var after := 0.0
	for u in hurt:
		after += u.hp
	assert_lt(after, before)


func test_stomp_knocks_back_group():
	var sim := _sim({ "piechota_lanowa": 8 }, { "kolos": 1 })
	var k := _first(sim, "kolos")
	var ts: Array = []
	for u in sim.units:
		if u.side == 0 and not u.is_hero:
			u.pos = k.pos + Vector2(4.0, 0.3 * ts.size())
			ts.append(u)
	sim._grid_valid = false
	var d0: float = ts[0].pos.distance_to(k.pos)
	sim.time = 1.0
	sim._abil._acc = 0.3
	k.ab["cd"] = 0.0
	sim._abil.tick(sim, 0.1)
	assert_gt(ts[0].pos.distance_to(k.pos), d0 + 2.0)
	assert_gt(ts[0].stagger, 0.0)


func test_devour_kills_and_heals():
	var sim := _sim({ "piechota_lanowa": 4 }, { "pozeracz": 1 })
	var p := _first(sim, "pozeracz")
	for u in sim.units:
		if u.side == 0 and not u.is_hero:
			u.pos = p.pos + Vector2(3.0, 0)
	sim._grid_valid = false
	p.hp = p.max_hp * 0.5
	var hp0: float = p.hp
	sim._abil._acc = 0.3
	p.ab["cd"] = 0.0
	sim._abil.tick(sim, 0.1)
	assert_gt(p.hp, hp0)
	var dead := 0
	for u in sim.units:
		if u.side == 0 and u.state == "dead":
			dead += 1
	assert_eq(dead, 1)


func test_pancerna_resists_ranged():
	var sim := _sim({ "piechota_lanowa": 1 }, { "larwa_pancerna": 1 })
	var l := _first(sim, "larwa_pancerna")
	assert_lt(sim._abil.ranged_resist_mult(l), 1.0)
