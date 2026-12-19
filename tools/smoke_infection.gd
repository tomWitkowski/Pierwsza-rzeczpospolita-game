extends SceneTree
## Test dymny Pomiotu: przewija dni na północy i robi zdjęcia nakładki zakażenia.
## godot --path . -s tools/smoke_infection.gd -- <katalog_zdjęć>

var map: Node3D


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.parties_seeded = true
	gs.immune_until = 1.0e9
	root.get_node("DataDB").battle.map_parties["spawn_chance"] = 0.0
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(dir)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))


func _run() -> void:
	var gs = root.get_node("GameState")
	var db = root.get_node("DataDB")
	db.map_events.config["chance"] = 0.0
	db.battle.map_parties["spawn_chance"] = 0.0
	if not db.locations.has("aalborg"):
		print("Brak lokacji północy: pomijam.")
		quit(0)
		return
	var al: Dictionary = db.locations["aalborg"]
	var days := [1, 12, 30, 60]
	var d := 0
	for target in days:
		while gs.day < target:
			gs.day += 1
			gs._infection_day()
			d += 1
		map._war_tick(0.0)
		map.rig.look_at_point(Vector3(float(al.x) + 4.0, 0.0, float(al.z) + 4.0), true)
		map.rig.distance = 40.0
		map.rig._target_distance = 40.0
		map.chronicle_screen.visible = false
		map.town_menu.visible = false
		for ui in map.get_children():
			if ui is CanvasLayer and ui != map.hud:
				ui.visible = false
		await _shot("dzien_%02d" % target)
		print("dzień %d: zakażone %d, pomiot: %s, nakładka: %d" % [gs.day, gs.infection.size(), load("res://logic/Infection.gd").pomiot_places(gs), map.infection_overlay.instance_count])
	quit(0)
