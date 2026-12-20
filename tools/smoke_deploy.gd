extends SceneTree
## Test dymny rozstawienia i grup: lewe skrzydło dla piechoty, zrzuty przed i po,
## zaznaczenie grupy jednym dotknięciem.
## godot --path . -s tools/smoke_deploy.gd -- katalog_na_zrzuty

var battle: Node3D
var Dep
var Grp
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	Dep = load("res://logic/Deployment.gd")
	Grp = load("res://logic/SquadGroups.gd")
	root.get_node("DataDB").load_all()
	root.get_node("GameState").pending_battle = {}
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
	await _shot("d_before")
	var t: Dictionary = Dep.template({ "slots": { "inf": { "wing": "left", "row": "front" }, "ranged": { "wing": "right", "row": "back" }, "cav": { "wing": "centre", "row": "back", "formation": "wedge" } } })
	Dep.apply(sim, t)
	var groups: Array = Grp.load_groups()
	var cav_ids: Array = Grp.ids_for(groups[0], sim.player_squads())
	battle.hud.select(cav_ids)
	for i in 8:
		await process_frame
	await _shot("d_after")
	var ok: bool = not cav_ids.is_empty() and battle.hud.selected == cav_ids
	for sq in sim.player_squads():
		if sq.kind == "inf" and sq.pos.x >= 0.0:
			ok = false
	print("DEPLOY_SMOKE ", "ok" if ok else "BAD")
	quit(0 if ok else 1)
