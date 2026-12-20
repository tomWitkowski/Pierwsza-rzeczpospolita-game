extends GutTest
## Umiejętności bohatera: wymagania, nauka, efekty i zgodność ze starymi zapisami.

var hero: Dictionary
var pc: Dictionary


func before_each():
	pc = DataDB.perks
	hero = Hero.new_hero(DataDB.hero)
	hero.perk_points = 9
	hero.level = 6


func test_data_valid():
	assert_eq(Perks.all(pc).size(), 19)
	for p in Perks.all(pc):
		assert_true(pc.branches.has(p.branch))
		assert_false(p.effects.is_empty())
		if p.req.has("perk"):
			assert_false(Perks.get_perk(p.req.perk, pc).is_empty())


func test_requirements():
	assert_ne(Perks.can_learn(hero, "ciezka_reka", pc), "", "sila 3 < 4")
	hero.attributes.sila = 4
	assert_eq(Perks.can_learn(hero, "ciezka_reka", pc), "")
	assert_ne(Perks.can_learn(hero, "tratowanie", pc), "", "wymaga Jeźdźca")
	hero.attributes.zrecznosc = 4
	assert_true(Perks.learn(hero, "jezdziec", pc))
	hero.attributes.sila = 5
	assert_eq(Perks.can_learn(hero, "tratowanie", pc), "")
	hero.level = 2
	hero.attributes.dowodzenie = 6
	Perks.learn(hero, "dyscyplina", pc)
	assert_ne(Perks.can_learn(hero, "postrach", pc), "", "wymaga poziomu 4")


func test_learning_consumes_point():
	hero.attributes.sila = 4
	assert_true(Perks.learn(hero, "ciezka_reka", pc))
	assert_eq(Perks.points(hero), 8)
	assert_false(Perks.learn(hero, "ciezka_reka", pc), "dwa razy nie")
	hero.perk_points = 0
	assert_ne(Perks.can_learn(hero, "zelazna_skora", pc), "")


func test_level_up_gives_points():
	var h := Hero.new_hero(DataDB.hero)
	Perks.on_level_up(h, 2, pc)
	assert_eq(Perks.points(h), 2 * int(pc.points_per_level))


func test_battle_effects():
	var base := Hero.battle_stats(hero, DataDB.battle.hero, DataDB.hero, DataDB.items, pc)
	hero.attributes.sila = 5
	hero.attributes.zrecznosc = 5
	hero.attributes.dowodzenie = 6
	var b0 := Hero.battle_stats(hero, DataDB.battle.hero, DataDB.hero, DataDB.items, pc)
	for id in ["ciezka_reka", "zelazna_skora", "jezdziec", "strzelec", "dyscyplina", "postrach"]:
		assert_true(Perks.learn(hero, id, pc), id)
	var s := Hero.battle_stats(hero, DataDB.battle.hero, DataDB.hero, DataDB.items, pc)
	assert_eq(float(s.attack), float(b0.attack) + 5.0)
	assert_eq(float(s.defense), float(b0.defense) + 4.0)
	assert_gt(float(s.speed), float(b0.speed))
	assert_gt(float(s.pistol_range), float(b0.pistol_range))
	assert_lt(float(s.pistol_reload), float(b0.pistol_reload))
	assert_lt(float(s.charge_cooldown), float(DataDB.battle.hero.charge_cooldown))
	assert_eq(float(s.perk_squad_morale), 10.0)
	assert_eq(float(s.perk_enemy_morale), -12.0)
	assert_false(base.has("perk_enemy_morale"))


func test_battle_morale_applied():
	hero.attributes.dowodzenie = 6
	Perks.learn(hero, "dyscyplina", pc)
	Perks.learn(hero, "postrach", pc)
	var stats := Hero.battle_stats(hero, DataDB.battle.hero, DataDB.hero, DataDB.items, pc)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var plain := BattleSim.new()
	plain.setup(DataDB.battle.test_battle.player, DataDB.battle.test_battle.enemy, DataDB.units, DataDB.battle, rng, 70, true)
	var sim := BattleSim.new()
	sim.setup(DataDB.battle.test_battle.player, DataDB.battle.test_battle.enemy, DataDB.units, DataDB.battle, rng, 70, true)
	Perks.apply_battle(sim, stats)
	var p0: BattleSim.Unit = null
	var e0: BattleSim.Unit = null
	for u in sim.units:
		if u.side == BattleSim.PLAYER and p0 == null:
			p0 = u
		if u.side != BattleSim.PLAYER and e0 == null:
			e0 = u
	var pp: BattleSim.Unit = plain.units[sim.units.find(p0)]
	var ee: BattleSim.Unit = plain.units[sim.units.find(e0)]
	assert_eq(p0.morale_max, pp.morale_max + 10.0)
	assert_lt(e0.morale_max, ee.morale_max)


func test_gamestate_perk_hooks():
	var old: Dictionary = GameState.hero
	GameState.hero = hero
	var base_limit := GameState.party_limit()
	var base_disc := GameState.trade_discount()
	var base_speed := GameState.map_speed_mult()
	hero.attributes.handel = 4
	hero.attributes.dowodzenie = 5
	for id in ["slawa_wojenna", "kwatermistrz", "kupiec", "cyrulik"]:
		assert_true(Perks.learn(hero, id, pc), id)
	assert_eq(GameState.party_limit(), base_limit + 10 + Hero.party_limit_bonus(hero, DataDB.hero) - Hero.party_limit_bonus(old, DataDB.hero))
	assert_gt(GameState.perk("heal"), 0.14)
	assert_almost_eq(GameState.perk("trade"), 0.05, 0.001)
	assert_gt(GameState.trade_discount(), base_disc)
	assert_almost_eq(GameState.perk("food"), 0.15, 0.001)
	assert_eq(GameState.map_speed_mult(), base_speed)
	GameState.hero = old


func test_old_save_compat():
	var d: Dictionary = GameState.to_dict()
	d.hero.erase("perks")
	d.hero.erase("perk_points")
	GameState.from_dict(d)
	assert_eq(GameState.hero.perks, [])
	assert_eq(GameState.hero.perk_points, 0)
	var s := GameState.hero_battle_stats()
	assert_true(float(s.attack) > 0.0)
