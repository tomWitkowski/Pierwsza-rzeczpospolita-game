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
var _ov_pan := Vector2.ZERO      # przesunięcie widoku z góry gałką, gdy bohater padł
var _fog_base := -1.0            # gęstość mgły z pogody; z góry rzednie (battle.json camera.overview_fog_mult)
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
var _sel_scale := 1.0             # płynny mnożnik czasu przy wyborze rozkazu (select_slowmo)
var _bt := 0.0                    # czas rzeczywisty trwania bitwy (do pomiaru FPS)
var _fps_checked := false
# widok zza ramienia (tryb "third"): HeroCam liczy kamerę, AimHud celownik i przyciski
var hero_cam: HeroCam
var aim_hud: AimHud
var spell_hud: SpellHud
var hero_model: Node3D            # HeroModel (bliski model bohatera), jeśli jest
var _tp: Dictionary = {}          # battle.json "third_person"
var _vibrate := true              # ustawienie: wibracje przy trafieniach
var _look_mult := 1.0             # ustawienie: czułość obracania kamery
var _model_weapon := ""
var siege_rules: SiegeRules        # bitwa pod murami (ctx.siege), inaczej null
var siege_deco: SiegeLayout
var sortie: SortieCamp              # nocny wypad (logic/SiegeInside.gd), inaczej null
var siege_layout: Dictionary = {}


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
	if ctx.has("siege"):
		b = _siege_cfg(b)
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
		if ctx.has("ally_units"):
			# bitwa historyczna (logic/Campaign.gd): do twoich ludzi dołącza wojsko strony, którą wybrałeś
			player_units = GameState.party.duplicate()
			for uid in ctx.ally_units:
				player_units[uid] = int(player_units.get(uid, 0)) + int(ctx.ally_units[uid])
		hero_stats = GameState.hero_battle_stats()
		companions = GameState.battle_companions()
		if ctx.has("duel_only"):    # pojedynek w karczmie: bez wojska i towarzyszy, pieszo, na szable
			player_units = {}
			companions = []
			hero_stats["mounted"] = false
			hero_stats["weapon_kind"] = "sabre"
			hero_stats["speed"] = float(Duels.cfg(DataDB.duels).get("hero_speed", 7.0))
	title = ctx.get("enemy_name", "Bitwa")

	_environment()
	_apply_weather_look()
	field = BattleField.new()
	add_child(field)
	field.build(b, "siege" if ctx.has("siege") else ctx.get("terrain", "steppe"), rng)
	if ctx.has("siege"):
		_siege_prepare()

	sim = BattleSim.new()
	var enemy_form := "loose" if ctx.get("enemy_faction", "") == "bandy" else "line"
	sim.setup(player_units, enemy_units, DataDB.units, b, rng, (GameState.morale + int(Hero.battle_morale_bonus(GameState.hero, DataDB.hero))) if ctx.source == "map" else 70, true,
		field.obstacles, hero_stats, companions, enemy_form)
	Perks.apply_battle(sim, hero_stats)
	Swedes.apply_terrain(sim, "siege" if ctx.has("siege") else String(ctx.get("terrain", "steppe")))   # zdyscyplinowani, ale słabi w ciasnocie
	_join_allies()   # BattleAllies: pobliskie oddziały z mapy po obu stronach
	_setup_ally_orders()
	if ctx.source == "map" and not ctx.has("duel_only"):
		sim.prepare_angel_descent(DataDB.angels, DataDB.units)   # Angels: anioł w rezerwie
	sim.phase = "deploy"
	sim.apply_faction(ctx.get("enemy_faction", ""))
	if Deployment.load_template().auto and not ctx.has("duel_only"):
		Deployment.apply(sim, Deployment.load_template())   # domyślne rozstawienie z ustawień
	Ambush.apply(sim, String(ctx.get("surprise", "")), Ambush.cfg(b))   # zasadzka / zaskoczenie
	field.attach_sim(sim, ctx.get("enemy_faction", ""), rng)   # rzeźba, mury, tabor kozacki
	sim.prepare_duel(ctx.get("enemy_lord", {}), DataDB.units, ctx.get("enemy_faction", ""))   # wyzwanie dowódcy (HeroCombat)
	if ctx.has("duel_only"):
		var foe_uid := String(ctx.duel_only.get("uid", ""))
		sim.prepare_duel_foe(Duels.foe_stats(DataDB.duels, ctx.duel_only, DataDB.units.get(foe_uid, {})), foe_uid)
	if ctx.has("siege"):
		_siege_start()
	if ctx.has("sortie"):
		_sortie_start()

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
	if not ctx.has("duel_only"):
		EventBus.hint_trigger.emit.call_deferred("deploy")
	hud.power_pressed.connect(sim.hero_power_strike)
	if sim.duel_pending() and not ctx.has("duel_only"):
		DuelPrompt.attach(self)
	hud.shoot_pressed.connect(func():
		if not sim.hero_shoot():
			EventBus.notify.emit("Brak celu w zasięgu pistoletu", "info"))
	hud.charge_pressed.connect(sim.hero_charge)
	hud.menu_pressed.connect(_open_pause)
	hud.view_pressed.connect(_toggle_view)
	hud.begin_pressed.connect(begin)
	hud.deploy_default_pressed.connect(func():
		var n := Deployment.apply(sim, Deployment.load_template())
		EventBus.notify.emit("Rozstawiono według domyślnego układu." if n > 0 else "Brak oddziałów do rozstawienia.", "info"))
	hud.deploy_editor_pressed.connect(_open_deploy_editor)
	hud.deploy_preset.connect(func(id: String):
		var t: Dictionary = Deployment.preset(id)
		if t.is_empty():
			return
		Deployment.save_template(t)       # ten sam szyk stanie sam w następnych bitwach
		Deployment.apply(sim, t)
		EventBus.notify.emit(Deployment.preset_text(id), "good"))
	hud.deploy_drag.connect(func(id: int, screen: Vector2):
		if sim.phase == "deploy" and id >= 0 and id < sim.squads.size():
			sim.order_move(sim.squads[id], _screen_to_ground(screen)))
	hud.deploy_save_pressed.connect(func():
		Deployment.save_template(Deployment.capture(sim, Deployment.load_template()))
		EventBus.notify.emit("Zapamiętano obecny układ jako domyślny.", "good"))
	hud.zoom_by.connect(_zoom)
	_setup_third(colors[0])
	spell_hud = SpellHud.attach(self)   # czary bohatera i efekty czarów (Spells)
	hud.command.connect(_on_command)
	hud.ally_order.connect(_on_ally_order)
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
	if not ctx.has("duel_only"):
		pass     # podpowiedź rozstawienia jest na dole ekranu (BattleHUD._hint)
	var amb := Ambush.banner(sim.surprise)
	if not amb.is_empty():
		var sb := SurpriseBanner.new()
		add_child(sb)
		sb.show_banner(amb[0], amb[1], sim.surprise == Ambush.PLAYER_SURPRISED)
		EventBus.notify.emit(amb[0], "bad" if sim.surprise == Ambush.PLAYER_SURPRISED else "good")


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
	_fog_base = _env.fog_density
	weather_fx = WeatherFX.new()
	add_child(weather_fx)
	weather_fx.setup(str(weather.get("kind", "")), fx, Settings.get_value("quality", "high") == "low")


## Okno „Rozstawienie” w fazie rozstawienia; po zamknięciu szablon od razu rozstawia wojsko.
func _open_deploy_editor() -> void:
	if sim.phase != "deploy" or hud.blocked:
		return
	hud.blocked = true
	hud.select([])
	var m := DeploymentModal.show_in(self)
	m.closed.connect(func():
		hud.blocked = false
		hud._grp_sig = ""
		hud._groups = SquadGroups.load_groups()
		if sim.phase == "deploy":
			var n := Deployment.apply(sim, Deployment.load_template())
			EventBus.notify.emit("Rozstawiono według nowego układu." if n > 0 else "Brak oddziałów do rozstawienia.", "info"))


## Koniec rozstawienia: zaczyna się bitwa.
func begin() -> void:
	if sim.phase != "deploy":
		return
	sim.start_battle()
	hud.set_deploy(false)
	EventBus.hint_trigger.emit("battle")
	hud.select([])
	_set_cam_mode(str(Settings.get_value("battle_view", "third")))
	audio.play("shout", sim.hero.pos if sim.hero else Vector2.ZERO)
	EventBus.notify.emit("Do boju! Zaznacz chorągiew, by wydać jej rozkaz.", "good")
	var ally_names := []
	for sq in sim.squads:
		if sq.tag >= 0 and sq.reserve_t < 0.0 and sq.side == BattleSim.PLAYER and not ally_names.has(sq.label):
			ally_names.append(sq.label)
	if not ally_names.is_empty():
		EventBus.notify.emit("Po twojej stronie: %s." % ", ".join(PackedStringArray(ally_names)), "good")


var _hero_fell_noted := false
var _unhorse_t := 0.0
var _lead_t := -100.0   # ostatnia wspólna szarża (czas rzeczywisty)
var _allyo: AllyOrders = null       # rozkazy dla sojuszników (logic/AllyOrders.gd)
var _ally_rel: Dictionary = {}      # tag sojusznika -> relacja z jego frakcją
var _hero_colors: Array = [Color.WHITE, Color.WHITE]     # bohater leży po upadku z konia (animacja)
var _lock: BattleSim.Unit = null   # wróg namierzony przez pomoc w celowaniu


func _process(delta: float) -> void:
	fps_samples.append(delta)
	if fps_samples.size() > 240:
		fps_samples.pop_front()
	if not pause_menu.visible and (sim.phase == "battle" or sim.phase == "duel"):
		var input := hud.joystick
		var k := Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
		if k.length() > 0.0:
			input = k.normalized()
		if not _hero_fell_noted and sim.hero != null and not sim.hero.alive():
			_hero_fell_noted = true
			EventBus.notify.emit("Padłeś ranny! Twoi ludzie walczą dalej – dowodź nimi.", "bad")
			if cam_mode != "overview":
				_set_cam_mode("overview")
		if cam_mode == "third":
			sim.hero_input = _third_drive(input, delta)
			_aim_to_sim()
		elif sim.hero == null or not sim.hero.alive():
			# bez bohatera gałka przesuwa widok, a szczypanie przybliża
			var cc: Dictionary = DataDB.battle.get("camera", {})
			_ov_pan += input * float(cc.get("pan_speed", 40.0)) * delta * (overview_dist / 70.0)
			var lim := float(cc.get("pan_limit", 120.0))
			_ov_pan = _ov_pan.clamp(Vector2(-lim, -lim), Vector2(lim, lim))
			sim.hero_input = Vector2.ZERO
		else:
			sim.hero_input = input     # ekran: w górę = -z świata (kamera patrzy na północ)
		var bc: Dictionary = DataDB.battle
		var scale := BattleTiming.slow_scale(_slow_enabled, _slow_left, float(bc.get("slowmo", 0.5)))
		_slow_left = BattleTiming.tick_slow(_slow_left, delta)
		# wybór rozkazu: płynne spowolnienie, dopóki oddział jest zaznaczony (bez limitu czasu)
		var ss: Dictionary = bc.get("select_slowmo", {})
		var sel_target := BattleTiming.select_target(_slow_enabled and sim.phase == "battle" and not hud.selected.is_empty(), float(ss.get("scale", 0.35)))
		_sel_scale = BattleTiming.ease_scale(_sel_scale, sel_target, delta, float(ss.get("ease_s", 0.25)))
		scale = minf(scale, _sel_scale)
		if sim.result != "":
			scale = 0.35
		scale *= hero_cam.time_mult()     # hit-stop po zabiciu (tylko w widoku zza ramienia)
		# prędkość gry niezależna od FPS: klatka dzielona na równe kroki symulacji
		var pl := BattleTiming.plan(delta, scale, float(bc.get("sim_max_step", 0.05)),
			int(bc.get("sim_max_substeps", 4)), float(bc.get("sim_max_frame", 0.2)))
		for i in int(pl.steps):
			sim.step(float(pl.dt))
			if _allyo != null:
				_allyo.tick(sim, float(pl.dt))
			if siege_rules != null:
				siege_rules.tick(sim, float(pl.dt))
			if sortie != null:
				sortie.tick(sim, float(pl.dt))
		hud.set_slowmo(_slow_enabled and scale < 1.0 and not (cam_mode == "third" and hud.selected.is_empty()) and (_slow_left > 0.0 or _sel_scale < 0.97), _slow_left if _slow_left > 0.0 else 99.0)
		_check_low_fps(delta)
	view.update(delta)
	_music_tick(delta)
	_third_feedback(delta)
	audio.listener = Vector2(_cam_target.x, _cam_target.z)
	audio.on_events(view.frame_events)
	if spell_hud != null:
		spell_hud.frame(view.frame_events)
	if _allyo != null and _allyo.on_events(sim, view.frame_events):
		var ac: Dictionary = _allyo.cfg
		_slow_left = maxf(_slow_left, float(ac.get("impact_slowmo_s", 0.9)))
		hero_cam.shake = maxf(hero_cam.shake, float(ac.get("impact_shake", 0.5)))
		_shake = maxf(_shake, float(ac.get("impact_shake", 0.5)))
		audio.play("thunder", sim.hero.pos if sim.hero != null else Vector2.ZERO, float(ac.get("thunder_db", 4.0)))
		_buzz(80)
	for e in view.frame_events:
		if e.type == "reinforce":
			EventBus.notify.emit("Nadciągają posiłki: %s" % e.squad.label, "good" if e.squad.side == BattleSim.PLAYER else "bad")
		if e.type == "angel_descend":
			EventBus.notify.emit(String(DataDB.angels.get("texts", {}).get("descend", "Z nieba zstępuje anioł!")), "good")
		if e.type == "rally" and e.squad.side == BattleSim.PLAYER and not e.squad.ally_ai:
			EventBus.notify.emit("%s zebrali się i wracają do boju!" % e.squad.base_name, "good")
		if e.type == "commander_down" and e.squad.side == BattleSim.PLAYER:
			EventBus.notify.emit("%s padł! %s bez dowódcy." % [e.unit.name, e.squad.base_name], "bad")
	_shake = maxf(_shake, view.shake)
	view.shake = 0.0
	_follow_camera(delta)
	_update_markers()
	hud.refresh(sim, title, _banner_screen())
	if siege_rules != null:
		_siege_update()
	if sortie != null:
		sortie.update_hud()
	if ctx.has("duel_only") and not _done:
		_duel_only_tick(delta)
	elif sim.result != "" and not _done:
		if _end_t < 0.0:
			_end_t = 0.0
			Music.sting(sim.result == "win")
			hud.select([])
			if siege_rules != null and siege_rules.reason != "":
				var sm := { "flag": "Plac zajęty, chorągiew zmieniła pana!", "rout": "Obrońcy rozbici!", "repelled": "Szturm odparty!", "time": "Napastnicy odstąpili od murów." }
				EventBus.notify.emit(String(sm.get(siege_rules.reason, "")), "good" if sim.result == "win" else "bad")
			else:
				EventBus.notify.emit("Wróg rozbity!" if sim.result == "win" else "Padłeś! Bitwa przegrana.", "good" if sim.result == "win" else "bad")
		_end_t += delta
		if _end_t > 2.2:
			_finish()


## Zaznaczenie oddziału zwalnia czas na ograniczony czas rzeczywisty; odznaczenie,
## rozkaz albo "Do boju" kończy spowolnienie.
func _on_selection_changed() -> void:
	var cnt := hud.selected.size() if sim.phase == "battle" else 0
	if DataDB.battle.has("select_slowmo"):
		return     # spowolnienie zaznaczenia obsługuje _sel_scale (płynnie, do odznaczenia)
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
	if sim.phase == "deploy":
		return
	# za bohaterem -> zza ramienia -> dowódcy -> za bohaterem
	var next: String = { "hero": "third", "third": "overview", "overview": "hero" }.get(cam_mode, "hero")
	_set_cam_mode(next)
	Settings.set_value("battle_view", next)
	EventBus.notify.emit({ "overview": "Widok dowódcy", "hero": "Widok za bohaterem", "third": "Zza ramienia: prawa strona ekranu – rozglądanie i celowanie" }[next], "info")


func _zoom(f: float) -> void:
	if cam_mode == "third" and _fighting():
		return
	if cam_mode == "overview" or sim.phase == "deploy":
		overview_dist = clampf(overview_dist / f, 30.0, MAX_DIST)
	else:
		cam_dist = clampf(cam_dist / f, MIN_DIST, 40.0)


func _follow_camera(delta: float) -> void:
	if cam_mode == "third" and _fighting() and sim.hero:
		_follow_third(delta)
		return
	if camera.fov != 50.0:
		camera.fov = 50.0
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
		want = Vector3(c.x * 0.6 + _ov_pan.x, 0, c.y + 4.0 + _ov_pan.y)
	elif sim.hero:
		var h := sim.hero
		var ahead: Vector2 = h.pos + h.vel * 0.45 + sim.hero_input.limit_length(1.0) * 3.0 + Vector2(0, -3.5)
		want = Vector3(ahead.x, field.height_at(h.pos) + 1.2, ahead.y)
	_cam_target = _cam_target.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
	_shake = maxf(0.0, _shake - delta * 1.2)
	_apply_camera()


func _apply_camera() -> void:
	var dist := cam_dist if (cam_mode == "hero" and _fighting()) else overview_dist
	# im dalej, tym bardziej z góry: blisko widok zza pleców, daleko mapa dowódcy
	var pitch := lerpf(PITCH, deg_to_rad(58.0), clampf((dist - MIN_DIST) / 40.0, 0.0, 1.0))
	var off := Vector3(0, sin(pitch), cos(pitch)) * dist
	var jitter := Vector3.ZERO
	if _shake > 0.0:
		jitter = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.6
	if _env != null:
		if _fog_base < 0.0:
			_fog_base = _env.fog_density
		var far_k := clampf((dist - 30.0) / 40.0, 0.0, 1.0)
		_env.fog_density = _fog_base * lerpf(1.0, float(DataDB.battle.get("camera", {}).get("overview_fog_mult", 0.3)), far_k)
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
		if cam_mode == "third" and sq.side != BattleSim.PLAYER and sim.hero:
			vis = vis and c.distance_to(sim.hero.pos) < float(_tp.get("enemy_banner_dist", 70.0))   # widok zza ramienia: bez dalekich znaczników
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
					"advance":
						# krok naprzód w szyku: ku wrogowi o advance_dist m, potem stać (battle.json squad.advance_dist)
						var c: Vector2 = sq.center()
						var dir: Vector2 = sim.enemy_center_of(sq.side) - c
						dir = dir.normalized() if dir.length() > 0.5 else Vector2(0, -1)
						sim.order_move(sq, c + dir * float(DataDB.battle.squad.get("advance_dist", 14.0)))
			EventBus.notify.emit({ "hold": "Trzymać pozycję!", "follow": "Za mną!", "charge": "Szarża!", "advance": "Naprzód, marsz!" }[arg], "info")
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
		"hill":   # teren (BattleTerrain): najbliższe wzgórze
			if not sim.order_take_high_ground(sq):
				EventBus.notify.emit("W pobliżu nie ma wzgórza.", "warn")
		"cover":   # za mur, płot albo wóz od strony wroga
			if not sim.order_take_cover(sq):
				EventBus.notify.emit("W pobliżu nie ma osłony.", "warn")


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
	pause_menu.text("Lewa strona ekranu: jazda bohaterem. Bohater sam tnie wrogów przed sobą.\nKarta lub chorągiew: zaznacz oddział (czas zwalnia), potem dotknij ziemi albo wrogiej chorągwi.\nSzyk klin: silna szarża. Linia: trzyma przed jazdą. Luźny: mniej strat od kul.\nChorągiewka u góry zmienia widok: za bohaterem → zza ramienia (prawa strona ekranu: rozglądanie i celowanie, STRZAŁ: trzymaj i puść) → dowódcy.\nPogoda: " + BattleWeather.label(weather, DataDB.battle), 18)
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
	pause_menu.button_row(_third_settings_buttons())
	var retreat := UiTheme.make_button("Odwrót (przegrana)")
	retreat.pressed.connect(func():
		pause_menu.close()
		sim.phase = "battle"
		sim.result = "loss"
		_end_t = 2.2)
	pause_menu.button_row([retreat])
	pause_menu.open_anim()


## Pojedynek w karczmie: start zaraz po wczytaniu sceny, koniec po rozstrzygnięciu (albo odwrocie z pauzy).
func _duel_only_tick(delta: float) -> void:
	if sim.duel_pending() and sim.phase == "deploy":
		if sim.accept_duel():
			hud.set_deploy(false)
			_set_cam_mode("hero")
			EventBus.notify.emit("Na szable! Karczma robi miejsce.", "warn")
		return
	if sim.duel_result == "" and sim.result != "loss":
		return
	if _end_t < 0.0:
		_end_t = 0.0
		hud.select([])
		var won := sim.duel_result == "won"
		EventBus.notify.emit("Przeciwnik prosi o łaskę!" if won else "Ustępujesz pola.", "good" if won else "bad")
	_end_t += delta
	if _end_t > 1.8:
		_finish()


func _finish_duel_only() -> void:
	var res := "lose"
	if sim.result != "loss":
		res = { "won": "win", "lost": "lose" }.get(sim.duel_result, "draw")
	var o := Duels.apply(GameState, DataDB.duels, res, ctx.duel_only, GameState.rng, DataDB.items, int(DataDB.economy().get("morale_max", 100)))
	GameState.pending_battle = {}
	SaveSystem.autosave()
	summary.show_duel(ctx.duel_only, res, o)


## Oddziały z mapy dołączone do bitwy (ctx.allies, BattleAllies): dodatkowe chorągwie z AI.
func _join_allies() -> void:
	for e in ctx.get("allies", []):
		var ent: Dictionary = e.duplicate()
		var hex := String(ent.get("color", ""))
		if hex != "":
			ent["color"] = Color(hex)
		else:
			ent.erase("color")
		sim.add_party(int(ent.get("side", 0)), ent, int(ent.get("tag", 0)), DataDB.units)


## AllyOrders: relacje sojuszników i kolejka rozkazów.
func _setup_ally_orders() -> void:
	_allyo = AllyOrders.new(DataDB.battle.get("ally_orders", {}))
	for e in ctx.get("allies", []):
		if int(e.get("side", 0)) == BattleSim.PLAYER:
			_ally_rel[int(e.get("tag", 0))] = AllyOrders.relation_of(e, func(f: String) -> int: return GameState.relation(f))


## Przycisk grupy „Sojusznicy”: rozkaz z opóźnieniem i szansą zależną od relacji.
func _on_ally_order(order: String) -> void:
	if _allyo == null or sim.phase != "battle":
		return
	var r := _allyo.issue(sim, order, _ally_rel, rng)
	var names := { "hold": "Trzymajcie pozycję!", "advance": "Naprzód, ruszać!", "charge": "Szarża, bracia!", "follow": "Za mną, panowie!", "free": "Walczcie wedle uznania." }
	EventBus.notify.emit("Do sojuszników: " + String(names.get(order, order)), "info")
	if r.ignore > 0:
		EventBus.notify.emit("%d chorągwi udaje, że nie słyszy…" % r.ignore if r.obey > 0 else "Sojusznicy nie słuchają rozkazów!", "warn")
	audio.play("shout", sim.hero.pos if sim.hero != null else Vector2.ZERO, -2.0)


func _finish() -> void:
	_done = true
	hud.blocked = true
	if ctx.has("duel_only"):
		_finish_duel_only()
		return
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


# --- widok zza ramienia (HeroCam, AimHud, HeroModel) ---

const WEAPON_NAMES := { "lance": "Kopia", "saber": "Szabla", "sabre": "Szabla", "pistol": "Pistolet",
	"musket": "Bandolet", "bow": "Łuk" }

var _aim_dist := 40.0
var _swing_alt := false
var _next_swing := "swing_right"
var _last_swing_t := 9.0
var _model_couched := false
var _last_phase := ""


## Bohater walczy: bitwa albo pojedynek przed nią.
func _fighting() -> bool:
	return sim.phase == "battle" or sim.phase == "duel"


## Widok zza ramienia: kamera, nakładka celownika, bliski model bohatera.
func _setup_third(hero_colors: Array) -> void:
	_hero_colors = hero_colors
	_tp = DataDB.battle.get("third_person", {})
	_vibrate = bool(Settings.get_value("vibration", true))
	_look_mult = float(Settings.get_value("look_sens", 1.0))
	_aim_dist = float(_tp.get("aim_range", 40.0))
	hero_cam = HeroCam.new(_tp)
	aim_hud = AimHud.new()
	aim_hud.hud = hud
	add_child(aim_hud)
	aim_hud.look.connect(func(d: Vector2): hero_cam.look_by(d, _look_mult))
	# STRZAŁ: dotknięcie = strzał od razu w namierzonego wroga (bez trzymania i celowania kciukiem)
	aim_hud.aim_started.connect(_aimed_shot)
	aim_hud.aim_released.connect(func(): hero_cam.aiming = false)
	aim_hud.swing.connect(_hero_swing)
	aim_hud.guard_changed.connect(func(on: bool):
		if sim.duelist != null:
			sim.duelist.set_block(on))
	aim_hud.has_combat_api = sim.has_method("hero_fire_aimed")
	if sim.hero and ResourceLoader.exists("res://scenes/battle/HeroModel.gd"):
		var hm_script: Script = load("res://scenes/battle/HeroModel.gd")
		hero_model = hm_script.new(hero_colors[0], hero_colors[1], Horses.coat(GameState.hero, DataDB.items))
		add_child(hero_model)
		EventBus.hero_unhorsed.connect(_on_hero_unhorsed)
		var hmm = view.get("_hero_mm")
		if hmm is MultiMesh:
			(hmm as MultiMesh).visible_instance_count = 0     # bohatera rysuje HeroModel


## Bohater spada z konia: on sam leży chwilę na ziemi, a koń bez jeźdźca ucieka galopem.
func _on_hero_unhorsed() -> void:
	if hero_model == null or sim.hero == null:
		return
	hero_model.call("play", "fall")
	_unhorse_t = float((DataDB.battle.get("hero_combat", {}).get("horse", {}) as Dictionary).get("unhorse_stun", 1.2)) + 0.4
	var horse: Node3D = (hero_model.get_script() as Script).new(_hero_colors[0], _hero_colors[1], Horses.coat(GameState.hero, DataDB.items))
	add_child(horse)
	horse.call("set_mounted", true)
	var r = horse.get("_rider")
	if r is Node3D:
		(r as Node3D).visible = false
	horse.call("set_speed", 1.0)
	var h := sim.hero
	var dir := Vector2(sin(h.facing), cos(h.facing)).rotated(randf_range(-0.6, 0.6))
	var yaw := atan2(dir.x, dir.y)
	var start := h.pos
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var p: Vector2 = start + dir * t * 9.0
		horse.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, field.height_at(p), p.y)), 0.0, 4.5, 4.5)
	tw.tween_callback(horse.queue_free)


## Przełącza tryb kamery: "hero" / "third" / "overview".
func _set_cam_mode(m: String) -> void:
	if not (m in ["hero", "third", "overview"]):
		m = "hero"
	if m == "third" and (sim.hero == null or not sim.hero.alive()):
		m = "hero"
	var was_third := cam_mode == "third"
	cam_mode = m
	var third := m == "third" and _fighting()
	if third and not was_third:
		hero_cam.enter(sim.hero.facing)
	aim_hud.set_active(third)
	hud.set_third(third)
	if "hero_manual_aim" in sim:
		sim.hero_manual_aim = third
	hero_cam.aiming = false
	view.third = third
	view.show_hp_bars = bool(Settings.get_value("hp_bars", true)) and not (third and bool(_tp.get("hide_hp_bars", true)))


func _hero_weapon() -> String:
	if sim.has_method("hero_weapon"):
		return str(sim.call("hero_weapon"))
	return str(sim.get("hero_weapon_kind")) if "hero_weapon_kind" in sim else "sabre"


## Kierunek i wzniesienie celowania z promienia kamery (środek ekranu) do symulacji.
## Sterowanie zza ramienia jak jeździec: kamera wyznacza kierunek, bohater (koń) skręca za nią.
## Gałka w lewo/prawo obraca kamerę (a z nią bohatera), w górę = naprzód tam, gdzie patrzy
## bohater, w dół = hamowanie i powolne cofanie. Nigdy nie biegnie tyłem do kierunku jazdy.
func _third_drive(stick: Vector2, delta: float) -> Vector2:
	var dead := float(_tp.get("stick_dead", 0.18))
	var tx := 0.0 if absf(stick.x) < dead else (stick.x - signf(stick.x) * dead) / (1.0 - dead)
	if tx != 0.0:
		hero_cam.yaw = wrapf(hero_cam.yaw - tx * float(_tp.get("stick_turn_rate", 2.2)) * delta, -PI, PI)
	var thr := -stick.y
	if absf(thr) < dead:
		thr = 0.0
	elif thr < 0.0:
		thr *= float(_tp.get("reverse_mult", 0.3))
	var h := sim.hero
	if h == null:
		return Vector2.ZERO
	return HeroCam.forward(h.facing) * thr


func _aim_to_sim() -> void:
	if sim.hero == null or not ("hero_aim_dir" in sim):
		return
	var h := sim.hero
	var muzzle := Vector3(h.pos.x, field.height_at(h.pos) + float(_tp.get("muzzle_height", 2.3)), h.pos.y)
	var a := HeroCam.aim_from_ray(hero_cam.cam_pos, hero_cam.look, muzzle, _aim_dist)
	sim.hero_aim_dir = a.dir
	sim.hero_aim_pitch = a.pitch
	if sim.has_method("hero_pitch_to"):
		# punkt pod celownikiem; wysokość względem gruntu pod bohaterem (jak lufa w symulacji)
		var pt := hero_cam.cam_pos + hero_cam.look * _aim_dist
		pt.y -= field.height_at(h.pos)
		sim.hero_aim_pitch = float(sim.call("hero_pitch_to", pt))
	sim.hero_manual_aim = true


func _follow_third(delta: float) -> void:
	var h := sim.hero
	var hp3 := Vector3(h.pos.x, field.height_at(h.pos), h.pos.y)
	var spd_k := h.vel.length() / maxf(h.speed, 0.1)
	hero_cam.shake = maxf(hero_cam.shake, _shake)
	_shake = 0.0
	var walls: Array = []
	var fw = field.get("walls")
	if fw is Array:
		walls = fw
	hero_cam.update(delta, camera, hp3, h.facing, spd_k, field.height_at, walls, hud.joystick, sim.hero_charge_t > 0.0)
	_cam_target = hp3     # słuchacz dźwięku przy bohaterze
	# cel pod celownikiem: odległość celowania i czerwony celownik
	var pick = HeroCam.ray_pick(hero_cam.cam_pos, hero_cam.look, sim.units, BattleSim.PLAYER, float(_tp.get("pick_range", 80.0)), field.height_at)
	_lock = _assist_target()
	if pick == null:
		pick = _lock
	aim_hud.reticle_hot = pick != null
	aim_hud.lock_pos = Vector2(-1, -1)
	if _lock != null:
		var lp3 := Vector3(_lock.pos.x, field.height_at(_lock.pos) + 1.3, _lock.pos.y)
		if not camera.is_position_behind(lp3):
			aim_hud.lock_pos = camera.unproject_position(lp3)
	if pick != null:
		_aim_dist = hero_cam.cam_pos.distance_to(Vector3(pick.pos.x, field.height_at(pick.pos) + 1.4, pick.pos.y))
	else:
		_aim_dist = float(_tp.get("aim_range", 40.0))


## Zdarzenia z klatki -> odczucia (hit-stop, wstrząs, wibracje, znaczniki) i stan nakładki.
func _third_feedback(_delta: float) -> void:
	_update_hero_model()
	if sim.phase != _last_phase:
		_last_phase = sim.phase
		if sim.phase == "duel":     # pojedynek: zawsze z bliska, za bohaterem
			_set_cam_mode(str(Settings.get_value("battle_view", "third")))
		elif sim.phase == "deploy":
			_set_cam_mode(cam_mode)
	if cam_mode != "third" or not _fighting() or sim.hero == null:
		return
	var vib: Dictionary = _tp.get("vibrate_ms", {})
	for e in view.frame_events:
		match e.type:
			"death":
				var by = e.get("by")
				if by != null and by.is_hero:
					hero_cam.on_kill()
					aim_hud.flash_hit(true)
					_buzz(int(vib.get("kill", 40)))
			"hit":
				var by = e.get("by")
				if by != null and by.is_hero:
					aim_hud.flash_hit(false)
					_buzz(int(vib.get("hit", 18)))
				elif e.unit.is_hero:
					if e.damage >= 4.0:
						aim_hud.flash_hurt()
					hero_cam.shake = maxf(hero_cam.shake, 0.3)
					_buzz(int(vib.get("hurt", 60)))
	_duelist_feedback(vib)
	var h := sim.hero
	var ring = view.get("_hero_ring")
	if ring is Node3D:
		(ring as Node3D).visible = false     # zza pleców pierścień pod koniem tylko zasłania
	var alive := h.alive()
	var w := _hero_weapon()
	aim_hud.hp_k = h.hp / maxf(h.max_hp, 1.0)
	aim_hud.weapon = w
	aim_hud.weapon_name = WEAPON_NAMES.get(w, "")
	aim_hud.speed_k = h.vel.length() / maxf(h.speed, 0.1) * (1.25 if sim.hero_charge_t > 0.0 else 1.0)
	var spread := 0.02 + 0.07 * clampf(aim_hud.speed_k, 0.0, 1.0)
	if sim.has_method("hero_aim_spread"):
		spread = float(sim.call("hero_aim_spread"))
	aim_hud.spread_px = HeroCam.spread_px(spread, camera.fov, get_viewport().get_visible_rect().size.y)
	aim_hud.couched = _sim_couched()
	var shoot_cd := sim.hero_pistol_cd / maxf(float(sim.hero_cfg.get("pistol_reload", 7.0)), 0.1)
	var shoot_off := false
	if sim.has_method("hero_ammo"):
		var am: Dictionary = sim.call("hero_ammo")
		shoot_off = am.is_empty()     # brak broni palnej i łuku
		shoot_cd = 0.0 if am.is_empty() or int(am.get("ready", 0)) > 0 else 1.0 - float(am.get("reload", 1.0))
		if not am.is_empty():
			aim_hud.weapon_name += "  %d/%d" % [int(am.get("ready", 0)), int(am.get("max", 1))] if w in ["pistol", "musket", "bow"] else ""
	var swing_cd := sim.hero_power_cd / 3.5
	if sim.has_method("hero_swing"):
		swing_cd = float(sim.get("_hc_swing_cd")) / maxf(float(((sim.get("hc") as Dictionary).get("saber", {}) as Dictionary).get("cooldown", 0.55)), 0.05) if "_hc_swing_cd" in sim else 0.0
	aim_hud.attack_kind = _auto_attack_kind()
	aim_hud.set_buttons(clampf(shoot_cd, 0.0, 1.0), shoot_off, clampf(swing_cd, 0.0, 1.0), alive)
	aim_hud.edge_marks = _edge_marks()


var _heat := 0.0


## Natężenie muzyki: ciosy, strzały i śmierci w pobliżu podgrzewają, cisza studzi.
func _music_tick(delta: float) -> void:
	if _end_t >= 0.0:
		return
	Music.play_battle()
	for e in view.frame_events:
		match e.type:
			"hit": _heat += 0.012
			"death": _heat += 0.03
			"charge", "fury": _heat += 0.3
	_heat = clampf(_heat - delta * 0.09, 0.0, 1.0)
	var base := 0.0 if sim.phase == "deploy" else 0.3
	Music.set_intensity(maxf(base, _heat))


## Zasłona, kontra, seria i szał (HeroDuelist): napisy, dźwięki, wstrząs i wskaźniki ciosów.
func _duelist_feedback(vib: Dictionary) -> void:
	var du: HeroDuelist = sim.duelist
	if du == null:
		return
	for e in view.frame_events:
		match e.type:
			"parry":
				aim_hud.say("PAROWANIE!", Color("9adcff"))
				hero_cam.on_kill()
				_slow_left = maxf(_slow_left, 0.35)
				_buzz(int(vib.get("kill", 40)))
			"blocked":
				hero_cam.shake = maxf(hero_cam.shake, 0.12)
				_buzz(int(vib.get("hit", 18)))
			"riposte":
				aim_hud.say("KONTRA!", UiTheme.GOLD)
				hero_cam.shake = maxf(hero_cam.shake, 0.3)
			"streak":
				aim_hud.say(String(e.text), UiTheme.GOLD)
			"fury":
				aim_hud.say("SZAŁ BOJOWY!", Color("ff9a2a"))
				_slow_left = maxf(_slow_left, 0.7)
				hero_cam.shake = maxf(hero_cam.shake, 0.5)
				_buzz(120)
	aim_hud.fury_k = du.fury
	aim_hud.fury_on = du.fury_t > 0.0
	aim_hud.riposte = du.riposte_t > 0.0
	aim_hud.streak = du.streak
	var th := []
	var fwd := Vector2(hero_cam.look.x, hero_cam.look.z)
	for inc in du.incoming:
		var rel: Vector2 = inc.unit.pos - sim.hero.pos
		var left := float(inc.t)
		th.append({ "ang": fwd.angle_to(rel), "k": 1.0 - left / maxf(float(inc.total), 0.01), "parry": left <= float(du.guard.get("parry_window_s", 0.35)) })
	aim_hud.threats = th


func _sim_couched() -> bool:
	if sim.has_method("hero_lance_couched"):
		return bool(sim.call("hero_lance_couched"))
	if "hero_couched" in sim:
		return bool(sim.get("hero_couched"))
	if "_hc_couched" in sim:
		return bool(sim.get("_hc_couched"))
	return false


## Strzałki na brzegu ekranu do własnych chorągwi, których nie widać.
func _edge_marks() -> Array:
	var out := []
	var vs := get_viewport().get_visible_rect().size
	var inner := Rect2(Vector2(70, 90), vs - Vector2(140, 200))
	var inv := camera.global_transform.affine_inverse()
	for sq in sim.squads:
		if sq.kind == "hero" or sq.side != BattleSim.PLAYER or not sq.is_active():
			continue
		var c: Vector2 = sq.center()
		var w := Vector3(c.x, field.height_at(c) + 3.0, c.y)
		if not camera.is_position_behind(w) and Rect2(Vector2.ZERO, vs).has_point(camera.unproject_position(w)):
			continue
		var loc := inv * w
		var d := Vector2(loc.x, -loc.y)
		if loc.z > 0.0:
			d = Vector2(loc.x, maxf(absf(loc.y), 1.0))   # za plecami: strzałka u dołu ekranu
		if d.length() < 0.01:
			d = Vector2(0, 1)
		d = d.normalized()
		var half := inner.size * 0.5
		var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
		out.append({ "pos": inner.get_center() + d * k, "ang": d.angle(), "color": hud.side_colors[0] })
	return out


## Bliski model bohatera: pozycja, chód, broń w ręku i animacje.
func _update_hero_model() -> void:
	if hero_model == null or sim.hero == null:
		return
	var h := sim.hero
	hero_model.transform = Transform3D(Basis(Vector3.UP, h.facing), Vector3(h.pos.x, field.height_at(h.pos), h.pos.y))
	hero_model.call("set_speed", h.vel.length() / maxf(h.speed, 0.1))
	var w := _hero_weapon()
	if w != _model_weapon:
		_model_weapon = w
		hero_model.call("set_weapon", w)
	if sim.has_method("hero_mounted") and bool(hero_model.get("mounted")) != bool(sim.call("hero_mounted")):
		hero_model.call("set_mounted", bool(sim.call("hero_mounted")))
	if not h.alive():
		if str(hero_model.get("anim")) != "fall":
			hero_model.call("play", "fall")
		return
	if _unhorse_t > 0.0:
		_unhorse_t -= get_process_delta_time()
		if _unhorse_t <= 0.0:
			hero_model.call("play", "release")     # wstaje i walczy pieszo
		return
	var couched := _sim_couched()
	var guarding: bool = sim.duelist != null and sim.duelist.blocking
	if bool(hero_model.get("guarding")) != guarding:
		hero_model.set("guarding", guarding)
	if couched != _model_couched:
		_model_couched = couched
		hero_model.call("play", "couch" if couched else "release")
	if h.swing_t < _last_swing_t and h.swing_t < 0.1 and not couched:
		hero_model.call("play", _next_swing)
		_next_swing = "swing_left" if _next_swing == "swing_right" else "swing_right"
	_last_swing_t = h.swing_t
	for e in view.frame_events:
		if e.type == "shot" and e.unit == h:
			hero_model.call("play", "shoot")
		elif e.type == "hit" and e.unit == h and bool(hero_model.call("anim_done")):
			hero_model.call("play", "hit")


func _buzz(ms: int) -> void:
	if _vibrate and ms > 0:
		Input.vibrate_handheld(ms)


## Strzał zza ramienia: puszczenie przycisku strzela tam, gdzie celownik.
## Pomoc w celowaniu: wróg najbliżej środka ekranu w stożku przed kamerą i w zasięgu strzału.
func _assist_target() -> BattleSim.Unit:
	if sim.hero == null or not sim.hero.alive():
		return null
	var cone := deg_to_rad(float(_tp.get("assist_deg", 16.0)))
	var rng_max := float(_tp.get("assist_range", 38.0))
	var fwd := Vector2(hero_cam.look.x, hero_cam.look.z).normalized()
	var best: BattleSim.Unit = null
	var best_s := INF
	for u in sim.units:
		if u.side == BattleSim.PLAYER or not u.alive():
			continue
		var to: Vector2 = u.pos - sim.hero.pos
		var d := to.length()
		if d > rng_max or d < 0.5:
			continue
		var ang := absf(fwd.angle_to(to))
		if ang > cone:
			continue
		var score := ang * 30.0 + d     # bliżej środka i bliżej konia = lepiej
		if score < best_s:
			best_s = score
			best = u
	return best


func _aimed_shot() -> void:
	hero_cam.aiming = false
	if not _fighting() or sim.hero == null or not sim.hero.alive():
		return
	var ok := false
	if sim.has_method("hero_fire_aimed"):
		_aim_to_sim()
		if _lock != null and _lock.alive():
			# strzał prosto w namierzonego wroga
			var to: Vector2 = _lock.pos - sim.hero.pos
			sim.hero_aim_dir = to.normalized()
			if sim.has_method("hero_pitch_to"):
				sim.hero_aim_pitch = float(sim.call("hero_pitch_to", Vector3(_lock.pos.x, field.height_at(_lock.pos) + 1.2 - field.height_at(sim.hero.pos), _lock.pos.y)))
			sim.hero_assist_spread_mult = float(_tp.get("assist_spread_mult", 0.45))
		ok = bool(sim.call("hero_fire_aimed"))
		sim.hero_assist_spread_mult = 1.0
		if not ok:
			EventBus.notify.emit("Broń nienabita", "info")
	else:
		ok = sim.hero_shoot()
		if not ok:
			EventBus.notify.emit("Brak celu w zasięgu pistoletu", "info")
	if ok:
		hero_cam.shake = maxf(hero_cam.shake, 0.2)
		_buzz(int((_tp.get("vibrate_ms", {}) as Dictionary).get("shot", 25)))


## Stan do automatycznego wyboru ataku: jazda konna, kopia, tempo i najbliższy wróg przed bohaterem.
func _auto_attack_state() -> Dictionary:
	var h := sim.hero
	var st := { "mounted": false, "has_lance": false, "speed_ratio": 0.0, "enemy_dist": -1.0, "enemy_dot": 0.0 }
	if h == null:
		return st
	st["mounted"] = h.mounted
	st["has_lance"] = sim.has_method("hero_loadout") and (sim.call("hero_loadout") as Array).has("lance")
	st["speed_ratio"] = h.vel.length() / maxf(h.speed, 0.1) * (1.25 if sim.hero_charge_t > 0.0 else 1.0)
	var aim: Vector2 = sim.hero_aim_dir if sim.hero_aim_dir.length() > 0.01 else Vector2(sin(h.facing), cos(h.facing))
	var best := INF
	for u in sim.units:
		if u.side == h.side or not u.alive() or u.reserve:
			continue
		var rel: Vector2 = u.pos - h.pos
		var d := rel.length()
		if d < best and d > 0.01 and rel.normalized().dot(aim.normalized()) >= 0.0:
			best = d
			st["enemy_dist"] = d
			st["enemy_dot"] = rel.normalized().dot(aim.normalized())
	return st


func _auto_attack_kind() -> String:
	if sim.duelist != null and sim.duelist.riposte_t > 0.0:
		return "sabre"      # po parowaniu przycisk zawsze daje kontrę szablą
	return HeroCombat.auto_attack_kind(_auto_attack_state(), (sim.get("hc") as Dictionary).get("auto_attack", {}) if "hc" in sim else {})


## ATAK (jeden przycisk): kopia w szarży na wroga przed nami, w innych przypadkach szabla.
## side: kierunek machnięcia szabli ("auto" = na przemian lewo/prawo).
func _hero_swing(side: String) -> void:
	if not sim.has_method("hero_swing"):
		sim.hero_power_strike()
		return
	if _auto_attack_kind() == "lance" and sim.has_method("hero_couch_lance"):
		_hero_couch()
		if _sim_couched():
			return
	if _hero_weapon() == "lance" and sim.has_method("hero_set_weapon"):
		sim.call("hero_set_weapon", "saber")
	if side == "auto":
		side = "left" if _swing_alt else "right"
		_swing_alt = not _swing_alt
	_next_swing = { "left": "swing_left", "right": "swing_right", "thrust": "thrust" }[side]
	sim.call("hero_swing", side)


func _hero_couch() -> void:
	if sim.has_method("hero_couch_lance"):
		var on := not _sim_couched()
		sim.call("hero_couch_lance", on)
		if on:
			_lead_charge()
	else:
		sim.hero_charge()


## Opuszczona kopia w pędzie = sygnał do wspólnej szarży: cała jazda rusza z bohaterem,
## słychać okrzyk, a chwila zwolnionego tempa pozwala nacieszyć oko.
func _lead_charge() -> void:
	if sim.hero == null or not sim.hero.alive() or not _fighting():
		return
	var cfg: Dictionary = _tp.get("lead_charge", {})
	if sim.hero.vel.length() < sim.hero.speed * float(cfg.get("min_speed_ratio", 0.5)):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _lead_t < float(cfg.get("cooldown_s", 12.0)):
		return
	var cav := sim.player_squads().filter(func(q): return q.kind == "cav" and q.count_alive() > 0)
	if cav.is_empty():
		return
	_lead_t = now
	sim.set_order("cav", "charge")
	if _allyo != null:
		var n_all := _allyo.combined_charge(sim, _ally_rel, rng)
		if _allyo.wing_units_in_charge() > 0:
			audio.play("thunder", sim.hero.pos, float(_allyo.cfg.get("thunder_db", 4.0)))
			audio.play("wings", sim.hero.pos, 2.0)
		if n_all > cav.size():
			EventBus.notify.emit("Sojusznicza jazda rusza razem z wami!", "good")
	audio.play("shout", sim.hero.pos, 4.0)
	EventBus.notify.emit(str(cfg.get("text", "Jazda, za mną! Szarża!")), "good")
	_slow_left = maxf(_slow_left, float(cfg.get("slowmo_s", 1.2)))
	hero_cam.shake = maxf(hero_cam.shake, 0.3)
	_buzz(60)


func _hero_cycle() -> void:
	if sim.has_method("hero_cycle_weapon"):
		var w := str(sim.call("hero_cycle_weapon"))
		EventBus.notify.emit("W ręku: " + str(WEAPON_NAMES.get(w, w)).to_lower(), "info")


## Przyciski ustawień widoku zza ramienia (menu pauzy).
func _third_settings_buttons() -> Array:
	var vb := UiTheme.make_button("Wibracje: " + ("wł." if _vibrate else "wył."))
	vb.pressed.connect(func():
		_vibrate = not _vibrate
		Settings.set_value("vibration", _vibrate)
		vb.text = "Wibracje: " + ("wł." if _vibrate else "wył."))
	var sb := UiTheme.make_button("Czułość kamery: %.2f×" % _look_mult)
	sb.pressed.connect(func():
		var steps := [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
		var i := 0
		while i < steps.size() and steps[i] <= _look_mult + 0.01:
			i += 1
		_look_mult = steps[i % steps.size()]
		Settings.set_value("look_sens", _look_mult)
		sb.text = "Czułość kamery: %.2f×" % _look_mult)
	return [vb, sb]


# --- oblężenie (logic/SiegeRules.gd, scenes/battle/SiegeLayout.gd) ---

## Konfiguracja bitwy pod murami: osobny wariant terenu (gładkie pole), wróg nie rusza sam
## (atakiem lub obroną kieruje SiegeRules).
func _siege_cfg(b: Dictionary) -> Dictionary:
	var out := b.duplicate(true)
	out.terrain["siege"] = DataDB.sieges.get("terrain", out.terrain.steppe).duplicate()
	# twierdze górskie mają własny teren (wzgórza, urwiska): data/sieges.json -> fortresses.<id>.terrain
	out.terrain["siege"].merge(SiegeRules.fortress(String(ctx.siege.get("loc_id", ""))).get("terrain", {}), true)
	out.enemy_ai.advance_delay = 1.0e9
	var fbt: Dictionary = DataDB.sieges.get("battle", {}).get("field_by_type", {}).get(String(ctx.siege.get("type", "town")), {})
	for k in fbt:
		out.field[k] = fbt[k]
	return out


## Plan murów, domy jako przeszkody, mury do pola (albo własny prosty renderer) i wystrój.
func _siege_prepare() -> void:
	siege_layout = SiegeLayout.build(ctx.siege, DataDB.sieges, rng)
	for h in siege_layout.houses:
		field.obstacles.append(h)
	var own_render := not field.has_method("add_walls")
	if not own_render:
		field.add_walls(siege_layout.walls)
	siege_deco = SiegeLayout.new()
	add_child(siege_deco)
	siege_deco.decorate(field, siege_layout, own_render)
	add_child(siege_deco.make_hud())


func _siege_start() -> void:
	var bid := SiegeInside.breach_wall_id(siege_layout) if bool(ctx.siege.get("breach", false)) else -1
	var walk := SiegeWalk.new(siege_layout, DataDB.sieges.get("battle", {}), bid)
	siege_deco.add_walk(field, walk, String(siege_layout.kind) == "stone")
	field.walk = walk
	if sim.has_method("set_walls"):
		var all: Array = []
		if "walls" in field:
			for w in field.walls:
				if not siege_layout.walls.has(w):
					all.append(w)
		all.append_array(siege_layout.walls)
		all.append_array(walk.barriers)
		sim.set_walls(all)
		sim.terrain.walk = walk
	siege_rules = SiegeRules.new()
	siege_rules.setup(sim, siege_layout, ctx.siege, DataDB.sieges)
	if bool(ctx.siege.get("breach", false)):    # podkop wybuchł: wyłom w murze od początku bitwy
		if bid >= 0:
			sim.break_wall(bid)
			EventBus.notify.emit("Wróg wysadził mur w podkopie! Bronić wyłomu!", "bad")
	var attack := String(ctx.siege.get("attacker", "player")) == "player"
	EventBus.notify.emit("Wyważcie bramę albo wejdźcie po drabinach i utrzymajcie plac z chorągwią!" if attack
		else "Wróg idzie na mury! Brońcie bramy, drabin i placu z chorągwią.", "warn")


## Nocny wypad: obóz z machinami do spalenia (scenes/battle/SortieCamp.gd).
func _sortie_start() -> void:
	sortie = SortieCamp.new()
	add_child(sortie)
	sortie.setup(field, sim, ctx.sortie, SiegeInside.cfg().get("sortie", {}), rng)
	add_child(sortie.hud_node())
	EventBus.notify.emit("Wypad! Podpalcie machiny oblężnicze, potem wracajcie do bramy.", "warn")


func _siege_update() -> void:
	var attack := String(ctx.siege.get("attacker", "player")) == "player"
	for e in siege_rules.events:
		if e.type == "gate_broken":
			EventBus.notify.emit("Brama wyważona! Droga do miasta stoi otworem." if attack else "Wróg wyważył bramę!", "good" if attack else "bad")
			_shake = maxf(_shake, 0.8)
	siege_rules.events.clear()
	var pf := DataDB.get_faction(GameState.player_faction if ctx.source == "map" else "rp")
	var ef := DataDB.get_faction(ctx.get("enemy_faction", "bandy"))
	siege_deco.update_state(siege_rules, attack, [[Color(pf.get("color", "#b8202e"))], [Color(ef.get("color", "#4a4a4a"))]])
