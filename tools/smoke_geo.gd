extends SceneTree
## Zrzuty geografii: cała mapa z oddalenia, Polska, Prusy/Gdańsk, Dania, Polesie, Krym.
## xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s tools/smoke_geo.gd -- <katalog>

var map: Node3D


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	root.get_node("GameState").parties_seeded = true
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
		["whole", _ll(52.5, 20.0), 135.0], ["whole_far", _ll(52.5, 20.0), 200.0],
		["poland", _ll(52.0, 21.0), 80.0],
		["prussia", _ll(54.3, 19.6), 45.0],
		["denmark", _ll(56.0, 10.5), 55.0],
		["polesie", _ll(52.0, 27.5), 60.0],
		["crimea", _ll(45.6, 34.0), 55.0],
		["ruthenia", _ll(50.0, 27.0), 50.0],
	]
	for s in shots:
		map.follow_party = false
		map.town_menu.hide()
		map.rig.max_distance = 220.0
		map.rig.look_at_point(s[1], true)
		map.rig.set_distance(s[2], true)
		for i in 8:
			await process_frame
			for n in map.get_children():
				if n is CanvasLayer:
					n.hide()
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [dir, s[0]])
		print("zrzut ", s[0])
	quit()
