extends SceneTree
## Test dymny oblężenia od środka. Tryb sortie: nocny wypad (oddziały i bohater idą do machin, potem do bramy);
## tryb breach: obrona z wyłomem po podkopie.
## godot --path . -s tools/smoke_siegeinside.gd -- katalog_na_zrzuty [sortie|breach]

var battle: Node3D
var shots := ""
var mode := "sortie"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	if args.size() > 1:
		mode = args[1]
	root.theme = UiTheme.shared()
	var db = root.get_node("DataDB")
	db.load_all()
	var gs = root.get_node("GameState")
	if mode == "sortie":
		gs.pending_battle = { "source": "test", "enemy_name": "Obóz oblegających", "enemy_faction": "kozacy",
			"enemy_units": { "czern": 16, "molojec": 10, "samopalnik": 8 }, "terrain": "steppe",
			"weather": { "kind": "clear", "time": "night" }, "surprise": "enemy",
			"sortie": { "loc_id": "proba", "army_id": -1, "engines": 3, "target": 2, "burned": 0, "retreated": false } }
	else:
		gs.pending_battle = { "source": "test", "enemy_name": "Oblegający", "enemy_faction": "kozacy",
			"enemy_units": { "czern": 30, "molojec": 20, "samopalnik": 12 }, "terrain": "siege",
			"siege": { "loc_id": "proba", "attacker": "enemy", "walls": "palisade", "garrison": 0, "type": "town", "food": 1.0, "breach": true } }
	_start.call_deferred()


func _start() -> void:
	await process_frame
	battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	_run()


func _shot(n: String) -> void:
	if shots != "":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join("%s_%s.png" % [mode, n]))


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _wait(20)
	var sim = battle.sim
	battle.overview_dist = 110.0
	await _wait(10)
	await _shot("1_deploy")
	battle.begin()
	battle.cam_mode = "overview"
	await _wait(10)
	Engine.time_scale = 2.0
	var frames := 0
	var k := 0
	while sim.result == "" and sim.time < 300.0:
		if mode == "sortie":
			_drive_sortie(sim, frames)
		else:
			var to: Vector2 = Vector2(0, -10) - sim.hero.pos
			battle.hud.joystick = to.normalized() if to.length() > 2.0 else Vector2.ZERO
			sim.hero_attack_held = true
		await process_frame
		frames += 1
		if frames % 240 == 0 and k < 5:
			battle.cam_mode = "overview"
			await _shot("t%d" % int(sim.time))
			k += 1
	Engine.time_scale = 1.0
	await _shot("end")
	if mode == "sortie":
		var sc = battle.sortie
		print("wynik: %s, spalone %d/%d, faza %s, t=%.0f" % [sim.result, sc.burned(), int(battle.ctx.sortie.target), sc.phase, sim.time])
	else:
		print("wynik: %s t=%.0f" % [sim.result, sim.time])
	quit(0)


func _drive_sortie(sim, frames: int) -> void:
	var sc = battle.sortie
	var tgt: Vector2 = sc.gate_pos
	if sc.phase == "burn":
		for e in sc.engines:
			if not bool(e.done):
				tgt = e.pos
				break
	if frames % 10 == 0:
		for sq in sim.player_squads():
			if sq.kind != "hero" and sq.is_active():
				sim.order_move(sq, tgt)
	var to: Vector2 = tgt - sim.hero.pos
	battle.hud.joystick = to.normalized() if to.length() > 2.0 else Vector2.ZERO
