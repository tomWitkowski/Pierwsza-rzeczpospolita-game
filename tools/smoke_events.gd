extends SceneTree
## Test dymny zdarzeń losowych: otwiera okno zdarzenia na mapie, wybiera opcję
## i robi zrzuty. godot --path . -s tools/smoke_events.gd -- katalog_na_zrzuty

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.current_location = ""
	gs.gold = 300
	gs.food = 40
	gs.party = { "pacholek": 6, "czeladz": 8 }
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred(map)


func _shot(name: String) -> void:
	for i in 8:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run(map) -> void:
	var db = root.get_node("DataDB")
	var gs = root.get_node("GameState")
	for i in 30:
		await process_frame
	map.town_menu.close()
	var ev: Dictionary = db.map_events.events.filter(func(e): return e.id == "kupiec_armenski")[0]
	map._open_event(ev, gs.now_hours())
	await _shot("event_choices")
	var gold_before: int = gs.gold
	map.event_dialog._choose(ev.choices[1])
	await _shot("event_result")
	if gs.gold != gold_before - 40:
		printerr("BŁĄD: koszt nie zastosowany")
		quit(1)
		return
	# zdarzenie z bitwą: wróg pojawia się obok gracza
	var ev2: Dictionary = db.map_events.events.filter(func(e): return e.id == "dezerterzy")[0]
	var before: int = gs.map_parties.size()
	map.event_dialog._show_result(map.event_dialog.apply_to_game(ev2.choices[2].outcome), ev2.choices[2].outcome)
	map.event_dialog.event = ev2
	map._on_event_finished({ "battle": ev2.choices[2].outcome.battle })
	await _shot("event_battle")
	if gs.map_parties.size() != before + 1:
		printerr("BŁĄD: brak oddziału po zdarzeniu")
		quit(1)
		return
	print("SMOKE EVENTS OK")
	quit(0)
