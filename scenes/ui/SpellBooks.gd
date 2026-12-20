class_name SpellBooks
extends RefCounted
## Sekcja "księgarz i zielarz" w zbrojowni miasta: księgi czarów bohatera (data/spells.json,
## "books"). Zakup uczy czaru od razu; czar można też zdobyć umiejętnością (gałąź Tajemne sztuki).


## Dopisuje do listy wiersze ksiąg dostępnych w miejscu danego typu. on_done(err, ok_text) po zakupie.
static func add_rows(list: VBoxContainer, location_type: String, on_done: Callable) -> void:
	var books: Dictionary = Spells.load_data().get("books", {})
	var texts: Dictionary = books.get("texts", {})
	var any := false
	for id in Spells.load_data().get("hero_spells", {}):
		if not Spells.book_available(String(id), location_type):
			continue
		if not any:
			any = true
			var hdr := UiTheme.label(String(texts.get("header", "Księgi")), 24, UiTheme.GOLD)
			hdr.add_theme_font_override("font", UiTheme.bold_font())
			list.add_child(hdr)
		var sp: Dictionary = Spells.hero_spell(String(id))
		var bk: Dictionary = books[id]
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var nm := UiTheme.label("%s — %s" % [sp.get("name", id), bk.get("title", "")], 22, UiTheme.PARCHMENT)
		nm.add_theme_font_override("font", UiTheme.bold_font())
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(nm)
		col.add_child(UiTheme.label("%s · mana %d · odnowienie %d s" % [sp.get("desc", ""), int(sp.get("mana", 0)), int(sp.get("cooldown", 0))], 18, UiTheme.PARCHMENT_DIM))
		row.add_child(col)
		var known := Spells.known_for(GameState.hero, DataDB.perks).has(String(id))
		if known:
			row.add_child(UiTheme.label(String(texts.get("known", "umiesz")), 20, UiTheme.GOLD))
		else:
			var price := int(bk.get("price", 0))
			var buy := UiTheme.make_button(String(texts.get("buy", "Kup · %d zł")) % price)
			buy.disabled = GameState.gold < price
			buy.pressed.connect(func(): on_done.call(Spells.buy_book(GameState, String(id), location_type), String(texts.get("learned", "Nauczyłeś się czaru: %s.")) % sp.get("name", id)))
			row.add_child(buy)
