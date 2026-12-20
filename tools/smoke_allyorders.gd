extends SceneTree
## Test dymny rozkazów dla sojuszników: potyczka próbna z dołączoną sojuszniczą chorągwią.
## godot --path . -s tools/smoke_allyorders.gd -- katalog_na_zrzuty

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var ctx: Dictionary = load("res://scenes/battle/Battle.gd").test_context()
	ctx["allies"] = [{ "ref": 1, "source": "party", "name": "Chorągiew: Test", "label": "Chorągiew: Test", "faction": "rp",
		"units": { "pancerny": 8, "husarz": 6, "czeladz": 6 }, "delay": 0.0, "own": false, "side": 0, "tag": 0, "color": "#2a5fb0" }]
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
	battle.begin()
	for i in 40:
		await process_frame
	battle._on_ally_order("charge")
	for i in 400:
		await process_frame
	await _shot("ally_orders")
	var charging := 0
	for sq in sim.squads:
		if sq.ally_ai and sq.ally_order == "charge":
			charging += 1
	print("ALLY charging squads: ", charging)
	if charging == 0 and battle._allyo.pending.is_empty():
		printerr("BŁĄD: sojusznicy nie dostali rozkazu (możliwe zignorowanie)")
	quit(0)
