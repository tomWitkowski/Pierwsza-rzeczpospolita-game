extends GutTest
## Pogoda w bitwie: kopia konfiguracji, wpływ deszczu, losowanie z wag.

var rng := RandomNumberGenerator.new()


func test_apply_does_not_mutate():
	var before := JSON.stringify(DataDB.battle)
	var out := BattleWeather.apply(DataDB.battle, { "kind": "rain", "time": "night" })
	assert_eq(JSON.stringify(DataDB.battle), before)
	assert_ne(JSON.stringify(out), before)


func test_rain_lowers_accuracy_and_charge():
	var out := BattleWeather.apply(DataDB.battle, { "kind": "rain", "time": "day" })
	assert_lt(float(out.combat.ranged_acc_near), float(DataDB.battle.combat.ranged_acc_near))
	assert_lt(float(out.combat.charge_bonus_max), float(DataDB.battle.combat.charge_bonus_max))


func test_clear_day_is_identity():
	var out := BattleWeather.apply(DataDB.battle, { "kind": "clear", "time": "day" })
	assert_eq(JSON.stringify(out), JSON.stringify(DataDB.battle))


func test_night_lowers_morale():
	var out := BattleWeather.apply(DataDB.battle, { "kind": "clear", "time": "night" })
	assert_lt(float(out.morale.start_base), float(DataDB.battle.morale.start_base))


func test_pick_deterministic_and_valid():
	rng.seed = 11
	var a := BattleWeather.pick(12.0, 10, "steppe", rng, DataDB.battle)
	rng.seed = 11
	var b := BattleWeather.pick(12.0, 10, "steppe", rng, DataDB.battle)
	assert_eq(a, b)
	assert_eq(a.time, "day")
	assert_true(BattleWeather.KINDS.has(a.kind))


func test_pick_respects_weights():
	var cfg: Dictionary = DataDB.battle.duplicate(true)
	cfg.weather.weights = { "clear": 0.0, "rain": 1.0, "fog": 0.0, "wind": 0.0 }
	cfg.weather.terrain_kind_mult = {}
	rng.seed = 3
	for i in 20:
		assert_eq(BattleWeather.pick(-1.0, 5, "steppe", rng, cfg).kind, "rain")


func test_time_of_day():
	assert_eq(BattleWeather.time_of_day(6.0, DataDB.battle), "dawn")
	assert_eq(BattleWeather.time_of_day(13.0, DataDB.battle), "day")
	assert_eq(BattleWeather.time_of_day(19.5, DataDB.battle), "dusk")
	assert_eq(BattleWeather.time_of_day(2.0, DataDB.battle), "night")
