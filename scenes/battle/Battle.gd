extends Node3D
## Scena bitwy: pole, symulacja (BattleSim), widok (BattleView), kamera
## podążająca za bohaterem, sterowanie (BattleHUD) i podsumowanie.
## Kontekst bierze z GameState.pending_battle: "map" (starcie z bandą)
## albo "test" (potyczka próbna z menu głównego, bez wpływu na grę).

const PITCH := deg_to_rad(57.0)
const MIN_DIST := 13.0
const MAX_DIST := 36.0

var sim: BattleSim
var view: BattleView
var field: BattleField
var hud: BattleHUD
var camera: Camera3D
var summary: BattleSummary
var pause_menu: ModalLayer
var ctx: Dictionary
var rng := RandomNumberGenerator.new()
var title := ""
var cam_dist := 24.0
var _cam_target := Vector3.ZERO
var _end_t := -1.0
var _done := false
var _keys_attack := false
var fps_samples: Array = []


func _ready() -> void:
	ctx = GameState.pending_battle
	if ctx.is_empty():
		ctx = test_context()
	rng.randomize()
	var b := DataDB.battle
	var player_units: Dictionary
	var enemy_units: Dictionary = ctx.get("enemy_units", {})
	if ctx.source == "test":
		player_units = b.test_battle.player
	else:
		player_units = GameState.party
	title = "%s · %d na %d" % [ctx.get("enemy_name", "Bitwa"), mini(_n(player_units), int(b.max_per_side)) + 1, mini(_n(enemy_units), int(b.max_per_side))]

	_environment()
	field = BattleField.new()
	add_child(field)
	field.build(b, ctx.get("terrain", "steppe"), rng)

	sim = BattleSim.new()
	sim.setup(player_units, enemy_units, DataDB.units, b, rng, GameState.morale if ctx.source == "map" else 70, true, field.obstacles)

	var pf := DataDB.get_faction(GameState.player_faction if ctx.source == "map" else "rp")
	var ef := DataDB.get_faction(ctx.get("enemy_faction", "bandy"))
	var colors := [
		[Color(pf.get("color", "#b8202e")), Color(pf.get("secondary_color", "#f2ece0"))],
		[Color(ef.get("color", "#4a4a4a")), Color(ef.get("secondary_color", "#8c6a3f"))],
	]
	view = BattleView.new()
	add_child(view)
	view.build(sim, colors)
	view.show_hp_bars = Settings.get_value("hp_bars", true)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.far = 400.0
	add_child(camera)
	view.camera = camera
	_cam_target = Vector3(sim.hero.pos.x, 0, sim.hero.pos.y - 14.0)
	_apply_camera(1.0)

	hud = BattleHUD.new()
	add_child(hud)
	hud.attack_changed.connect(func(h): sim.hero_attack_held = h)
	hud.shoot_pressed.connect(sim.hero_shoot)
	hud.charge_pressed.connect(sim.hero_charge)
	hud.order_given.connect(_on_order)
	hud.fire_toggled.connect(func(on):
		sim.fire_at_will = on
		EventBus.notify.emit("Strzelcy: " + ("ognia według uznania!" if on else "wstrzymać ogień!"), "info"))
	hud.menu_pressed.connect(_open_pause)
	hud.zoom_by.connect(func(f): cam_dist = clampf(cam_dist / f, MIN_DIST, MAX_DIST))
	var toasts := Toasts.new()
	toasts.top_margin = 96.0
	add_child(toasts)

	summary = BattleSummary.new()
	add_child(summary)
	summary.done.connect(_leave)
	_build_pause()
	EventBus.notify.emit("Trzymać szyk! Rozkazy wydajesz na dole ekranu.", "info")


static func test_context() -> Dictionary:
	var tb: Dictionary = DataDB.battle.test_battle
	return { "source": "test", "enemy_name": tb.get("enemy_name", "Potyczka"), "enemy_faction": tb.get("enemy_faction", "kozacy"),
		"enemy_units": tb.enemy, "terrain": "steppe" }


static func _n(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("b9c3c8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9cfd6")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color("b9c3c8")
	env.fog_density = 0.0022
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(35), 0)
	sun.light_color = Color("fff1d8")
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)


func _process(delta: float) -> void:
	fps_samples.append(delta)
	if fps_samples.size() > 240:
		fps_samples.pop_front()
	if not pause_menu.visible:
		var input := hud.joystick
		var k := Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
		if k.length() > 0.0:
			input = k.normalized()
		# ekran: w górę = -z świata (kamera patrzy na północ)
		sim.hero_input = input
		var space := Input.is_key_pressed(KEY_SPACE)
		if space != _keys_attack:
			_keys_attack = space
			sim.hero_attack_held = space
		var dt := minf(delta, 0.1)
		var steps := 2 if dt > 1.0 / 40.0 else 1
		for i in steps:
			sim.step(dt / steps)
	view.update(delta)
	_follow_camera(delta)
	hud.refresh(sim, title)
	if sim.result != "" and not _done:
		if _end_t < 0.0:
			_end_t = 0.0
			EventBus.notify.emit("Wróg rozbity!" if sim.result == "win" else "Padłeś! Bitwa przegrana.", "good" if sim.result == "win" else "bad")
		_end_t += delta
		if _end_t > 1.8:
			_finish()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F: sim.hero_shoot()
			KEY_SHIFT, KEY_C: sim.hero_charge()
			KEY_ESCAPE: _open_pause()


func _follow_camera(delta: float) -> void:
	if sim.hero:
		var h := Vector3(sim.hero.pos.x, 0, sim.hero.pos.y)
		# patrzymy trochę przed bohatera, w stronę wroga
		var ahead := h + Vector3(0, 0, -5.0)
		_cam_target = _cam_target.lerp(ahead, clampf(delta * 3.0, 0.0, 1.0))
	_apply_camera(clampf(delta * 6.0, 0.0, 1.0))


func _apply_camera(_t: float) -> void:
	var off := Vector3(0, sin(PITCH), cos(PITCH)) * cam_dist
	camera.position = _cam_target + off
	camera.look_at(_cam_target, Vector3.UP)


func _on_order(group: String, order: String) -> void:
	sim.set_order(group, order)
	var who: String = BattleHUD.GROUP_NAMES[group]
	var what: String = { "follow": "za mną!", "hold": "trzymać pozycję!", "charge": "szarża!" }[order]
	EventBus.notify.emit("%s: %s" % [who, what], "info")


func _build_pause() -> void:
	pause_menu = ModalLayer.new()
	pause_menu.layer = 8
	add_child(pause_menu)


func _open_pause() -> void:
	if _done or pause_menu.visible:
		return
	hud.blocked = true
	pause_menu.clear_body()
	pause_menu.header("Pauza", "Narada", 48)
	var resume := UiTheme.make_button("Wznów bitwę", 0, true)
	resume.pressed.connect(func():
		pause_menu.close()
		hud.blocked = false)
	var bars := UiTheme.make_button("Paski zdrowia: " + ("wł." if view.show_hp_bars else "wył."))
	bars.pressed.connect(func():
		view.show_hp_bars = not view.show_hp_bars
		Settings.set_value("hp_bars", view.show_hp_bars)
		bars.text = "Paski zdrowia: " + ("wł." if view.show_hp_bars else "wył."))
	pause_menu.button_row([resume, bars])
	var retreat := UiTheme.make_button("Odwrót (przegrana)")
	retreat.pressed.connect(func():
		pause_menu.close()
		sim.result = "loss"
		_end_t = 1.8)
	pause_menu.button_row([retreat])
	pause_menu.open_anim()


func _finish() -> void:
	_done = true
	hud.blocked = true
	var s := sim.summary()
	var report: Dictionary
	if ctx.source == "map":
		report = GameState.finish_battle(s, sim.participants[BattleSim.PLAYER])
		report["button"] = "Wróć na mapę"
		SaveSystem.autosave()
	else:
		report = s.duplicate()
		report["enemy_name"] = ctx.get("enemy_name", "")
		report["dead"] = s.player_fallen
		report["button"] = "Wróć do menu"
		GameState.pending_battle = {}
	summary.show_report(report)


func _leave() -> void:
	if ctx.source == "map":
		Router.go(Router.WORLD_MAP)
	else:
		Router.go(Router.MAIN_MENU)


func average_fps() -> float:
	if fps_samples.is_empty():
		return 0.0
	var s := 0.0
	for d in fps_samples:
		s += d
	return fps_samples.size() / maxf(s, 0.0001)
