extends Control
## Menu główne. Układ budowany w kodzie, żeby .tscn był minimalny.

var _continue_btn: Button
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("1e0f0c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var banner := BannerDrawing.new()
	banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)

	var safe := SafeAreaContainer.new()
	add_child(safe)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	safe.add_child(row)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	col.custom_minimum_size.x = 520
	row.add_child(col)
	row.add_child(_spacer_h(60))

	var title := Label.new()
	title.text = "Pod Chorągwią"
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Rzeczpospolita, Anno Domini 1648"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(subtitle)

	col.add_child(_spacer(24))

	_continue_btn = UiTheme.make_button("Kontynuuj")
	_continue_btn.pressed.connect(_on_continue)
	col.add_child(_continue_btn)

	var new_btn := UiTheme.make_button("Nowa gra")
	new_btn.pressed.connect(_on_new_game)
	col.add_child(new_btn)

	var settings_btn := UiTheme.make_button("Ustawienia")
	settings_btn.disabled = true  # M5
	col.add_child(settings_btn)

	var quit_btn := UiTheme.make_button("Wyjdź")
	quit_btn.pressed.connect(func(): get_tree().quit())
	col.add_child(quit_btn)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 22)
	_status.modulate = Color(1, 1, 1, 0.6)
	_status.text = "wersja %s" % ProjectSettings.get_setting("application/config/version")
	if not DataDB.errors.is_empty():
		_status.text = "Błąd danych: " + DataDB.errors[0]
		_status.modulate = Color(1, 0.5, 0.5)
	col.add_child(_status)

	_continue_btn.disabled = SaveSystem.latest_slot() == ""
	(new_btn if _continue_btn.disabled else _continue_btn).grab_focus.call_deferred()


func _on_new_game() -> void:
	GameState.new_game()
	Router.go(Router.WORLD_MAP)


func _on_continue() -> void:
	if SaveSystem.load_game(SaveSystem.latest_slot()):
		Router.go(Router.WORLD_MAP)


static func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


static func _spacer_h(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = w
	return c
