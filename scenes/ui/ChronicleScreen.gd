class_name ChronicleScreen
extends ModalLayer
## Kronika 1648-49: okno "Wieści z kraju" z datą (kolejka wydarzeń) oraz dziennik
## wszystkich dotychczasowych wieści. Treść wydarzeń: data/chronicle.json.

signal closed

var _queue: Array = []
var _was_paused := false
var _pausing := false


func _init() -> void:
	super()
	layer = 10


## Dodaje wieść do kolejki; okno otwiera się samo i zatrzymuje czas, dopóki gracz nie przeczyta.
func enqueue(entry: Dictionary) -> void:
	_queue.append(entry)
	if not visible:
		_pause()
		_show_next()


func _pause() -> void:
	if not _pausing and is_inside_tree():
		_was_paused = get_tree().paused
		get_tree().paused = true
		_pausing = true


func _unpause() -> void:
	if _pausing and is_inside_tree():
		get_tree().paused = _was_paused
	_pausing = false


func _show_next() -> void:
	if _queue.is_empty():
		_unpause()
		close()
		return
	var e: Dictionary = _queue.pop_front()
	build_event(e)
	open_anim()


func build_event(e: Dictionary) -> void:
	clear_body()
	var when := Chronicle.date_text(int(e.get("day", GameState.day)))
	header("%s · %s" % [String(e.get("kicker", "Wieści z kraju")), when], String(e.title), 44)
	var t := text(String(e.text), 28, UiTheme.PARCHMENT)
	t.custom_minimum_size.y = 150
	var more := _queue.size()
	var next := UiTheme.make_button("Dalej (+%d)" % more if more > 0 else "Rozumiem", 0, true)
	next.pressed.connect(_show_next)
	var log := UiTheme.make_button("Kronika")
	log.pressed.connect(func():
		_queue.clear()
		open_log())
	button_row([log, next] if more == 0 else [next])


## Dziennik wieści, od najnowszych.
func open_log() -> void:
	build_log()
	if not visible:
		_pause()
		open_anim()


func build_log(tab := "news") -> void:
	clear_body()
	header(Chronicle.date_text(GameState.day), "Kronika", 48)
	_tab_row(tab)
	var list := scroll_list(320)
	var entries: Array = GameState.chronicle_log.duplicate()
	entries.reverse()
	if tab == "dzieje":
		entries = []
		_dzieje_list(list)
	elif entries.is_empty():
		list.add_child(text("Na razie nic wielkiego nie zaszło. Kroniki jeszcze nie zapisano.", 24, UiTheme.PARCHMENT_DIM))
	for e in entries:
		var pr := ModalLayer.list_row()
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var war: bool = e.get("kind", "") == "war"
		var head := UiTheme.label("%s · %s" % [Chronicle.date_text(int(e.day)), String(e.title)], 26, Color("f2c15a") if war else UiTheme.GOLD)
		head.add_theme_font_override("font", UiTheme.bold_font())
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(head)
		var body_l := UiTheme.label(String(e.text), 21, UiTheme.PARCHMENT_DIM)
		body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(body_l)
		pr[1].add_child(col)
		list.add_child(pr[0])
	var back := UiTheme.make_button("Zamknij", 0, true)
	back.pressed.connect(func():
		_unpause()
		close())
	button_row([back])


func close() -> void:
	super()
	closed.emit()


# --- zakładka "Dzieje": kampania 1648-51 (logic/Campaign.gd) ---

func _tab_row(tab: String) -> void:
	var news := UiTheme.make_button("Wieści", 0, tab == "news")
	news.pressed.connect(func(): build_log("news"))
	var dz := UiTheme.make_button("Dzieje", 0, tab == "dzieje")
	dz.pressed.connect(func(): build_log("dzieje"))
	for b in [news, dz]:
		b.custom_minimum_size.y = 56
	button_row([news, dz])


func _dzieje_list(list: VBoxContainer) -> void:
	var j := Campaign.journal(GameState)
	var ch: Dictionary = j.chapter
	if not ch.is_empty():
		list.add_child(_dz_block("%s · %s" % [ch.get("kicker", ""), ch.get("title", "")], String(ch.get("goal", "")), UiTheme.GOLD))
	var sd: Dictionary = DataDB.campaign.get("sides", {}).get(String(j.side), {})
	if not sd.is_empty():
		list.add_child(_dz_block("Twoja strona: %s" % sd.name, String(sd.desc), UiTheme.PARCHMENT))
	if String(j.ending) != "":
		var e := Campaign.ending_def(String(j.ending))
		list.add_child(_dz_block("Zakończenie: %s" % e.title, String(e.text), Color("b9dc8a")))
	for s in j.sites:
		var line := "Trwa przygotowanie do bitwy. Dojedź na miejsce do dnia %d." % int(s.close_day)
		var col := Color("f08a7a")
		if s.state == "done":
			var w: String = String(s.winner)
			line = "Rozstrzygnięta: zwyciężyła strona %s%s." % [Campaign.side_name(w), " (z twoim udziałem)" if s.player else ""]
			col = UiTheme.PARCHMENT_DIM
		elif s.state == "missed":
			line = "Bitwa już się odbyła bez ciebie."
			col = UiTheme.PARCHMENT_DIM
		list.add_child(_dz_block("⚔ " + String(s.name), line, col))
	for c in j.chains:
		var state_txt := ""
		match String(c.state):
			"offered": state_txt = "Czeka na odpowiedź."
			"active": state_txt = "Krok %d z %d: %s" % [int(c.step) + 1, int(c.steps), c.text]
			"done": state_txt = "Wykonane."
			"failed": state_txt = "Nie powiodło się."
			"expired": state_txt = "Oferta wygasła."
		var blk := _dz_block("%s · od: %s" % [c.name, c.giver], state_txt, UiTheme.GOLD if c.state == "active" else UiTheme.PARCHMENT_DIM)
		list.add_child(blk)
		if c.state == "offered" and bool(c.get("can_accept", false)):
			var id := String(c.id)
			var b := UiTheme.make_button("Przyjmij zlecenie")
			b.pressed.connect(func():
				Campaign.accept(GameState, id)
				build_log("dzieje"))
			list.add_child(b)


func _dz_block(head: String, body_text: String, color: Color) -> Control:
	var pr := ModalLayer.list_row()
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	var h := UiTheme.label(head, 26, color)
	h.add_theme_font_override("font", UiTheme.bold_font())
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(h)
	var t := UiTheme.label(body_text, 21, UiTheme.PARCHMENT_DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	pr[1].add_child(col)
	return pr[0]
