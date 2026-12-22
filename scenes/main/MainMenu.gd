extends Control
## Menu główne: przelot nad mapą w tle, przyciemnienie z lewej, iskry,
## tytuł z ornamentem i przyciski wjeżdżające po kolei.

var _continue_btn: EpicButton
var _animated: Array[Control] = []


func _ready() -> void:
	Music.play_map()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.shared()
	add_child(MenuBackdrop.new())

	# przyciemnienie: od lewej (pod menu) i winieta góra/dół
	var left := TextureRect.new()
	left.texture = UiTheme.gradient_texture(
		[Color(0.04, 0.02, 0.02, 0.92), Color(0.05, 0.03, 0.02, 0.75), Color(0, 0, 0, 0)],
		[0.0, 0.42, 0.78], true)
	left.stretch_mode = TextureRect.STRETCH_SCALE
	left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	var vignette := TextureRect.new()
	vignette.texture = UiTheme.gradient_texture(
		[Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.7)],
		[0.0, 0.22, 0.7, 1.0])
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	add_child(_embers())

	var safe := SafeAreaContainer.new()
	safe.extra_margin = 24
	add_child(safe)
	var row := HBoxContainer.new()
	safe.add_child(row)
	var pad := Control.new()
	pad.custom_minimum_size.x = 56
	row.add_child(pad)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size.x = 560
	row.add_child(col)

	var kicker := UiTheme.label("RZECZPOSPOLITA  ·  ANNO DOMINI 1648", 22, UiTheme.GOLD)
	kicker.add_theme_font_override("font", UiTheme.title_font())
	col.add_child(kicker)
	_animated.append(kicker)

	var title := UiTheme.title_label("Pod Chorągwią", 72)
	col.add_child(title)
	_animated.append(title)

	var orn := Ornament.new()
	orn.custom_minimum_size = Vector2(540, 24)
	col.add_child(orn)
	_animated.append(orn)

	var tagline := UiTheme.label("Ogień na Ukrainie. Szabla w dłoni. Twoja chorągiew.", 24, UiTheme.PARCHMENT_DIM)
	col.add_child(tagline)
	_animated.append(tagline)

	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	col.add_child(gap)

	var has_save := SaveSystem.latest_slot() != ""
	_continue_btn = _menu_button(col, "Kontynuuj", has_save)
	_continue_btn.disabled = not has_save
	_continue_btn.pressed.connect(_on_continue)
	var new_btn := _menu_button(col, "Nowa gra", not has_save)
	new_btn.pressed.connect(_on_new_game)
	var skirmish := _menu_button(col, "Potyczka próbna", false)
	skirmish.pressed.connect(func():
		GameState.pending_battle = {}
		Router.go(Router.BATTLE))
	var mrow := HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_CENTER
	mrow.add_theme_constant_override("separation", 10)
	col.add_child(mrow)
	var menu := GameMenu.new()
	add_child(menu)
	var load_btn := UiTheme.make_button("Wczytaj", 225)
	load_btn.disabled = not has_save
	load_btn.pressed.connect(func(): menu.open("load", false))
	mrow.add_child(load_btn)
	var set_btn := UiTheme.make_button("Ustawienia", 225)
	set_btn.pressed.connect(func(): menu.open("settings", false))
	mrow.add_child(set_btn)
	var codex_btn := UiTheme.make_button("Księga", 225)
	var codex := CodexScreen.new()
	add_child(codex)
	codex_btn.pressed.connect(func(): codex.open())
	mrow.add_child(codex_btn)
	var quit_btn := _menu_button(col, "Wyjdź", false)
	quit_btn.pressed.connect(func(): get_tree().quit())

	var version := UiTheme.label("wersja %s" % ProjectSettings.get_setting("application/config/version"), 20, Color(UiTheme.PARCHMENT_DIM, 0.7))
	if not DataDB.errors.is_empty():
		version.text = "Błąd danych: " + DataDB.errors[0]
		version.add_theme_color_override("font_color", Color(1, 0.5, 0.5))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	version.position -= Vector2(28, 18)
	add_child(version)

	(new_btn if _continue_btn.disabled else _continue_btn).grab_focus.call_deferred()
	_play_intro.call_deferred()


func _menu_button(parent: Control, text: String, primary: bool) -> EpicButton:
	var b := UiTheme.make_button(text, 460, primary)
	b.align_left = true
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size = Vector2(460, 88)
	parent.add_child(b)
	_animated.append(b)
	return b


func _play_intro() -> void:
	var tw := create_tween().set_parallel()
	for i in _animated.size():
		var c := _animated[i]
		c.modulate.a = 0.0
		var to := c.position
		c.position.x -= 40
		tw.tween_property(c, "modulate:a", 1.0, 0.6).set_delay(0.25 + i * 0.07)
		tw.tween_property(c, "position:x", to.x, 0.7).set_delay(0.25 + i * 0.07) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _embers() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 10)
	p.position = Vector2(640, 760)
	p.direction = Vector2(0.15, -1)
	p.spread = 18
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 22
	p.initial_velocity_max = 60
	p.scale_amount_min = 1.5
	p.scale_amount_max = 5.0
	p.angular_velocity_min = -40
	p.angular_velocity_max = 40
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.75, 0.35, 0), Color(1, 0.7, 0.3, 0.9), Color(1, 0.45, 0.2, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	p.color_ramp = g
	return p


func _on_new_game() -> void:
	GameState.new_game()
	Router.go(Router.WORLD_MAP)


func _on_continue() -> void:
	if SaveSystem.load_game(SaveSystem.latest_slot()):
		Router.go(Router.WORLD_MAP)
