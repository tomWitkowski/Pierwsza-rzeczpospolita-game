extends SceneTree
## Test dymny kroniki: okno "Wieści z kraju", dziennik, armia oblegająca miasto (podpis i flaga).
## godot --path . -s tools/smoke_chronicle.gd [-- katalog_na_zrzuty]

var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	var gs = root.get_node("GameState")
	gs.new_game()
	gs.parties_seeded = true
	gs.day = 26
	gs.hours = 23.9
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	_run.call_deferred(map)


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Karty kampanii (logic/Campaign.gd) zatrzymują czas do odpowiedzi: zamykamy je jak gracz.
func _drain_campaign_cards(map) -> void:
	var gs = root.get_node("GameState")
	for g in 20:
		for i in 25:
			await process_frame
		if map.chronicle_screen.visible:
			map.chronicle_screen._show_next()
		elif map.chapter_card.visible:
			map.chapter_card._choose("")
		elif not gs.campaign.pending.is_empty():
			map.chapter_card._pump()
		else:
			return


func _fail(msg: String) -> void:
	printerr("BŁĄD: " + msg)
	quit(1)


func _run(map) -> void:
	var gs = root.get_node("GameState")
	for i in 30:
		await process_frame
	map.town_menu.close()
	gs.advance_time(0.5)   # przejście w dzień 27: Kozacy ruszają z Siczy
	for i in 10:
		await process_frame
	if gs.chronicle_fired.size() < 1 or not map.chronicle_screen.visible:
		return _fail("wydarzenie nie otworzyło okna")
	await _shot("chronicle_event")
	while map.chronicle_screen.visible and not map.chronicle_screen._queue.is_empty():
		map.chronicle_screen._show_next()
	map.chronicle_screen._show_next()
	for i in 20:
		await process_frame
	await _drain_campaign_cards(map)
	if get_root().get_tree().paused:
		return _fail("czas nadal zatrzymany po zamknięciu okna")
	# armia pod Zbarażem
	var loc: Dictionary = root.get_node("DataDB").get_location("zbaraz")
	var war = load("res://logic/WarSim.gd")
	var a: Dictionary = war.make_army("kozacy_wojsko", gs.next_party_id, loc, "zbaraz", gs.rng)
	gs.next_party_id += 1
	a.x = float(loc.x) + 1.5
	gs.map_parties.append(a)
	gs.parties_dirty = true
	gs.advance_time(0.5)
	for i in 6:
		await process_frame
	if not gs.sieges.has("zbaraz"):
		return _fail("brak oblężenia")
	map.chronicle_screen.close()
	var node: Node3D = map.locations.filter(func(l): return l.location_id == "zbaraz")[0]
	map.rig.look_at_point(node.position, true)
	map.rig.distance = 18.0
	await create_timer(3.2).timeout
	await _shot("siege")
	gs.advance_time(24.0 * 14.0)
	for i in 10:
		await process_frame
	if gs.location_faction("zbaraz") != "kozacy":
		return _fail("miasto nie padło")
	map.chronicle_screen.close()
	map.chronicle_screen._unpause()
	await create_timer(3.2).timeout
	await _shot("captured")
	map.chronicle_screen.open_log()
	await create_timer(3.2).timeout
	await _shot("chronicle_log")
	print("OK: kronika, oblężenie, zdobycie")
	quit(0)
