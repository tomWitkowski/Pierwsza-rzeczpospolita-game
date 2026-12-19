extends SceneTree
## Test dymny nowych okien: zbrojownia, karczma (zlecenia, towarzysze), karta
## postaci (wszystkie zakładki, odłączenie oddziału) i menu gry z zapisem.
## godot --path . -s tools/smoke_ui.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.gold = 2000
	gs.party = { "pacholek": 6, "czeladz": 8 }
	gs.hero.points = 3
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred(map)


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _fail(msg: String) -> void:
	printerr("BŁĄD: " + msg)
	quit(1)


func _run(map) -> void:
	var gs = root.get_node("GameState")
	for i in 30:
		await process_frame
	var tm = map.town_menu
	tm.open("lwow")
	tm._show_page("armory")
	await _shot("ui_armory")
	if gs.buy_item("szabla_2") != "" or gs.hero.equipment.weapon != "szabla_2":
		return _fail("zakup broni")
	tm._show_page("tavern")
	await _shot("ui_tavern")
	var offers: Array = gs.tavern_offers("lwow")
	if offers.is_empty():
		return _fail("brak zleceń")
	if gs.accept_quest("lwow", int(offers[0].id)) != "":
		return _fail("przyjęcie zlecenia")
	if gs.hire_companion("ostroga") != "":
		return _fail("najęcie towarzysza")
	tm.close()
	var cs = map.character
	cs.open("hero")
	await _shot("ui_hero")
	cs._go("gear")
	await _shot("ui_gear")
	cs._cid = "ostroga"
	cs._pick = { "pacholek": 4 }
	cs._go("detach")
	await _shot("ui_detach")
	cs._make_det("hold")
	await _shot("ui_companions")
	if gs.detachments.size() != 1:
		return _fail("oddział nie powstał")
	cs._go("quests")
	await _shot("ui_quests")
	cs.close()
	gs.advance_time(6.0)
	for i in 10:
		await process_frame
	if map.allies.size() != 1:
		return _fail("brak żetonu oddziału na mapie")
	await _shot("ui_map_ally")
	map.game_menu.open("save", true)
	await _shot("ui_save")
	if not root.get_node("SaveSystem").save_game("slot2"):
		return _fail("zapis")
	map.game_menu._go("settings")
	await _shot("ui_settings")
	print("SMOKE UI OK")
	quit(0)
