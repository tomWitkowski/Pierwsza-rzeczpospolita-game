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


func _ll(lat: float, lon: float) -> Vector3:
	var p := MapGeo.latlon_to_map(lat, lon)
	return Vector3(p.x, 0, p.y)


func _run() -> void:
	var dir := "user://"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	map.town_menu.hide()
	map.hud.hide()
	var shots := [
		["denmark_far", _ll(56.0, 10.0), 90.0],
		["denmark_mid", _ll(55.9, 10.4), 45.0],
		["jutland_north", _ll(57.3, 10.1), 30.0],
		["zealand", _ll(55.7, 12.0), 26.0],
		["corridor", _ll(54.0, 14.0), 70.0],
		["whole", _ll(53.0, 17.0), 135.0],
	]
	for s in shots:
		map.follow_party = false
		map.town_menu.hide()
		map.rig.max_distance = 200.0
		map.rig.look_at_point(s[1], true)
		map.rig.set_distance(s[2], true)
		for i in 6:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [dir, s[0]])
		print("zrzut ", s[0])
	quit()
