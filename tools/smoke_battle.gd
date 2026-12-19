extends SceneTree
## Test dymny bitwy: potyczka próbna 20 na 20. Bohater sam jedzie na najbliższego
## wroga z wciśniętym atakiem, wojsko dostaje rozkaz szarży. Sprawdza, że bitwa
## się kończy i pokazuje podsumowanie; mierzy średni FPS.
## godot --path . -s tools/smoke_battle.gd [-- katalog_na_zrzuty]

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	root.get_node("GameState").pending_battle = {}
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
	sim.set_order("all", "charge")
	var frames := 0
	var shot_mid := false
	while sim.result == "" and frames < 60 * 150:
		var e = sim._nearest_enemy(sim.hero, 999.0)
		if e:
			var to: Vector2 = e.pos - sim.hero.pos
			battle.hud.joystick = to.normalized() if to.length() > 1.8 else Vector2.ZERO
		sim.hero_attack_held = true
		if frames % 200 == 50:
			sim.hero_shoot()
		if frames == 300:
			sim.hero_charge()
		await process_frame
		frames += 1
		if not shot_mid and sim.counts(1).x <= 18:
			shot_mid = true
			await _shot("b_fight")
			battle.hud.select([ids[ids.size() - 1]])
			for i in 3:
				await process_frame
			await _shot("b_command")
			battle.hud.select([])
			battle.cam_mode = "overview"
			for i in 60:
				await process_frame
			await _shot("b_overview")
			battle.cam_mode = "hero"
	print("wynik: %s po %.1f s gry, klatek %d, średnio %.1f FPS" % [sim.result, sim.time, frames, battle.average_fps()])
	print("gracz: %s, wróg: %s" % [sim.counts(0), sim.counts(1)])
	for i in 200:
		await process_frame
	await _shot("b_summary")
	if sim.result == "" or not battle.summary.visible:
		printerr("BŁĄD: bitwa się nie zakończyła albo brak podsumowania")
		quit(1)
		return
	print("SMOKE BITWA OK")
	quit(0)
