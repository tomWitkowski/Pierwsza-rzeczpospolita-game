class_name EventDialog
extends ModalLayer
## Okno zdarzenia losowego na mapie: tytuł, opis, 2–3 wybory, potem wynik i „Dalej”.
## Skutki stosuje MapEvents.apply na stanie GameState.

## Zdarzenie zamknięte; report: { text, lines, battle }.
signal finished(report: Dictionary)

var event: Dictionary = {}


func open_event(ev: Dictionary) -> void:
	event = ev
	clear_body()
	card.accent = Color("c9a24a")
	header(String(ev.get("kicker", "Na szlaku")), String(ev.title), 50)
	text(String(ev.text), 25, UiTheme.PARCHMENT)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	body.add_child(spacer)
	for ch in ev.choices:
		body.add_child(_choice_button(ch))
	open_anim()


func _choice_button(ch: Dictionary) -> Control:
	var b := UiTheme.make_button(String(ch.text))
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sub := String(ch.get("hint", ""))
	if sub != "":
		b.subtitle = sub
	b.disabled = not MapEvents.choice_available(ch, _state())
	b.pressed.connect(func(): _choose(ch))
	return b


func _state() -> Dictionary:
	return { "gold": GameState.gold, "food": GameState.food }


func _choose(ch: Dictionary) -> void:
	var outcome := MapEvents.resolve(ch, GameState.hero, GameState.rng)
	var report := apply_to_game(outcome)
	_show_result(report, outcome)


## Stosuje wynik do GameState i wysyła sygnały odświeżenia. Zwraca raport.
static func apply_to_game(outcome: Dictionary) -> Dictionary:
	var names := {}
	for f in DataDB.factions.values():
		names[f.id] = String(f.name)
	var st := {
		"gold": GameState.gold, "food": GameState.food, "morale": GameState.morale, "fame": GameState.fame,
		"party": GameState.party, "wounded": GameState.wounded, "relations": GameState.faction_relations,
		"hero": GameState.hero, "party_limit": GameState.party_limit(), "faction_names": names,
	}
	var report := MapEvents.apply(outcome, st, GameState.rng, DataDB.units, DataDB.items, DataDB.hero)
	GameState.gold = int(st.gold)
	GameState.food = int(st.food)
	GameState.morale = int(st.morale)
	GameState.fame = int(st.fame)
	EventBus.gold_changed.emit(GameState.gold)
	EventBus.food_changed.emit(GameState.food)
	EventBus.morale_changed.emit(GameState.morale)
	EventBus.party_changed.emit()
	return report


func _show_result(report: Dictionary, outcome: Dictionary) -> void:
	clear_body()
	var good: bool = outcome.get("success", true)
	card.accent = Color("8ab86a") if good else Color("c05a4a")
	header(String(event.title), "Rozstrzygnięcie", 44)
	text(String(report.text), 25, UiTheme.PARCHMENT)
	if not report.lines.is_empty():
		text("  ·  ".join(report.lines), 23, Color("f2c15a"))
	if not (report.battle as Dictionary).is_empty():
		text("Do broni!", 26, Color("f08a7a"))
	var go := UiTheme.make_button("Dalej", 0, true)
	go.custom_minimum_size = Vector2(0, 64)
	go.pressed.connect(func():
		close()
		finished.emit(report))
	button_row([go])
