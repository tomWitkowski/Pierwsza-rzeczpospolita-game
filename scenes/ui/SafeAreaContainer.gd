class_name SafeAreaContainer
extends MarginContainer
## Kontener pełnoekranowy, który odsuwa zawartość od wycięcia (notch)
## i zaokrągleń ekranu, korzystając z DisplayServer.get_display_safe_area().

@export var extra_margin := 16


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_update)
	_update()


func _update() -> void:
	var m := Vector4i(extra_margin, extra_margin, extra_margin, extra_margin)  # l, t, r, b
	if OS.has_feature("mobile"):
		var screen := DisplayServer.screen_get_size()
		var safe := DisplayServer.get_display_safe_area()
		var vp := get_viewport_rect().size
		if screen.x > 0 and screen.y > 0:
			var sx := vp.x / screen.x
			var sy := vp.y / screen.y
			m.x += int(safe.position.x * sx)
			m.y += int(safe.position.y * sy)
			m.z += int((screen.x - safe.end.x) * sx)
			m.w += int((screen.y - safe.end.y) * sy)
	add_theme_constant_override("margin_left", m.x)
	add_theme_constant_override("margin_top", m.y)
	add_theme_constant_override("margin_right", m.z)
	add_theme_constant_override("margin_bottom", m.w)
