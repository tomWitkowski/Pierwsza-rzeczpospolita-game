extends SceneTree
## Test dymny: bitwa gracza z armią potworów Pomiotu (larwa, zębacz, plwacz,
## mackowiec, drążyciel, matka). Zrzuty: rozstawienie, walka, widok z bliska.
## godot --path . -s tools/smoke_monsters.gd -- katalog_na_zrzuty

var battle: Node3D
var shots := ""

const FALLBACK := {
	"larwa": { "name": "Larwy", "tier": 1, "hp": 38, "attack": 6, "defense": 1, "speed": 6.2, "range": 1.1, "reload": 1.0, "mounted": false },
	"zebacz": { "name": "Zębacz", "tier": 2, "hp": 120, "attack": 14, "defense": 5, "speed": 4.0, "range": 1.6, "reload": 1.6, "mounted": false },
	"plwacz": { "name": "Plwacz", "tier": 2, "hp": 62, "attack": 14, "defense": 2, "speed": 4.0, "range": 14.0, "reload": 3.0, "mounted": false },
	"mackowiec": { "name": "Mackowiec", "tier": 3, "hp": 200, "attack": 20, "defense": 6, "speed": 7.0, "range": 2.4, "reload": 1.6, "mounted": true },
	"drazyciel": { "name": "Drążyciel", "tier": 3, "hp": 260, "attack": 16, "defense": 16, "speed": 2.6, "range": 1.8, "reload": 2.0, "mounted": false },
	"matka": { "name": "Matka Roju", "tier": 5, "hp": 1500, "attack": 38, "defense": 14, "speed": 3.2, "range": 3.2, "reload": 2.0, "mounted": false },
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	var db = root.get_node("DataDB")
	db.load_all()
	for uid in FALLBACK:
		if not db.units.has(uid):
			var d: Dictionary = FALLBACK[uid].duplicate()
			d["id"] = uid
			d["faction"] = "pomiot"
			db.units[uid] = d
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx.enemy_name = "Pomiot"
	ctx.enemy_faction = "pomiot"
	ctx.enemy_units = { "larwa": 16, "zebacz": 8, "plwacz": 6, "mackowiec": 3, "drazyciel": 4, "matka": 1,
		"larwa_kwasna": 6, "larwa_skoczek": 5, "larwa_pancerna": 5, "pozeracz": 1, "kolos": 1 }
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
	await _shot("m_deploy")
	await _lineup(sim)
	battle.hud.select([])
	battle.begin()
	for i in 30:
		await process_frame
	await _shot("m_start")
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
		if frames in [30, 60, 90] and shot_n < 3:
			shot_n += 1
			await _shot("m_fight%d" % shot_n)
	print("wynik: %s po %.1f s, klatek %d, %.1f FPS" % [sim.result, sim.time, frames, battle.average_fps()])
	print("gracz: %s, potwory: %s" % [sim.counts(0), sim.counts(1)])
	await _shot("m_end")
	print("SMOKE POTWORY OK")
	quit(0)


## Rząd potworów przed kamerą (symulacja stoi, kamera ustawiona ręcznie).
func _lineup(sim) -> void:
	battle.set_process(false)
	var order := ["larwa", "zebacz", "plwacz", "mackowiec", "drazyciel", "matka", "larwa_kwasna", "larwa_skoczek", "larwa_pancerna", "pozeracz", "kolos"]
	var xs := [-14.0, -9.0, -3.5, 3.5, 10.0, 18.0, -16.0, -17.5, -19.0, 30.0, 48.0]
	for i in order.size():
		for u in sim.units:
			if u.uid == order[i] and u.state in ["form", "burrowed"]:
				u.state = "form"
				u.pos = Vector2(xs[i], -14.0)
				u.facing = 0.35
				break
	battle.camera.position = Vector3(2, 4.5, 4)
	battle.camera.look_at(Vector3(2, 1.8, -14), Vector3.UP)
	for i in 6:
		battle.view.update(0.016)
		await process_frame
	await _shot("m_lineup")
	battle.camera.position = Vector3(-8, 2.2, -6)
	battle.camera.look_at(Vector3(-8, 1.0, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_close_small")
	battle.camera.position = Vector3(8, 3.5, -4)
	battle.camera.look_at(Vector3(5, 1.6, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_close_big")
	battle.camera.position = Vector3(18, 5.0, -2)
	battle.camera.look_at(Vector3(18, 3.0, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_matka")
	battle.camera.position = Vector3(30, 5.0, -2)
	battle.camera.look_at(Vector3(30, 2.5, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_pozeracz")
	battle.camera.position = Vector3(46, 8.0, 6)
	battle.camera.look_at(Vector3(48, 5.0, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_kolos")
	battle.camera.position = Vector3(-17.5, 1.6, -9)
	battle.camera.look_at(Vector3(-17.5, 0.5, -14), Vector3.UP)
	battle.view.update(0.016)
	await process_frame
	await _shot("m_larwy_nowe")
	battle.set_process(true)
