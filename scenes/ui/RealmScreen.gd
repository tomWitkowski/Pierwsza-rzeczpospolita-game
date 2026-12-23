class_name RealmScreen
extends ModalLayer
## Własne państwo: proklamacja, szlachta i wasale (rozkazy), dyplomacja. Logika w logic/Realm.gd.

signal closed

var page := "state"
var _vid := ""          # wasal, któremu wybieramy cel
var _kind := ""         # "guard" | "attack"
var _name := ""


func _init() -> void:
	super()
	layer = 9


func open() -> void:
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _go(p: String) -> void:
	if p != page:
		forget_scroll()
	page = p
	call_deferred("_build")


func _act(err: String, ok_text: String) -> void:
	if err == "":
		if ok_text != "":
			EventBus.notify.emit(ok_text, "good")
		EventBus.gold_changed.emit(GameState.gold)
		EventBus.party_changed.emit()
	else:
		EventBus.notify.emit(err, "warn")
	_go(page)


func _build() -> void:
	clear_body()
	header("Złoto: %d zł" % GameState.gold, Realm.realm_name(GameState) if Realm.founded(GameState) else "Własne państwo", 44)
	var tabs := []
	for t in [["state", "Państwo"], ["nobles", "Szlachta"], ["diplomacy", "Dyplomacja"]]:
		var b := UiTheme.make_button(t[1], 0, page == t[0] or (page == "target" and t[0] == "nobles"))
		b.pressed.connect(_go.bind(t[0]))
		tabs.append(b)
	button_row(tabs)
	match page:
		"nobles": _nobles()
		"diplomacy": _diplomacy()
		"target": _target()
		_: _state()
	var close_b := UiTheme.make_button("Zamknij", 0, true)
	close_b.pressed.connect(close)
	button_row([close_b])


func _state() -> void:
	if not Realm.founded(GameState):
		var c: Dictionary = DataDB.realm.found
		text("Możesz ogłosić własne państwo w mieście, w którym stoisz. Towarzyszy mianujesz wtedy szlachtą, a ich chorągwie będą werbować, strzec miast i oblegać wroga.", 22)
		text("Warunki: %d zł, sława %d, %d ludzi, brak służby u pana. Proklamacja w cudzym mieście to bunt wobec jego pana; miasto zdobyte szturmem przejmiesz bez sporu." % [int(c.cost), int(c.min_fame), int(c.min_party)], 20)
		var edit := LineEdit.new()
		edit.text = _name if _name != "" else String(DataDB.realm.default_name)
		edit.max_length = 28
		edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		edit.text_changed.connect(func(t): _name = t)
		body.add_child(edit)
		var loc := GameState.current_location
		var err := Realm.found_error(GameState, loc) if loc != "" else "Wejdź do miasta, miasteczka albo twierdzy."
		var b := UiTheme.make_button("Proklamuj państwo", 0, true)
		b.icon_name = "flag"
		b.subtitle = err if err != "" else "stolica: %s" % DataDB.get_location(loc).get("name", loc)
		b.disabled = err != ""
		b.pressed.connect(func(): _act(Realm.found(GameState, loc, edit.text), "Niech żyje nowe państwo!"))
		button_row([b])
		return
	var names := []
	for t in Realm.towns(GameState):
		names.append(String(DataDB.get_location(t).get("name", t)))
	text("Miasta: %s" % (", ".join(names) if not names.is_empty() else "brak — zdobądź któreś"), 23, UiTheme.PARCHMENT)
	text("Dochód: %d zł dziennie   ·   żołd chorągwi: %d zł tygodniowo   ·   limit chorągwi: %d ludzi" % [
		Realm.daily_income(GameState), Realm.weekly_wages(GameState), Realm.cap(GameState)], 21, UiTheme.GOLD)
	text("Nowe miasta zdobywasz sam (Oblegaj) albo rozkazem dla szlachty. Werbunek chorągwi opłaca skarb, czyli twoja sakwa.", 20)


func _nobles() -> void:
	if not Realm.founded(GameState):
		text("Najpierw załóż własne państwo.", 24)
		return
	var list := scroll_list(300)
	for vid in GameState.realm.vassals:
		_vassal_row(list, vid)
	for cid in GameState.companions:
		var cd: Dictionary = DataDB.companions.get(cid, {})
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var l := UiTheme.label("%s, %s — w twoim poczcie" % [cd.get("name", cid), cd.get("title", "")], 22)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := UiTheme.make_button("Mianuj szlachcicem · %d zł" % int(DataDB.realm.appoint.cost))
		var err := Realm.appoint_error(GameState, cid)
		b.disabled = err != ""
		b.tooltip_text = err
		var id: String = cid
		b.pressed.connect(func(): _act(Realm.appoint(GameState, id), "%s dostaje herb i chorągiew." % cd.get("name", id)))
		row.add_child(b)
	if list.get_child_count() == 0:
		list.add_child(UiTheme.label("Nie masz kogo mianować. Towarzyszy najmiesz w karczmach; wodzów przekonasz na szlaku.", 21, UiTheme.PARCHMENT_DIM))


func _vassal_row(list: VBoxContainer, vid: String) -> void:
	var v: Dictionary = GameState.realm.vassals[vid]
	var p := Realm.party_of(GameState, vid)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	pr[1].add_child(box)
	var status := "zbiera siły do dnia %d" % int(v.down_until) if p.is_empty() else "%d ludzi · %s" % [MapAI.size_of(p), String(p.get("order_text", ""))]
	var kind := "szlachcic" if v.kind == "noble" else "wasal"
	var l := UiTheme.label("%s (%s) · %s" % [v.name, kind, status], 22, UiTheme.GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for o in [["auto", "Sam"], ["recruit", "Werbuj"], ["guard", "Strzeż…"], ["attack", "Oblegaj…"], ["follow", "Za mną"]]:
		var b := UiTheme.make_button(o[1], 0, v.order == o[0])
		b.disabled = p.is_empty()
		var k: String = o[0]
		b.pressed.connect(func():
			if k == "guard" or k == "attack":
				_vid = vid
				_kind = k
				_go("target")
			else:
				_act(Realm.order(GameState, vid, k), ""))
		row.add_child(b)
	var rm := UiTheme.make_button("Odbierz nadanie" if v.kind == "noble" else "Zwolnij")
	rm.pressed.connect(func():
		Realm.revoke(GameState, vid)
		_act("", ""))
	row.add_child(rm)


func _target() -> void:
	text("Które miasto ma strzec?" if _kind == "guard" else "Które miasto oblegać? (tylko wrogów)", 24, UiTheme.GOLD)
	var ids: Array = Realm.towns(GameState) if _kind == "guard" else DataDB.locations.keys().filter(func(id): return Realm.attackable(GameState, id))
	ids.sort_custom(func(a, b): return String(DataDB.locations[a].name) < String(DataDB.locations[b].name))
	if ids.is_empty():
		text("Brak celów. Wojnę wypowiesz w zakładce Dyplomacja.", 22)
	var list := scroll_list(260)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for lid in ids:
		var b := UiTheme.make_button(DataDB.locations[lid].name)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target: String = lid
		b.pressed.connect(func():
			var e := Realm.order(GameState, _vid, _kind, target)
			if e != "":
				EventBus.notify.emit(e, "warn")
			_go("nobles"))
		grid.add_child(b)
	var back := UiTheme.make_button("Wróć")
	back.pressed.connect(_go.bind("nobles"))
	button_row([back])


func _diplomacy() -> void:
	var list := scroll_list(300)
	for f in Realm.powers():
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pr[1].add_child(box)
		var state := "rozejm jeszcze %d dni" % Realm.truce_days_left(GameState, f) if Realm.truce_active(GameState, f) \
			else ("wojna" if GameState.is_hostile(f) else "pokój")
		box.add_child(UiTheme.label("%s · stosunki %+d · %s" % [DataDB.get_faction(f).get("name", f), GameState.relation(f), state], 22, UiTheme.GOLD))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)
		var id: String = f
		var truce := UiTheme.make_button("Rozejm · %d zł" % Realm.truce_cost(GameState, f))
		truce.disabled = Realm.truce_error(GameState, f) != ""
		truce.pressed.connect(func(): _act(Realm.make_truce(GameState, id), "Rozejm zawarty."))
		row.add_child(truce)
		var gift := UiTheme.make_button("Dar · %d zł" % int(DataDB.realm.gift.cost))
		gift.disabled = GameState.gold < int(DataDB.realm.gift.cost)
		gift.pressed.connect(func(): _act(Realm.gift(GameState, id), "Posłowie przyjęli dar."))
		row.add_child(gift)
		var help := UiTheme.make_button("Posiłki · %d zł" % int(DataDB.realm.reinforce.cost))
		help.disabled = Realm.reinforce_error(GameState, f) != ""
		help.pressed.connect(func(): _act(Realm.reinforce(GameState, id), "Sojusznicza chorągiew dołącza do ciebie."))
		row.add_child(help)
		if Realm.founded(GameState):
			var war := UiTheme.make_button("Wypowiedz wojnę")
			war.disabled = GameState.is_hostile(f) or Realm.truce_active(GameState, f)
			war.pressed.connect(func(): _act(Realm.declare_war(GameState, id), "Wojna!"))
			row.add_child(war)
	text("Posiłki przyślą tylko przyjaciele (stosunki od %+d). Rozejm przerywa napaści i oblężenia; złamanie go kosztuje sławę." % int(DataDB.realm.reinforce.min_relation), 18)
