extends SceneTree
## Test dymny: bitwa gracza z armią orków (wszystkie jednostki, w tym troll). Zrzuty: szereg przed kamerą
## (zbliżenia), walka i koniec. godot --path . -s tools/smoke_orcs.gd -- katalog_na_zrzuty

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	var db = root.get_node("DataDB")
	db.load_all()
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx.enemy_name = "Puszcza"
	ctx.enemy_faction = "basn"
	ctx.enemy_units = { "elf_zwiadowca": 8, "elf_lucznik": 10, "krasnolud_topornik": 10, "krasnolud_mlotnik": 6, "krasnolud_kusznik": 6,
		"jezdziec_jelenia": 6, "rycerz_niedzwiedzia": 4, "smok_basni": 1 }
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
	await _shot("o_deploy")
	await _lineup(sim)
	battle.hud.select([])
	battle.begin()
	for i in 30:
		await process_frame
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
		if frames in [60, 240, 480] and shot_n < 3:
			shot_n += 1
			await _shot("o_fight%d" % shot_n)
	print("wynik: %s po %.1f s, klatek %d, %.1f FPS" % [sim.result, sim.time, frames, battle.average_fps()])
	print("gracz: %s, orkowie: %s" % [sim.counts(0), sim.counts(1)])
	await _shot("o_end")
	print("SMOKE BASN OK")
	quit(0)


## Szereg orków przed kamerą (symulacja stoi, kamera ustawiona ręcznie).
func _lineup(sim) -> void:
	battle.set_process(false)
	var order := ["elf_lucznik", "elf_zwiadowca", "krasnolud_topornik", "krasnolud_mlotnik", "krasnolud_kusznik", "jezdziec_jelenia", "rycerz_niedzwiedzia", "smok_basni"]
	var xs := [-6.0, -3.0, 0.0, 3.5, 7.0, 11.0, 16.0, 24.0]
	for i in order.size():
		for u in sim.units:
			if u.uid == order[i] and u.state in ["form", "burrowed"]:
				u.state = "form"
				u.pos = Vector2(xs[i], -14.0)
				u.facing = 0.35
				break
	battle.camera.position = Vector3(6, 3.8, 2)
	battle.camera.look_at(Vector3(6, 1.5, -14), Vector3.UP)
	for i in 6:
		battle.view.update(0.016)
		await process_frame
	await _shot("o_lineup")
	battle.camera.position = Vector3(-4.5, 2.2, -7)
	battle.camera.look_at(Vector3(-3, 1.2, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("o_close_a")
	battle.camera.position = Vector3(5, 2.6, -6)
	battle.camera.look_at(Vector3(4, 1.3, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("o_close_b")
	battle.camera.position = Vector3(13, 4.5, -4)
	battle.camera.look_at(Vector3(14, 2.2, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("o_giants1")
	battle.camera.position = Vector3(22, 6.0, -2)
	battle.camera.look_at(Vector3(24, 3.0, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("o_troll")
	battle.set_process(true)
