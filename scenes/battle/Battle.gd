extends Node3D
## Scena bitwy: pole, symulacja (BattleSim), widok (BattleView), kamera, dźwięk,
## sterowanie (BattleHUD) i podsumowanie. Najpierw rozstawienie (czas stoi,
## widok z góry na własną strefę), potem bitwa: kamera za bohaterem albo widok
## dowódcy (przycisk z chorągiewką). Zaznaczenie oddziału zwalnia czas.
## Kontekst z GameState.pending_battle: "map" (starcie z bandą) albo "test".

const PITCH := deg_to_rad(38.0)      # niżej = bardziej trójwymiarowy widok zza pleców
const MIN_DIST := 10.0
const MAX_DIST := 150.0

var sim: BattleSim
var view: BattleView
var field: BattleField
var hud: BattleHUD
var audio: BattleAudio
var camera: Camera3D
var summary: BattleSummary
var pause_menu: ModalLayer
var ctx: Dictionary
var rng := RandomNumberGenerator.new()
var title := ""
var cam_mode := "hero"            # hero / overview
var cam_dist := 17.0
var overview_dist := 70.0
var _cam_target := Vector3.ZERO
var _shake := 0.0
var _end_t := -1.0
var _done := false
var fps_samples: Array = []
var weather := {}                 # { kind, time } z BattleWeather
var _env: Environment
var _sun: DirectionalLight3D
var weather_fx: WeatherFX
var _slow_enabled := true         # ustawienie: spowolnienie przy rozkazach
var _slow_left := 0.0             # pozostałe rzeczywiste sekundy spowolnienia
var _bt := 0.0                    # czas rzeczywisty trwania bitwy (do pomiaru FPS)
var _fps_checked := false


func _ready() -> void:
	ctx = GameState.pending_battle
	if ctx.is_empty():
		ctx = test_context()
	rng.randomize()
	var b: Dictionary = DataDB.battle
	_slow_enabled = bool(Settings.get_value("slowmo", true))
	_apply_quality(b)
	# pogoda: z godziny gry (mapa) albo losowa (potyczka próbna); ctx.weather wymusza
	if ctx.has("weather"):
		weather = ctx.weather
	elif ctx.source == "map":
		weather = BattleWeather.pick(GameState.hours, GameState.day, ctx.get("terrain", "steppe"), rng, b)
	else:
		weather = BattleWeather.pick(-1.0, 1, ctx.get("terrain", "steppe"), rng, b)
	b = BattleWeather.apply(b, weather)
	var player_units: Dictionary
	var enemy_units: Dictionary = ctx.get("enemy_units", {})
	var hero_stats := {}
	var companions := []
	if ctx.source == "test":
		player_units = b.test_battle.player
		# w potyczce próbnej dwóch towarzyszy, żeby sprawdzić dowodzenie
		for cid in ["ostroga", "wilczur"]:
			if DataDB.companions.has(cid):
				companions.append(DataDB.companions[cid])
	else:
		player_units = GameState.party
		hero_stats = GameState.hero_battle_stats()
		companions = GameState.battle_companions()
	title = ctx.get("enemy_name", "Bitwa")

	_environment()
	_apply_weather_look()
	field = BattleField.new()
	add_child(field)
	field.build(b, ctx.get("terrain", "steppe"), rng)

	sim = BattleSim.new()
	var enemy_form := "loose" if ctx.get("enemy_faction", "") == "bandy" else "line"
	sim.setup(player_units, enemy_units, DataDB.units, b, rng, (GameState.morale + int(Hero.battle_morale_bonus(GameState.hero, DataDB.hero))) if ctx.source == "map" else 70, true,
		field.obstacles, hero_stats, companions, enemy_form)
	Perks.apply_battle(sim, hero_stats)
	sim.phase = "deploy"
	sim.apply_faction(ctx.get("enemy_faction", ""))

	var pf := DataDB.get_faction(GameState.player_faction if ctx.source == "map" else "rp")
	var ef := DataDB.get_faction(ctx.get("enemy_faction", "bandy"))
	var colors := [
		[Color(pf.get("color", "#b8202e")), Color(pf.get("secondary_color", "#f2ece0"))],
		[Color(ef.get("color", "#4a4a4a")), Color(ef.get("secondary_color", "#8c6a3f"))],
	]
	view = BattleView.new()
	view.field = field
	add_child(view)
	view.build(sim, colors)
	view.show_hp_bars = Settings.get_value("hp_bars", true)

	camera = Camera3D.new()
	weather_fx.camera = camera
	camera.fov = 50.0
	camera.far = 500.0
	add_child(camera)
	view.camera = camera
	_cam_target = _deploy_center()
	_apply_camera()

	audio = BattleAudio.new()
	add_child(audio)
	audio.setup(b.get("audio", {}), float(Settings.get_value("volume", 0.8)))

	hud = BattleHUD.new()
	add_child(hud)
	hud.side_colors = [colors[0][0], colors[1][0]]
	hud.setup(sim)
	hud.set_deploy(true)
	var hint_banner := HintBanner.new()
	hint_banner.at_top = true
	add_child(hint_banner)
	EventBus.hint_trigger.emit.call_deferred("deploy")
	hud.power_pressed.connect(sim.hero_power_strike)
	hud.shoot_pressed.connect(func():
		if not sim.hero_shoot():
			EventBus.notify.emit("Brak celu w zasięgu pistoletu", "info"))
	hud.charge_pressed.connect(sim.hero_charge)
	hud.menu_pressed.connect(_open_pause)
	hud.view_pressed.connect(_toggle_view)
	hud.begin_pressed.connect(begin)
	hud.zoom_by.connect(_zoom)
	hud.command.connect(_on_command)
	hud.selection_changed.connect(_on_selection_changed)
	hud.ground_tapped.connect(_on_ground_tap)
	hud.enemy_tapped.connect(_on_enemy_tap)
	var toasts := Toasts.new()
	toasts.top_margin = 190.0
	add_child(toasts)

	summary = BattleSummary.new()
	add_child(summary)
	summary.done.connect(_leave)
	_build_pause()
	var wmsg := BattleWeather.describe(weather, DataDB.battle)
	if wmsg != "":
		EventBus.notify.emit(wmsg, "info")
	EventBus.notify.emit("Rozstaw chorągwie, podziel je i daj dowódców. Potem: Do boju!", "info")


static func test_context() -> Dictionary:
	var tb: Dictionary = DataDB.battle.test_battle
	return { "source": "test", "enemy_name": tb.get("enemy_name", "Potyczka"), "enemy_faction": tb.get("enemy_faction", "kozacy"),
		"enemy_units": tb.enemy, "terrain": ["steppe", "forest", "village"][randi() % 3] }


func _deploy_center() -> Vector3:
	var z := float(DataDB.battle.field.deploy_gap) * 0.5 + 2.0
	return Vector3(0, 0, z - 6.0)


func _environment() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("aebfcc")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9cfd6")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.fog_enabled = true
	env.fog_light_color = Color("b4c2cc")
	env.fog_density = 0.0015
	env.fog_sky_affect = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(30), 0)
	sun.light_color = Color("ffeccc")
	sun.light_energy = 1.2
	sun.shadow_enabled = false
	add_child(sun)


## Oświetlenie, mgła i efekty cząsteczkowe wg pogody i pory dnia.
func _apply_weather_look() -> void:
	var wc: Dictionary = DataDB.battle.get("weather", {})
	var fx: Dictionary = wc.get("fx", {})
	var lt: Dictionary = (fx.get("lighting", {}) as Dictionary).get(weather.get("time", "day"), {})
	if not lt.is_empty():
		var oc := float((fx.get("overcast_mult", {}) as Dictionary).get(weather.get("kind", ""), 1.0))
		_sun.rotation.x = deg_to_rad(float(lt.sun_pitch))
		_sun.light_color = Color(lt.sun_color)
		_sun.light_energy = float(lt.sun_energy) * oc
		_env.ambient_light_color = Color(lt.ambient_color)
		_env.ambient_light_energy = float(lt.ambient_energy)
		_env.background_color = Color(lt.bg)
		_env.fog_light_color = Color(lt.fog_color)
	var fd: Dictionary = fx.get("fog_density", {})
	var dens := 0.0
	for key in [str(weather.get("kind", "")), str(weather.get("time", ""))]:
		dens = maxf(dens, float(fd.get(key, 0.0)))
	if dens > 0.0:
		_env.fog_density = maxf(_env.fog_density, dens)
	weather_fx = WeatherFX.new()
	add_child(weather_fx)
	weather_fx.setup(str(weather.get("kind", "")), fx, Settings.get_value("quality", "high") == "low")


## Koniec rozstawienia: zaczyna się bitwa.
func begin() -> void:
	if sim.phase != "deploy":
		return
	sim.start_battle()
	hud.set_deploy(false)
	EventBus.hint_trigger.emit("battle")
	hud.select([])
	cam_mode = "hero"
	audio.play("shout", sim.hero.pos if sim.hero else Vector2.ZERO)
	EventBus.notify.emit("Do boju! Zaznacz chorągiew, by wydać jej rozkaz.", "good")


func _process(delta: float) -> void:
	fps_samples.append(delta)
	if fps_samples.size() > 240:
		fps_samples.pop_front()
	if not pause_menu.visible and sim.phase == "battle":
		var input := hud.joystick
		var k := Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
		if k.length() > 0.0:
			input = k.normalized()
		sim.hero_input = input     # ekran: w górę = -z świata (kamera patrzy na północ)
		var bc: Dictionary = DataDB.battle
		var scale := BattleTiming.slow_scale(_slow_enabled, _slow_left, float(bc.get("slowmo", 0.5)))
		_slow_left = BattleTiming.tick_slow(_slow_left, delta)
		if sim.result != "":
			scale = 0.35
		# prędkość gry niezależna od FPS: klatka dzielona na równe kroki symulacji
		var pl := BattleTiming.plan(delta, scale, float(bc.get("sim_max_step", 0.05)),
			int(bc.get("sim_max_substeps", 4)), float(bc.get("sim_max_frame", 0.2)))
		for i in int(pl.steps):
			sim.step(float(pl.dt))
		hud.set_slowmo(_slow_enabled and _slow_left > 0.0 and scale < 1.0, _slow_left)
		_check_low_fps(delta)
	view.update(delta)
	audio.listener = Vector2(_cam_target.x, _cam_target.z)
	audio.on_events(view.frame_events)
	for e in view.frame_events:
		if e.type == "commander_down" and e.squad.side == BattleSim.PLAYER:
			EventBus.notify.emit("%s padł! %s bez dowódcy." % [e.unit.name, e.squad.base_name], "bad")
	_shake = maxf(_shake, view.shake)
	view.shake = 0.0
	_follow_camera(delta)
	_update_markers()
	hud.refresh(sim, title, _banner_screen())
	if sim.result != "" and not _done:
		if _end_t < 0.0:
			_end_t = 0.0
			hud.select([])
			EventBus.notify.emit("Wróg rozbity!" if sim.result == "win" else "Padłeś! Bitwa przegrana.", "good" if sim.result == "win" else "bad")
		_end_t += delta
		if _end_t > 2.2:
			_finish()


## Zaznaczenie oddziału zwalnia czas na ograniczony czas rzeczywisty; odznaczenie,
## rozkaz albo "Do boju" kończy spowolnienie.
func _on_selection_changed() -> void:
	var cnt := hud.selected.size() if sim.phase == "battle" else 0
	_slow_left = BattleTiming.slow_after_selection(_slow_left, cnt, _slow_enabled, float(DataDB.battle.get("slowmo_max_s", 4.0)))


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = 1.0     # mapa zawsze w pełnej rozdzielczości


## Tryb oszczędny: niższa rozdzielczość 3D, bez MSAA (realna oszczędność na telefonie).
func _apply_quality(b: Dictionary) -> void:
	var vp := get_viewport()
	if Settings.get_value("quality", "high") == "low":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(b.get("low_quality_scale_3d", 0.7))
		vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_scale = 1.0


## Po pierwszych sekundach bitwy: słaby FPS na pełnej grafice -> jednorazowa podpowiedź.
func _check_low_fps(delta: float) -> void:
	if _fps_checked:
		return
	_bt += delta
	var b: Dictionary = DataDB.battle
	if _bt < float(b.get("low_fps_check_s", 5.0)):
		return
	_fps_checked = true
	if Settings.get_value("quality", "high") == "low" or Settings.get_value("fps_tip_shown", false):
		return
	if BattleTiming.low_fps_detected(_bt, fps_samples, float(b.get("low_fps_check_s", 5.0)), float(b.get("low_fps_threshold", 25.0))):
		Settings.set_value("fps_tip_shown", true)
		EventBus.notify.emit("Bitwa chodzi wolno? Ustawienia → Grafika: oszczędna.", "info")


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE: sim.hero_power_strike()
		KEY_F: sim.hero_shoot()
		KEY_SHIFT, KEY_C: sim.hero_charge()
		KEY_TAB: _toggle_view()
		KEY_ENTER: begin()
		KEY_ESCAPE: _open_pause()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			var ids := sim.player_squads().filter(func(s): return s.kind != "hero").map(func(s): return s.id)
			var i: int = event.keycode - KEY_1
			if i < ids.size():
				hud.select([ids[i]])
		KEY_0: hud.select([])


func _toggle_view() -> void:
	cam_mode = "overview" if cam_mode == "hero" else "hero"
	EventBus.notify.emit("Widok dowódcy" if cam_mode == "overview" else "Widok za bohaterem", "info")


func _zoom(f: float) -> void:
	if cam_mode == "overview" or sim.phase == "deploy":
		overview_dist = clampf(overview_dist / f, 30.0, MAX_DIST)
	else:
		cam_dist = clampf(cam_dist / f, MIN_DIST, 40.0)


func _follow_camera(delta: float) -> void:
	var want := _cam_target
	if sim.phase == "deploy":
		want = _deploy_center()
	elif cam_mode == "overview":
		var s := Vector2.ZERO
		var n := 0
		for u in sim.units:
			if u.alive():
				s += u.pos
				n += 1
		var c := s / maxf(n, 1)
		want = Vector3(c.x * 0.6, 0, c.y + 4.0)
	elif sim.hero:
		var h := sim.hero
		var ahead: Vector2 = h.pos + h.vel * 0.45 + sim.hero_input.limit_length(1.0) * 3.0 + Vector2(0, -3.5)
		want = Vector3(ahead.x, field.height_at(h.pos) + 1.2, ahead.y)
	_cam_target = _cam_target.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
	_shake = maxf(0.0, _shake - delta * 1.2)
	_apply_camera()


func _apply_camera() -> void:
	var dist := cam_dist if (cam_mode == "hero" and sim.phase == "battle") else overview_dist
	# im dalej, tym bardziej z góry: blisko widok zza pleców, daleko mapa dowódcy
	var pitch := lerpf(PITCH, deg_to_rad(58.0), clampf((dist - MIN_DIST) / 40.0, 0.0, 1.0))
	var off := Vector3(0, sin(pitch), cos(pitch)) * dist
	var jitter := Vector3.ZERO
	if _shake > 0.0:
		jitter = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.6
	camera.position = _cam_target + off + jitter
	camera.look_at(_cam_target + jitter, Vector3.UP)


## Pozycje chorągwi na ekranie (do rysowania i dotykania w HUD).
func _banner_screen() -> Array:
	var out := []
	for sq in sim.squads:
		if sq.kind == "hero":
			continue
		var n: int = sq.count_alive()
		var c: Vector2 = sq.center()
		var w := Vector3(c.x, field.height_at(c) + 4.6, c.y)
		var vis: bool = n > 0 and not camera.is_position_behind(w)
		var p := camera.unproject_position(w)
		out.append({ "id": sq.id, "side": sq.side, "pos": p, "kind": sq.kind, "morale": sq.morale(),
			"routed": sq.routed, "visible": vis and (not sq.routed or sq.side == BattleSim.PLAYER) })
	return out


func _update_markers() -> void:
	var pts := []
	for id in hud.selected:
		var sq: BattleSim.Squad = sim.squads[id]
		if sq.order == "move" or sim.phase == "deploy":
			pts.append(sq.target_pos)
	view.set_markers(pts)


func _screen_to_ground(screen: Vector2) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var h := 0.0
	var hit := Vector3.ZERO
	for i in 3:
		if absf(dir.y) < 0.001:
			break
		var t := (h - from.y) / dir.y
		hit = from + dir * t
		h = field.height_at(Vector2(hit.x, hit.z))
	return Vector2(hit.x, hit.z)


func _selected_squads() -> Array:
	return hud.selected.map(func(i): return sim.squads[i]).filter(func(s): return s.is_active())


func _on_ground_tap(screen: Vector2) -> void:
	var sqs := _selected_squads()
	if sqs.is_empty():
		return
	var p := _screen_to_ground(screen)
	# kilka oddziałów: zachowują wzajemny układ
	var mid := Vector2.ZERO
	for sq in sqs:
		mid += sq.pos
	mid /= sqs.size()
	for sq in sqs:
		sq.auto = false
		sim.order_move(sq, p + (sq.pos - mid) if sqs.size() > 1 else p)
	audio.play("shout", p, -10.0)
	if sim.phase == "battle":
		hud.select([])     # rozkaz wydany: czas wraca do normy


func _on_enemy_tap(squad_id: int) -> void:
	var target: BattleSim.Squad = sim.squads[squad_id]
	for sq in _selected_squads():
		sq.auto = false
		sim.order_attack(sq, target)
	EventBus.notify.emit("Na nich! Cel: " + target.name.to_lower(), "info")
	if sim.phase == "battle":
		hud.select([])


func _on_command(kind: String, arg: String) -> void:
	var sqs := _selected_squads()
	if sqs.is_empty():
		return
	if kind == "order":
		for sq in sqs:
			sq.auto = false
	match kind:
		"squad":
			_squad_command(sqs[0], arg)
		"formation":
			for sq in sqs:
				sim.set_formation(sq, arg)
			EventBus.notify.emit("Szyk: " + str(DataDB.battle.formations[arg].name), "info")
		"order":
			for sq in sqs:
				match arg:
					"hold": sim.order_hold(sq)
					"follow": sim.order_follow(sq)
					"charge": sim.order_charge(sq)
			EventBus.notify.emit({ "hold": "Trzymać pozycję!", "follow": "Za mną!", "charge": "Szarża!" }[arg], "info")
			if arg == "charge":
				audio.play("shout", sqs[0].center())
			if sim.phase == "battle":
				hud.select([])
		"fire":
			var next := ""
			for sq in sqs:
				if sq.kind == "ranged":
					next = { "free": "volley", "volley": "hold", "hold": "free" }[sq.fire_mode] if next == "" else next
					sim.set_fire(sq, next)
			if next != "":
				EventBus.notify.emit({ "free": "Ognia według uznania!", "volley": "Strzelać salwą na rozkaz!", "hold": "Wstrzymać ogień!" }[next], "info")


## Podział oddziału, przydział towarzysza na dowódcę, samodzielna walka.
func _squad_command(sq: BattleSim.Squad, arg: String) -> void:
	match arg:
		"split":
			var ns := sim.split_squad(sq)
			if ns == null:
				EventBus.notify.emit("Za mało ludzi, by dzielić chorągiew.", "warn")
				return
			hud.rebuild_cards()
			hud.select([ns.id])
			EventBus.notify.emit("Nowy oddział: %s (%d ludzi). Daj mu dowódcę albo rozkaz." % [ns.name, ns.count_alive()], "info")
		"commander":
			# kolejny towarzysz z listy; po ostatnim dowódca wraca do pocztu
			var comps := sim.player_companions()
			if comps.is_empty():
				EventBus.notify.emit("Nie masz towarzyszy. Najmiesz ich w karczmie.", "warn")
				return
			var i := comps.find(sq.commander)
			if i + 1 >= comps.size():
				if sq.commander != null:
					var c = sq.commander
					sim.assign_commander(sim.hero_squad, c)
					EventBus.notify.emit("%s wraca do twojego pocztu." % c.name, "info")
				else:
					sim.assign_commander(sq, comps[0])
					EventBus.notify.emit("%s obejmuje: %s." % [comps[0].name, sq.base_name], "good")
			else:
				sim.assign_commander(sq, comps[i + 1])
				EventBus.notify.emit("%s obejmuje: %s." % [comps[i + 1].name, sq.base_name], "good")
		"auto":
			if sq.commander == null:
				return
			sq.auto = not sq.auto
			EventBus.notify.emit(("%s dowodzi sam: wybiera cel i atakuje." if sq.auto else "%s czeka na twoje rozkazy.") % sq.commander.name, "info")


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
	pause_menu.text("Lewa strona ekranu: jazda bohaterem. Bohater sam tnie wrogów przed sobą.\nKarta lub chorągiew: zaznacz oddział (czas zwalnia), potem dotknij ziemi albo wrogiej chorągwi.\nSzyk klin: silna szarża. Linia: trzyma przed jazdą. Luźny: mniej strat od kul.\nPogoda: " + BattleWeather.label(weather, DataDB.battle), 18)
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
		sim.phase = "battle"
		sim.result = "loss"
		_end_t = 2.2)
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
