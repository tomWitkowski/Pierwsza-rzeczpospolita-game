extends SceneTree
## Zrzut z pogodą (WEATHER=rain|fog|wind|clear, WTIME=dawn|day|dusk|night).
## Test dymny bitwy: potyczka próbna 20 na 20. Bohater sam jedzie na najbliższego
## wroga z wciśniętym atakiem, wojsko dostaje rozkaz szarży. Sprawdza, że bitwa
## się kończy i pokazuje podsumowanie; mierzy średni FPS.
## godot --path . -s tools/smoke_battle.gd [-- katalog_na_zrzuty]

var battle: Node3D
var shots := ""
var kind := ""
var tm := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	kind = OS.get_environment("WEATHER") if OS.get_environment("WEATHER") != "" else "rain"
	tm = OS.get_environment("WTIME") if OS.get_environment("WTIME") != "" else "day"
	var ctx0: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx0.weather = { "kind": kind, "time": tm }
	root.get_node("GameState").pending_battle = ctx0
	# drugi argument: wymuszony teren z rzeką (np. "village"), do zrzutów ekranu
	if args.size() > 1:
		var db = root.get_node("DataDB")
		db.battle.terrain[args[1]].river_chance = 1.0
		var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
		ctx.terrain = args[1]
		root.get_node("GameState").pending_battle = ctx
	battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	_run.call_deferred()


func _shot(name: String) -> void:
	if shots != "":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	for i in 20:
		await process_frame
	var sim = battle.sim
	var ids := []
	for sq in sim.player_squads():
		if sq.kind != "hero":
			ids.append(sq.id)
	battle.hud.select([ids[0]])
	battle._squad_command(sim.squads[ids[0]], "split")
	battle._squad_command(sim.squads[battle.hud.selected[0]], "commander")
	for i in 5:
		await process_frame
	await _shot("b_deploy")
	if sim.squads.back().commander == null:
		printerr("BŁĄD: podział lub dowódca nie zadziałał")
		quit(1)
		return
	battle.hud.select([])
	battle.begin()
	if sim.phase != "battle":
		printerr("BŁĄD: rozstawienie się nie skończyło")
		quit(1)
		return
	for i in 30:
		await process_frame
	await _shot("b_start")
	for i in 90:
		await process_frame
	await _shot("w_" + kind + "_" + tm)
	battle.cam_mode = "overview"
	for i in 40:
		await process_frame
	await _shot("w_" + kind + "_" + tm + "_over")
	print("POGODA OK ", battle.weather)
	quit(0)
