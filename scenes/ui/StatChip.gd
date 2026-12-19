class_name StatChip
extends HBoxContainer
## Ikona + wartość, np. monety i liczba złotych.

var icon_name := "coin"
var icon_color := UiTheme.GOLD
var value: Label
var _icon: Control


func _init(p_icon: String = "coin", p_color: Color = UiTheme.GOLD) -> void:
	icon_name = p_icon
	icon_color = p_color
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon = Control.new()
	_icon.custom_minimum_size = Vector2(38, 38)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.draw.connect(func(): Icons.draw(_icon, icon_name, _icon.size * 0.5, 36, icon_color))
	add_child(_icon)
	value = UiTheme.label("", 30)
	value.add_theme_font_override("font", UiTheme.bold_font())
	add_child(value)


func set_value(text: String) -> void:
	value.text = text


func set_icon(name: String) -> void:
	if name != icon_name:
		icon_name = name
		_icon.queue_redraw()
