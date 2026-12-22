extends SceneTree
## Test dymny widoku zza ramienia: potyczka próbna, przełączenie na "third",
## gałka (palec 0) i rozglądanie (palec 1) naraz przez prawdziwe zdarzenia dotyku,
## celowanie i strzał przyciskiem STRZAŁ, jazda na wroga, zrzuty ekranu.
## godot --path . -s tools/smoke_third.gd [-- katalog_na_zrzuty]

var battle: Node3D
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shots = args[0]
	root.theme = UiTheme.shared()
	root.get_node("DataDB").load_all()
	root.get_node("GameState").pending_battle = {}
	battle = load("res://scenes/battle/Battle.tscn").instantiate()
	root.add_child(battle)
	_run.call_deferred()


func _shot(name: String) -> void:
	if shots != "":
		await process_frame
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _touch(i: int, p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = on
	Input.parse_input_event(e)


func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	Input.parse_input_event(e)


## Najbliższy wróg, który nie ucieka.
func _target(sim):
	var best = null
	var bd := 1e9
	for u in sim.units:
		if u.side == 1 and u.alive() and u.state != "flee":
			var d: float = u.pos.distance_to(sim.hero.pos)
			if d < bd:
				bd = d
				best = u
	return best


func _fail(msg: String) -> void:
	printerr("BŁĄD: " + msg)
	quit(1)


func _run() -> void:
	for i in 20:
		await process_frame
	var sim = battle.sim
	var vs: Vector2 = root.get_visible_rect().size
	battle.begin()
	battle._set_cam_mode("third")
	if battle.cam_mode != "third" or not battle.aim_hud.visible:
		_fail("nie włączył się widok zza ramienia")
		return
	for i in 40:
		await process_frame
	await _shot("t_start")
	var yaw0: float = battle.hero_cam.yaw
	# palec 0: gałka w lewej części, palec 1: rozglądanie po prawej – naraz
	var joy := Vector2(160, vs.y - 170)
	var look := Vector2(vs.x * 0.62, vs.y * 0.45)
	_touch(0, joy, true)
	_touch(1, look, true)
	await process_frame
	for i in 40:
		_drag(0, joy + Vector2(0, -95), Vector2(0, -3))
		_drag(1, look + Vector2(i * 6, 0), Vector2(6, 0))
		await process_frame
	var p_before: Vector2 = sim.hero.pos
	for i in 40:
		await process_frame
	await _shot("t_turn_ride")
	var yaw1: float = battle.hero_cam.yaw
	print("yaw %.2f -> %.2f, joystick %s, ruch %.1f m" % [yaw0, yaw1, battle.hud.joystick, sim.hero.pos.distance_to(p_before)])
	if absf(angle_difference(yaw0, yaw1)) < 0.3:
		_fail("przeciąganie nie obróciło kamery")
		return
	if battle.hud.joystick.length() < 0.5:
		_fail("gałka nie działa razem z rozglądaniem")
		return
	_touch(1, look + Vector2(240, 0), false)
	_touch(0, joy + Vector2(0, -95), false)
	# zwrot kamery na najbliższego wroga i jazda na niego
	var frames := 0
	var aimed := false
	var shot_done := false
	var fight_shot := false
	var threat_shot := false
	var parry_shot := false
	var fury_shot := false
	while sim.result == "" and frames < 900:
		sim.hero.hp = sim.hero.max_hp     # test sterowania, nie przeżywalności
		var e = _target(sim)
		if e == null:
			break
		var to: Vector2 = e.pos - sim.hero.pos
		if frames % 100 == 0:
			print("klatka %d: do wroga %.1f m (%s), yaw %.2f, wejście %s, prędkość %s, faza %s, wynik '%s'" % [frames, to.length(), to.normalized(), battle.hero_cam.yaw, sim.hero_input, sim.hero.vel, sim.phase, sim.result])
		var want := atan2(to.x, to.y)
		battle.hero_cam.yaw = rotate_toward(battle.hero_cam.yaw, want, 0.08)
		battle.hero_cam.pitch = 0.02
		battle.hud.joystick = Vector2(0, -1) if to.length() > 2.5 else Vector2.ZERO
		if not aimed and to.length() < 24.0:
			aimed = true
			# STRZAŁ: trzymaj (celowanie), potem puść
			var sb: Control = battle.aim_hud._shoot
			var c: Vector2 = sb.global_position + sb.size * 0.5
			battle.hud.joystick = Vector2.ZERO
			_touch(2, c, true)
			for i in 25:
				await process_frame
			await _shot("t_aim")
			_touch(2, c, false)
			for i in 3:
				await process_frame
			shot_done = true
			await _shot("t_fired")
		if frames % 40 == 0 and to.length() < 4.0:
			battle._hero_swing("auto")
		if frames == 200:
			sim.hero_charge()
		if frames == 215:
			await _shot("t_gallop")
		# zasłona w ostatniej chwili (HeroDuelist), potem kontra
		var du = sim.duelist
		if not du.incoming.is_empty() and float(du.incoming[0].t) < 0.3 and frames % 3 != 0:
			if not threat_shot:
				threat_shot = true
				await _shot("t_threat")
			du.set_block(true)
		elif du.blocking and du.incoming.is_empty():
			du.set_block(false)
			battle._hero_swing("auto")
		if du.parries > 0 and not parry_shot:
			parry_shot = true
			await _shot("t_parry")
		if du.fury_t > 0.0 and not fury_shot:
			fury_shot = true
			await _shot("t_fury")
		if not fight_shot and to.length() < 3.0 and frames > 100:
			fight_shot = true
			await _shot("t_melee")
		await process_frame
		frames += 1
		if frames == 500:
			sim.set_order("all", "charge")
	print("parowania %d, kontry %d, seria %d, szały %d" % [sim.duelist.parries, sim.duelist.ripostes, sim.duelist.best_streak, sim.duelist.furies])
	print("strzał: %s, zabici przez bohatera: %d, wynik: %s, %.1f FPS" % [shot_done, sim.hero.kills, sim.result, battle.average_fps()])
	if battle.cam_mode != "overview":
		battle._toggle_view()
	for i in 30:
		await process_frame
	await _shot("t_overview")
	if battle.cam_mode != "overview" or battle.aim_hud.visible:
		_fail("przełączenie na widok dowódcy nie zadziałało")
		return
	battle._toggle_view()
	print("SMOKE THIRD OK")
	quit(0)
