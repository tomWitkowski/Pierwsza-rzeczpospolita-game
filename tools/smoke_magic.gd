extends SceneTree
## Test dymny czarów: potyczka próbna, bohater zna wszystkie czary, w szeregach wroga są
## czarodzieje. Rzuca każdym czarem i robi zrzuty (widok zza ramienia i z góry).
## godot --path . -s tools/smoke_magic.gd -- katalog_na_zrzuty

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	var en: Dictionary = ctx.get("enemy_units", {})
	for uid in ["zakonnik_egzorcysta", "wiedzma", "szaman_stepowy", "wolchw"]:
		en[uid] = 2
	ctx["enemy_units"] = en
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
	battle.hud.select([])
	battle.begin()
	battle._set_cam_mode("third")
	for i in 30:
		await process_frame
	var foes: Array = sim.units.filter(func(u): return u.side == 1 and u.alive())
	foes.sort_custom(func(a, b): return a.pos.distance_to(sim.hero.pos) < b.pos.distance_to(sim.hero.pos))
	sim.hero.pos = foes[0].pos + Vector2(0, 14)
	sim.hero_aim_dir = Vector2(0, -1)
	battle.hero_cam.yaw = 0.0
	for i in 40:
		await process_frame
	await _shot("m_third_start")
	battle.aim_hud.picker_open = true
	for i in 3:
		await process_frame
	await _shot("m_picker")
	battle.aim_hud.picker_open = false
	var cast_ok := 0
	for id in ["ognista_kula", "blyskawica", "okrzyk_grozy", "tarcza_wiary", "uzdrowienie"]:
		sim.spells.mana = sim.spells.mana_max
		sim.spells.cds = {}
		var t: Vector2 = foes[0].pos if foes[0].alive() else sim.hero.pos + Vector2(0, -10)
		var err: String = sim.spells.cast_hero(sim, id, t)
		print("czar ", id, " -> ", "OK" if err == "" else err)
		if err == "":
			cast_ok += 1
		for i in 8:
			await process_frame
		await _shot("m_" + id)
	battle.cam_mode = "overview"
	for i in 40:
		await process_frame
	sim.spells.mana = sim.spells.mana_max
	sim.spells.cds = {}
	sim.spells.cast_hero(sim, "ognista_kula", foes[1].pos)
	for i in 6:
		await process_frame
	battle.spell_hud._toggle_list(true)
	for i in 3:
		await process_frame
	await _shot("m_overview_list")
	battle.spell_hud._toggle_list(false)
	await _shot("m_overview")
	var frames := 0
	while sim.result == "" and frames < 60 * 8:
		for u in sim.units:
			pass
		await process_frame
		frames += 1
	print("SMOKE_MAGIC casts=", cast_ok, " frames=", frames, " result=", sim.result)
	quit(0 if cast_ok >= 4 else 1)
