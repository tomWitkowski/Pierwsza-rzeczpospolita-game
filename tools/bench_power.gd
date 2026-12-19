extends SceneTree
## Pomiar liczby wyrenderowanych klatek w 10 s: mapa bezczynna / w ruchu / bitwa.
## xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/bench_power.gd -- [off|on]
## "off" wyłącza Power (stan sprzed optymalizacji, vsync/limit bez ograniczeń).

var map: Node3D


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	root.get_node("GameState").parties_seeded = true
	root.get_node("DataDB").battle.map_parties["spawn_chance"] = 0.0
	var args := OS.get_cmdline_user_args()
	var off := args.size() > 0 and args[0] == "off"
	var pw: Node = root.get_node("Power")
	pw.disabled = off
	if off:
		Engine.max_fps = 0
	else:
		pw.disabled = false
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	current_scene = map
	_run.call_deferred(off)


func _frames(seconds: float) -> int:
	var f0 := Engine.get_process_frames()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await process_frame
	return Engine.get_process_frames() - f0


func _run(off: bool) -> void:
	for i in 60:
		await physics_frame
	map.town_menu.hide()
	var probe: Vector3 = map.party.position
	for i in 240:
		await physics_frame
		if NavigationServer3D.map_get_path(map.nav_map, probe, probe + Vector3(3, 0, 0), true).size() > 0:
			break
	await _frames(1.5)
	var idle := await _frames(10.0)
	print("BENCH mapa bezczynna: %d klatek / 10 s (%s)" % [idle, "Power wyłączony" if off else "Power włączony"])
	# ruch: marsz do najbliższej lokacji
	var gs = root.get_node("GameState")
	gs.food = 100000
	var target: Node3D = null
	var best := 1.0e9
	for l in map.locations:
		var d: float = l.position.distance_to(map.party.position)
		if d > 8.0 and d < best:
			best = d
			target = l
	map.rig.look_at_point(target.position, true)
	await process_frame
	map._on_tap(map.rig.camera.unproject_position(target.position))
	await _frames(0.5)
	var moving := await _frames(10.0)
	print("BENCH mapa w ruchu (marsz=%s): %d klatek / 10 s" % [str(map.party.is_moving()), moving])
	map.queue_free()
	await process_frame
	# bitwa
	var b = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(b)
	current_scene = b
	await _frames(2.0)
	var bf := await _frames(10.0)
	print("BENCH bitwa: %d klatek / 10 s" % bf)
	quit()
