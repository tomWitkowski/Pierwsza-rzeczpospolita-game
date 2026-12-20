extends SceneTree
## Test dymny oblężenia: potyczka próbna pod murami. Gracz szturmuje (attack) albo broni
## miasta (defend); typ miejsca town/fort/city. Piechota idzie pod bramę i na drabiny,
## bohater prowadzi, po wyważeniu bramy wszyscy na plac. Sprawdza, że bitwa się kończy.
## Tryb map: obóz pod wrogim miasteczkiem na mapie (Oblegaj, czekanie, zdobycie, łaska).
## godot --path . -s tools/smoke_siege.gd -- katalog_na_zrzuty [attack|defend|map] [town|fort|city]

var battle: Node3D
var shots := ""
var mode := "attack"
var loc_type := "city"
var loc_id := "proba"      # 4. argument: id miejsca z data/locations.json (np. bielsko): jego twierdza i typ


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	if args.size() > 1:
		mode = args[1]
	if args.size() > 2:
		loc_type = args[2]
	if args.size() > 3:
		loc_id = args[3]
	root.theme = UiTheme.shared()
	var db = root.get_node("DataDB")
	db.load_all()
	if mode == "map":
		_map_flow.call_deferred()
		return
	if loc_id != "proba":
		loc_type = String(db.get_location(loc_id).get("type", loc_type))
	var walls := String(db.sieges.garrison[loc_type].walls)
	root.get_node("GameState").pending_battle = { "source": "test", "enemy_name": "Załoga: Próbne", "enemy_faction": "kozacy",
		"enemy_units": { "czern": 24, "samopalnik": 18, "molojec": 18, "jezdziec_kozacki": 10 } if mode == "attack" else
			{ "czern": 40, "molojec": 30, "samopalnik": 20, "jezdziec_kozacki": 16 },
		"terrain": "siege",
		"siege": { "loc_id": loc_id, "attacker": "player" if mode == "attack" else "enemy", "walls": walls, "garrison": 70,
			"type": loc_type, "food": 0.0 } }
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var db = root.get_node("DataDB")
	db.battle.test_battle.player = { "piechota_lanowa": 24, "czeladz": 16, "muszkieter": 14, "pancerny": 10, "husarz": 6 }
	battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	_run()


func _shot(name: String) -> void:
	if shots != "":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join("%s_%s_%s.png" % [mode, loc_type, name]))


func _run() -> void:
	for i in 20:
		await process_frame
	var sim = battle.sim
	var rules = battle.siege_rules
	if rules == null:
		printerr("BŁĄD: brak reguł oblężenia")
		quit(1)
		return
	var lay: Dictionary = battle.siege_layout
	print("mury: %d odcinków, drabiny: %d, teren w sim: %s, gracz %d, wróg %d" % [lay.walls.size(), lay.ladders.size(), str(sim.has_method("set_walls")), sim.counts(0).x, sim.counts(1).x])
	battle.overview_dist = 120.0
	await _wait(10)
	await _shot("1_deploy")
	battle.begin()
	battle.cam_mode = "overview"
	await _wait(10)
	await _shot("2_start")
	var frames := 0
	var shot_n := 3
	var gate_seen := false
	Engine.time_scale = 2.0
	var next_shot := 20.0
	var next_log := 10.0
	while sim.result == "" and sim.time < 420.0:
		if mode == "attack":
			_command_attack(sim, rules, lay, frames)
		else:
			_command_defend(sim, lay)
		await process_frame
		frames += 1
		if sim.time >= next_shot and shot_n < 9:
			next_shot += 40.0
			battle.cam_mode = "hero" if shot_n % 2 == 0 else "overview"
			await _shot("%d_t%d" % [shot_n, int(sim.time)])
			shot_n += 1
		if rules.gate_broken and not gate_seen:
			gate_seen = true
			print("brama wyważona po %.1f s" % sim.time)
			battle.cam_mode = "hero"
			await _wait(4)
			await _shot("gate")
		if sim.time >= next_log:
			next_log += 20.0
			print("t=%.0f  %s  gracz %d  wróg %d" % [sim.time, rules.status_text(), sim.counts(0).x, sim.counts(1).x])
	Engine.time_scale = 1.0
	battle.cam_mode = "overview"
	await _wait(10)
	await _shot("9_end")
	print("wynik: %s (%s) po %.1f s, FPS %.1f" % [sim.result, rules.reason, sim.time, battle.average_fps()])
	if sim.result == "":
		printerr("BŁĄD: oblężenie się nie rozstrzygnęło")
		quit(1)
		return
	quit(0)


func _wait(n: int) -> void:
	for i in n:
		await process_frame


## Gracz szturmuje: piechota pod bramę i na drabiny, strzelcy ostrzeliwują mury, jazda czeka
## na bramę; bohater idzie z piechotą pod bramę. Po wyważeniu wszyscy na plac.
func _command_attack(sim, rules, lay: Dictionary, frames: int) -> void:
	var gp: Vector2 = lay.gate_pos
	var go: Vector2 = lay.gate_out
	var flag: Vector2 = lay.flag
	if frames % 10 == 0:
		var k := 0
		for sq in sim.player_squads():
			if sq.kind == "hero" or not sq.is_active():
				continue
			var tgt: Vector2
			match sq.kind:
				"ranged":
					tgt = gp + go * 16.0 + Vector2(-14.0 + k * 9.0, 0)
				"cav":
					tgt = flag if rules.gate_broken else gp + go * 14.0 + Vector2(12, 0)
				_:
					if rules.gate_broken:
						tgt = flag
					elif k % 2 == 0 or lay.ladders.is_empty():
						tgt = gp - go * 3.0
					else:
						var li: int = (k / 2) % lay.ladders.size()
						tgt = lay.ladders[li] - lay.ladder_out[li] * 5.0
			sim.order_move(sq, tgt)
			k += 1
	var aim: Vector2 = gp + go * 12.0     # bohater dowodzi zza pleców piechoty
	var to: Vector2 = aim - sim.hero.pos
	battle.hud.joystick = to.normalized() if to.length() > 2.0 else Vector2.ZERO
	sim.hero_attack_held = true


## Gracz broni: strzelcy za murem przy bramie, piechota za bramą, jazda na placu; bohater przy bramie.
func _command_defend(sim, lay: Dictionary) -> void:
	var gp: Vector2 = lay.gate_pos
	var go: Vector2 = lay.gate_out
	var to: Vector2 = (gp - go * 4.0) - sim.hero.pos
	battle.hud.joystick = to.normalized() if to.length() > 2.0 else Vector2.ZERO
	sim.hero_attack_held = true


## Mapa: wrogie miasteczko -> menu z "Oblegaj" -> obóz -> dni czekania -> zdobycie -> łaska.
func _map_flow() -> void:
	await process_frame
	var gs = root.get_node("GameState")
	var db = root.get_node("DataDB")
	gs.new_game()
	var target := ""
	for id in db.locations:
		if db.locations[id].type == "town" and db.locations[id].faction == "kozacy":
			target = id
			break
	gs.faction_relations["kozacy"] = -80
	gs.current_location = target
	var l: Dictionary = db.locations[target]
	gs.party_position = Vector3(float(l.x), 0, float(l.z))
	gs.food = 200
	var map = load("res://scenes/world_map/WorldMap.tscn").instantiate()
	root.add_child(map)
	await _wait(30)
	map.town_menu.open(target)
	await _wait(20)
	await _shot("1_town")
	map._open_siege(target)
	await _wait(20)
	await _shot("2_camp")
	if gs.player_siege.is_empty():
		printerr("BŁĄD: obóz nie powstał")
		quit(1)
		return
	for i in 6:
		map.siege_dialog._on_wait()
		await _wait(5)
		if gs.player_siege.is_empty() or bool(gs.player_siege.get("await_choice", false)) or not map.siege_dialog.visible:
			break
	await _wait(20)
	await _shot("3_days")
	print("po %d dniach: załoga %d, zapasy %.0f, odsiecz za %d" % [int(gs.player_siege.get("days", 0)), int(gs.player_siege.get("garrison", 0)),
		float(gs.player_siege.get("food", 0)), int(gs.player_siege.get("relief_eta", -1))])
	if not gs.player_siege.is_empty() and not bool(gs.player_siege.get("await_choice", false)):
		load("res://logic/SiegeRules.gd").capture(gs, target, true)
	if not map.siege_dialog.visible:
		map.siege_dialog.open_for(target)
	else:
		map.siege_dialog._show()
	await _wait(20)
	await _shot("4_choice")
	map.siege_dialog._choose("spare")
	await _wait(20)
	await _shot("5_after")
	print("właściciel: %s (gracz: %s)" % [gs.location_faction(target), gs.player_faction])
	quit(0 if gs.location_faction(target) == gs.player_faction else 1)
