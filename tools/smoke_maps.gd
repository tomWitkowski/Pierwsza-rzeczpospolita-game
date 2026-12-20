extends SceneTree
## Test dymny pól kanion/gory/miasto (kopia smoke_battle): -- katalog kanion|gory|miasto [ziarno].
## Zrzuty: przegląd i widok zza ramienia na starcie i w trakcie walki; liczy dojście armii do siebie.
## Oryginał: potyczka próbna 20 na 20. Bohater sam jedzie na najbliższego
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
		var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
		ctx.terrain = args[1]
		root.get_node("GameState").pending_battle = ctx
	if args.size() > 2:
		seed(int(args[2]))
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
	battle.cam_mode = "overview"
	for i in 40:
		await process_frame
	await _shot("m_deploy_overview")
	battle.cam_mode = "hero"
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
	await _shot("m_start")
	battle._set_cam_mode("third")
	for i in 30:
		await process_frame
	await _shot("m_third_start")
	battle._set_cam_mode("overview")
	for i in 20:
		await process_frame
	await _shot("m_overview_start")
	battle._set_cam_mode("hero")
	sim.set_order("all", "charge")
	var frames := 0
	var shot_mid := false
	while sim.result == "" and frames < 60 * 150:
		var e = sim._nearest_enemy(sim.hero, 999.0)
		if e:
			var to: Vector2 = e.pos - sim.hero.pos
			battle.hud.joystick = to.normalized() if to.length() > 1.8 else Vector2.ZERO
		if frames == 600 or frames == 1500:
			battle._set_cam_mode("overview")
			for i in 5:
				await process_frame
			await _shot("m_overview_t%d" % frames)
			battle._set_cam_mode("hero")
		sim.hero_attack_held = true
		if frames % 200 == 50:
			sim.hero_shoot()
		if frames == 300:
			sim.hero_charge()
		await process_frame
		frames += 1
		if not shot_mid and sim.counts(1).x <= 18:
			shot_mid = true
			battle._set_cam_mode("third")
			for i in 20:
				await process_frame
			await _shot("m_third_fight")
			battle._set_cam_mode("overview")
			for i in 30:
				await process_frame
			await _shot("m_overview_fight")
			battle._set_cam_mode("hero")
	print("wynik: %s po %.1f s gry, klatek %d, średnio %.1f FPS" % [sim.result, sim.time, frames, battle.average_fps()])
	print("gracz: %s, wróg: %s" % [sim.counts(0), sim.counts(1)])
	for i in 200:
		await process_frame
	await _shot("m_summary")
	if sim.result == "" or not battle.summary.visible:
		printerr("BŁĄD: bitwa się nie zakończyła albo brak podsumowania")
		quit(1)
		return
	print("SMOKE BITWA OK")
	quit(0)
