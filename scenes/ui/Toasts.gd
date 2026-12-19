class_name Toasts
extends CanvasLayer
## Komunikaty dla gracza (żołd, głód, dezercje, odmowy) wysuwane u góry ekranu.

const COLORS := { "info": UiTheme.PARCHMENT, "good": Color("b9dc8a"), "warn": Color("f2c15a"), "bad": Color("f08a7a") }
const SHOW_TIME := 2.6
const MAX_VISIBLE := 3

var _box: VBoxContainer
var top_margin := 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var safe := SafeAreaContainer.new()
	safe.theme = UiTheme.shared()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 8)
	_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	safe.add_child(_box)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = top_margin
	_box.add_child(spacer)
	EventBus.notify.connect(show_toast)


func show_toast(text: String, kind := "info") -> void:
	if _box.get_child_count() > MAX_VISIBLE:
		_box.get_child(1).queue_free()
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK, 0.9)
	sb.border_color = COLORS.get(kind, UiTheme.GOLD)
	sb.border_width_left = 6
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 10
	p.add_theme_stylebox_override("panel", sb)
	var l := UiTheme.label(text, 25, COLORS.get(kind, UiTheme.PARCHMENT))
	p.add_child(l)
	_box.add_child(p)
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(SHOW_TIME)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)
