extends GutTest
## Konie jako ekwipunek: rasy, szybkość, utrata konia.

var rng := RandomNumberGenerator.new()


func test_breeds_have_data():
	var n := 0
	for id in DataDB.items:
		var it: Dictionary = DataDB.items[id]
		if it.slot == "horse":
			n += 1
			assert_true(it.has("speed_mult") and it.has("coat") and it.has("charge") and it.has("stamina"), id)
			assert_true(Color(String(it.coat)) != Color.BLACK or String(it.coat) == "000000")
	assert_true(n >= 5)


func test_start_horse_and_speed():
	var h := Hero.new_hero(DataDB.hero)
	assert_eq(Hero.equipped(h, "horse", DataDB.items).slot, "horse")
	assert_almost_eq(Horses.speed_mult(h, DataDB.items), 1.0, 0.001)
	h.equipment["horse"] = "kon_6"
	assert_gt(Horses.speed_mult(h, DataDB.items), 1.2)
	var base := Hero.battle_stats(Hero.new_hero(DataDB.hero), DataDB.battle.hero, DataDB.hero, DataDB.items)
	var fast := Hero.battle_stats(h, DataDB.battle.hero, DataDB.hero, DataDB.items)
	assert_gt(fast.speed, base.speed)
	assert_gt(fast.trample_damage, base.trample_damage)
	assert_gt(fast.horse_hp_bonus, 0.0)


func test_loss():
	var cfg := { "chance_lost": 1.0, "recover_on_win": true }
	assert_false(Horses.roll_loss(false, false, cfg, rng))
	assert_false(Horses.roll_loss(true, true, cfg, rng))
	assert_true(Horses.roll_loss(true, false, cfg, rng))
	cfg.chance_lost = 0.0
	assert_false(Horses.roll_loss(true, false, cfg, rng))


func test_lose_and_foot():
	var h := Hero.new_hero(DataDB.hero)
	assert_ne(Horses.lose(h, DataDB.items), "")
	assert_eq(Horses.lose(h, DataDB.items), "")
	assert_lt(Horses.speed_mult(h, DataDB.items), 1.0)
	var s := Hero.battle_stats(h, DataDB.battle.hero, DataDB.hero, DataDB.items)
	assert_false(s.mounted)


func test_coat_color():
	var h := Hero.new_hero(DataDB.hero)
	h.equipment["horse"] = "kon_6"
	assert_gt(Horses.coat(h, DataDB.items).v, 0.8)
