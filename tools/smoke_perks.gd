extends SceneTree
## Test dymny zakładki Umiejętności: nauka umiejętności i zrzut ekranu.
## godot --path . -s tools/smoke_perks.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.hero.perk_points = 3
	gs.hero.level = 5
	gs.hero.attributes.sila = 5
	gs.hero.attributes.dowodzenie = 5
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred(map)


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run(map) -> void:
	var gs = root.get_node("GameState")
	for i in 30:
		await process_frame
	var cs = map.character
	cs.open("perks")
	await _shot("perks_before")
	if not gs.learn_perk("ciezka_reka") or not gs.learn_perk("dyscyplina"):
		printerr("BŁĄD: nauka")
		quit(1)
		return
	cs._go("perks")
	await _shot("perks_after")
	if gs.hero.perk_points != 1:
		printerr("BŁĄD: punkty")
		quit(1)
		return
	print("SMOKE PERKS OK")
	quit(0)
