class_name ModalLayer
extends CanvasLayer
## Baza okien modalnych: przyciemnienie, ozdobna karta, animacja otwarcia/zamknięcia.
## Treść buduje się w `body` (VBoxContainer wewnątrz karty).

var dim: ColorRect
var card: OrnatePanel
var body: VBoxContainer
var _tween: Tween
var _page: ScrollContainer
var _saved_scroll: Array = []
var _saved_page := 0
var _scroll_i := 0
var _skip_save := false


func _init() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("modal")


func _ready() -> void:
	dim = ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.02, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.theme = UiTheme.shared()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	card = OrnatePanel.new()
	card.custom_minimum_size = Vector2(900, 0)
	center.add_child(card)
	# cała treść okna przewija się palcem, gdy nie mieści się na ekranie
	_page = UiTheme.make_scroll()
	card.add_child(_page)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(body)
	body.resized.connect(_fit_page)
	get_viewport().size_changed.connect(_fit_page)
	hide()


## Wysokość przewijanej strony: tyle, ile treść, ale nie więcej niż ekran.
func _fit_page() -> void:
	if _page == null:
		return
	var vh := get_viewport().get_visible_rect().size.y
	var want := body.get_combined_minimum_size().y
	_page.custom_minimum_size.y = minf(want, vh - 120.0)


## Przebudowa treści zachowuje miejsce przewinięcia (np. po przydzieleniu żołnierza
## lista nie skacze na górę). Nowe otwarcie okna albo forget_scroll() zaczyna od góry.
func clear_body() -> void:
	_saved_scroll = []
	_saved_page = 0
	_scroll_i = 0
	if visible and not _skip_save:
		for sc in body.find_children("*", "ScrollContainer", true, false):
			_saved_scroll.append((sc as ScrollContainer).scroll_vertical)
		_saved_page = _page.scroll_vertical if _page != null else 0
	_skip_save = false
	if _saved_page > 0:
		_restore_page.call_deferred()
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()


func forget_scroll() -> void:
	_saved_scroll = []
	_saved_page = 0
	_skip_save = true


func _restore_scroll(sc: ScrollContainer, v: int) -> void:
	await get_tree().process_frame     # lista musi najpierw policzyć swoją wysokość
	if is_instance_valid(sc):
		sc.scroll_vertical = v


func _restore_page() -> void:
	var v := _saved_page
	await get_tree().process_frame
	await get_tree().process_frame
	if _page != null and v > 0:
		_page.scroll_vertical = v


func open_anim() -> void:
	if not visible:
		_skip_save = false
		if _page != null:
			_page.scroll_vertical = 0
	show()
	if _tween:
		_tween.kill()
	dim.modulate.a = 0.0
	card.modulate.a = 0.0
	card.scale = Vector2(0.95, 0.95)
	await get_tree().process_frame
	card.pivot_offset = card.size * 0.5
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(dim, "modulate:a", 1.0, 0.22)
	_tween.tween_property(card, "modulate:a", 1.0, 0.22)
	_tween.tween_property(card, "scale", Vector2.ONE, 0.28)


func close() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(dim, "modulate:a", 0.0, 0.18)
	_tween.tween_property(card, "modulate:a", 0.0, 0.18)
	_tween.tween_property(card, "scale", Vector2(0.96, 0.96), 0.18)
	_tween.chain().tween_callback(hide)


# --- pomocnicze elementy treści ---

func header(kicker: String, title: String, title_size := 56) -> void:
	var k := UiTheme.label(kicker.to_upper(), 21, UiTheme.GOLD)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(k)
	var t := UiTheme.title_label(title, title_size)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var orn := Ornament.new()
	orn.custom_minimum_size = Vector2(420, 20)
	orn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(orn)


func text(t: String, size := 24, color := UiTheme.PARCHMENT_DIM, center := true) -> Label:
	var l := UiTheme.label(t, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(l)
	return l


## Pozioma lista przycisków rozciągniętych na całą szerokość.
func button_row(buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	body.add_child(row)
	return row


## Przewijana lista o stałej wysokości (palcem da się przewijać).
func scroll_list(height: float) -> VBoxContainer:
	var sc := UiTheme.make_scroll(height)
	body.add_child(sc)
	if _scroll_i < _saved_scroll.size() and int(_saved_scroll[_scroll_i]) > 0:
		_restore_scroll.call_deferred(sc, int(_saved_scroll[_scroll_i]))
	_scroll_i += 1
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)
	return list


## Wiersz listy: tło z cienką ramką; zwraca HBox na zawartość.
static func list_row() -> Array:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS    # nie blokuj przeciągania listy
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK_SOFT, 0.85)
	sb.border_color = Color(UiTheme.GOLD, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	return [panel, row]


static func unit_info_column(unit: Dictionary, extra := "") -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", -2)
	var name := UiTheme.label(unit.get("name", "?"), 28)
	name.add_theme_font_override("font", UiTheme.bold_font())
	col.add_child(name)
	col.add_child(UiTheme.label(unit_summary(unit) + extra, 20, UiTheme.PARCHMENT_DIM))
	return col


static func unit_summary(u: Dictionary) -> String:
	var kind := "jazda" if u.get("mounted", false) else "piechota"
	if float(u.get("range", 0)) > 3.0:
		kind += ", strzelcy"
	var tiers := ["", "I", "II", "III"]
	return "%s · %s · atak %d · obrona %d · żołd %d zł/tydz." % [
		tiers[clampi(int(u.get("tier", 1)), 0, 3)], kind, int(u.attack), int(u.defense), int(u.weekly_wage)]
