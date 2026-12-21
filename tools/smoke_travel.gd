extends SceneTree
## Test dymny M1: oddział odwiedza po kolei wszystkie miejsca, wybierając je
## "tapnięciem" w ich pozycję na ekranie. Czas gry przyspieszony.
## godot --headless --path . -s tools/smoke_travel.gd

var map: Node3D
var arrived_at := ""


func _initialize() -> void:
	root.get_node("DataDB").load_all()
	root.get_node("GameState").new_game()
	# ten test sprawdza tylko drogi: bez band i zasadzek
	root.get_node("GameState").parties_seeded = true
	# długa trasa (cała Rzeczpospolita, kilkanaście dni): zapasy i morale nie mogą zatrzymać marszu
	root.get_node("GameState").food = 100000
	root.get_node("GameState").gold = 100000
	root.get_node("GameState").immune_until = 1.0e9
	root.get_node("DataDB").battle.map_parties["spawn_chance"] = 0.0
	map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred()


func _run() -> void:
	root.add_child(load("res://tools/CampaignAutoSkip.gd").new())
	# DataDB może przeładować dane w swoim _ready, więc wyłączamy wydarzenia dopiero tutaj
	root.get_node("DataDB").battle.map_parties["spawn_chance"] = 0.0
	root.get_node("DataDB").map_events.config["chance"] = 0.0
	root.get_node("DataDB").world_events.config["chance"] = 0.0
	root.get_node("GameState").food = 100000
	root.get_node("GameState").gold = 100000
	# czekamy, aż serwer nawigacji zsynchronizuje mapę
	var probe: Vector3 = map.party.position
	for i in 240:
		await physics_frame
		if NavigationServer3D.map_get_path(map.nav_map, probe, probe + Vector3(3, 0, 0), true).size() > 0:
			break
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
		map.rig.look_at_point(loc.position, true)
		await process_frame
		var screen: Vector2 = map.rig.camera.unproject_position(loc.position)
		arrived_at = "<none>"
		map._on_tap(screen)
		var t := 0
		while arrived_at == "<none>" and t < 900000:
			await process_frame
			t += 1
			# okna kroniki (Pomiot, wieści) zatrzymują czas: zamykamy je od razu
			if t % 10 == 0 and paused:
				map.chronicle_screen._show_next()
		var gs = root.get_node("GameState")
		gs.morale = 100
		print("%-13s -> %s  (%s)" % [id, "OK" if arrived_at == id else "BŁĄD: " + arrived_at, MapClock.format(gs.day, gs.hours)])
		var held: bool = gs.location_faction(id) in ["pomiot", "orkowie"] or root.get_node("DataDB").get_location(id).get("type", "") in ["nest", "orc_hold"]
		if arrived_at == id and (gs.current_location == id or held):
			ok += 1
	print("Odwiedzone: %d / %d" % [ok, ids.size()])
	quit(0 if ok == ids.size() else 1)
