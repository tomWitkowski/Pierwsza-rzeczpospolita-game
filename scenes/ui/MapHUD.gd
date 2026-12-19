class_name MapHUD
extends CanvasLayer
## Pasek stanu mapy (data, złoto, prowiant, ludzie) i przyciski.

signal menu_pressed
signal center_pressed

var _date: Label
var _gold: Label
var _food: Label
var _men: Label
var _status: Label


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
	top.add_theme_constant_override("separation", 12)
	root.add_child(top)

	var panel := PanelContainer.new()
	top.add_child(panel)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 28)
	panel.add_child(stats)
	_date = _stat(stats)
	_gold = _stat(stats)
	_food = _stat(stats)
	_men = _stat(stats)

	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fill)

	var center := UiTheme.make_button("Do oddziału")
	center.pressed.connect(func(): center_pressed.emit())
	top.add_child(center)
	var menu := UiTheme.make_button("Menu")
	menu.pressed.connect(func(): menu_pressed.emit())
	top.add_child(menu)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_constant_override("outline_size", 10)
	_status.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.04))
	root.add_child(_status)
	refresh()


func _stat(parent: Control) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 26)
	parent.add_child(l)
	return l


func refresh() -> void:
	_date.text = MapClock.format(GameState.day, GameState.hours)
	_gold.text = "Złoto: %d" % GameState.gold
	_food.text = "Prowiant: %d" % int(GameState.food)
	_men.text = "Ludzie: %d" % GameState.party_size()


func set_status(text: String) -> void:
	_status.text = text
