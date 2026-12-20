extends SceneTree
## Test dymny pętli mapa -> bitwa -> mapa (M4). Kilka razy z rzędu: stawia bandę
## obok drogi, oddział rusza w jej stronę, na spotkaniu wybiera raz szybkie
## rozstrzygnięcie, a raz bitwę 3D (bohater prowadzony skryptem), potem wraca
## na mapę i sprawdza stan gry.
## godot --path . -s tools/smoke_loop.gd [-- katalog_na_zrzuty]

const ROUNDS := 3
var gs: Node
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	gs = root.get_node("GameState")
	gs.new_game()
	gs.party = { "pancerny": 4, "piechota_lanowa": 6, "czeladz": 4 }
	gs.gold = 500
	change_scene_to_file("res://scenes/world_map/WorldMap.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	if shots != "":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _fail(msg: String) -> void:
	printerr("BŁĄD: ", msg)
	quit(1)


func _wait_nav(map) -> void:
	var probe: Vector3 = map.party.position
	for i in 300:
		await physics_frame
		if NavigationServer3D.map_get_path(map.nav_map, probe, probe + Vector3(3, 0, 0), true).size() > 0:
			return


func _find_button(node: Node, text: String) -> BaseButton:
	for c in node.get_children():
		if c is EpicButton and c.text.begins_with(text):
			return c
		var r := _find_button(c, text)
		if r:
			return r
	return null


func _wait_scene(name: String) -> bool:
	for i in 600:
		await process_frame
		if current_scene and current_scene.name == name:
			await _frames(10)
			return true
	return false


func _run() -> void:
	root.add_child(load("res://tools/CampaignAutoSkip.gd").new())
	# test pętli walki: bez obcych oddziałów, które mogłyby przechwycić podstawioną bandę
	root.get_node("DataDB").battle.map_parties["spawn_chance"] = 0.0
	gs.parties_seeded = true
	gs.map_parties = []
	await _frames(20)
	for round in ROUNDS:
		var map = current_scene
		await _wait_nav(map)
		map.town_menu.hide()
		# banda kilka jednostek od gracza, na lądzie
		var pp := Vector2(gs.party_position.x, gs.party_position.z)
		var spot := Vector2.INF
		for a in 24:
			var cand := pp + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * 7.0
			if map.geo.is_land(cand.x, cand.y) and map.field.is_dry(cand.x, cand.y) \
					and not MapAI.is_safe_spot(cand, root.get_node("DataDB").locations.values(), root.get_node("DataDB").battle.map_parties):
				spot = cand
				break
		if spot == Vector2.INF:
			return _fail("brak miejsca na bandę")
		var bands: Array = root.get_node("DataDB").battle.map_parties.templates.filter(func(t): return String(t.get("spawn_faction", "")) == "" and int(t.get("min_day", 0)) <= 1)
		var tpl: Dictionary = bands[round % bands.size()]
		var d := MapAI.make_party(tpl, gs.next_party_id, spot, gs.rng)
		gs.next_party_id += 1
		gs.map_parties.append(d)
		var node = map._add_bandit_node(d)
		gs.immune_until = 0.0
		map.rig.look_at_point(node.position, true)
		await process_frame
		map._on_tap(map.rig.camera.unproject_position(node.position))
		var met := false
		for i in 900:
			await process_frame
			if map.encounter.visible:
				met = true
				break
		if not met:
			return _fail("runda %d: nie doszło do spotkania" % round)
		await _frames(20)
		await _shot("loop%d_encounter" % round)
		var before_bandits: int = gs.map_parties.size()
		if round == 1:
			_find_button(map.encounter.body, "Rozstrzygnij").pressed.emit()
			await _frames(40)
			if not map.battle_summary.visible:
				return _fail("brak podsumowania po szybkim rozstrzygnięciu")
			await _shot("loop%d_auto" % round)
			_find_button(map.battle_summary.body, "Dalej").pressed.emit()
			await _frames(20)
		else:
			_find_button(map.encounter.body, "Do boju").pressed.emit()
			if not await _wait_scene("Battle"):
				return _fail("nie otworzyła się bitwa")
			var battle = current_scene
			var sim = battle.sim
			battle.begin()
			sim.set_order("all", "charge")
			var f := 0
			while sim.result == "" and f < 60 * 120:
				var e = sim._nearest_enemy(sim.hero, 999.0)
				if e:
					var to: Vector2 = e.pos - sim.hero.pos
					battle.hud.joystick = to.normalized() if to.length() > 1.8 else Vector2.ZERO
				sim.hero_attack_held = true
				await process_frame
				f += 1
			if f == 40:
				await _shot("loop%d_battle" % round)
			for i in 150:
				await process_frame
			if not battle.summary.visible:
				return _fail("brak podsumowania bitwy")
			await _shot("loop%d_summary" % round)
			print("runda %d: bitwa %s (%.0f s)" % [round, sim.result, sim.time])
			_find_button(battle.summary.body, "Wróć").pressed.emit()
			if not await _wait_scene("WorldMap"):
				return _fail("nie wróciliśmy na mapę")
		print("runda %d: ludzie %d (+%d rannych), złoto %d, sława %d, band na mapie %d -> %d" % [
			round, gs.party_size(), gs.wounded_count(), gs.gold, gs.fame, before_bandits, gs.map_parties.size()])
	await _shot("loop_end_map")
	print("SMOKE PĘTLA OK")
	quit(0)
