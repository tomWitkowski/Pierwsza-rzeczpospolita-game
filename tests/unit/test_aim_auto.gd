extends GutTest
## Automatyczny wybór ataku bohatera (HeroCombat.auto_attack_kind) i lista czarów w okienku wyboru.

const CFG := { "min_speed_ratio": 0.55, "lance_range": 20.0, "min_dot": 0.8 }


func _st(over: Dictionary) -> Dictionary:
	var s := { "mounted": true, "has_lance": true, "speed_ratio": 1.0, "enemy_dist": 10.0, "enemy_dot": 0.95 }
	s.merge(over, true)
	return s


func test_lance_when_charging_enemy_ahead() -> void:
	assert_eq(HeroCombat.auto_attack_kind(_st({}), CFG), "lance")


func test_sabre_when_slow_or_no_enemy_or_no_lance() -> void:
	assert_eq(HeroCombat.auto_attack_kind(_st({ "speed_ratio": 0.2 }), CFG), "sabre")
	assert_eq(HeroCombat.auto_attack_kind(_st({ "enemy_dist": -1.0 }), CFG), "sabre")
	assert_eq(HeroCombat.auto_attack_kind(_st({ "enemy_dist": 40.0 }), CFG), "sabre")
	assert_eq(HeroCombat.auto_attack_kind(_st({ "enemy_dot": 0.2 }), CFG), "sabre")
	assert_eq(HeroCombat.auto_attack_kind(_st({ "has_lance": false }), CFG), "sabre")
	assert_eq(HeroCombat.auto_attack_kind(_st({ "mounted": false }), CFG), "sabre")


func test_config_in_battle_json() -> void:
	var aa: Dictionary = DataDB.battle.hero_combat.get("auto_attack", {})
	assert_false(aa.is_empty())
	assert_eq(HeroCombat.auto_attack_kind(_st({}), aa), "lance")


func test_start_spells_known_and_picker_entries() -> void:
	var h := Hero.new_hero(DataDB.hero)
	var sp := Spells.new()
	sp.setup_hero(h, DataDB.perks)
	assert_true(sp.has_spells(), "nowy bohater zna czary startowe")
	var list: Array = sp.picker_entries()
	assert_eq(list.size(), sp.known.size())
	for e in list:
		assert_true(sp.known.has(e.id))
		assert_true(e.has("mana") and e.has("cd_k") and e.has("ready"))
	assert_eq(list.filter(func(e): return e.selected).size(), 1)
	# nieznany czar nie pojawia się w okienku ani nie da się go wybrać
	assert_false(list.any(func(e): return e.id == "blyskawica"))
	assert_false(sp.select_id("blyskawica"))
	Spells.learn(h, "blyskawica")
	sp.setup_hero(h, DataDB.perks)
	assert_true(sp.select_id("blyskawica"))
	assert_eq(sp.selected_id(), "blyskawica")
	var sel: Array = sp.picker_entries().filter(func(e): return e.selected)
	assert_eq(sel[0].id, "blyskawica")
