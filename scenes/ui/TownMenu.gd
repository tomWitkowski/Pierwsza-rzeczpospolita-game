class_name TownMenu
extends ModalLayer
## Menu miasta: strona główna z kafelkami usług oraz podstrony
## Werbunek, Karczma, Targ i Odpoczynek. Cała logika siedzi w GameState/Economy;
## tu jest tylko prezentacja i przyciski.

signal leave_pressed
signal party_pressed

const TYPE_NAMES := { "city": "Miasto", "town": "Miasteczko", "fort": "Twierdza", "village": "Wieś" }
const BLURBS := {
	"city": "Za murami gwar kupców i cechów. Oddział rozbił obóz przed bramą.",
	"town": "Rynek, karczma i kilka kramów. Ludzie odpoczywają przy ogniskach.",
	"fort": "Wały, palisada i działa na basztach. Załoga przygląda się twoim ludziom.",
	"village": "Kilka chat, cerkiewka i pastwisko. Chłopi patrzą nieufnie na zbrojnych.",
}

var location_id := ""
var page := "home"
var _rumor := ""


func open(p_location_id: String) -> void:
	location_id = p_location_id
	_rumor = ""
	card.accent = DataDB.faction_color(DataDB.get_location(location_id).get("faction", ""))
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
		_: _page_home()


func _loc() -> Dictionary:
	return DataDB.get_location(location_id)


func _kicker() -> String:
	var loc := _loc()
	return "%s · %s" % [TYPE_NAMES.get(loc.get("type", ""), ""), DataDB.get_faction(loc.get("faction", "")).get("name", "")]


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
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	body.add_child(grid)
	for t in tiles:
		var b := UiTheme.make_button(t[0])
		b.icon_name = t[1]
		b.subtitle = t[3]
		b.align_left = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 100
		b.pressed.connect(_go.bind(t[2]))
		grid.add_child(b)

	var party := UiTheme.make_button("Oddział")
	party.icon_name = "men"
	party.pressed.connect(func(): party_pressed.emit())
	var leave := UiTheme.make_button("Wyrusz w drogę", 0, true)
	leave.icon_name = "march"
	leave.pressed.connect(func(): leave_pressed.emit())
	button_row([party, leave])


# --- werbunek ---

func _page_recruit() -> void:
	header(_kicker(), "Werbunek", 44)
	text(_status_line(), 22, UiTheme.GOLD)
	var loc := _loc()
	if not Economy.can_recruit_from(GameState.relation(loc.get("faction", "")), DataDB.economy()):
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
	button_row([round, listen])
	button_row([_back_button()])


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
