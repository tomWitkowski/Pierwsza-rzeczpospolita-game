extends SceneTree
## Test dymny: bitwa z zasadzką (baner + ustawienie). godot --path . -s tools/smoke_ambush.gd -- katalog [player|enemy]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var shots: String = args[0] if args.size() > 0 else ""
	var mode: String = args[1] if args.size() > 1 else "enemy"
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx["surprise"] = mode
	root.get_node("GameState").pending_battle = ctx
	var battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	for i in 40:
		await process_frame
	print("surprise=", battle.sim.surprise, " enemy_go=", battle.sim.enemy_go)
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join("ambush_" + mode + ".png"))
	quit()
