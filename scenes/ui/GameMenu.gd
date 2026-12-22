class_name GameMenu
extends ModalLayer
## Menu gry: zapis do 3 slotów, wczytanie (także autozapisu), ustawienia,
## wyjście do menu głównego. Z menu głównego otwierane tylko strony
## "load" i "settings".

signal closed
signal loaded

var page := "main"
var in_game := true
var _codex: CodexScreen


func _init() -> void:
	super()
	layer = 9


func open(p_page := "main", p_in_game := true) -> void:
	page = p_page
	in_game = p_in_game
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _open_chronicle() -> void:
	close()
	var scr := ChronicleScreen.new()
	get_parent().add_child(scr)
	scr.closed.connect(func(): scr.queue_free.call_deferred())
	scr.open_log()


func _open_career() -> void:
	close()
	var scr := CareerScreen.new()
	get_parent().add_child(scr)
	scr.closed.connect(func(): scr.queue_free.call_deferred())
	scr.open()


func _go(p: String) -> void:
	page = p
	call_deferred("_build")


func _build() -> void:
	clear_body()
	match page:
		"save": _slots(true)
		"load": _slots(false)
		"settings": _settings()
		"deploy": DeploymentEditor.build(self)
		_: _main()


func _main() -> void:
	header("Dzień %d · %s" % [GameState.day, Chronicle.date_text(GameState.day)], "Menu", 48)
	var resume := UiTheme.make_button("Wróć do gry", 0, true)
	resume.pressed.connect(close)
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button_row([resume])
	# przeglądy: kronika, kariera, dostojnicy, księga
	var chron := UiTheme.make_button("Kronika wojny")
	chron.pressed.connect(_open_chronicle)
	var career := UiTheme.make_button("Kariera")
	career.pressed.connect(_open_career)
	var lords_btn := UiTheme.make_button("Dostojnicy")
	lords_btn.pressed.connect(func():
		var scr := LordsScreen.new()
		add_child(scr)
		scr.closed.connect(func(): scr.queue_free.call_deferred())
		scr.open())
	var codex := UiTheme.make_button("Księga")
	codex.pressed.connect(func():
		if _codex == null:
			_codex = CodexScreen.new()
			add_child(_codex)
		_codex.open())
	button_row([chron, career])
	button_row([lords_btn, codex])
	# system: zapis, wczytanie, ustawienia, wyjście
	var save := UiTheme.make_button("Zapisz grę")
	save.pressed.connect(_go.bind("save"))
	var load := UiTheme.make_button("Wczytaj")
	load.pressed.connect(_go.bind("load"))
	var settings := UiTheme.make_button("Ustawienia")
	settings.pressed.connect(_go.bind("settings"))
	var quit := UiTheme.make_button("Menu główne")
	quit.pressed.connect(func():
		SaveSystem.autosave()
		close()
		Router.go(Router.MAIN_MENU))
	button_row([save, load])
	button_row([settings, quit])


func _slot_label(slot: String) -> String:
	if not SaveSystem.has_save(slot):
		return "pusty"
	var info := SaveSystem.slot_info(slot)
	if info.is_empty():
		return "uszkodzony"
	return "dzień %d · %d zł · %d ludzi · %s" % [int(info.day), int(info.gold), int(info.men), info.when]


func _slots(saving: bool) -> void:
	header("Zapis w pamięci telefonu", "Zapisz grę" if saving else "Wczytaj grę", 44)
	var list := scroll_list(300)
	var slots := Array(SaveSystem.SLOTS)
	if not saving:
		slots.push_front(SaveSystem.AUTO_SLOT)
	for slot in slots:
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var name := "Autozapis" if slot == SaveSystem.AUTO_SLOT else "Miejsce %s" % slot.substr(4)
		var l := UiTheme.label("%s — %s" % [name, _slot_label(slot)], 23)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := UiTheme.make_button("Zapisz" if saving else "Wczytaj", 0, true)
		var s: String = slot
		if saving:
			b.pressed.connect(func():
				if SaveSystem.save_game(s):
					EventBus.notify.emit("Zapisano grę.", "good")
				_go("save"))
		else:
			b.disabled = not SaveSystem.has_save(slot)
			b.pressed.connect(func():
				if SaveSystem.load_game(s):
					close()
					loaded.emit()
					Router.go(Router.WORLD_MAP)
				else:
					EventBus.notify.emit("Nie udało się wczytać zapisu.", "bad"))
		row.add_child(b)
	var back := UiTheme.make_button("Wróć")
	back.pressed.connect(func():
		if in_game:
			_go("main")
		else:
			close())
	button_row([back])


func _settings() -> void:
	header("Ustawienia", "Ustawienia", 44)
	var bars: bool = Settings.get_value("hp_bars", true)
	var b1 := UiTheme.make_button("Paski zdrowia w bitwie: " + ("wł." if bars else "wył."))
	b1.pressed.connect(func():
		Settings.set_value("hp_bars", not bars)
		_go("settings"))
	var vol := float(Settings.get_value("volume", 0.8))
	var minus := UiTheme.make_button("Głośniej -")
	minus.text = "Ciszej"
	minus.pressed.connect(func():
		Settings.set_value("volume", clampf(vol - 0.2, 0.0, 1.0))
		_go("settings"))
	var vl := UiTheme.label("Głośność: %d%%" % int(round(vol * 100)), 24)
	var plus := UiTheme.make_button("Głośniej")
	plus.pressed.connect(func():
		Settings.set_value("volume", clampf(vol + 0.2, 0.0, 1.0))
		_go("settings"))
	button_row([b1])
	var cdeath: bool = Settings.get_value("companion_death", false)
	var bd := UiTheme.make_button("Śmierć towarzyszy: " + ("wł." if cdeath else "wył."))
	bd.pressed.connect(func():
		Settings.set_value("companion_death", not cdeath)
		_go("settings"))
	button_row([bd])
	var row := button_row([minus, plus])
	row.add_child(vl)
	row.move_child(vl, 1)
	var mus := float(Settings.get_value("music", 0.6))
	var mb := UiTheme.make_button("Muzyka: " + ("wył." if mus <= 0.0 else ("cicho" if mus < 0.5 else ("średnio" if mus < 0.9 else "głośno"))))
	mb.pressed.connect(func():
		Settings.set_value("music", 0.0 if mus >= 0.9 else (1.0 if mus >= 0.5 else (0.6 if mus > 0.0 else 0.3)))
		_go("settings"))
	button_row([mb])
	var q: String = Settings.get_value("quality", "high")
	var qb := UiTheme.make_button("Grafika: " + ("pełna" if q == "high" else "oszczędna (słabszy telefon)"))
	qb.pressed.connect(func():
		Settings.set_value("quality", "low" if q == "high" else "high")
		Power.apply_quality()
		_go("settings"))
	var smooth: bool = int(Settings.get_value("fps_pref", 30)) >= 60
	var fb := UiTheme.make_button("Klatki: " + ("60 (płynniej)" if smooth else "30 (oszczędza baterię)"))
	fb.pressed.connect(func():
		Settings.set_value("fps_pref", 30 if smooth else 60)
		Power.wake(1.0)
		_go("settings"))
	var sm_on: bool = bool(Settings.get_value("slowmo", true))
	var smb := UiTheme.make_button("Spowolnienie przy rozkazach: " + ("wł." if sm_on else "wył."))
	smb.pressed.connect(func():
		Settings.set_value("slowmo", not sm_on)
		_go("settings"))
	button_row([qb, smb])
	button_row([fb])
	var hints_on := Hints.enabled()
	var hb := UiTheme.make_button("Podpowiedzi: " + ("wł." if hints_on else "wył."))
	hb.pressed.connect(func():
		Hints.set_enabled(not hints_on)
		_go("settings"))
	var hr := UiTheme.make_button("Pokaż podpowiedzi od nowa")
	hr.pressed.connect(func():
		Hints.reset()
		EventBus.notify.emit("Podpowiedzi pojawią się ponownie.", "info"))
	button_row([hb, hr])
	# widok zza ramienia w bitwie: wibracje i czułość obracania kamery
	var vib_on: bool = bool(Settings.get_value("vibration", true))
	var vb := UiTheme.make_button("Wibracje w bitwie: " + ("wł." if vib_on else "wył."))
	vb.pressed.connect(func():
		Settings.set_value("vibration", not vib_on)
		_go("settings"))
	var sens := float(Settings.get_value("look_sens", 1.0))
	var sb := UiTheme.make_button("Czułość kamery: %.2f×" % sens)
	sb.pressed.connect(func():
		var steps := [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
		var i := 0
		while i < steps.size() and steps[i] <= sens + 0.01:
			i += 1
		Settings.set_value("look_sens", steps[i % steps.size()])
		_go("settings"))
	button_row([vb, sb])
	var dep := UiTheme.make_button("Rozstawienie i grupy oddziałów")
	dep.pressed.connect(_go.bind("deploy"))
	button_row([dep])
	var back := UiTheme.make_button("Wróć", 0, true)
	back.pressed.connect(func():
		if in_game:
			_go("main")
		else:
			close())
	button_row([back])
