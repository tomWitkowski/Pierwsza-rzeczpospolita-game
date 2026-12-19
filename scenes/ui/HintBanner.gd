class_name HintBanner
extends CanvasLayer
## Karta z jednorazową podpowiedzią (logic/Hints.gd). Dodaj do sceny, a sama
## nasłuchuje EventBus.hint_trigger i location_entered. Zamyka się przyciskiem.

const AUTO_HIDE := 14.0

var _safe: SafeAreaContainer
var _card: PanelContainer
var _title: Label
var _text: Label
var _queue: Array = []
var _current: Array = []
var _left := 0.0


var at_top := false


func _ready() -> void:
	layer = 19
	process_mode = Node.PROCESS_MODE_ALWAYS
	_safe = SafeAreaContainer.new()
	_safe.theme = UiTheme.shared()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	_card = PanelContainer.new()
	_card.visible = false
	_card.custom_minimum_size = Vector2(760, 0)
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# w bitwie u góry, żeby nie zasłaniać przycisków akcji w prawym dolnym rogu
	_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if at_top else Control.SIZE_SHRINK_END
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK, 0.94)
	sb.border_color = UiTheme.GOLD
	sb.set_border_width_all(2)
	sb.border_width_left = 8
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	_card.add_theme_stylebox_override("panel", sb)
	_safe.add_child(_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var kicker := UiTheme.label("PODPOWIEDŹ", 18, UiTheme.GOLD)
	col.add_child(kicker)
	_title = UiTheme.title_label("", 28)
	col.add_child(_title)
	_text = UiTheme.label("", 23, UiTheme.PARCHMENT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	var close := UiTheme.make_button("Jasne", 120, true)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(dismiss)
	row.add_child(close)
	EventBus.hint_trigger.connect(trigger)
	EventBus.location_entered.connect(func(_id: String): trigger("town"))


## Pokazuje podpowiedź o danym id, jeśli włączone i jeszcze nie widziana.
func trigger(id: String) -> void:
	var h := Hints.take(id)
	if h.is_empty():
		return
	_queue.append(h)
	if _current.is_empty():
		_next()


## Baner chowa się, gdy otwarte jest okno modalne (nie zasłania przycisków), a licznik stoi.
func _process(delta: float) -> void:
	if _current.is_empty():
		return
	var blocked := false
	for m in get_tree().get_nodes_in_group("modal"):
		if m != self and m is CanvasLayer and m.visible:
			blocked = true
			break
	_card.visible = not blocked
	if not blocked:
		_left -= delta
		if _left <= 0.0:
			dismiss()


func _next() -> void:
	if _queue.is_empty():
		_current = []
		_card.visible = false
		return
	_current = _queue.pop_front()
	_title.text = _current[0]
	_text.text = _current[1]
	_left = AUTO_HIDE
	_card.visible = true


func dismiss() -> void:
	_current = []
	_card.visible = false
	_next()
