extends SceneTree
## Test dymny M1: oddział odwiedza po kolei wszystkie miejsca, wybierając je
## "tapnięciem" w ich pozycję na ekranie. Czas gry przyspieszony.
## godot --headless --path . -s tools/smoke_travel.gd

var map: Node3D
var arrived_at := ""


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _run() -> void:
	for i in 10:
		await physics_frame
	map.party.arrived.connect(func(id): arrived_at = id)
	Engine.time_scale = 20.0
	var ok := 0
	var ids: Array = root.get_node("DataDB").locations.keys()
	for id in ids:
		if id == root.get_node("GameState").current_location:
			ok += 1
			continue
		map.town_menu.hide()
		var loc: Node3D = map.locations.filter(func(l): return l.location_id == id)[0]
		map.rig.look_at_point(loc.position)
		await process_frame
		var screen: Vector2 = map.rig.camera.unproject_position(loc.position)
		arrived_at = "<none>"
		map._on_tap(screen)
		var t := 0
		while arrived_at == "<none>" and t < 20000:
			await process_frame
			t += 1
		var gs = root.get_node("GameState")
		print("%-13s -> %s  (%s)" % [id, "OK" if arrived_at == id else "BŁĄD: " + arrived_at, MapClock.format(gs.day, gs.hours)])
		if arrived_at == id and gs.current_location == id:
			ok += 1
	print("Odwiedzone: %d / %d" % [ok, ids.size()])
	quit(0 if ok == ids.size() else 1)
