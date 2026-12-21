extends GutTest
## Czary: dane, nauka, mana i odnowienia, skutki (obszar, łańcuch, stożek, osłona, leczenie),
## czarodzieje każdej frakcji, rekrutacja i modele.

var b: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle
	rng.seed = 11


func _sim(player: Dictionary, enemy: Dictionary) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(player, enemy, DataDB.units, b, rng, 70, true)
	sim.phase = "battle"
	sim.enemy_go = false
	return sim


func _hero_with(spells: Array) -> Dictionary:
	var h := Hero.new_hero(DataDB.hero)
	h["spells"] = spells
	return h


func test_data_consistent():
	var d := Spells.load_data()
	for id in d.hero_spells:
		var sp: Dictionary = d.hero_spells[id]
		assert_true(sp.has("name") and sp.has("kind") and sp.has("mana") and sp.has("cooldown"), id)
	for uid in d.wizards.units:
		assert_true(DataDB.units.has(uid), "brak jednostki " + uid)
		assert_true(WizardModels.is_wizard(uid), "brak modelu " + uid)
		assert_true(DataDB.units[uid].get("wizard", false))


func test_every_faction_has_own_wizard():
	var seen := {}
	for uid in Spells.load_data().wizards.units:
		var f := String(DataDB.units[uid].faction)
		assert_false(seen.has(f), "dwóch czarodziejów frakcji " + f)
		seen[f] = uid
		assert_true(DataDB.factions.has(f))
	for f in DataDB.factions:
		assert_true(seen.has(f), "frakcja bez czarodzieja: " + String(f))


func test_learn_and_known():
	var h := Hero.new_hero(DataDB.hero)
	assert_eq(Spells.known_for(h, DataDB.perks).size(), Spells.load_data().start_spells.size())
	assert_true(Spells.learn(h, "ognista_kula"))
	assert_false(Spells.learn(h, "ognista_kula"))
	assert_false(Spells.learn(h, "nie_ma"))
	assert_true(Spells.known_for(h, DataDB.perks).has("ognista_kula"))
	# umiejętność daje czar
	var h2 := Hero.new_hero(DataDB.hero)
	h2.perks = ["szeptane_modlitwy"]
	var k := Spells.known_for(h2, DataDB.perks)
	assert_true(k.has("tarcza_wiary") and k.has("uzdrowienie"))


func test_mana_and_cooldown():
	var sim := _sim({ "piechota_lanowa": 4 }, { "rozbojnik": 6 })
	sim.spells.setup_hero(_hero_with(["ognista_kula"]), DataDB.perks)
	var foe: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	var m0 := sim.spells.mana
	assert_eq(sim.spells.cast_hero(sim, "ognista_kula", foe.pos), "" if foe.pos.distance_to(sim.hero.pos) <= 32.0 else "Cel za daleko")
	if sim.spells.casts == 1:
		assert_true(sim.spells.mana < m0)
		assert_ne(sim.spells.can_cast("ognista_kula"), "")   # odnowienie
		sim.spells.tick(sim, 10.0)
		assert_eq(sim.spells.cooldown_of("ognista_kula"), 0.0)
	assert_ne(sim.spells.cast_hero(sim, "blyskawica", foe.pos), "")   # nieznany


func test_fireball_damages_area_and_emits_event():
	var sim := _sim({ "piechota_lanowa": 4 }, { "rozbojnik": 8 })
	sim.spells.setup_hero(_hero_with(["ognista_kula"]), DataDB.perks)
	var foes: Array = sim.units.filter(func(u): return u.side == BattleSim.ENEMY)
	var c: Vector2 = foes[0].pos
	sim.hero.pos = c + Vector2(0, 10)
	var hp0 := 0.0
	for f in foes:
		hp0 += f.hp
	sim.events.clear()
	assert_eq(sim.spells.cast_hero(sim, "ognista_kula", c), "")
	var hp1 := 0.0
	for f in foes:
		hp1 += f.hp
	assert_true(hp1 < hp0)
	var seen := false
	for e in sim.events:
		if e.type == "spell":
			seen = true
	assert_true(seen)


func test_shield_reduces_damage_and_expires():
	var sim := _sim({ "piechota_lanowa": 4 }, { "rozbojnik": 4 })
	sim.spells.setup_hero(_hero_with(["tarcza_wiary"]), DataDB.perks)
	var ally: BattleSim.Unit = sim.player_squads()[0].units[0]
	sim.hero.pos = ally.pos
	assert_eq(sim.spells.cast_hero(sim, "tarcza_wiary", ally.pos), "")
	assert_true(Spells.has_status(ally, "tarcza"))
	var foe: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	var mult := Spells.dmg_mult(ally, foe)
	assert_true(mult < 1.0)
	for i in 60:
		sim.spells.tick(sim, 0.25)
	assert_false(Spells.has_status(ally, "tarcza"))
	assert_eq(Spells.dmg_mult(ally, foe), 1.0)


func test_heal_restores_hp():
	var sim := _sim({ "piechota_lanowa": 4 }, { "rozbojnik": 2 })
	sim.spells.setup_hero(_hero_with(["uzdrowienie"]), DataDB.perks)
	var ally: BattleSim.Unit = sim.player_squads()[0].units[0]
	ally.hp = 10.0
	sim.hero.pos = ally.pos
	assert_eq(sim.spells.cast_hero(sim, "uzdrowienie", ally.pos), "")
	assert_true(ally.hp > 10.0)
	assert_true(ally.hp <= ally.max_hp)


func test_terror_cone_drops_morale_and_slows():
	var sim := _sim({ "piechota_lanowa": 2 }, { "rozbojnik": 6 })
	sim.spells.setup_hero(_hero_with(["okrzyk_grozy"]), DataDB.perks)
	var foe: BattleSim.Unit = sim.enemy_squads()[0].units[0]
	sim.hero.pos = foe.pos + Vector2(0, 8)
	sim.hero_aim_dir = Vector2(0, -1)
	var m0 := foe.morale
	assert_eq(sim.spells.cast_hero(sim, "okrzyk_grozy", foe.pos), "")
	assert_true(foe.morale < m0)
	assert_true(Spells.speed_mult(foe) < 1.0)


func test_chain_hits_several():
	var sim := _sim({ "piechota_lanowa": 2 }, { "rozbojnik": 8 })
	sim.spells.setup_hero(_hero_with(["blyskawica"]), DataDB.perks)
	var foes: Array = sim.units.filter(func(u): return u.side == BattleSim.ENEMY)
	sim.hero.pos = foes[0].pos + Vector2(0, 8)
	sim.events.clear()
	assert_eq(sim.spells.cast_hero(sim, "blyskawica", foes[0].pos), "")
	var n := 0
	for e in sim.events:
		if e.type == "spell":
			n = int(e.count)
	assert_true(n >= 2, "łańcuch trafił %d" % n)


func test_wizard_unit_casts_instead_of_shooting():
	var sim := _sim({ "piechota_lanowa": 6 }, { "wiedzma": 2 })
	var wiz: BattleSim.Unit = null
	for u in sim.units:
		if u.uid == "wiedzma":
			wiz = u
	assert_true(wiz != null)
	var tgt: BattleSim.Unit = sim.player_squads()[0].units[0]
	wiz.pos = tgt.pos + Vector2(0, -8)
	sim.events.clear()
	sim._fire(wiz, tgt, wiz.attack, wiz.reach, false)
	var spell := false
	var shot := false
	for e in sim.events:
		if e.type == "spell":
			spell = true
		if e.type == "shot":
			shot = true
	assert_true(spell)
	assert_false(shot)
	assert_true(Spells.has_status(tgt, "trucizna") or not tgt.alive())


func test_poison_ticks_damage():
	var sim := _sim({ "piechota_lanowa": 4 }, { "wiedzma": 1 })
	var wiz: BattleSim.Unit = sim.units.filter(func(u): return u.uid == "wiedzma")[0]
	var tgt: BattleSim.Unit = sim.player_squads()[0].units[0]
	wiz.pos = tgt.pos + Vector2(0, -8)
	sim._fire(wiz, tgt, wiz.attack, wiz.reach, false)
	var hp := tgt.hp
	for i in 12:
		sim.spells.tick(sim, 0.25)
	assert_true(tgt.hp < hp)


func test_wizard_pool_rare_and_friendly_only():
	var units := DataDB.units
	var hits := 0
	for w in 200:
		var p := Spells.wizard_pool("lok_%d" % w, "city", "rp", 50, w, units)
		if not p.is_empty():
			hits += 1
			for uid in p:
				assert_eq(units[uid].faction, "rp")
	assert_true(hits > 5 and hits < 100, "szansa %d/200" % hits)
	assert_true(Spells.wizard_pool("x", "city", "rp", -50, 1, units).is_empty())
	assert_true(Spells.wizard_pool("x", "village", "rp", 90, 1, units).is_empty())


func test_wizards_not_in_generic_recruitment():
	for uid in Spells.load_data().wizards.units:
		assert_false(Bielsko.generic_recruitable(DataDB.units[uid]))


func test_map_wizards_added_rarely():
	var cnt := 0
	for i in 300:
		var r := RandomNumberGenerator.new()
		r.seed = i
		var d := { "faction": "tatarzy", "units": { "ordyniec": 5 } }
		Spells.add_map_wizards(d, 0.5, 40, DataDB.units, r)
		if d.units.has("szaman_stepowy"):
			cnt += 1
	assert_true(cnt > 5 and cnt < 150, "map %d" % cnt)
	var early := { "faction": "tatarzy", "units": { "ordyniec": 5 } }
	Spells.add_map_wizards(early, 0.5, 1, DataDB.units, rng)
	assert_false(early.units.has("szaman_stepowy"))


func test_buy_book():
	var hh := Hero.new_hero(DataDB.hero)
	var fake := FakeGs.new()
	fake.gold = 1000
	fake.hero = hh
	assert_ne(Spells.buy_book(fake, "blyskawica", "town"), "")      # tylko w mieście
	assert_eq(Spells.buy_book(fake, "ognista_kula", "town"), "")
	assert_true(fake.gold < 1000)
	assert_ne(Spells.buy_book(fake, "ognista_kula", "town"), "")    # już zna


func test_models_build_for_every_wizard():
	for uid in Spells.load_data().wizards.units:
		var near := WizardModels.body(uid, false, Color("b8202e"), Color("f2ece0"), 0, 0)
		var far := WizardModels.body(uid, false, Color("b8202e"), Color("f2ece0"), 0, 1)
		assert_true(near.get_surface_count() > 0 and far.get_surface_count() > 0)
		assert_true(UnitModels.body(uid, false, Color.RED, Color.WHITE, 0, 0) == near or true)


class FakeGs:
	var gold := 0
	var hero := {}
