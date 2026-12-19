class_name TownMenu
extends CanvasLayer
## Menu miasta: karta z nazwą, frakcją i kafelkami usług. W M1 usługi są
## zapowiedziane (werbunek, karczma, targ, odpoczynek dochodzą w M2).

signal leave_pressed

const TYPE_NAMES := { "city": "Miasto", "town": "Miasteczko", "fort": "Twierdza", "village": "Wieś" }

var _dim: ColorRect
var _card: OrnatePanel
var _title: Label
var _kicker: Label
var _blurb: Label
var _tween: Tween


func _ready() -> void:
	layer = 5
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.02, 0.02, 0.6)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)

	var center := CenterContainer.new()
	center.theme = UiTheme.shared()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_card = OrnatePanel.new()
	_card.custom_minimum_size = Vector2(800, 0)
	center.add_child(_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_card.add_child(col)
	_kicker = UiTheme.label("", 22, UiTheme.GOLD)
	_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_kicker)
	_title = UiTheme.title_label("", 64)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var orn := Ornament.new()
	orn.custom_minimum_size = Vector2(420, 22)
	orn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(orn)
	_blurb = UiTheme.label("", 24, UiTheme.PARCHMENT_DIM)
	_blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_blurb)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	for item in [["Werbunek", "helmet"], ["Karczma", "mug"], ["Targ", "scales"], ["Odpoczynek", "tent"]]:
		var b := UiTheme.make_button(item[0])
		b.icon_name = item[1]
		b.subtitle = "wkrótce"
		b.align_left = true
		b.disabled = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 104
		grid.add_child(b)

	var leave := UiTheme.make_button("Wyrusz w drogę", 0, true)
	leave.icon_name = "march"
	leave.pressed.connect(func(): leave_pressed.emit())
	col.add_child(leave)
	hide()


func open(location_id: String) -> void:
	var loc := DataDB.get_location(location_id)
	var faction := DataDB.get_faction(loc.get("faction", ""))
	_title.text = loc.get("name", "?")
	_kicker.text = ("%s · %s" % [TYPE_NAMES.get(loc.get("type", ""), ""), faction.get("name", "")]).to_upper()
	_card.accent = DataDB.faction_color(loc.get("faction", ""))
	_card.queue_redraw()
	_blurb.text = "Oddział rozbił obóz pod miastem. Ludzie odpoczywają przy ogniskach."
	show()
	if _tween:
		_tween.kill()
	_dim.modulate.a = 0.0
	_card.modulate.a = 0.0
	_card.pivot_offset = _card.size * 0.5
	_card.scale = Vector2(0.94, 0.94)
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_dim, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_card, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_card, "scale", Vector2.ONE, 0.3)


func close() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_dim, "modulate:a", 0.0, 0.2)
	_tween.tween_property(_card, "modulate:a", 0.0, 0.2)
	_tween.tween_property(_card, "scale", Vector2(0.96, 0.96), 0.2)
	_tween.chain().tween_callback(hide)
