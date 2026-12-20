class_name CareerScreen
extends ModalLayer
## Ekran kariery: ranga, pan, pasek zasług do następnego awansu, żołd, wezwanie z terminem
## oraz lenna z dochodem i ulepszeniami. Uroczystość awansu: open_ceremony(). Logika: logic/Career.gd.

signal closed

var page := "main"
var _rank_shown := 0
var _confirm_leave := false


func _init() -> void:
	super()
	layer = 8


func open(p_page := "main") -> void:
	page = p_page
	_confirm_leave = false
	_build()
	open_anim()


## Okno uroczystości po awansie.
func open_ceremony(rank: int) -> void:
	_rank_shown = rank
	page = "ceremony"
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _go(p: String) -> void:
	page = p
	_confirm_leave = false
	call_deferred("_build")


func _build() -> void:
	clear_body()
	match page:
		"ceremony": _ceremony()
		"fiefs": _fiefs()
		_: _main()


func _tabs() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for t in [["main", "Służba"], ["fiefs", "Lenna"]]:
		var b := UiTheme.make_button(t[1], 0, page == t[0])
		var p: String = t[0]
		b.pressed.connect(func(): _go(p))
		row.add_child(b)


func _bar(value: float, color: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = value
	pb.custom_minimum_size = Vector2(0, 22)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


func _main() -> void:
	var c: Dictionary = GameState.career
	var rk := int(c.rank)
	header("Dzień %d · %s" % [GameState.day, Chronicle.date_text(GameState.day)], "Kariera", 44)
	_tabs()
	if not Career.in_service(GameState):
		text("Jesteś wolnym najemnikiem: %s." % String(Career.rank_def(0).get("text", "")), 24, UiTheme.PARCHMENT)
		if GameState.day < int(c.ban_until):
			text("Drogę do służby masz zamkniętą jeszcze na %d dni." % (int(c.ban_until) - GameState.day), 22, UiTheme.CRIMSON_LIGHT)
		else:
			text("Udaj się do miasta i wybierz „Służba”, by wstąpić pod chorągiew pana. Wymagane: zaufanie strony, ludzie w oddziale i dobre imię.", 22)
		button_row([_close_button()])
		return
	var fname := String(DataDB.get_faction(String(c.faction)).get("name", c.faction))
	text("%s · %s" % [Career.rank_name(rk), fname], 32, UiTheme.GOLD)
	text("Pan: %s · dni służby: %d" % [Career.patron_name(GameState), int(c.service_days)], 22, UiTheme.PARCHMENT)
	text(String(Career.rank_def(rk).get("text", "")), 21)
	# pasek zasług
	if rk < Career.max_rank():
		var nxt := Career.rank_def(rk + 1)
		text("Zasługi: %d / %d do stopnia „%s”" % [int(c.merit), int(nxt.merit), nxt.name], 22, UiTheme.PARCHMENT)
		body.add_child(_bar(Career.progress(GameState), UiTheme.GOLD))
		if int(c.service_days) < int(nxt.min_days):
			text("Awans możliwy po %d dniach służby (jeszcze %d)." % [int(nxt.min_days), int(nxt.min_days) - int(c.service_days)], 20)
	else:
		text("Zasługi: %d. Nie ma wyższego stopnia." % int(c.merit), 22, UiTheme.PARCHMENT)
	var next_pay := maxi(0, int(c.last_pay_day) + int(DataDB.career.get("pay_interval_days", 30)) - GameState.day)
	text("Żołd: %d zł miesięcznie (następny za %d dni) · limit oddziału +%d" % [Career.monthly_pay(rk), next_pay, Career.party_bonus(GameState)], 22, UiTheme.GOLD)
	# wezwanie
	var s: Dictionary = c.summons
	if not s.is_empty():
		var lname := String(DataDB.get_location(String(s.loc)).get("name", s.loc))
		var t := text("WEZWANIE: %s. Zbiórka: %s, zostało dni: %d. Nagroda: %d zł i zasługi. Zignorowanie kosztuje zasługi i łaski." % [
			String(DataDB.career.summons.kinds.get(s.kind, "Wezwanie")), lname, Career.summons_days_left(GameState), int(s.reward_gold)], 21, UiTheme.CRIMSON_LIGHT)
		t.custom_minimum_size.y = 70
	else:
		text("Brak wezwań. Pan wezwie cię, gdy zbierze wojsko.", 20)
	var back := _close_button()
	var leave: EpicButton
	if _confirm_leave:
		leave = UiTheme.make_button("Na pewno? Odejdź")
		leave.pressed.connect(func():
			var l: Dictionary = DataDB.career.get("leave", {})
			Career.leave(GameState)
			EventBus.notify.emit("Odszedłeś ze służby. Stosunki ze stroną spadły o %d." % -int(l.get("relation", -12)), "warn")
			_go("main"))
	else:
		leave = UiTheme.make_button("Odejdź ze służby")
		leave.pressed.connect(func():
			_confirm_leave = true
			call_deferred("_build"))
	button_row([back, leave])


func _close_button() -> EpicButton:
	var b := UiTheme.make_button("Zamknij", 0, true)
	b.pressed.connect(close)
	return b


func _fiefs() -> void:
	var c: Dictionary = GameState.career
	header("Dobra", "Lenna", 44)
	_tabs()
	if not Career.in_service(GameState):
		text("Lenna dostaje tylko ten, kto służy. Zdobądź miasto w imieniu pana albo dosłuż się starostwa.", 22)
		button_row([_close_button()])
		return
	var inc := Career.total_daily_income(GameState)
	text("Lenna: %d / %d · dochód dzienny: %d zł, %d racji" % [c.fiefs.size(), Career.max_fiefs(GameState), int(inc.gold), int(inc.food)], 22, UiTheme.GOLD)
	var list := scroll_list(300)
	if c.fiefs.is_empty():
		var l := UiTheme.label("Nie masz jeszcze żadnych dóbr. Zdobądź miasto w imieniu pana albo, jako starosta, poproś o nadanie.", 22, UiTheme.PARCHMENT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(l)
	for loc in c.fiefs:
		_fief_row(list, String(loc))
	var req := UiTheme.make_button("Poproś o nadanie")
	var rmin := int(DataDB.career.get("fiefs", {}).get("request_min_rank", 5))
	req.disabled = int(c.rank) < rmin or c.fiefs.size() >= Career.max_fiefs(GameState)
	if int(c.rank) < rmin:
		req.subtitle = "od stopnia: %s" % Career.rank_name(rmin)
	req.pressed.connect(func():
		var e := Career.request_fief(GameState, GameState.rng)
		EventBus.notify.emit(e if e != "" else "Pan nadał ci nowe dobra.", "warn" if e != "" else "good")
		_go("fiefs"))
	button_row([_close_button(), req])


func _fief_row(list: VBoxContainer, loc: String) -> void:
	var e: Dictionary = GameState.career.fief_data.get(loc, {})
	var inc := Career.fief_income(GameState, loc)
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	pr[1].add_child(vb)
	var paused := GameState.day < int(e.get("pause_until", 0))
	vb.add_child(UiTheme.label(String(DataDB.get_location(loc).get("name", loc)), 28, UiTheme.GOLD))
	var line := "%d zł/dzień · %d racji/dzień · rekruci: %d (+%.1f/tydz.)" % [int(inc.gold), int(inc.food), int(e.get("recruits", 0)), float(inc.recruits_week)]
	if paused:
		line = "Po napadzie: dochód wstrzymany jeszcze %d dni." % (int(e.pause_until) - GameState.day)
	var ll := UiTheme.label(line, 20, UiTheme.CRIMSON_LIGHT if paused else UiTheme.PARCHMENT_DIM)
	ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(ll)
	var ups := HBoxContainer.new()
	ups.add_theme_constant_override("separation", 8)
	vb.add_child(ups)
	var defs: Dictionary = DataDB.career.get("fiefs", {}).get("upgrades", {})
	for id in defs:
		var lv := Career.upgrade_level(GameState, loc, id)
		var cost := Career.upgrade_cost(GameState, loc, id)
		var b := UiTheme.make_button("%s %d" % [defs[id].name, lv])
		b.subtitle = "%d zł" % cost if cost >= 0 else "maks."
		b.disabled = cost < 0 or GameState.gold < cost
		var uid: String = id
		b.pressed.connect(func():
			var err := Career.buy_upgrade(GameState, loc, uid)
			if err == "":
				EventBus.gold_changed.emit(GameState.gold)
			EventBus.notify.emit(err if err != "" else "Ulepszono: %s." % defs[uid].name, "warn" if err != "" else "good")
			_go("fiefs"))
		ups.add_child(b)
	var collect := UiTheme.make_button("Zabierz rekrutów (%d)" % int(e.get("recruits", 0)))
	collect.disabled = int(e.get("recruits", 0)) <= 0 or GameState.party_size() >= GameState.party_limit()
	collect.pressed.connect(func():
		var n := Career.collect_recruits(GameState, loc)
		if n > 0:
			EventBus.party_changed.emit()
			EventBus.notify.emit("Z lenna dołączyło %d ludzi." % n, "good")
		_go("fiefs"))
	vb.add_child(collect)


func _ceremony() -> void:
	var rn := Career.rank_name(_rank_shown)
	header("Nominacja · %s" % Chronicle.date_text(GameState.day), "Awans: %s" % rn, 46)
	var t := text("%s przypina ci znak nowej rangi i wręcza buławę przed całą chorągwią. %s" % [Career.patron_name(GameState), String(Career.rank_def(_rank_shown).get("text", ""))], 27, UiTheme.PARCHMENT)
	t.custom_minimum_size.y = 150
	var rd := Career.rank_def(_rank_shown)
	text("Żołd: %d zł miesięcznie · limit oddziału +%d · lenna: do %d" % [int(rd.pay), int(rd.party_bonus), int(rd.max_fiefs)], 22, UiTheme.GOLD)
	var ok := UiTheme.make_button("Dziękuję, panie", 0, true)
	ok.pressed.connect(close)
	var more := UiTheme.make_button("Karta kariery")
	more.pressed.connect(func(): _go("main"))
	button_row([ok, more])
