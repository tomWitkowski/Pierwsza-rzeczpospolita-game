extends GutTest
## Zasadzka i zaskoczenie (logic/Ambush.gd).

var b: Dictionary
var c: Dictionary
var rng := RandomNumberGenerator.new()


func before_each():
	b = DataDB.battle
	c = Ambush.cfg(b)
	rng.seed = 11


func _sim(mode: String) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(b.test_battle.player, b.test_battle.enemy, DataDB.units, b, rng, 70, true)
	sim.phase = "deploy"
	Ambush.apply(sim, mode, c)
	return sim


func test_can_hide_only_in_forest():
	assert_true(Ambush.can_hide("forest", c))
	assert_false(Ambush.can_hide("steppe", c))
	assert_false(Ambush.can_hide("village", c))


func test_night_window_wraps_midnight():
	assert_true(Ambush.is_night(23.0, c))
	assert_true(Ambush.is_night(2.0, c))
	assert_false(Ambush.is_night(12.0, c))


func test_spring_and_spotted():
	assert_eq(Ambush.spring(10.0, 0.9, c), "")
	assert_eq(Ambush.spring(1.0, 0.9, c), "ambush")
	assert_eq(Ambush.spring(1.0, 0.0, c), "spotted")


func test_scout_lowers_night_chance():
	var base := Ambush.night_chance(23.0, 0.0, c)
	assert_gt(base, 0.0)
	assert_lt(Ambush.night_chance(23.0, 0.12, c), base)
	assert_eq(Ambush.night_chance(12.0, 0.0, c), 0.0)
	assert_gt(Ambush.night_chance(23.0, 5.0, c), -0.001)


func test_enemy_surprised_loose_closer_and_delayed():
	var ref := _sim("")
	var sim := _sim(Ambush.ENEMY_SURPRISED)
	assert_eq(sim.surprise, "enemy")
	var e0: BattleSim.Squad = ref.enemy_squads()[0]
	var e1: BattleSim.Squad = sim.enemy_squads()[0]
	assert_gt(e1.pos.y, e0.pos.y, "wróg bliżej gracza (+z)")
	assert_gt(sim.free_seconds, 0.0)
	assert_lt(e1.units[0].morale, e0.units[0].morale)
	assert_false(sim.enemy_go)


func test_player_surprised_encircled():
	var sim := _sim(Ambush.PLAYER_SURPRISED)
	assert_eq(sim.surprise, "player")
	assert_true(sim.enemy_go)
	var behind := 0
	for sq in sim.enemy_squads():
		if sq.pos.y > sim.hero.pos.y:
			behind += 1
	assert_gt(behind, 0, "część wroga zachodzi od tyłu")
	for sq in sim.player_squads():
		if sq.kind != "hero":
			assert_eq(sq.formation, "loose")


func test_banner_texts():
	assert_eq(Ambush.banner("").size(), 0)
	assert_true(String(Ambush.banner("enemy")[0]).contains("zasadzk"))


func test_save_roundtrip_ambush_flag():
	GameState.new_game()
	GameState.ambush_hidden = true
	var d := GameState.to_dict()
	GameState.ambush_hidden = false
	GameState.from_dict(d)
	assert_true(GameState.ambush_hidden)
	d.erase("ambush_hidden")
	GameState.from_dict(d)
	assert_false(GameState.ambush_hidden)
