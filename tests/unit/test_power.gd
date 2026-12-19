extends GutTest
## Oszczędzanie baterii: kontekst -> limit klatek.

var cfg: Dictionary


func before_each():
	var f := FileAccess.open("res://data/power.json", FileAccess.READ)
	cfg = JSON.parse_string(f.get_as_text())


func test_pref_fps():
	assert_eq(PowerPolicy.pref_fps(cfg, false), 30)
	assert_eq(PowerPolicy.pref_fps(cfg, true), 60)


func test_map_moving_uses_pref():
	var d := PowerPolicy.decide({ "scene": "map", "busy": true }, cfg)
	assert_eq(d.fps, 30)
	assert_false(d.low_proc)
	assert_eq(PowerPolicy.decide({ "scene": "map", "busy": true, "smooth": true }, cfg).fps, 60)


func test_map_idle_drops():
	var d := PowerPolicy.decide({ "scene": "map", "busy": false }, cfg)
	assert_eq(d.fps, 15)
	assert_false(d.low_proc)


func test_map_modal_low_processor():
	var d := PowerPolicy.decide({ "scene": "map", "busy": false, "modal": true }, cfg)
	assert_true(d.low_proc)
	assert_eq(d.fps, 20)
	# tuż po dotyku (busy) pełna płynność, żeby animacja okna była gładka
	assert_false(PowerPolicy.decide({ "scene": "map", "busy": true, "modal": true }, cfg).low_proc)


func test_battle_cap_and_pause():
	assert_eq(PowerPolicy.decide({ "scene": "battle" }, cfg).fps, 30)
	assert_eq(PowerPolicy.decide({ "scene": "battle", "smooth": true }, cfg).fps, 60)
	assert_true(PowerPolicy.decide({ "scene": "battle", "modal": true }, cfg).low_proc)


func test_background_lowest():
	var d := PowerPolicy.decide({ "scene": "battle", "background": true, "busy": true }, cfg)
	assert_eq(d.fps, 5)
	assert_true(d.low_proc)


func test_menu_capped():
	assert_eq(PowerPolicy.decide({ "scene": "menu", "smooth": true }, cfg).fps, 30)


func test_wake_window():
	assert_true(PowerPolicy.is_awake(1.0, 2.0))
	assert_false(PowerPolicy.is_awake(2.0, 2.0))


func test_scale_by_quality():
	assert_lt(PowerPolicy.scale_3d(cfg, "low"), PowerPolicy.scale_3d(cfg, "high"))
	assert_eq(PowerPolicy.scale_3d({}, "low"), 0.65)
