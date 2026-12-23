class_name CharacterScreen
extends ModalLayer
## Karta postaci: poziom i doświadczenie, atrybuty (rozdawanie punktów),
## ekwipunek z sakwą (zakładanie), poczet towarzyszy i dziennik zadań.

signal closed

var page := "hero"
var _cid := ""              # towarzysz, któremu tworzymy oddział
var _pick := {}             # uid -> ilu ludzi odłączyć
var _det_id := -1           # oddział, któremu wybieramy cel (-1 = nowy)
const ROLE_NAMES := { "hero": "jedzie przy tobie", "inf": "dowodzi piechotą", "cav": "dowodzi jazdą", "ranged": "dowodzi strzelcami" }


func _init() -> void:
	super()
	layer = 7


func open(p_page := "hero") -> void:
	page = p_page
	_build()
	open_anim()


func close() -> void:
	super()
	closed.emit()


func _go(p: String) -> void:
	if p != page:
		forget_scroll()     # inna zakładka: od góry; ta sama: zostajemy w miejscu
	page = p
	call_deferred("_build")


func _tabs() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for t in [["hero", "Bohater", "star"], ["gear", "Ekwipunek", "sword"], ["perks", "Umiejętności", "star"], ["companions", "Poczet", "men"], ["quests", "Zlecenia", "flag"]]:
		var b := UiTheme.make_button(t[1], 0, page == t[0] or (t[0] == "companions" and page in ["detach", "target"]))
		# pięć zakładek bez ikon mieści się na szerokość ekranu telefonu
		var p: String = t[0]
		b.pressed.connect(func(): _go(p))
		row.add_child(b)


func _build() -> void:
	clear_body()
	var h: Dictionary = GameState.hero
	header("Poziom %d · sława %d" % [int(h.level), GameState.fame], "Karta postaci", 44)
	_tabs()
	match page:
		"gear": _gear()
		"perks": _perks()
		"companions": _companions()
		"quests": _quests()
		"detach": _detach()
		"target": _target()
		_: _hero()
	var close_b := UiTheme.make_button("Zamknij", 0, true)
	close_b.pressed.connect(close)
	var realm_b := UiTheme.make_button("Państwo i dyplomacja")
	realm_b.icon_name = "flag"
	realm_b.pressed.connect(_open_realm)
	button_row([realm_b, close_b])


func _open_realm() -> void:
	var scr := RealmScreen.new()
	get_parent().add_child(scr)
	scr.closed.connect(func():
		scr.queue_free.call_deferred()
		if visible:
			_go(page))
	scr.open()


func _hero() -> void:
	var h: Dictionary = GameState.hero
	var hc: Dictionary = DataDB.hero
	var next := Hero.xp_to_next(h, hc)
	text("Doświadczenie: %d%s   ·   wolne punkty: %d" % [int(h.xp), "  (do awansu: %d)" % next if next >= 0 else "", int(h.points)], 22, UiTheme.GOLD)
	var list := scroll_list(220)
	for a in hc.attributes:
		var ad: Dictionary = hc.attributes[a]
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var name := UiTheme.label("%s  %d" % [ad.name, Hero.attr(h, a)], 26)
		name.add_theme_font_override("font", UiTheme.bold_font())
		col.add_child(name)
		col.add_child(UiTheme.label(ad.desc, 19, UiTheme.PARCHMENT_DIM))
		row.add_child(col)
		var plus := UiTheme.make_button("+1")
		plus.disabled = int(h.points) <= 0 or Hero.attr(h, a) >= int(hc.attribute_max)
		var attr: String = a
		plus.pressed.connect(func():
			GameState.raise_attribute(attr)
			_go("hero"))
		row.add_child(plus)
	var s := GameState.hero_battle_stats()
	text("W bitwie: zdrowie %d · atak %d · obrona %d · szybkość %.1f · strzał %d (zasięg %d)\nPoczet: limit ludzi %d · upust w handlu %d%%" % [
		int(s.hp), int(s.attack), int(s.defense), float(s.speed), int(s.pistol_attack), int(s.pistol_range),
		GameState.party_limit(), int(round(GameState.trade_discount() * 100))], 20, UiTheme.PARCHMENT)


## Umiejętności bohatera: karty pogrupowane w gałęzie, nauka za punkt umiejętności.
func _perks() -> void:
	var h: Dictionary = GameState.hero
	var pc: Dictionary = DataDB.perks
	text("Wolne punkty umiejętności: %d   ·   jeden punkt za każdy awans" % Perks.points(h), 22, UiTheme.GOLD)
	var attr_names := {}
	for a in DataDB.hero.attributes:
		attr_names[a] = DataDB.hero.attributes[a].name
	var list := scroll_list(300)
	for br in pc.branches:
		var bt := UiTheme.label("%s — %s" % [pc.branches[br].name, pc.branches[br].desc], 24, UiTheme.GOLD)
		bt.add_theme_font_override("font", UiTheme.bold_font())
		list.add_child(bt)
		for p in Perks.all(pc):
			if p.branch != br:
				continue
			var known := Perks.has(h, p.id)
			var why := Perks.can_learn(h, p.id, pc)
			var pr := ModalLayer.list_row()
			list.add_child(pr[0])
			var row: HBoxContainer = pr[1]
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", -2)
			var nm := UiTheme.label(("✔ " if known else "") + String(p.name), 25, UiTheme.GOLD if known else UiTheme.PARCHMENT)
			nm.add_theme_font_override("font", UiTheme.bold_font())
			col.add_child(nm)
			var dl := UiTheme.label(p.desc, 19, UiTheme.PARCHMENT_DIM)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(dl)
			var locked := not known and why != "" and why != "Brak wolnych punktów umiejętności."
			var rl := UiTheme.label(("Wymaga: " if not known else "Wymagania spełnione: ") + Perks.req_text(p, pc, attr_names), 18, UiTheme.PARCHMENT_DIM if not locked else Color(0.85, 0.45, 0.4))
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(rl)
			row.add_child(col)
			var b := UiTheme.make_button("Umiesz" if known else ("Zablokowane" if locked else "Naucz się"), 0, not known and why == "")
			b.disabled = known or why != ""
			var pid: String = p.id
			b.pressed.connect(func():
				GameState.learn_perk(pid)
				_go("perks"))
			row.add_child(b)


func _gear() -> void:
	var h: Dictionary = GameState.hero
	var slots: Dictionary = DataDB.hero.slots
	var list := scroll_list(300)
	for slot in slots:
		var it := Hero.equipped(h, slot, DataDB.items)
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var l := UiTheme.label("%s: %s %s · %s" % [slots[slot], it.get("name", "—"), "★".repeat(int(it.get("tier", 0))), TownMenu.item_stats(it) if not it.is_empty() else ""], 22, UiTheme.GOLD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
	if h.inventory.is_empty():
		list.add_child(UiTheme.label("Sakwa jest pusta. Łupy z bitew i zakupy ze zbrojowni trafiają tutaj.", 20, UiTheme.PARCHMENT_DIM))
	for id in h.inventory.duplicate():
		var it: Dictionary = DataDB.items.get(id, {})
		if it.is_empty():
			continue
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var l := UiTheme.label("W sakwie: %s %s · %s" % [it.name, "★".repeat(int(it.tier)), TownMenu.item_stats(it)], 21)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var eq := UiTheme.make_button("Załóż")
		var iid: String = id
		eq.pressed.connect(func():
			GameState.equip_item(iid)
			_go("gear"))
		row.add_child(eq)


func _companions() -> void:
	var list := scroll_list(300)
	if GameState.companions.is_empty():
		list.add_child(UiTheme.label("Nikt jeszcze nie jedzie u twego boku. Towarzyszy najmiesz w karczmach: Lwów, Zbaraż, Kamieniec, Białocerkiew, Kijów.", 21, UiTheme.PARCHMENT_DIM))
	for cid in GameState.companions.duplicate():
		var cd: Dictionary = DataDB.companions.get(cid, {})
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var name := UiTheme.label("%s, %s" % [cd.name, cd.title], 24)
		name.add_theme_font_override("font", UiTheme.bold_font())
		col.add_child(name)
		var where: String = "w polu z oddziałem" if GameState.is_detached(cid) else "w bitwie " + ROLE_NAMES[GameState.companion_roles.get(cid, "hero")]
		if GameState.companion_injury.has(cid):
			where = "ranny do dnia %d" % int(GameState.companion_injury[cid])
		col.add_child(UiTheme.label("%s · atak %d · obrona %d · żołd %d zł" % [where, int(cd.attack), int(cd.defense), int(cd.wage)], 18, UiTheme.PARCHMENT_DIM))
		var loy := Campfire.loyalty(GameState.companion_story, cid, DataDB.campfire)
		col.add_child(UiTheme.label("Lojalność: %d (%s)" % [loy, Campfire.loyalty_label(loy)], 18, UiTheme.GOLD))
		if cd.has("squad_perk"):
			col.add_child(UiTheme.label("Zdolność dowódcy: " + String(cd.squad_perk.get("name", "")), 17, UiTheme.PARCHMENT_DIM))
		var ql := Campfire.quest_line(GameState.companion_story, cid, cd, DataDB.locations)
		if ql != "":
			var qlab := UiTheme.label(ql, 17, UiTheme.PARCHMENT_DIM)
			qlab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(qlab)
		row.add_child(col)
		var id: String = cid
		if not GameState.is_detached(cid):
			var role := UiTheme.make_button("Rola w bitwie")
			role.pressed.connect(func():
				GameState.cycle_companion_role(id)
				_go("companions"))
			row.add_child(role)
			var det := UiTheme.make_button("Daj mu ludzi")
			det.disabled = GameState.party_size() == 0
			det.pressed.connect(func():
				_cid = id
				_pick = {}
				_go("detach"))
			row.add_child(det)
			var b := UiTheme.make_button("Odpraw")
			b.pressed.connect(func():
				GameState.dismiss_companion(id)
				_go("companions"))
			row.add_child(b)
	for d in GameState.detachments:
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var parts := []
		for uid in d.units:
			parts.append("%d× %s" % [int(d.units[uid]), DataDB.get_unit(uid).get("name", uid)])
		var l := UiTheme.label("%s (%s) · %s\n%s" % [d.name, Detachments.size_of(d), Detachments.status(d, DataDB.locations), ", ".join(parts)], 20, UiTheme.GOLD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var did := int(d.id)
		for o in [["Wróć", "return"], ["Poluj", "hunt"], ["Stój", "hold"]]:
			var b := UiTheme.make_button(o[0], 0, d.order == o[1])
			var ord: String = o[1]
			b.pressed.connect(func():
				GameState.order_detachment(did, ord)
				_go("companions"))
			row.add_child(b)
		var go := UiTheme.make_button("Do miasta…", 0, d.order == "go")
		go.pressed.connect(func():
			_det_id = did
			_go("target"))
		row.add_child(go)


## Wybór ludzi dla nowego oddziału towarzysza.
func _detach() -> void:
	var cd: Dictionary = DataDB.companions.get(_cid, {})
	text("Kogo dajesz pod komendę: %s?" % cd.get("name", "?"), 24, UiTheme.GOLD)
	var list := scroll_list(230)
	var ids := GameState.party.keys()
	ids.sort_custom(func(a, b): return int(DataDB.get_unit(a).tier) < int(DataDB.get_unit(b).tier))
	for uid in ids:
		var have := int(GameState.party[uid])
		var n := int(_pick.get(uid, 0))
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var l := UiTheme.label("%s: %d z %d" % [DataDB.get_unit(uid).get("name", uid), n, have], 23)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var u: String = uid
		for step in [-5, -1, 1, 5]:
			var b := UiTheme.make_button("%+d" % step)
			var st: int = step
			b.disabled = (st < 0 and n <= 0) or (st > 0 and n >= have)
			b.pressed.connect(func():
				_pick[u] = clampi(int(_pick.get(u, 0)) + st, 0, have)
				_go("detach"))
			row.add_child(b)
	var total := 0
	for k in _pick:
		total += int(_pick[k])
	var hunt := UiTheme.make_button("Poluj na bandy", 0, true)
	hunt.disabled = total == 0
	hunt.pressed.connect(func(): _make_det("hunt"))
	var hold := UiTheme.make_button("Stój tutaj")
	hold.disabled = total == 0
	hold.pressed.connect(func(): _make_det("hold"))
	var go := UiTheme.make_button("Do miasta…")
	go.disabled = total == 0
	go.pressed.connect(func():
		_det_id = -1
		_go("target"))
	var back := UiTheme.make_button("Wróć")
	back.pressed.connect(_go.bind("companions"))
	button_row([hunt, hold, go, back])


func _make_det(order: String, target := "") -> void:
	var err := GameState.create_detachment(_cid, _pick)
	if err != "":
		EventBus.notify.emit(err, "warn")
		_go("companions")
		return
	var d: Dictionary = GameState.detachments.back()
	GameState.order_detachment(int(d.id), order, target)
	EventBus.notify.emit("%s wyrusza: %s." % [d.name, Detachments.status(d, DataDB.locations)], "good")
	_go("companions")


## Wybór miasta, do którego idzie oddział.
func _target() -> void:
	text("Dokąd ma iść oddział? Zostanie tam jako załoga, dopóki go nie odwołasz.", 22)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	var ids := DataDB.locations.keys()
	ids.sort_custom(func(a, b): return String(DataDB.locations[a].name) < String(DataDB.locations[b].name))
	for lid in ids:
		var b := UiTheme.make_button(DataDB.locations[lid].name)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l: String = lid
		b.pressed.connect(func():
			if _det_id < 0:
				_make_det("go", l)
			else:
				GameState.order_detachment(_det_id, "go", l)
				_go("companions"))
		grid.add_child(b)
	var back := UiTheme.make_button("Wróć")
	back.pressed.connect(_go.bind("companions"))
	button_row([back])


func _quests() -> void:
	var list := scroll_list(300)
	var act := GameState.active_quests()
	if act.is_empty():
		list.add_child(UiTheme.label("Brak przyjętych zleceń. Pytaj w karczmach.", 21, UiTheme.PARCHMENT_DIM))
	for q in act:
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name := UiTheme.label(String(q.name), 25, UiTheme.GOLD)
		name.add_theme_font_override("font", UiTheme.bold_font())
		col.add_child(name)
		col.add_child(UiTheme.label("%s · nagroda %d zł · termin: dzień %d (zostało %d)" % [QuestGen.summary(q, DataDB.locations), int(q.reward_gold), int(q.deadline), int(q.deadline) - GameState.day], 19, UiTheme.PARCHMENT_DIM))
		row.add_child(col)
