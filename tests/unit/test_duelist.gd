extends GutTest
## HeroDuelist: zamach, parowanie, kontra, seria i szał; ogień smoka.

func _sim() -> BattleSim:
	var sim := BattleSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	sim.setup({ "kozak_zaporoski": 3 }, { "kozak_zaporoski": 4 }, DataDB.units, DataDB.battle, rng, 70, true)
	sim.start_battle()
	sim.hero_manual_aim = true
	return sim


func _foe(sim: BattleSim) -> BattleSim.Unit:
	for u in sim.units:
		if u.side == BattleSim.ENEMY:
			u.pos = sim.hero.pos + Vector2(sin(sim.hero.facing), cos(sim.hero.facing)) * 2.0
			return u
	return null


func test_windup_then_hit() -> void:
	var sim := _sim()
	var u := _foe(sim)
	u.attack = 400.0
	var hp0 := sim.hero.hp + sim.hero_horse_hp
	sim._melee(u, sim.hero)
	assert_eq(sim.hero.hp + sim.hero_horse_hp, hp0)
	assert_eq(sim.duelist.incoming.size(), 1)
	sim.duelist.tick(sim, 2.0)
	assert_eq(sim.duelist.incoming.size(), 0)


func test_parry_opens_riposte() -> void:
	var sim := _sim()
	var u := _foe(sim)
	sim._melee(u, sim.hero)
	sim.duelist.set_block(true)
	var hp0 := sim.hero.hp + sim.hero_horse_hp
	sim.duelist.incoming[0].t = 0.01
	sim.duelist.tick(sim, 0.05)
	assert_eq(sim.duelist.parries, 1)
	assert_eq(sim.hero.hp + sim.hero_horse_hp, hp0)
	assert_true(u.stagger > 1.0)
	assert_true(sim.duelist.riposte_mult() > 2.0)


func test_late_block_only_softens() -> void:
	var sim := _sim()
	var u := _foe(sim)
	sim.duelist.set_block(true)
	sim.duelist.tick(sim, 1.0)
	assert_almost_eq(sim.duelist.block_mult(sim, u), 0.15, 0.001)
	assert_eq(sim.duelist.parries, 0)


func test_stagger_cancels_blow() -> void:
	var sim := _sim()
	var u := _foe(sim)
	sim._melee(u, sim.hero)
	u.stagger = 0.4
	sim.duelist.tick(sim, 0.01)
	assert_eq(sim.duelist.incoming.size(), 0)
	assert_eq(u.windup, 0.0)


func test_streak_and_fury() -> void:
	var sim := _sim()
	for i in 7:
		sim.duelist.on_kill(sim)
	assert_eq(sim.duelist.best_streak, 7)
	assert_eq(sim.duelist.furies, 1)
	assert_true(sim.duelist.cooldown_mult() < 1.0)
	sim.duelist.tick(sim, 20.0)
	assert_eq(sim.duelist.streak, 0)
	assert_eq(sim.duelist.fury_t, 0.0)


func test_dragon_breath() -> void:
	var sim := BattleSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	sim.setup({ "kozak_zaporoski": 12 }, { "smok_basni": 1 }, DataDB.units, DataDB.battle, rng, 70, false)
	sim.start_battle()
	var d: BattleSim.Unit = null
	for u in sim.units:
		if u.uid == "smok_basni":
			d = u
	for u in sim.units:
		if u != d:
			u.pos = d.pos + Vector2(randf_range(-1.0, 1.0), 9.0)
	sim._build_grid()
	assert_true(sim._abil._breath(sim, d, d.ab.cfg.breath))
	var ev: Dictionary = sim.events.filter(func(e): return e.type == "breath")[0]
	assert_true(int(ev.hits) >= 6)


func test_presets() -> void:
	for id in ["zwykly", "obrona", "natarcie"]:
		var t := Deployment.preset(id)
		assert_true(t.auto)
		assert_eq(t.slots.size(), 3)
	assert_true(Deployment.preset("brak").is_empty())
