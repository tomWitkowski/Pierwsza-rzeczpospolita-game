extends GutTest
## Potwory Pomiotu w bitwie: modele i zdolności (jad, regeneracja, aura, trwoga,
## zakopanie, rój).

var rng := RandomNumberGenerator.new()

const TEST_UNITS := {
	"larwa": { "id": "larwa", "name": "Larwy", "tier": 1, "hp": 38, "attack": 6, "defense": 1, "speed": 6.2, "range": 1.1, "reload": 1.0, "mounted": false },
	"zebacz": { "id": "zebacz", "name": "Zębacz", "tier": 1, "hp": 120, "attack": 14, "defense": 5, "speed": 4.0, "range": 1.6, "reload": 1.6, "mounted": false },
	"plwacz": { "id": "plwacz", "name": "Plwacz", "tier": 1, "hp": 62, "attack": 14, "defense": 2, "speed": 4.0, "range": 14.0, "reload": 3.0, "mounted": false },
	"mackowiec": { "id": "mackowiec", "name": "Mackowiec", "tier": 1, "hp": 200, "attack": 20, "defense": 6, "speed": 7.0, "range": 2.4, "reload": 1.6, "mounted": true },
	"drazyciel": { "id": "drazyciel", "name": "Drążyciel", "tier": 1, "hp": 260, "attack": 16, "defense": 16, "speed": 2.6, "range": 1.8, "reload": 2.0, "mounted": false },
	"matka": { "id": "matka", "name": "Matka Roju", "tier": 1, "hp": 1500, "attack": 38, "defense": 14, "speed": 3.2, "range": 3.2, "reload": 2.0, "mounted": false },
	"piechota_lanowa": { "id": "piechota_lanowa", "name": "Piechota", "tier": 1, "hp": 80, "attack": 8, "defense": 4, "speed": 4.0, "range": 1.2, "reload": 1.4, "mounted": false },
}


func before_each():
	rng.seed = 11


func _sim(player: Dictionary, enemy: Dictionary) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, TEST_UNITS, DataDB.battle, rng, 70, false)
	sim.phase = "battle"
	return sim


func _first(sim: BattleSim, uid: String) -> BattleSim.Unit:
	for u in sim.units:
		if u.uid == uid:
			return u
	return null


func test_every_monster_builds_mesh_within_budget():
	var budget := { "larwa": 800, "zebacz": 1500, "plwacz": 1500, "mackowiec": 1500, "drazyciel": 1500, "matka": 2500, "larwa_kwasna": 1000, "larwa_skoczek": 1000, "larwa_pancerna": 1000, "pozeracz": 2200, "kolos": 3500, "smok_basni": 3500 }
	for uid in MonsterModels.IDS:
		var mesh := MonsterModels.body(uid)
		assert_true(mesh.get_surface_count() > 0, uid)
		var tris := MonsterModels.tri_count(mesh)
		assert_true(tris > 100, "%s: za mało trójkątów (%d)" % [uid, tris])
		assert_true(tris <= int(budget[uid]), "%s: %d trójkątów ponad budżet" % [uid, tris])
		assert_true(MonsterModels.material(uid) != null)
	assert_true(MonsterModels.is_monster("matka"))
	assert_false(MonsterModels.is_monster("husarz"))
	assert_true(UnitModels.body("zebacz", false, Color.RED, Color.WHITE).get_surface_count() > 0)


func test_venom_ticks_and_ignores_defense():
	var sim := _sim({ "piechota_lanowa": 1 }, { "plwacz": 1 })
	var sp := _first(sim, "plwacz")
	var tgt := _first(sim, "piechota_lanowa")
	assert_lt(sim._abil.def_mult(sp), 1.0)
	var hp0 := tgt.hp
	sim._abil.after_shot(sim, sp, tgt, tgt.pos, true)
	assert_true(tgt.ab.has("poison"))
	for i in 8:
		sim._abil.tick(sim, 0.25)
	assert_lt(tgt.hp, hp0 - 3.0, "jad zadaje obrażenia w czasie")
	for i in 40:
		sim._abil.tick(sim, 0.25)
	assert_false(tgt.ab.has("poison"), "jad wygasa")


func test_regen():
	var sim := _sim({ "piechota_lanowa": 1 }, { "matka": 1 })
	var m := _first(sim, "matka")
	m.hp = 500.0
	for i in 8:
		sim._abil.tick(sim, 0.25)
	assert_gt(m.hp, 510.0)


func test_aura_prevents_rout():
	var sim := _sim({ "piechota_lanowa": 1 }, { "matka": 1, "zebacz": 3 })
	var z := _first(sim, "zebacz")
	z.morale = 0.0
	z.state = "flee"
	sim._abil.tick(sim, 0.3)
	assert_gt(z.morale, 5.0)
	assert_ne(z.state, "flee")
	var m := _first(sim, "matka")
	m.state = "dead"
	z.morale = 0.0
	sim._abil.tick(sim, 0.3)
	assert_eq(z.morale, 0.0, "bez matki aura znika")


func test_terror_lowers_human_morale():
	var sim := _sim({ "piechota_lanowa": 1 }, { "zebacz": 1 })
	var h := _first(sim, "piechota_lanowa")
	var z := _first(sim, "zebacz")
	h.pos = Vector2(0, 0)
	z.pos = Vector2(3, 0)
	var m0 := h.morale
	sim._abil.tick(sim, 1.0)
	assert_lt(h.morale, m0)
	z.pos = Vector2(80, 0)
	var m1 := h.morale
	sim._abil.tick(sim, 1.0)
	assert_eq(h.morale, m1)


func test_burrow_untargetable_then_emerges():
	var sim := _sim({ "piechota_lanowa": 1 }, { "drazyciel": 1 })
	var hidden := []
	for u in sim.units:
		if u.uid == "drazyciel" and u.state == "burrowed":
			hidden.append(u)
	assert_gt(hidden.size(), 0)
	var d: BattleSim.Unit = hidden[0]
	assert_false(d.alive())
	var h := _first(sim, "piechota_lanowa")
	h.pos = Vector2(0, 0)
	d.pos = Vector2(50, 0)
	assert_true(sim._nearest_enemy(h, 999.0) == null)
	var hp0 := h.hp
	h.pos = Vector2(5, 0)
	d.pos = Vector2(8, 0)
	sim._abil.tick(sim, 0.3)
	assert_true(d.alive(), "wynurzył się")
	assert_lt(h.hp, hp0, "wybuch zadaje obrażenia")
	assert_gt(h.stagger, 0.0)


func test_burrow_emerges_on_timer():
	var sim := _sim({ "piechota_lanowa": 1 }, { "drazyciel": 5 })
	var d: BattleSim.Unit = null
	for u in sim.units:
		if u.state == "burrowed":
			d = u
	d.pos = Vector2(0, -60)
	_first(sim, "piechota_lanowa").pos = Vector2(0, 40)
	sim.time = 100.0
	sim._abil.tick(sim, 0.3)
	assert_true(d.alive())


func test_swarm_bonus():
	var sim := _sim({ "piechota_lanowa": 1 }, { "larwa": 4 })
	var h := _first(sim, "piechota_lanowa")
	var n := 0
	for u in sim.units:
		if u.uid == "larwa":
			u.target = h
			n += 1
			if n == 3:
				break
	sim._abil.tick(sim, 0.3)
	var boosted := 0
	for u in sim.units:
		if u.uid == "larwa" and sim._abil.swarm_mult(u) > 1.0:
			boosted += 1
	assert_eq(boosted, 3)


func test_spit_event():
	var sim := _sim({ "piechota_lanowa": 1 }, { "plwacz": 1 })
	var sp := _first(sim, "plwacz")
	var t := _first(sim, "piechota_lanowa")
	sim.events.clear()
	sim._fire(sp, t, sp.attack, 14.0, false)
	var found := false
	for e in sim.events:
		if e.type == "spit":
			found = true
	assert_true(found)
