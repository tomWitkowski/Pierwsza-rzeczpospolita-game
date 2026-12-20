extends SceneTree
## Test dymny: anioły (Anioł Stróż, Archanioł) w armii gracza przeciw Pomiotowi i orkom.
## Zrzuty: zbliżenie modelu, walka, zstąpienie z nieba.
## godot --path . -s tools/smoke_angels.gd -- katalog_na_zrzuty

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	_start.call_deferred()


func _start() -> void:
	await process_frame   # autoload DataDB wczytuje dane dopiero w pierwszej klatce
	var db = root.get_node("DataDB")
	db.battle.test_battle.player["aniol_straznik"] = 2
	db.battle.test_battle.player["archaniol"] = 1
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx.enemy_name = "Pomiot"
	ctx.enemy_faction = "pomiot"
	ctx.enemy_units = { "larwa": 30, "zebacz": 12, "plwacz": 6, "mackowiec": 3, "pozeracz": 1, "kolos": 1 }
	ctx.terrain = "steppe"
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
	var angels := []
	for u in sim.units:
		if AngelModels.is_angel(u.uid):
			angels.append(u)
	if angels.size() != 3:
		printerr("BŁĄD: brak aniołów w armii (%d)" % angels.size())
		quit(1)
		return
	battle.set_process(false)
	var xs := [-2.5, 2.5, 9.0]
	for i in angels.size():
		angels[i].state = "form"
		angels[i].pos = Vector2(xs[i], -14.0)
		angels[i].facing = 0.4
	battle.camera.position = Vector3(1, 3.2, 1)
	battle.camera.look_at(Vector3(2, 2.2, -14), Vector3.UP)
	for i in 8:
		battle.view.update(0.016)
		await process_frame
	await _shot("a_lineup")
	battle.camera.position = Vector3(-6, 2.6, -8)
	battle.camera.look_at(Vector3(-2.5, 2.4, -14), Vector3.UP)
	for i in 4:
		battle.view.update(0.016)
		await process_frame
	await _shot("a_close")
	battle.camera.position = Vector3(5.5, 3.6, -22.0)
	battle.camera.look_at(Vector3(2.5, 2.6, -14.0), Vector3.UP)
	for i in 4:
		battle.view.update(0.016)
		await process_frame
	await _shot("a_back")
	battle.camera.position = Vector3(8.0, 7.0, 6.0)
	battle.camera.look_at(Vector3(6.0, 4.0, -14.0), Vector3.UP)
	for i in 4:
		battle.view.update(0.016)
		await process_frame
	await _shot("a_arch")
	battle.camera.position = Vector3(2.5, 5.0, 2.0)
	battle.camera.look_at(Vector3(2.5, 8.0, -14.0), Vector3.UP)
	battle.view._afx.on_event({ "type": "angel_descend", "unit": angels[2] })
	for i in 25:
		battle.view.update(0.016)
		await process_frame
	await _shot("a_descend")
	battle.set_process(true)
	battle.hud.select([])
	battle.begin()
	sim.set_order("all", "charge")
	var frames := 0
	var shot_n := 0
	while sim.result == "" and frames < 60 * 90:
		var e = sim._nearest_enemy(sim.hero, 999.0)
		if e:
			var to: Vector2 = e.pos - sim.hero.pos
			battle.hud.joystick = to.normalized() if to.length() > 1.8 else Vector2.ZERO
		sim.hero_attack_held = true
		await process_frame
		frames += 1
		if frames in [240, 480, 720] and shot_n < 3:
			shot_n += 1
			await _shot("a_fight%d" % shot_n)
	print("wynik: %s po %.1f s, klatek %d, %.1f FPS" % [sim.result, sim.time, frames, battle.average_fps()])
	print("gracz: %s, wróg: %s" % [sim.counts(0), sim.counts(1)])
	print("SMOKE ANIOŁY OK")
	quit(0)
