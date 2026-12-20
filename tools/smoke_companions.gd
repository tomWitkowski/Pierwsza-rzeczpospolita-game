extends SceneTree
## Test dymny kart towarzyszy: rekrutacja, ognisko, kłótnia, zadanie, zakończenie.
## godot --path . -s tools/smoke_companions.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.gold = 2000
	gs.fame = 50
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 12:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	var gs = root.get_node("GameState")
	for i in 30:
		await process_frame
	for m in root.get_tree().get_nodes_in_group("modal"):
		if m.visible and not _is_card(m):
			m.hide()
	paused = false
	for id in ["bajda", "burza", "niemy"]:
		gs.hire_companion(id)
	gs.companion_story.loyalty["bajda"] = 12
	gs.companion_story.pending.append({ "kind": "camp", "scene": "klotnia_bajda_burza" })
	gs.companion_story.pending.append({ "kind": "camp", "scene": "bajda_niemy" })
	await _wait_card()
	await _shot("comp_recruit")
	_press_first()
	await _shot("comp_recruit_result")
	_press_first()
	await _wait_card()
	await _shot("comp_quest_start")
	_press_first()
	var n := 0
	while not gs.companion_story.pending.is_empty() and n < 12:
		await _wait_card()
		if n == 5:
			await _shot("comp_camp")
		_press_first()
		n += 1
		for i in 20:
			await process_frame
	gs.companion_visit("zamosc")
	await _wait_card()
	await _shot("comp_quest_done")
	print("SMOKE TOWARZYSZE OK")
	quit(0)


func _wait_card() -> void:
	for i in 200:
		await process_frame
		for m in root.get_tree().get_nodes_in_group("modal"):
			if _is_card(m) and m.visible and m.card.modulate.a > 0.9:
				return


func _press_first() -> void:
	for m in root.get_tree().get_nodes_in_group("modal"):
		if _is_card(m) and m.visible:
			for b in m.body.find_children("*", "EpicButton", true, false):
				b.pressed.emit()
				return


func _is_card(m) -> bool:
	return String(m.get_script().resource_path).ends_with("CampfireCard.gd")
