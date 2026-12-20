extends SceneTree
## Test dymny: potyczka próbna z sojusznikami z mapy (BattleAllies) i posiłkami.
## godot --path . -s tools/smoke_allies.gd [-- katalog_na_zrzuty]

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx["allies"] = [
		{ "ref": 1, "source": "party", "name": "Chorągiew pana Zamoyskiego", "label": "Chorągiew pana Zamoyskiego", "faction": "rp",
			"units": { "piechota_lanowa": 10, "muszkieter": 6 }, "delay": 0.0, "own": false, "side": 0, "tag": 0, "color": "#2a6fb0" },
		{ "ref": 2, "source": "party", "name": "Husaria pana Lubomirskiego", "label": "Husaria pana Lubomirskiego", "faction": "rp",
			"units": { "pancerny": 6 }, "delay": 6.0, "own": false, "side": 0, "tag": 1, "color": "#2a9d4a" },
		{ "ref": 3, "source": "party", "name": "Podjazd tatarski", "label": "Podjazd tatarski", "faction": "kozacy",
			"units": { "jezdziec_kozacki": 6 }, "delay": 0.0, "own": false, "side": 1, "tag": 2, "color": "#c0a020" }]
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
	await _shot("a_deploy")
	var sim = battle.sim
	var n_ally := 0
	for sq in sim.squads:
		if sq.tag >= 0:
			n_ally += 1
	print("squads z tagiem: ", n_ally)
	battle.begin()
	var t := 0.0
	var reinforced := false
	while sim.result == "" and t < 120.0:
		await process_frame
		t += 1.0 / 60.0
		if not reinforced and sim.time > 7.0:
			reinforced = true
			await _shot("a_reinforce")
	await _shot("a_end")
	var s = sim.summary()
	print("wynik: ", sim.result, " tag_fallen: ", s.tag_fallen, " reinforced: ", reinforced, " t=", sim.time)
	quit(0)
