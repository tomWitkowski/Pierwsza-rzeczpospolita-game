class_name TownMenu
extends ModalLayer
## Menu miasta: strona główna z kafelkami usług oraz podstrony
## Werbunek, Karczma, Targ i Odpoczynek. Cała logika siedzi w GameState/Economy;
## tu jest tylko prezentacja i przyciski.

signal leave_pressed
signal party_pressed
signal parties_changed
## Oblężenia (logic/SiegeRules.gd): obóz pod wrogim miastem / obrona przyjaznego.
signal siege_pressed(location_id: String)
signal defend_pressed(location_id: String)
signal inside_pressed(location_id: String)

const TYPE_NAMES := { "city": "Miasto", "town": "Miasteczko", "fort": "Twierdza", "village": "Wieś", "nest": "Gniazdo", "orc_hold": "Twierdza orków" }
const BLURBS := {
	"city": "Za murami gwar kupców i cechów. Oddział rozbił obóz przed bramą.",
	"town": "Rynek, karczma i kilka kramów. Ludzie odpoczywają przy ogniskach.",
	"fort": "Wały, palisada i działa na basztach. Załoga przygląda się twoim ludziom.",
	"village": "Kilka chat, cerkiewka i pastwisko. Chłopi patrzą nieufnie na zbrojnych.",
}

var location_id := ""
var page := "home"
var _rumor := ""
var _duel: Dictionary = {}          # zaczepka szlachcica w karczmie (logic/Duels.gd)
var _duel_rolled := false


func open(p_location_id: String) -> void:
	location_id = p_location_id
	_rumor = ""
	_duel = {}
	_duel_rolled = false
	card.accent = DataDB.faction_color(GameState.location_faction(location_id))
	card.queue_redraw()
	_show_page("home")
	open_anim()


func refresh() -> void:
	if visible:
		_show_page(page)


func _go(p: String) -> void:
	# przebudowa w następnej klatce: nie usuwamy przycisku w trakcie jego sygnału
	call_deferred("_show_page", p)


func _show_page(p: String) -> void:
	page = p
	clear_body()
	match p:
		"recruit": _page_recruit()
		"tavern": _page_tavern()
		"market": _page_market()
		"rest": _page_rest()
		"armory": _page_armory()
		"service": _page_service()
		"sanctuary": _page_sanctuary()
		"train": _page_train()
		"trade": _page_trade()
		_: _page_home()


func _loc() -> Dictionary:
	return DataDB.get_location(location_id)


func _kicker() -> String:
	var loc := _loc()
	return "%s · %s" % [TYPE_NAMES.get(loc.get("type", ""), ""), DataDB.get_faction(GameState.location_faction(location_id)).get("name", "")]


func _status_line() -> String:
	return "Złoto: %d zł   ·   Ludzie: %d/%d   ·   Prowiant: %d dni   ·   Morale: %d" % [
		GameState.gold, GameState.party_size(), GameState.party_limit(), GameState.days_of_food(), GameState.morale]


func _back_button() -> EpicButton:
	var b := UiTheme.make_button("Wróć")
	b.pressed.connect(_go.bind("home"))
	return b


func _act(err: String, ok_text: String) -> void:
	if err == "":
		if ok_text != "":
			EventBus.notify.emit(ok_text, "good")
	else:
		EventBus.notify.emit(err, "warn")
	_go(page)


# --- strona główna ---

func _page_home() -> void:
	var loc := _loc()
	header(_kicker(), loc.get("name", "?"), 60)
	text(BLURBS.get(loc.get("type", ""), ""), 23)
	var fort_title := SiegeRules.defence_title(location_id)
	if fort_title != "":
		text("%s · poziom obrony %d/3" % [fort_title, SiegeRules.defence_level(location_id)], 22, Color("e0b060"))
	text(_status_line(), 22, UiTheme.GOLD)

	var pool := GameState.recruit_pool(location_id)
	var volunteers := 0
	for n in pool.values():
		volunteers += int(n)
	var tiles := [
		["Werbunek", "helmet", "recruit", "%d chętnych" % volunteers],
		["Karczma", "mug", "tavern", "plotki i kolejka"],
		["Targ", "scales", "market", "prowiant %d zł / %d racji" % [GameState.food_bundle_price(location_id), int(DataDB.economy().get("food_bundle", 10))]],
		["Postój", "tent", "rest", "odpoczynek lub straż"],
		["Zbrojownia", "sword", "armory", "broń, zbroje, konie"],
		["Kupiec", "coin", "trade", "towary: %d/%d ładunku" % [Trade.cargo_weight(DataDB.goods_cfg, GameState.cargo), Trade.capacity(DataDB.goods_cfg, GameState.party_size() + 1)]],
		["Służba", "flag", "service", _service_subtitle()],
	]
	if GameState.sanctuary_status(location_id) != "":
		tiles.append(["Sanktuarium", "flag", "sanctuary", _sanctuary_subtitle()])
	if Realm.founded(GameState) or String(loc.get("type", "")) in DataDB.realm.found.types:
		tiles.append(["Państwo", "flag", "realm", Realm.realm_name(GameState) if Realm.founded(GameState) else "załóż własne"])
	if GameState.location_faction(location_id) == Realm.ID:
		var waiting := 0
		for n in Realm.town_state(GameState, location_id).done.values():
			waiting += int(n)
		tiles.append(["Szkolenie", "men", "train", "%d czeka na odbiór!" % waiting if waiting > 0 else "koszary, stajnie"])
	var ready := GameState.completable_quests(location_id)
	if not ready.is_empty():
		tiles[1][3] = "zlecenie do oddania!"
	elif not GameState.companion_available(location_id).is_empty():
		tiles[1][3] = "ktoś szuka służby"
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	body.add_child(grid)
	for t in tiles:
		var b := UiTheme.make_button(t[0])
		b.icon_name = t[1]
		b.subtitle = t[3]
		b.align_left = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 92
		if t[2] == "realm":
			b.pressed.connect(_open_realm)
		else:
			b.pressed.connect(_go.bind(t[2]))
		grid.add_child(b)

	var party := UiTheme.make_button("Oddział")
	party.icon_name = "men"
	party.size_flags_stretch_ratio = 0.55
	party.pressed.connect(func(): party_pressed.emit())
	var leave := UiTheme.make_button("Wyrusz w drogę", 0, true)
	leave.icon_name = "march"
	leave.size_flags_stretch_ratio = 1.45
	leave.pressed.connect(func(): leave_pressed.emit())
	button_row([party, leave])
	_siege_buttons()
	_bielsko_button()


## Bielsko-Biała: "Wypad z twierdzy" (załoga na wyprawę przeciw orkom, logic/Bielsko.gd).
func _bielsko_button() -> void:
	if not Bielsko.is_bielsko(location_id) or not Bielsko.held_by_crown(GameState):
		return
	var tx: Dictionary = Bielsko.cfg().get("texts", {})
	var err := Bielsko.sortie_error(GameState, GameState.relation(String(Bielsko.cfg().get("faction", "rp"))))
	var b := UiTheme.make_button(String(tx.get("button", "Wypad z twierdzy")), 0, true)
	b.icon_name = "sword"
	var tgt := Bielsko.nearest_target(GameState, float(Bielsko.cfg().get("player_sortie", {}).get("reach", 45.0)))
	b.subtitle = err if err != "" else "cel: %s" % String(DataDB.get_location(tgt).get("name", "?"))
	b.disabled = err != ""
	b.pressed.connect(func():
		var e := GameState.bielsko_sortie()
		if e != "":
			EventBus.notify.emit(e, "warn")
		refresh())
	button_row([b])


## "Oblegaj" pod wrogim miastem, "Broń miasta", gdy przyjazne miasto oblega armia z mapy.
func _siege_buttons() -> void:
	var owner := GameState.location_faction(location_id)
	if not GameState.player_siege.is_empty() and String(GameState.player_siege.get("loc", "")) == location_id:
		var b := UiTheme.make_button("Obóz oblężniczy", 0, true)
		b.icon_name = "tent"
		b.subtitle = "załoga: %d ludzi" % int(GameState.player_siege.get("garrison", 0))
		b.pressed.connect(func(): siege_pressed.emit(location_id))
		button_row([b])
	elif SiegeRules.can_besiege(_loc(), owner, GameState.is_hostile(owner)):
		var b := UiTheme.make_button("Oblegaj")
		b.icon_name = "sword"
		b.subtitle = "rozbij obóz pod murami"
		b.pressed.connect(func(): siege_pressed.emit(location_id))
		button_row([b])
	elif not WarSim.besieger_of(GameState.map_parties, location_id).is_empty() and not WarSim.besieger_of(GameState.map_parties, location_id).has("vassal"):
		var army: Dictionary = WarSim.besieger_of(GameState.map_parties, location_id)
		var b := UiTheme.make_button("Broń miasta", 0, true)
		b.icon_name = "flag"
		b.subtitle = "%s pod murami" % String(army.get("name", "wróg"))
		b.pressed.connect(func(): defend_pressed.emit(location_id))
		var ib := UiTheme.make_button("Obrona od środka")
		ib.icon_name = "moon"
		ib.subtitle = "wypad, kontrmina, list"
		ib.pressed.connect(func(): inside_pressed.emit(location_id))
		button_row([b, ib])


# --- służba (kariera, logic/Career.gd) ---

func _service_subtitle() -> String:
	if Career.in_service(GameState):
		return "%s · %s" % [Career.rank_name(int(GameState.career.rank)), "wezwanie!" if not GameState.career.summons.is_empty() else "żołd i zaciąg"]
	return "wstąp pod chorągiew pana"


func _open_realm() -> void:
	var scr := RealmScreen.new()
	get_parent().add_child(scr)
	scr.closed.connect(func():
		scr.queue_free.call_deferred()
		parties_changed.emit()
		refresh())
	scr.open()


func _open_career() -> void:
	var scr := CareerScreen.new()
	get_parent().add_child(scr)
	scr.closed.connect(func():
		scr.queue_free.call_deferred()
		refresh())
	scr.open()


func _page_service() -> void:
	header(_kicker(), "Służba", 44)
	text(_status_line(), 22, UiTheme.GOLD)
	var faction := GameState.location_faction(location_id)
	var fname := String(DataDB.get_faction(faction).get("name", faction))
	if not Career.in_service(GameState):
		var lord := Career.lord_for(faction)
		var err := Career.enlist_error(GameState, faction, String(lord.id))
		text("Pod chorągwią możesz zrobić karierę: od towarzysza po wojewodę. Dostaniesz żołd, zaciąg po zniżce, a z czasem dobra. Wezwania pana trzeba jednak szanować.", 23)
		text("Pan: %s (%s)" % [lord.name, fname], 24, UiTheme.PARCHMENT)
		var join := UiTheme.make_button("Wstąp do służby · +%d zł" % int(DataDB.career.get("enlist", {}).get("signing_bonus", 0)), 0, true)
		join.icon_name = "flag"
		join.disabled = err != ""
		if err != "":
			join.subtitle = err
		join.pressed.connect(func():
			var e := Career.enlist(GameState, faction, String(lord.id))
			if e == "":
				EventBus.gold_changed.emit(GameState.gold)
				EventBus.party_changed.emit()
				EventBus.notify.emit("Złożyłeś przysięgę: %s przyjmuje cię jako towarzysza." % lord.name, "good")
			_act(e, ""))
		var card_btn := UiTheme.make_button("Karta kariery")
		card_btn.pressed.connect(_open_career)
		button_row([_back_button(), card_btn, join])
		return
	var rk := int(GameState.career.rank)
	text("%s · pan: %s" % [Career.rank_name(rk), Career.patron_name(GameState)], 26, UiTheme.PARCHMENT)
	if faction != String(GameState.career.faction):
		text("To nie ziemie twojego pana. Zaciąg po zniżce dostaniesz tylko u swoich.", 23)
	else:
		text("Zaciąg dla oficerów: -%d%%. Przydział na ten tydzień: %d." % [int(float(Career.rank_def(rk).get("muster_discount", 0.0)) * 100.0), Career.muster_left(GameState)], 23)
		var list := scroll_list(250)
		for uid in Career.muster_units(GameState):
			var unit := DataDB.get_unit(uid)
			var pr := ModalLayer.list_row()
			list.add_child(pr[0])
			var row: HBoxContainer = pr[1]
			row.add_child(ModalLayer.unit_info_column(unit))
			var cost := Career.muster_cost(GameState, uid)
			for n in [1, 5]:
				var b := UiTheme.make_button("+%d · %d zł" % [n, cost * n])
				b.disabled = GameState.gold < cost * n or Career.muster_left(GameState) < n or GameState.party_size() + n > GameState.party_limit()
				var cnt: int = n
				b.pressed.connect(func():
					var e := Career.muster(GameState, uid, cnt)
					if e == "":
						EventBus.gold_changed.emit(GameState.gold)
						EventBus.party_changed.emit()
					_act(e, "Przybyli żołnierze: %s × %d." % [unit.name, cnt]))
				row.add_child(b)
	var open_btn := UiTheme.make_button("Karta kariery", 0, true)
	open_btn.pressed.connect(_open_career)
	button_row([_back_button(), open_btn])


# --- szkolenie we własnym mieście (logic/Realm.gd) ---

func _page_train() -> void:
	header(_kicker(), "Szkolenie", 44)
	text(_status_line(), 22, UiTheme.GOLD)
	var town := Realm.town_state(GameState, location_id)
	var list := scroll_list(300)
	var batch := int(DataDB.realm.training.batch)
	var waiting := []
	for uid in town.done:
		waiting.append("%d× %s" % [int(town.done[uid]), DataDB.get_unit(uid).name])
	if not waiting.is_empty():
		var got := UiTheme.make_button("Odbierz wyszkolonych", 0, true)
		got.subtitle = ", ".join(waiting)
		got.disabled = GameState.party_size() >= GameState.party_limit()
		got.pressed.connect(func():
			var n := Realm.collect(GameState, location_id)
			EventBus.party_changed.emit()
			_act("" if n > 0 else "Brak miejsca w oddziale.", "Do chorągwi dołącza %d ludzi." % n))
		list.add_child(got)
	for q in town.queue:
		list.add_child(UiTheme.label("W szkoleniu: %d× %s · jeszcze %d dni" % [int(q.n), DataDB.get_unit(q.uid).name, int(q.ready) - GameState.day], 21, UiTheme.GOLD))
	for kind in DataDB.realm.training.buildings:
		var b: Dictionary = DataDB.realm.training.buildings[kind]
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var lv := Realm.building_level(GameState, location_id, kind)
		var l := UiTheme.label("%s (%s) · poziom %d/%d · wolne miejsca: %d" % [b.name, b.desc, lv, Realm.max_level(location_id), Realm.slots_left(GameState, location_id, kind)], 22)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var cost := Realm.build_cost(GameState, location_id, kind)
		var up := UiTheme.make_button(("Zbuduj" if lv == 0 else "Rozbuduj") + " · %d zł" % cost if cost >= 0 else "Pełny")
		up.disabled = cost < 0 or GameState.gold < cost
		var k: String = kind
		up.pressed.connect(func(): _act(Realm.build(GameState, location_id, k), "Budowa skończona: %s." % b.name))
		row.add_child(up)
	for u in Realm.trainable(GameState, location_id):
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		row.add_child(ModalLayer.unit_info_column(u, " · %d dni" % Realm.train_days(u)))
		var uid: String = u.id
		var price := int(u.recruit_cost) * batch
		var tb := UiTheme.make_button("Szkol %d · %d zł" % [batch, price])
		tb.disabled = GameState.gold < price or Realm.slots_left(GameState, location_id, Realm.unit_kind(u)) < batch
		tb.pressed.connect(func():
			var e := Realm.train(GameState, location_id, uid, batch)
			EventBus.gold_changed.emit(GameState.gold)
			_act(e, "Rozpoczęto szkolenie."))
		row.add_child(tb)
	# doszkalanie własnych ludzi
	for uid in GameState.party:
		var to := String(DataDB.get_unit(uid).get("upgrades_to", ""))
		if to == "" or not Realm.trainable(GameState, location_id).has(DataDB.get_unit(to)):
			continue
		var n := mini(mini(batch, int(GameState.party[uid])), Realm.slots_left(GameState, location_id, Realm.unit_kind(DataDB.get_unit(to))))
		var price := Realm.upgrade_cost(uid) * n
		var from: String = uid
		var db := UiTheme.make_button("Doszkol %d× %s → %s · %d zł" % [n, DataDB.get_unit(uid).name, DataDB.get_unit(to).name, price])
		db.disabled = n <= 0 or GameState.gold < price
		db.pressed.connect(func():
			var e := Realm.drill_men(GameState, location_id, from, n)
			EventBus.party_changed.emit()
			_act(e, "Ludzie poszli na plac ćwiczeń."))
		list.add_child(db)
	button_row([_back_button()])


# --- werbunek ---

func _page_recruit() -> void:
	header(_kicker(), "Werbunek", 44)
	text(_status_line(), 22, UiTheme.GOLD)
	var loc := _loc()
	if not Economy.can_recruit_from(GameState.relation(GameState.location_faction(location_id)), DataDB.economy()):
		text("Tutejsi nie chcą służyć pod twoją chorągwią. Popraw stosunki z tą stroną, a wrócą chętni.", 24)
	else:
		var pool := GameState.recruit_pool(location_id)
		if pool.is_empty():
			text("Wszyscy chętni już się zaciągnęli. Nowi zjawią się za %d dni." % GameState.days_to_payday(), 24)
		else:
			var list := scroll_list(300)
			var ids := pool.keys()
			ids.sort_custom(func(a, b): return int(DataDB.get_unit(a).tier) < int(DataDB.get_unit(b).tier))
			for uid in ids:
				_recruit_row(list, uid, int(pool[uid]))
	button_row([_back_button()])


func _recruit_row(list: VBoxContainer, uid: String, available: int) -> void:
	var unit := DataDB.get_unit(uid)
	var cost := GameState.recruit_cost(location_id, uid)
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var row: HBoxContainer = pr[1]
	row.add_child(ModalLayer.unit_info_column(unit, " · chętnych: %d" % available))
	var room := GameState.party_limit() - GameState.party_size()
	var one := UiTheme.make_button("+1 · %d zł" % cost)
	one.disabled = room <= 0 or GameState.gold < cost
	one.pressed.connect(func(): _act(GameState.recruit(location_id, uid, 1), "Zaciągnięto: %s." % unit.name))
	row.add_child(one)
	var max_n := mini(available, mini(room, GameState.gold / maxi(cost, 1)))
	var all := UiTheme.make_button("+%d" % maxi(max_n, 1))
	all.disabled = max_n <= 1
	all.pressed.connect(func(): _act(GameState.recruit(location_id, uid, max_n), "Zaciągnięto: %s × %d." % [unit.name, max_n]))
	row.add_child(all)


# --- sanktuarium (Angels) ---

func _sanctuary_subtitle() -> String:
	match GameState.sanctuary_status(location_id):
		"offer": return "pielgrzymka i ofiara"
		"vigil": return "trwa czuwanie"
		"ready": return "czuwanie dobiegło końca"
		"locked": return "wymaga sławy"
		_: return "cud już się wydarzył"


func _page_sanctuary() -> void:
	var cfg: Dictionary = DataDB.angels
	var s: Dictionary = cfg.get("sanctuary", {})
	var tx: Dictionary = cfg.get("texts", {})
	header(_kicker(), "Sanktuarium na Jasnej Górze", 44)
	text("Pielgrzymi mówią, że komu wiara i zasługi starczą, tego nocą nawiedzają posłańcy z nieba. Przeor przyjmie twoją ofiarę i każe ci czuwać przed obrazem.", 23)
	text(_status_line(), 22, UiTheme.GOLD)
	var st := GameState.sanctuary_status(location_id)
	var acts := []
	match st:
		"offer":
			var b := UiTheme.make_button("Złóż ofiarę · %d zł" % int(s.get("donation", 0)), 0, true)
			b.subtitle = "potem czuwanie przez %d dni" % int(s.get("vigil_days", 3))
			b.disabled = GameState.gold < int(s.get("donation", 0))
			b.pressed.connect(func():
				var err := GameState.sanctuary_donate()
				_act(err, String(tx.get("vigil_start", "")) % int(s.get("vigil_days", 3))))
			acts.append(b)
		"vigil":
			text(String(tx.get("not_yet", "")) % Angels.vigil_days_left(cfg, GameState.angel_state, GameState.day), 24, UiTheme.PARCHMENT)
		"ready":
			var b := UiTheme.make_button("Przyjmij błogosławieństwo", 0, true)
			b.pressed.connect(func(): _act(GameState.sanctuary_claim(), String(tx.get("granted", ""))))
			acts.append(b)
		"locked":
			text("Zakonnicy nie znają jeszcze twojego imienia. Potrzebna sława: %d i życzliwość Korony." % int(s.get("min_fame", 0)), 24, UiTheme.PARCHMENT)
		_:
			text("Nie możesz już prosić o więcej. Anioł już nad tobą czuwa.", 24, UiTheme.PARCHMENT)
	acts.append(_back_button())
	button_row(acts)


# --- karczma ---

func _page_tavern() -> void:
	header(_kicker(), "Karczma", 44)
	if _rumor == "":
		_rumor = GameState.random_rumor()
	text("„%s”" % _rumor, 26, UiTheme.PARCHMENT)
	text("Morale oddziału: %d / %d" % [GameState.morale, int(DataDB.economy().get("morale_max", 100))], 22, UiTheme.GOLD)
	var cost := GameState.tavern_round_cost()
	var round := UiTheme.make_button("Postaw kolejkę · %d zł" % cost, 0, true)
	round.icon_name = "mug"
	if not GameState.can_buy_round(location_id):
		round.subtitle = "ludzie jeszcze nie wytrzeźwieli"
		round.disabled = true
	elif GameState.gold < cost:
		round.subtitle = "brak złota"
		round.disabled = true
	else:
		round.subtitle = "+%d morale" % int(DataDB.economy().get("tavern_round_morale", 8))
	round.pressed.connect(func(): _act(GameState.buy_round(location_id), "Kufle w górę! Ludzie wiwatują na twoją cześć."))
	var listen := UiTheme.make_button("Posłuchaj plotek")
	listen.pressed.connect(func():
		_rumor = GameState.random_rumor()
		_go("tavern"))
	_duel_card()
	var list := scroll_list(250 if _duel.is_empty() else 120)
	for q in GameState.completable_quests(location_id):
		_quest_row(list, q, true)
	for q in GameState.tavern_offers(location_id):
		_quest_row(list, q, false)
	for cid in GameState.companion_available(location_id):
		_companion_row(list, cid)
	if list.get_child_count() == 0:
		list.add_child(UiTheme.label("Nikt nie ma dziś dla ciebie roboty. Zajrzyj za tydzień.", 22, UiTheme.PARCHMENT_DIM))
	button_row([round, listen, _back_button()])


## Zadziorny szlachcic: raz na wizytę losujemy zaczepkę (Duels.should_offer); wybór: ignoruj / przeproś / na szable.
func _duel_card() -> void:
	if not _duel_rolled:
		_duel_rolled = true
		var d: Dictionary = DataDB.duels
		if Duels.should_offer(d, GameState.fame, GameState.day, GameState.duel_last_day, GameState.rng.randf()):
			_duel = Duels.make_offer(d, GameState.fame, GameState.location_faction(location_id), GameState.rng)
			GameState.duel_last_day = GameState.day
	if _duel.is_empty():
		return
	text(String(_duel.insult), 22, Color("f0c078"))
	var fight := UiTheme.make_button("Na szable!", 0, true)
	fight.subtitle = "do poddania"
	fight.pressed.connect(func():
		GameState.pending_battle = Duels.make_ctx(DataDB.duels, _duel)
		_duel = {}
		SaveSystem.autosave()
		Router.go(Router.BATTLE))
	var apo := UiTheme.make_button("Przeproś")
	apo.subtitle = "−%d zł, −%d sławy" % [int(DataDB.duels.outcomes.apologise.gold), -int(DataDB.duels.outcomes.apologise.fame)]
	apo.disabled = GameState.gold < int(DataDB.duels.outcomes.apologise.gold)
	apo.pressed.connect(func(): _duel_resolve("apologise"))
	var ign := UiTheme.make_button("Zignoruj")
	ign.subtitle = "−%d sławy" % -int(DataDB.duels.outcomes.ignore.fame)
	ign.pressed.connect(func(): _duel_resolve("ignore"))
	button_row([fight, apo, ign])


func _duel_resolve(choice: String) -> void:
	var o := Duels.apply(GameState, DataDB.duels, choice, _duel, GameState.rng, DataDB.items, int(DataDB.economy().get("morale_max", 100)))
	_duel = {}
	EventBus.gold_changed.emit(GameState.gold)
	EventBus.morale_changed.emit(GameState.morale)
	EventBus.notify.emit(String(o.text), "info")
	EventBus.party_changed.emit()
	_go("tavern")


func _quest_row(list: VBoxContainer, q: Dictionary, done: bool) -> void:
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var row: HBoxContainer = pr[1]
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	var name := UiTheme.label(("Do oddania: " if done else "Zlecenie: ") + String(q.name), 25, UiTheme.GOLD if done else UiTheme.PARCHMENT)
	name.add_theme_font_override("font", UiTheme.bold_font())
	col.add_child(name)
	var info := UiTheme.label("%s  ·  nagroda %d zł, sława +%d  ·  termin: dzień %d" % [q.text, int(q.reward_gold), int(q.reward_fame), int(q.deadline)], 19, UiTheme.PARCHMENT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 560
	col.add_child(info)
	row.add_child(col)
	var qid := int(q.id)
	if done:
		var b := UiTheme.make_button("Oddaj", 0, true)
		b.pressed.connect(func(): _act(GameState.complete_quest(qid), "Zlecenie wykonane! +%d zł" % int(q.reward_gold)))
		row.add_child(b)
	else:
		var b := UiTheme.make_button("Przyjmij")
		b.pressed.connect(func(): _act(GameState.accept_quest(location_id, qid), "Przyjęto: %s" % q.name))
		row.add_child(b)


func _companion_row(list: VBoxContainer, cid: String) -> void:
	var cd: Dictionary = DataDB.companions[cid]
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var row: HBoxContainer = pr[1]
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	var name := UiTheme.label("%s, %s" % [cd.name, cd.title], 25)
	name.add_theme_font_override("font", UiTheme.bold_font())
	col.add_child(name)
	var perk_txt := { "drill": "ludzie szybciej awansują", "heal": "ranni szybciej wracają", "trade": "lepsze ceny", "scout": "szybszy marsz" }
	var info := UiTheme.label("„%s”  ·  %s  ·  żołd %d zł/tydz." % [cd.story, perk_txt.get(cd.perk, ""), int(cd.wage)], 19, UiTheme.PARCHMENT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 560
	col.add_child(info)
	row.add_child(col)
	var price := int(round(float(cd.price) * (1.0 - GameState.trade_discount())))
	var b := UiTheme.make_button("Najmij · %d zł" % price)
	b.disabled = GameState.gold < price
	b.pressed.connect(func(): _act(GameState.hire_companion(cid), "%s dołącza do pocztu!" % cd.name))
	row.add_child(b)


# --- zbrojownia ---

var _armory_filter := ""   ## "" = wszystko, inaczej miejsce przedmiotu (np. "horse")


func _page_armory() -> void:
	header(_kicker(), "Zbrojownia", 44)
	text("Złoto: %d zł   ·   upust z handlu: %d%%" % [GameState.gold, int(round(GameState.trade_discount() * 100))], 22, UiTheme.GOLD)
	var filters := []
	for f in [["", "Wszystko"], ["weapon", "Broń"], ["armor", "Zbroje"], ["horse", "Konie"]]:
		var fb := UiTheme.make_button(("● " if _armory_filter == f[0] else "") + f[1])
		fb.pressed.connect(func():
			_armory_filter = f[0]
			_go("armory"))
		filters.append(fb)
	button_row(filters)
	var list := scroll_list(280)
	var slots: Dictionary = DataDB.hero.slots
	for id in GameState.shop_items(location_id):
		var it: Dictionary = DataDB.items[id]
		if _armory_filter != "" and it.slot != _armory_filter:
			continue
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		var worn: bool = GameState.hero.equipment.values().has(id)
		var name := UiTheme.label("%s %s" % [it.name, "★".repeat(int(it.tier))], 25, UiTheme.GOLD if worn else UiTheme.PARCHMENT)
		name.add_theme_font_override("font", UiTheme.bold_font())
		col.add_child(name)
		col.add_child(UiTheme.label("%s · %s" % [slots.get(it.slot, ""), item_stats(it)], 19, UiTheme.PARCHMENT_DIM))
		row.add_child(col)
		if worn:
			row.add_child(UiTheme.label("noszone", 20, UiTheme.GOLD))
		elif GameState.hero.inventory.has(id):
			var eq := UiTheme.make_button("Załóż")
			eq.pressed.connect(func():
				GameState.equip_item(id)
				_go("armory"))
			row.add_child(eq)
			var sell := UiTheme.make_button("Sprzedaj · %d zł" % GameState.item_sell_price(id))
			sell.pressed.connect(func(): _act(GameState.sell_item(id), "Sprzedano: %s" % it.name))
			row.add_child(sell)
		else:
			var price := GameState.item_buy_price(id)
			var buy := UiTheme.make_button("Kup · %d zł" % price)
			buy.disabled = GameState.gold < price
			buy.pressed.connect(func(): _act(GameState.buy_item(id), "Kupiono i założono: %s" % it.name))
			row.add_child(buy)
	# łupy z sakwy, których tu nie sprzedają w ofercie
	for id in GameState.hero.inventory:
		if GameState.shop_items(location_id).has(id):
			continue
		var it: Dictionary = DataDB.items[id]
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var row: HBoxContainer = pr[1]
		var l := UiTheme.label("%s (łup) · %s" % [it.name, item_stats(it)], 22)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var eq := UiTheme.make_button("Załóż")
		eq.pressed.connect(func():
			GameState.equip_item(id)
			_go("armory"))
		row.add_child(eq)
		var sell := UiTheme.make_button("Sprzedaj · %d zł" % GameState.item_sell_price(id))
		sell.pressed.connect(func(): _act(GameState.sell_item(id), "Sprzedano: %s" % it.name))
		row.add_child(sell)
	SpellBooks.add_rows(list, String(_loc().get("type", "village")), func(err: String, ok_text: String): _act(err, ok_text))   # księgi czarów
	button_row([_back_button()])


static func item_stats(it: Dictionary) -> String:
	var parts := []
	for k in [["attack", "atak +%d"], ["defense", "obrona +%d"], ["hp", "zdrowie +%d"], ["speed", "szybkość %+.1f"],
			["pistol_attack", "strzał +%d"], ["pistol_range", "zasięg %d"], ["trample", "tratowanie +%d"]]:
		var v := float(it.get(k[0], 0))
		if v != 0.0:
			parts.append(k[1] % (v if k[0] == "speed" else int(v)))
	if it.has("reload_mult") and float(it.reload_mult) != 1.0:
		parts.append("tempo cięć %+d%%" % int(round((1.0 - float(it.reload_mult)) * 100)))
	if it.get("slot", "") == "horse" and Horses.stat_text(it) != "":
		parts.append(Horses.stat_text(it))
	return ", ".join(parts) if not parts.is_empty() else "podstawowy"


# --- targ ---

func _page_market() -> void:
	header(_kicker(), "Targ", 44)
	text("Prowiant: %d racji. Oddział zjada %d racji dziennie, czyli zapasów starczy na %d dni." % [
		GameState.food, GameState.food_need(), GameState.days_of_food()], 24, UiTheme.PARCHMENT)
	text("Złoto: %d zł" % GameState.gold, 22, UiTheme.GOLD)
	var price := GameState.food_bundle_price(location_id)
	var bundle := int(DataDB.economy().get("food_bundle", 10))
	var buttons := []
	for k in [1, 5]:
		var b := UiTheme.make_button("Kup %d racji · %d zł" % [bundle * k, price * k], 0, k == 5)
		b.icon_name = "bread"
		b.disabled = GameState.gold < price * k
		b.pressed.connect(func(): _act(GameState.buy_food(location_id, k), "Kupiono %d racji." % (bundle * k)))
		buttons.append(b)
	# zapas na tydzień: tyle paczek, by starczyło na 7 dni
	var need := maxi(0, GameState.food_need() * 7 - GameState.food)
	var week_bundles := ceili(float(need) / bundle)
	var week := UiTheme.make_button("Na tydzień · %d zł" % (price * week_bundles))
	week.disabled = week_bundles <= 0 or GameState.gold < price
	week.pressed.connect(func(): _act(GameState.buy_food(location_id, week_bundles), "Zapasy uzupełnione."))
	buttons.append(week)
	button_row(buttons)
	button_row([_back_button()])


# --- odpoczynek ---

func _page_rest() -> void:
	header(_kicker(), "Postój", 44)
	var cfg := DataDB.economy()
	var pay := GameState.guard_pay(location_id)
	text("Dzień odpoczynku podnosi morale o %d, jeśli ludzie mają co jeść. Służba w straży przynosi dniówkę (%d zł), ale ludzie się nudzą. Prowiant i żołd liczą się jak zwykle." % [
		int(cfg.get("morale_rest_per_day", 3)), pay], 23)
	text("Morale: %d   ·   Prowiant: %d dni   ·   Żołd (%d zł) za %d dni" % [
		GameState.morale, GameState.days_of_food(), GameState.weekly_wage(), GameState.days_to_payday()], 22, UiTheme.GOLD)
	var rest := UiTheme.make_button("Odpocznij dzień", 0, true)
	rest.icon_name = "tent"
	rest.pressed.connect(func():
		GameState.rest_day()
		EventBus.notify.emit("Mija dzień %d. Ludzie odpoczęli." % GameState.day, "info")
		_go("rest"))
	var guard := UiTheme.make_button("Straż · +%d zł" % pay)
	guard.icon_name = "coin"
	guard.disabled = pay <= 0
	guard.pressed.connect(func():
		var got := GameState.guard_duty(location_id)
		EventBus.notify.emit("Dzień %d. Za służbę w straży: +%d zł." % [GameState.day, got], "good")
		_go("rest"))
	button_row([rest, guard])
	button_row([_back_button()])


# --- kupiec ---

func _page_trade() -> void:
	header(_kicker(), "Kupiec", 44)
	GameState.remember_prices(location_id)
	var gcfg := DataDB.goods_cfg
	var used := Trade.cargo_weight(gcfg, GameState.cargo)
	var cap := Trade.capacity(gcfg, GameState.party_size() + 1)
	text("Złoto: %d zł   ·   Wozy: %d / %d   ·   Kupuj tanio tam, gdzie produkują, sprzedawaj tam, gdzie brakuje." % [GameState.gold, used, cap], 21, UiTheme.GOLD)
	var bar := ProgressBar.new()
	bar.max_value = maxi(cap, 1)
	bar.value = used
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	body.add_child(bar)
	var list := scroll_list(300)
	for g in gcfg.get("goods", []):
		_trade_row(list, g)
	button_row([_back_button()])


func _trade_row(list: VBoxContainer, g: Dictionary) -> void:
	var gid: String = g.id
	var owned := int(GameState.cargo.get(gid, 0))
	var pr := ModalLayer.list_row()
	list.add_child(pr[0])
	var row: HBoxContainer = pr[1]
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	var buy1 := GameState.trade_buy_total(location_id, gid, 1)
	var sell1 := GameState.trade_sell_total(location_id, gid, 1)
	var name := UiTheme.label("%s  ·  masz: %d" % [g.name, owned], 25, UiTheme.GOLD if owned > 0 else UiTheme.PARCHMENT)
	name.add_theme_font_override("font", UiTheme.bold_font())
	col.add_child(name)
	var hint := ""
	var best := GameState.best_known_sell(gid, location_id)
	if not best.is_empty() and int(best.sell) > int(sell1 * 1.1) + 1:
		hint = "  ·  najlepiej sprzedasz: %s, %d zł (dzień %d)" % [DataDB.get_location(best.loc).get("name", "?"), int(best.sell), int(best.day)]
	var info := UiTheme.label("kupno %d zł  ·  skup %d zł  ·  waga %d%s" % [buy1, sell1, int(g.weight), hint], 19, UiTheme.PARCHMENT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 430
	col.add_child(info)
	row.add_child(col)
	for n in [5, 1]:
		var s := UiTheme.make_button("−%d" % n)
		s.disabled = owned < n
		s.pressed.connect(func(): _act(GameState.trade_sell(location_id, gid, n), ""))
		row.add_child(s)
	for n in [1, 5]:
		var b := UiTheme.make_button("+%d" % n)
		b.disabled = GameState.gold < GameState.trade_buy_total(location_id, gid, n) or GameState.cargo_free_for(gid) < n
		b.pressed.connect(func(): _act(GameState.trade_buy(location_id, gid, n), ""))
		row.add_child(b)
