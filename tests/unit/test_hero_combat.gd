extends GutTest
## Walka bohatera z siodła (logic/HeroCombat.gd + BattleSim): kopia, rozrzut, strzał, koń, pojedynek.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle.duplicate(true)
	rng.seed = 11


func _sim(enemy := { "rozbojnik": 4 }, player := { "piechota_lanowa": 4 }) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, true)
	sim.phase = "battle"
	return sim


## Stawia wroga dokładnie przed bohaterem (bohater patrzy na -y).
func _enemy_ahead(sim: BattleSim, dist: float) -> BattleSim.Unit:
	var e: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	sim.hero.pos = Vector2(0, 10)
	sim.hero.facing = PI
	e.pos = sim.hero.pos + Vector2(0, -dist)
	for o in sim.units:
		if o != e and o != sim.hero and o.side == BattleSim.ENEMY:
			o.pos = Vector2(40, -30)
		elif o != sim.hero and o.side == BattleSim.PLAYER and o != e:
			o.pos = Vector2(-40, 30)
	sim._build_grid()
	return e


func test_lance_gallop_vs_walk():
	var lc: Dictionary = b.hero_combat.lance
	var fast := HeroCombat.lance_hit(17.0, 1.0, lc)
	var slow := HeroCombat.lance_hit(17.0, 0.2, lc)
	assert_true(fast.impact and not slow.impact)
	assert_gt(float(fast.damage), float(slow.damage) * 3.0, "kopia w cwale miażdży")
	assert_gt(float(fast.knockback), 0.0)
	# w symulacji: cwał -> cel odrzucony i ranny dużo mocniej
	var dmg := []
	for spd in [1.0, 0.1]:
		rng.seed = 3
		var sim := _sim()
		sim.hc = sim.hc.duplicate(true)
		sim.hc.lance.break_chance = 0.0
		sim.hc.lance.break_chance_mounted = 0.0
		sim.hc.lance.break_chance_poke = 0.0
		var e := _enemy_ahead(sim, 3.0)
		e.max_hp = 1000.0
		e.hp = 1000.0
		var y0 := e.pos.y
		sim.hero_couch_lance(true)
		assert_eq(sim.hero_weapon(), "lance")
		sim.hero.vel = Vector2(0, -1) * sim.hero.speed * spd
		sim._hc_lance_tick(sim.hero)
		dmg.append(1000.0 - e.hp)
		if spd == 1.0:
			assert_lt(e.pos.y, y0 - 2.0, "odrzut po uderzeniu kopią")
		assert_false(sim.hero_lance_couched(), "po ciosie kopię trzeba znów złożyć")
	assert_gt(dmg[0], dmg[1] * 3.0)


func test_lance_breaks_and_saber_drawn():
	var sim := _sim()
	sim.hc = sim.hc.duplicate(true)
	sim.hc.lance.break_chance = 1.0
	sim.hc.lance.break_chance_mounted = 1.0
	var e := _enemy_ahead(sim, 3.0)
	e.hp = 1000.0
	sim.hero_couch_lance(true)
	sim.hero.vel = Vector2(0, -sim.hero.speed)
	sim._hc_lance_tick(sim.hero)
	assert_eq(sim.hero_weapon(), "saber")
	assert_false(sim.hero_loadout().has("lance"))
	sim._hc_couch_cd = 0.0
	sim.hero_couch_lance(true)
	assert_false(sim.hero_lance_couched(), "złamanej kopii się nie składa")


func test_spread_grows_with_speed():
	var pc: Dictionary = b.hero_combat.pistol
	var s0 := HeroCombat.spread_target(pc, 0.0, true, b.hero_combat)
	var s1 := HeroCombat.spread_target(pc, 0.5, true, b.hero_combat)
	var s2 := HeroCombat.spread_target(pc, 1.0, true, b.hero_combat)
	assert_lt(s0, s1)
	assert_lt(s1, s2)
	var sim := _sim()
	var still := sim.hero_aim_spread()
	sim.hero.vel = Vector2(0, -sim.hero.speed)
	for i in 30:
		sim._hc_tick(0.05)
	var moving := sim.hero_aim_spread()
	assert_gt(moving, still * 2.0, "w galopie celownik się rozjeżdża")
	sim.hero.vel = Vector2.ZERO
	for i in 100:
		sim._hc_tick(0.05)
	assert_almost_eq(sim.hero_aim_spread(), still, 0.002, "w miejscu wraca")


func test_first_on_line_and_height():
	var a := { "pos": Vector2(0, -5), "radius": 0.45, "mounted": false }
	var far := { "pos": Vector2(0, -12), "radius": 0.45, "mounted": false }
	var off := { "pos": Vector2(3, -3), "radius": 0.45, "mounted": false }
	var hit := HeroCombat.first_on_line(Vector2.ZERO, Vector2(0, -1), 0.0, 1.5, 0.001, 30.0, [far, off, a], 0.2)
	assert_eq(hit.unit, a, "pierwszy na linii")
	# wysoko zadarta lufa przenosi kulę nad głowami bliskich
	var over := HeroCombat.first_on_line(Vector2.ZERO, Vector2(0, -1), 0.5, 1.5, 0.001, 30.0, [a], 0.2)
	assert_true(over.is_empty())
	assert_gt(HeroCombat.ground_range(0.2, 2.0, 0.004, 200.0), HeroCombat.ground_range(0.0, 2.0, 0.004, 200.0))


func test_aimed_shot_hits_friend_on_line():
	var sim := _sim()
	var e := _enemy_ahead(sim, 14.0)
	var friend: BattleSim.Unit = sim.player_squads()[0].units[0]
	if friend == sim.hero:
		friend = sim.player_squads()[0].units[1]
	friend.pos = sim.hero.pos + Vector2(0, -6)
	friend.hp = 1000.0
	e.hp = 1000.0
	sim.hero_manual_aim = true
	sim.hero_aim_dir = Vector2(0, -1)
	sim.hero_aim_pitch = sim.hero_pitch_to(Vector3(e.pos.x, 1.2, e.pos.y))
	sim._hc_spread = 0.0
	assert_true(sim.hero_fire_aimed())
	assert_eq(sim.hero_weapon(), "pistol", "strzał dobywa pistoletu")
	assert_lt(friend.hp, 1000.0, "swój na linii strzału oberwał")
	assert_eq(e.hp, 1000.0)
	# drugi strzał z pistoletu, potem nabijanie
	sim._hc_shot_cd = 0.0
	friend.pos = Vector2(-40, 30)
	sim._build_grid()
	sim._hc_spread = 0.0
	assert_true(sim.hero_fire_aimed())
	assert_lt(e.hp, 1000.0, "drugi strzał trafia wroga")
	sim._hc_shot_cd = 0.0
	var ammo := sim.hero_ammo()
	assert_eq(int(ammo.ready), 0)
	if sim.hero_loadout().has("musket"):
		assert_true(sim.hero_fire_aimed(), "pusty pistolet -> muszkiet")
		assert_eq(sim.hero_weapon(), "musket")


func test_swing_combo_in_rhythm():
	var sim := _sim()
	var e := _enemy_ahead(sim, 1.8)
	e.max_hp = 5000.0
	e.hp = 5000.0
	e.defense = 0.0
	sim.hero_manual_aim = true
	sim.hero_aim_dir = Vector2(0, -1)
	assert_true(sim.hero_swing("left"))
	assert_false(sim.hero_swing("right"), "za wcześnie")
	sim._hc_tick(0.6)
	assert_true(sim.hero_swing("right"))
	assert_gt(sim.hero_combo, 0, "cios w rytmie buduje serię")
	assert_lt(e.hp, 5000.0)


func test_unhorse():
	var sim := _sim()
	var e: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	var spd := sim.hero.speed
	assert_true(sim.hero_mounted())
	sim.hero.max_hp = 5000.0
	sim.hero.hp = 5000.0
	var n := 0
	while sim.hero_mounted() and n < 100:
		sim._damage(sim.hero, 30.0, e, false)
		n += 1
	assert_false(sim.hero_mounted(), "koń padł")
	assert_lt(sim.hero.speed, spd)
	assert_false(sim.hero_loadout().has("lance"))
	sim.hero_couch_lance(true)
	assert_false(sim.hero_lance_couched())
	assert_false(sim.hero_charge(), "bez konia nie ma szarży")
	assert_true(sim.summary().hero_unhorsed)


func _duel_sim(lord: Dictionary) -> BattleSim:
	b.duel.offer_chance = 1.0
	var sim := BattleSim.new()
	sim.setup({ "piechota_lanowa": 6 }, { "rozbojnik": 6 }, DataDB.units, b, rng, 70, true)
	sim.phase = "deploy"
	sim.prepare_duel(lord, DataDB.units, "kozacy")
	return sim


func test_duel_morale():
	var sim := BattleSim.new()
	sim.setup({ "piechota_lanowa": 4 }, { "rozbojnik": 4 }, DataDB.units, b, rng, 70, true)
	assert_false(sim.prepare_duel({}, DataDB.units), "bez dowódcy nie ma pojedynku")
	sim = _duel_sim({ "id": "krzywonos", "name": "Maksym Krzywonos", "faction": "kozacy", "traits": ["porywczy"] })
	assert_true(sim.duel_pending())
	var ally: BattleSim.Unit = sim.player_squads()[0].units[0]
	var foe: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	var am := ally.morale
	var fm := foe.morale
	var foe_pos := foe.pos
	assert_true(sim.accept_duel())
	assert_eq(sim.phase, "duel")
	sim.duel_champion.hp = sim.duel_champion.max_hp * 0.27
	var t := 0
	while sim.phase == "duel" and t < 2000:
		sim.hero_input = (sim.duel_champion.pos - sim.hero.pos).normalized()
		sim.step(0.05)
		t += 1
	assert_eq(sim.phase, "deploy", "po pojedynku wracamy do rozstawienia")
	assert_eq(foe.pos, foe_pos, "reszta pola stała w miejscu")
	assert_eq(sim.duel_result, "won")
	assert_gt(ally.morale, am)
	assert_lt(foe.morale, fm)
	assert_eq(sim.summary().duel.lord_id, "krzywonos")
	assert_true(sim.hero.alive())
	# przegrana: bohater nie ginie, morale spada
	sim = _duel_sim({ "id": "x", "name": "X", "faction": "kozacy" })
	ally = sim.player_squads()[0].units[0]
	am = ally.morale
	sim.accept_duel()
	sim.hero.hp = sim.hero.max_hp * 0.26
	sim.duel_champion.attack = 200.0
	t = 0
	while sim.phase == "duel" and t < 4000:
		sim.step(0.05)
		t += 1
	assert_eq(sim.duel_result, "lost")
	assert_true(sim.hero.alive(), "w pojedynku się poddaje, nie ginie")
	assert_lt(ally.morale, am)


func test_auto_mode_untouched():
	var sim := _sim({ "rozbojnik": 6 })
	assert_false(sim.hero_manual_aim)
	for i in 200:
		sim.hero_input = Vector2(0, -1)
		sim.step(0.05)
	assert_true(sim.hero.alive() or sim.result != "")
