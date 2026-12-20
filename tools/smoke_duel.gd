extends SceneTree
## Test dymny pojedynku w karczmie: wczytuje bitwę z ctx.duel_only, robi zrzuty, dobija przeciwnika
## i sprawdza podsumowanie oraz skutki. godot --path . -s tools/smoke_duel.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.fame = 60
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var offer: Dictionary = Duels.make_offer(root.get_node("DataDB").duels, gs.fame, "rp", rng)
	gs.pending_battle = Duels.make_ctx(root.get_node("DataDB").duels, offer)
	var battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	_run.call_deferred(battle)


func _run(battle) -> void:
	for i in 60:
		await process_frame
	var sim = battle.sim
	if sim.phase != "duel":
		printerr("BŁĄD: pojedynek się nie zaczął (faza %s)" % sim.phase)
		quit(1)
		return
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join("duel_1.png"))
	var gold0: int = root.get_node("GameState").gold
	sim.duel_champion.hp = 1.0
	sim.duel_champion.hp = 0.0
	for i in 200:
		await process_frame
		if battle._done:
			break
	if not battle._done or sim.duel_result != "won":
		printerr("BŁĄD: pojedynek się nie zakończył (%s)" % sim.duel_result)
		quit(1)
		return
	await process_frame
	await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join("duel_2.png"))
	var gs = root.get_node("GameState")
	if gs.gold <= gold0 or gs.fame <= 60:
		printerr("BŁĄD: brak nagrody")
		quit(1)
		return
	print("OK smoke_duel: złoto %d→%d sława %d" % [gold0, gs.gold, gs.fame])
	quit(0)
