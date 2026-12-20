class_name PrisonerDialog
extends ModalLayer
## Rozmowa po bitwie z wodzem: jeniec gracza (okup, wolność, wydanie władzom, obóz)
## albo gracz w niewoli wodza (okup, ucieczka, cierpliwe czekanie).

signal finished

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	super()
	layer = 9


func open_prisoner(lord_id: String) -> void:
	_rng.randomize()
	var ld := Lords.def(lord_id)
	if ld.is_empty():
		GameState.lord_event = {}
		finished.emit()
		return
	clear_body()
	card.accent = DataDB.faction_color(String(ld.faction))
	header("Jeniec · " + DataDB.get_faction(String(ld.faction)).get("name", ""), String(ld.name), 50)
	text("%s · %s" % [ld.title, ", ".join(PackedStringArray(Lords.trait_names(lord_id)))], 22, UiTheme.GOLD)
	text(String(ld.bio), 21, UiTheme.PARCHMENT_DIM)
	text("„%s”" % Lords.captive_line(lord_id, _rng), 25, UiTheme.PARCHMENT)
	var mem := Lords.memory_lines(lord_id, 2)
	if not mem.is_empty():
		text("\n".join(PackedStringArray(mem)), 19, UiTheme.PARCHMENT_DIM)
	var fac := String(ld.faction)
	var enemy_side := GameState.is_hostile(fac) or fac == "bandy" or fac == "pomiot"
	var opts := Lords.prisoner_options(lord_id, GameState.gold, GameState.player_faction, enemy_side)
	var buttons := []
	for o in opts:
		var b := UiTheme.make_button(String(o.text))
		b.subtitle = String(o.sub)
		b.disabled = not bool(o.enabled)
		var choice := String(o.id)
		b.pressed.connect(func(): _decide_prisoner(lord_id, choice))
		buttons.append(b)
	for i in range(0, buttons.size(), 2):
		button_row(buttons.slice(i, mini(i + 2, buttons.size())))
	open_anim()


func _decide_prisoner(lord_id: String, choice: String) -> void:
	var rep := GameState.resolve_prisoner(lord_id, choice)
	_result("Rozmowa zakończona", String(rep.get("text", "")))


## Gracz pokonany i pojmany. event = GameState.lord_event.
func open_captured(event: Dictionary) -> void:
	_rng.randomize()
	var lid := String(event.get("lord_id", ""))
	var o: Dictionary = event.get("outcome", {})
	var ld := Lords.def(lid)
	clear_body()
	card.accent = UiTheme.CRIMSON
	header("W niewoli", String(ld.get("name", "Nieprzyjaciel")), 50)
	text("„%s”" % Lords.captor_line(lid, _rng).trim_prefix("„").trim_suffix("”"), 25, UiTheme.PARCHMENT)
	var kind := String(o.get("kind", "dungeon"))
	match kind:
		"released":
			text("Dowódca uznaje twoją dzielność i puszcza cię wolno.", 23, UiTheme.PARCHMENT_DIM)
			var ok := UiTheme.make_button("Odjedź", 0, true)
			ok.pressed.connect(func(): _decide_capture("accept"))
			button_row([ok])
		_:
			var l := "Straty, jeśli poczekasz: %d zł, %d przedm., %d dni w niewoli." % [int(o.gold_lost), int(o.items_lost), int(o.days)]
			if float(o.get("men_share", 0.0)) > 0.0:
				l += " Część twoich ludzi zostanie rozstrzelana."
			text(l, 21, UiTheme.PARCHMENT_DIM)
			var pay := UiTheme.make_button("Zapłać okup: %d zł" % int(o.ransom))
			pay.subtitle = "bez strat w ekwipunku"
			pay.disabled = GameState.gold < int(o.ransom)
			pay.pressed.connect(func(): _decide_capture("ransom"))
			var esc := UiTheme.make_button("Spróbuj uciec")
			esc.subtitle = "szansa: %d%%" % int(round(Lords.escape_chance(GameState.hero) * 100.0))
			esc.pressed.connect(func(): _decide_capture("escape"))
			var wait := UiTheme.make_button("Czekaj cierpliwie")
			wait.subtitle = "stracisz złoto i ekwipunek"
			wait.pressed.connect(func(): _decide_capture("accept"))
			button_row([pay, esc, wait])
	open_anim()


func _decide_capture(choice: String) -> void:
	var rep := GameState.resolve_capture(choice)
	var lines := [String(rep.get("text", ""))]
	if int(rep.get("gold_lost", 0)) > 0:
		lines.append("Stracone złoto: %d zł." % int(rep.gold_lost))
	var lost := []
	for id in rep.get("items_lost", []):
		lost.append(String(DataDB.items.get(id, {}).get("name", id)))
	if not lost.is_empty():
		lines.append("Stracony ekwipunek: " + ", ".join(PackedStringArray(lost)) + ".")
	var men := 0
	for uid in rep.get("men_lost", {}):
		men += int(rep.men_lost[uid])
	if men > 0:
		lines.append("Rozstrzelani żołnierze: %d." % men)
	lines.append("Budzisz się w: %s." % _nearest_name())
	_result("Wolność", "\n".join(PackedStringArray(lines)))


func _nearest_name() -> String:
	var id := Lords.nearest_place_id(GameState.party_position.x, GameState.party_position.z)
	return String(DataDB.get_location(id).get("name", "obozie"))


func _result(title: String, body_text: String) -> void:
	clear_body()
	header("Skutki", title, 44)
	var t := text(body_text, 24, UiTheme.PARCHMENT)
	t.custom_minimum_size.y = 120
	var ok := UiTheme.make_button("Dalej", 0, true)
	ok.pressed.connect(func():
		close()
		finished.emit())
	button_row([ok])
