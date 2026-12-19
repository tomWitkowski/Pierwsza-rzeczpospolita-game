extends SceneTree
## Zrzuty dalekiej północy (Dania, Gniazdo) i korytarza do niej.
## xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s tools/smoke_north.gd -- <katalog>

var map: Node3D


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _run() -> void:
	var dir := "user://"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	map.town_menu.hide()
	map.hud.hide()
	var shots := [
		["denmark_far", Vector3(-25, 0, -55), 70.0],
		["denmark_mid", Vector3(-25, 0, -52), 40.0],
		["jutland_north", Vector3(-36, 0, -76), 28.0],
		["zealand", Vector3(-4, 0, -52), 24.0],
		["corridor", Vector3(-25, 0, -18), 60.0],
		["whole", Vector3(-10, 0, -20), 75.0],
	]
	for s in shots:
		map.follow_party = false
		map.town_menu.hide()
		map.rig.look_at_point(s[1], true)
		map.rig.set_distance(s[2], true)
		for i in 6:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [dir, s[0]])
		print("zrzut ", s[0])
	quit()
