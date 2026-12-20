class_name LordsScreen
extends ModalLayer
## Dostojnicy: znani wodzowie, ich cechy, stosunek do gracza i to, co o nim pamiętają.
## Jeńców gracza można stąd wezwać na rozmowę.

signal closed

var _dialog: PrisonerDialog


func open() -> void:
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _build() -> void:
	clear_body()
	header("Znani wodzowie", "Dostojnicy", 48)
	var ids := Lords.known()
	var list := scroll_list(400)
	if ids.is_empty():
		list.add_child(text("Nie znasz jeszcze żadnego wodza z imienia. Spotkasz ich na szlaku, na czele własnych chorągwi.", 22, UiTheme.PARCHMENT_DIM))
	for id in ids:
		var ld := Lords.def(id)
		var st := Lords.state(id)
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var nm := UiTheme.label("%s · %s" % [ld.name, ld.title], 24, DataDB.faction_color(String(ld.faction)).lightened(0.35))
		nm.add_theme_font_override("font", UiTheme.bold_font())
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(nm)
		var status := ""
		if not bool(st.alive):
			status = " · poległ"
		elif String(st.captive_of) == "player":
			status = " · twój jeniec"
		elif String(st.captive_of) != "":
			status = " · w niewoli władz"
		var l2 := UiTheme.label("%s · %s · sława %d · stosunek: %s (%+d)%s" % [
			DataDB.get_faction(String(ld.faction)).get("name", ""), ", ".join(PackedStringArray(Lords.trait_names(id))),
			int(st.renown), Lords.relation_text(int(st.relation)), int(st.relation), status], 18, UiTheme.PARCHMENT_DIM)
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l2)
		var bio := UiTheme.label(String(ld.bio), 18, UiTheme.PARCHMENT_DIM)
		bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(bio)
		for m in Lords.memory_lines(id, 3):
			var ml := UiTheme.label("• " + String(m), 18, UiTheme.GOLD)
			ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(ml)
		pr[1].add_child(col)
		if String(st.captive_of) == "player" and bool(st.alive):
			var talk := UiTheme.make_button("Rozmowa")
			var lid: String = id
			talk.pressed.connect(func():
				if _dialog == null:
					_dialog = PrisonerDialog.new()
					add_child(_dialog)
					_dialog.finished.connect(_build)
				_dialog.open_prisoner(lid))
			pr[1].add_child(talk)
	var back := UiTheme.make_button("Zamknij", 0, true)
	back.pressed.connect(close)
	button_row([back])
