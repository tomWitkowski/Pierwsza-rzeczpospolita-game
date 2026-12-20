class_name MapHUD
extends CanvasLayer
## HUD mapy: panel z datą i porą dnia, złotem, prowiantem i ludźmi;
## okrągłe przyciski (do oddziału, menu); pasek stanu na dole.

signal menu_pressed
signal center_pressed
signal party_pressed
signal hero_pressed
signal ambush_pressed
var _ambush_btn: EpicButton

var _day: Label
var _time: Label
var _time_icon: StatChip
var _gold: StatChip
var _food: StatChip
var _men: StatChip
var _morale: StatChip
var _status: Label
var _status_panel: PanelContainer
var _last_status := ""


func _ready() -> void:
	var safe := SafeAreaContainer.new()
	safe.theme = UiTheme.shared()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(root)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)

	var panel := OrnatePanel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.shared().get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.content_margin_left = 24
	sb.content_margin_right = 26
	panel.add_theme_stylebox_override("panel", sb)
	top.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	panel.add_child(row)

	_time_icon = StatChip.new("sun", UiTheme.GOLD)
	_time_icon.value.queue_free()
	row.add_child(_time_icon)
	var date_col := VBoxContainer.new()
	date_col.add_theme_constant_override("separation", -6)
	row.add_child(date_col)
	_day = UiTheme.title_label("", 28)
	date_col.add_child(_day)
	_time = UiTheme.label("", 21, UiTheme.PARCHMENT_DIM)
	date_col.add_child(_time)

	row.add_child(_vsep())
	_gold = StatChip.new("coin", UiTheme.GOLD)
	row.add_child(_gold)
	_food = StatChip.new("bread", Color("d9a466"))
	row.add_child(_food)
	_men = StatChip.new("men", UiTheme.PARCHMENT)
	row.add_child(_men)
	_morale = StatChip.new("flag", UiTheme.PARCHMENT)
	row.add_child(_morale)

	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fill)

	var hero_btn := IconButton.new()
	hero_btn.icon_name = "star"
	hero_btn.pressed.connect(func(): hero_pressed.emit())
	top.add_child(hero_btn)
	var party_btn := IconButton.new()
	party_btn.icon_name = "men"
	party_btn.pressed.connect(func(): party_pressed.emit())
	top.add_child(party_btn)
	var menu := IconButton.new()
	menu.icon_name = "menu"
	menu.pressed.connect(func(): menu_pressed.emit())
	top.add_child(menu)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	_status_panel = PanelContainer.new()
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(UiTheme.INK, 0.78)
	pill.border_color = Color(UiTheme.GOLD, 0.6)
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(40)
	pill.content_margin_left = 36
	pill.content_margin_right = 36
	pill.content_margin_top = 8
	pill.content_margin_bottom = 10
	_status_panel.add_theme_stylebox_override("panel", pill)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	var bl := HBoxContainer.new()
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ambush_btn = UiTheme.make_button("Zasadzka")
	_ambush_btn.icon_name = "tent"
	_ambush_btn.visible = false
	_ambush_btn.pressed.connect(func(): ambush_pressed.emit())
	bl.add_child(_ambush_btn)
	bottom.add_child(bl)
	bottom.add_child(_status_panel)
	# "wróć do oddziału" rzadko potrzebny: przycisk w prawym dolnym rogu
	var br := HBoxContainer.new()
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.alignment = BoxContainer.ALIGNMENT_END
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(br)
	var center := IconButton.new()
	center.icon_name = "target"
	center.pressed.connect(func(): center_pressed.emit())
	br.add_child(center)
	_status = UiTheme.label("", 26)
	_status_panel.add_child(_status)
	refresh()


func _vsep() -> Control:
	var c := ColorRect.new()
	c.color = Color(UiTheme.GOLD, 0.35)
	c.custom_minimum_size = Vector2(2, 44)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func refresh() -> void:
	_day.text = "Dzień %d" % GameState.day
	var h := int(GameState.hours)
	var pay := GameState.days_to_payday()
	_time.text = "%02d:00 · %s" % [h, _part_of_day(h)]
	if pay <= 3:
		_time.text += " · żołd %s" % ("jutro" if pay <= 1 else "za %d dni" % pay)
	_time_icon.set_icon("sun" if h >= 5 and h < 20 else "moon")
	_gold.set_value(str(GameState.gold))
	_food.set_value(str(int(GameState.food)))
	_men.set_value("%d/%d" % [GameState.party_size(), GameState.party_limit()])
	_morale.set_value(str(GameState.morale))
	var low := GameState.morale < int(DataDB.economy().get("desertion_morale_threshold", 30))
	_morale.value.add_theme_color_override("font_color", Color("f08a7a") if low else UiTheme.PARCHMENT)
	var hungry := GameState.days_of_food() <= 1
	_food.value.add_theme_color_override("font_color", Color("f08a7a") if hungry else UiTheme.PARCHMENT)


static func _part_of_day(h: int) -> String:
	if h < 5:
		return "noc"
	if h < 9:
		return "świt"
	if h < 17:
		return "dzień"
	if h < 21:
		return "zmierzch"
	return "noc"


## Przycisk zasadzki: widoczny w lesie (albo gdy już się ukrywamy).
func set_ambush(available: bool, hidden: bool) -> void:
	_ambush_btn.visible = available or hidden
	_ambush_btn.text = "Wyjdź z ukrycia" if hidden else "Zasadzka"


func set_status(text: String) -> void:
	if text == _last_status:
		return
	_last_status = text
	_status.text = text
	_status_panel.modulate.a = 0.0
	create_tween().tween_property(_status_panel, "modulate:a", 1.0, 0.25)
