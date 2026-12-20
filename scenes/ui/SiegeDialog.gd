class_name SiegeDialog
extends ModalLayer
## Obóz oblężniczy pod wrogim miastem: stan załogi i jej zapasów, wieści o odsieczy,
## a do wyboru: czekać (głód robi swoje), szturmować albo odstąpić. Po zdobyciu: łup albo łaska.
## Logika w logic/SiegeRules.gd; tu tylko prezentacja.

signal assault_pressed                 # mapa uruchamia bitwę pod murami (pending_battle gotowe)
signal relief_arrived(party: Dictionary)   # odsiecz stanęła pod obozem: mapa otwiera starcie
signal finished                        # okno zamknięte (oblężenie trwa albo się skończyło)

var _news: Array = []                  # [tekst, kolor] z ostatniego dnia


func open_for(loc_id: String) -> void:
	_news = []
	if GameState.player_siege.is_empty():
		var err := SiegeRules.begin(GameState, loc_id)
		if err != "":
			EventBus.notify.emit(err, "warn")
			return
		_news.append(["Bramy zatrzaśnięte, na murach zapalono pochodnie. Załoga szykuje się do obrony.", UiTheme.PARCHMENT])
	_show()
	open_anim()


func _loc_name() -> String:
	return DataDB.get_location(String(GameState.player_siege.get("loc", ""))).get("name", "")


func _show() -> void:
	clear_body()
	var st: Dictionary = GameState.player_siege
	if st.is_empty():
		close()
		return
	card.accent = DataDB.faction_color(String(st.get("owner", "")))
	card.queue_redraw()
	if bool(st.get("await_choice", false)):
		_show_choice()
		return
	header("Oblężenie · dzień %d" % (int(st.days) + 1), _loc_name(), 54)
	var walls := "kamienne mury i baszty" if SiegeRules.walls_of(String(st.type)) == "stone" else "drewniana palisada"
	var ft := SiegeRules.defence_title(String(st.loc))
	if ft != "":
		text("%s: wzmocnione mury, dodatkowe baszty i wyborna załoga." % ft, 22, Color("e0b060"))
	text("Miasto chroni %s. Wyważcie bramę taranem albo wejdźcie po drabinach i zajmijcie plac z chorągwią." % walls, 22)
	var food := float(st.food)
	var food_txt := "Zapasy załogi: na %d dni" % int(ceil(food)) if food > 0.0 else "Załoga głoduje!"
	text("Załoga: %d ludzi (było %d)   ·   %s" % [int(st.garrison), int(st.garrison_start), food_txt], 23,
		Color("f08a7a") if food <= 0.0 else UiTheme.GOLD)
	var eta := int(st.get("relief_eta", -1))
	if eta > 0:
		text("Zwiadowcy: odsiecz nadciąga, będzie pod miastem za %d %s!" % [eta, "dzień" if eta == 1 else "dni"], 23, Color("f2c15a"))
	text("Twoi: %d ludzi   ·   Prowiant: %d dni   ·   Morale: %d" % [GameState.party_size(), GameState.days_of_food(), GameState.morale], 22)
	for n in _news:
		text(String(n[0]), 21, n[1])
	var wait := UiTheme.make_button("Czekaj dzień")
	wait.icon_name = "tent"
	wait.subtitle = "głód osłabia załogę"
	wait.pressed.connect(_on_wait)
	var storm := UiTheme.make_button("Szturm!", 0, true)
	storm.icon_name = "sword"
	storm.subtitle = "bitwa pod murami"
	storm.pressed.connect(func():
		SiegeRules.assault(GameState)
		close()
		assault_pressed.emit())
	var lift := UiTheme.make_button("Odstąp")
	lift.icon_name = "march"
	lift.pressed.connect(func():
		SiegeRules.lift(GameState)
		EventBus.notify.emit("Zwinęliście obóz spod %s." % _loc_name(), "info")
		close()
		finished.emit())
	var back := UiTheme.make_button("Do obozu")
	back.icon_name = "flag"
	back.pressed.connect(func():
		close()
		finished.emit())
	button_row([wait, storm])
	button_row([lift, back])


func _on_wait() -> void:
	_news = []
	var name := _loc_name()
	var relief := {}
	for e in SiegeRules.wait(GameState):
		match String(e.type):
			"starving":
				_news.append(["W mieście skończył się prowiant. Załoga zaczyna głodować.", Color("b9dc8a")])
			"losses":
				_news.append(["Głód i choroby: załoga straciła %d ludzi." % int(e.n), Color("b9dc8a")])
			"surrender":
				EventBus.notify.emit("%s się poddaje! Bramy otwarte." % name, "good")
			"relief_coming":
				_news.append(["Zwiadowcy donoszą: z odsieczą nadciąga wojsko, będzie tu za %d dni." % int(e.eta), Color("f2c15a")])
			"relief_arrived":
				relief = e.get("party", {})
	if GameState.food <= 0:
		_news.append(["W obozie skończył się prowiant!", Color("f08a7a")])
	if not relief.is_empty():
		EventBus.notify.emit("Odsiecz pod %s! %s uderza na obóz." % [name, String(relief.get("name", "Wojsko"))], "bad")
		close()
		relief_arrived.emit(relief)
		return
	call_deferred("_show")


func _show_choice() -> void:
	var st: Dictionary = GameState.player_siege
	header("Miasto zdobyte", _loc_name(), 54)
	text("Mieszczanie czekają na twoje słowo. Żołnierze patrzą na kramy i piwnice.", 23, UiTheme.PARCHMENT)
	var cap: Dictionary = DataDB.sieges.get("capture", {})
	var loot := UiTheme.make_button("Złup", 0, false)
	loot.icon_name = "coin"
	loot.subtitle = "+%d zł, morale +%d, stosunki %d" % [SiegeRules.loot_gold(st, DataDB.sieges), int(cap.get("loot_morale", 8)), int(cap.get("loot_relation", -15))]
	loot.pressed.connect(_choose.bind("loot"))
	var spare := UiTheme.make_button("Oszczędź", 0, true)
	spare.icon_name = "star"
	spare.subtitle = "sława +%d, stosunki +%d" % [int(cap.get("spare_fame", 30)), int(cap.get("spare_relation", 4))]
	spare.pressed.connect(_choose.bind("spare"))
	button_row([loot, spare])


func _choose(choice: String) -> void:
	var t := SiegeRules.resolve(GameState, choice)
	EventBus.notify.emit(t, "good" if choice == "spare" else "warn")
	close()
	finished.emit()
