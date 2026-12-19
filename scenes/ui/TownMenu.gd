class_name TownMenu
extends CanvasLayer
## Menu miasta. W M1 tylko nazwa i wyjście; werbunek, karczma i targ dochodzą w M2.

signal leave_pressed

var _title: Label
var _info: Label


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.theme = UiTheme.shared()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	panel.add_child(col)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 52)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_info)
	var leave := UiTheme.make_button("Wyrusz w drogę")
	leave.pressed.connect(func(): leave_pressed.emit())
	col.add_child(leave)
	hide()


const TYPE_NAMES := { "city": "Miasto", "town": "Miasteczko", "fort": "Twierdza", "village": "Wieś" }


func open(location_id: String) -> void:
	var loc := DataDB.get_location(location_id)
	_title.text = loc.get("name", "?")
	_info.text = "%s · %s\nWerbunek, karczma i targ będą dostępne wkrótce." % [
		TYPE_NAMES.get(loc.get("type", ""), ""),
		DataDB.get_faction(loc.get("faction", "")).get("name", "")]
	show()
