class_name SurpriseBanner
extends CanvasLayer
## Baner na początku bitwy z zasadzką lub zaskoczeniem: karta u góry ekranu, gaśnie po kilku sekundach.


func show_banner(title: String, sub: String, bad: bool, seconds := 6.0) -> void:
	layer = 20
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK, 0.88)
	sb.border_color = Color("e0584a") if bad else Color("b9dc8a")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var t := UiTheme.label(title, 48)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color("f08a7a") if bad else Color("b9dc8a"))
	box.add_child(t)
	var s := UiTheme.label(sub, 24)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(s)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.4)
	tw.tween_interval(seconds)
	tw.tween_property(panel, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)
