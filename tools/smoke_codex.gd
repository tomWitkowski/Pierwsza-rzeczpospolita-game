extends SceneTree
## Test dymny Księgi i podpowiedzi: zakładki, menu ustawień, baner podpowiedzi.
## godot --path . -s tools/smoke_codex.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	Hints.reset()
	Hints.set_enabled(true)
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred(map)


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run(map) -> void:
	for i in 30:
		await process_frame
	await _shot("codex_hint_map")
	for n in map.find_children("*", "HintBanner", true, false):
		if not n._current.is_empty() and n._card.visible:
			print("hint visible")
	var cs = load("res://scenes/ui/CodexScreen.gd").new()
	root.add_child(cs)
	for t in ["units", "factions", "battle", "map", "places"]:
		cs.open(t)
		await _shot("codex_" + t)
	cs.close()
	var gm = load("res://scenes/ui/GameMenu.gd").new()
	root.add_child(gm)
	gm.open("settings", true)
	await _shot("codex_settings")
	gm.open("main", true)
	await _shot("codex_menu")
	if not Hints.is_seen("map"):
		printerr("BŁĄD: podpowiedź mapy nie oznaczona")
		quit(1)
		return
	print("smoke_codex OK")
	quit(0)
