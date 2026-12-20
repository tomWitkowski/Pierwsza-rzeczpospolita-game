class_name SiegeInsideCard
extends ModalLayer
## Obrona oblężonego miasta od środka: nocny wypad, kontrmina i list z prośbą o odsiecz.
## Logika w logic/SiegeInside.gd; tu tylko prezentacja i przyciski.

signal sortie_pressed                 # mapa uruchamia bitwę wypadu (pending_battle gotowe)
signal finished                       # okno zamknięte

var loc_id := ""
var _news: Array = []                 # [tekst, kolor]


func open_for(p_loc_id: String) -> void:
	loc_id = p_loc_id
	_news = []
	_show()
	open_anim()


func _loc_name() -> String:
	return DataDB.get_location(loc_id).get("name", loc_id)


func _show() -> void:
	clear_body()
	var army := SiegeInside.besieger(GameState, loc_id)
	if army.is_empty():
		close()
		finished.emit()
		return
	var st := SiegeInside.state(GameState, loc_id)
	var ic := SiegeInside.cfg()
	card.accent = DataDB.faction_color(String(army.get("faction", "")))
	card.queue_redraw()
	header("Obrona od środka", _loc_name(), 52)
	text("Pod murami stoi: %s (%d ludzi). Masz %d ludzi w mieście." % [String(army.get("name", "wróg")), MapAI.size_of(army), GameState.party_size()], 22)
	# nocny wypad
	var sortie := UiTheme.make_button("Nocny wypad", 0, true)
	sortie.icon_name = "moon"
	var serr := SiegeInside.sortie_ready(GameState, loc_id)
	sortie.subtitle = serr if serr != "" else "spal machiny oblężnicze i wróć za mury"
	sortie.disabled = serr != ""
	sortie.pressed.connect(func():
		if SiegeInside.start_sortie(GameState, loc_id, GameState.rng):
			close()
			sortie_pressed.emit())
	body.add_child(sortie)
	# kontrmina
	_mine_section(st, ic)
	# list
	_letter_section(st)
	for n in _news:
		text(String(n[0]), 21, n[1])
	var back := UiTheme.make_button("Wróć")
	back.icon_name = "flag"
	back.pressed.connect(func():
		close()
		finished.emit())
	body.add_child(back)


func _mine_section(st: Dictionary, ic: Dictionary) -> void:
	var men := SiegeInside.max_men(GameState)
	var t := UiTheme.label("Kontrmina", 24, UiTheme.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	if bool(st.breach):
		text("Podkop wybuchł: w murze jest wyłom. Przy następnym szturmie wróg wejdzie przez wyłom!", 21, Color("f08a7a"))
	if SiegeInside.mine_visible(st):
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 22)
		pb.max_value = 1.0
		pb.value = clampf(float(st.mine), 0.0, 1.0)
		pb.show_percentage = false
		body.add_child(pb)
		var cp := float(st.counter) / maxf(float(st.mine), 0.01)
		text("Wróg kopie: podkop %d%%. Wasz przeciwkop: %d%% jego długości." % [int(float(st.mine) * 100.0), int(clampf(cp, 0.0, 1.0) * 100.0)], 21,
			Color("f2c15a"))
	elif bool(st.mine_on):
		text("Z dołu coś dudni, ale nie wiadomo skąd. Wystaw nasłuch, a usłyszysz podkop.", 21, UiTheme.PARCHMENT_DIM)
	else:
		text("Cicho. Na razie nikt nie kopie pod murem.", 21, UiTheme.PARCHMENT_DIM)
	var minus := UiTheme.make_button("−", 96)
	var plus := UiTheme.make_button("+", 96)
	var lbl := UiTheme.label("Ludzie w przeciwkopie: %d / %d" % [int(st.men), men], 23, UiTheme.PARCHMENT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minus.pressed.connect(func():
		SiegeInside.set_men(GameState, loc_id, int(st.men) - 3)
		_show())
	plus.pressed.connect(func():
		SiegeInside.set_men(GameState, loc_id, int(st.men) + 3)
		_show())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(minus)
	row.add_child(lbl)
	row.add_child(plus)
	body.add_child(row)


func _letter_section(st: Dictionary) -> void:
	var t := UiTheme.label("List o odsiecz", 24, UiTheme.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var err := SiegeInside.letter_ready(GameState, loc_id)
	if String(st.letter) == "sent":
		text("List poszedł. Odsiecz ma być pod miastem w dniu %d." % int(st.relief_day), 21, Color("b9dc8a"))
		return
	if err != "":
		text(err, 21, UiTheme.PARCHMENT_DIM)
		return
	text("Sam przekradasz się nocą przez obóz wroga. Szansa zależy od trasy, patroli i zwiadu.", 21)
	var routes: Dictionary = SiegeInside.cfg().get("letter", {}).get("routes", {})
	var patrols := SiegeInside.patrols_near(GameState, loc_id)
	var btns: Array = []
	for rid in routes:
		var r: Dictionary = routes[rid]
		var ch := SiegeInside.letter_chance(String(rid), patrols, GameState.perk("scout"))
		var b := UiTheme.make_button(String(r.get("name", rid)))
		b.icon_name = "march"
		b.subtitle = "szansa %d%% · %d godz." % [int(round(ch * 100.0)), int(r.get("hours", 6))]
		b.pressed.connect(func():
			var res := SiegeInside.send_letter(GameState, loc_id, String(rid), GameState.rng)
			EventBus.notify.emit(String(res.text), "good" if bool(res.ok) else "bad")
			_news = [[String(res.text), Color("b9dc8a") if bool(res.ok) else Color("f08a7a")]]
			_show())
		btns.append(b)
	if patrols > 0:
		text("Patrole wroga w okolicy: %d." % patrols, 20, Color("f2c15a"))
	button_row(btns)
