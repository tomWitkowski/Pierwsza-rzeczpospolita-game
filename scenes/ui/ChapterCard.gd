class_name ChapterCard
extends ModalLayer
## Karty kampanii 1648-51 (logic/Campaign.gd): rozdziały z wyborem strony, listy od wodzów (oferty zadań),
## wyniki bitew historycznych i ekran zakończenia. Kolejka siedzi w GameState.campaign.pending, więc karta
## bez odpowiedzi wraca po wczytaniu zapisu. Osobne okno `open_site` pozwala dołączyć do bitwy historycznej.

var _was_paused := false
var _pausing := false
var _current: Dictionary = {}
var _site := ""


func _init() -> void:
	super()
	layer = 11


func _ready() -> void:
	super()
	EventBus.chapter_card_queued.connect(_pump)
	_pump.call_deferred()


func _pause() -> void:
	if not _pausing and is_inside_tree():
		_was_paused = get_tree().paused
		get_tree().paused = true
		_pausing = true


func _unpause() -> void:
	if _pausing and is_inside_tree():
		get_tree().paused = _was_paused
	_pausing = false


func _other_modal_open() -> bool:
	for m in get_tree().get_nodes_in_group("modal"):
		if m != self and m.visible:
			return true
	return false


## Pokazuje najstarszą kartę z kolejki, gdy żadne inne okno nie jest otwarte.
func _pump() -> void:
	if not is_inside_tree() or visible or _site != "":
		return
	var pend: Array = GameState.campaign.get("pending", [])
	if pend.is_empty():
		return
	if _other_modal_open():
		get_tree().create_timer(0.6, true).timeout.connect(_pump)
		return
	_current = pend[0]
	build_card(_current)
	_pause()
	open_anim()


func build_card(card: Dictionary) -> void:
	clear_body()
	var kind := String(card.get("kind", "chapter"))
	var when := Chronicle.date_text(GameState.day)
	header("%s · %s" % [String(card.get("kicker", "Kampania")), when], String(card.title), 50)
	var t := text(String(card.text), 27, UiTheme.PARCHMENT)
	t.custom_minimum_size.y = 120
	if String(card.get("goal", "")) != "":
		var g := text("Cel: " + String(card.goal), 24, Color("f2c15a"))
		g.custom_minimum_size.y = 40
	var choices: Array = card.get("choices", [])
	if choices.is_empty():
		var ok := UiTheme.make_button("Dalej" if kind != "result" else "Rozumiem", 0, true)
		ok.pressed.connect(func(): _choose(""))
		button_row([ok])
		return
	for ch in choices:
		var b := UiTheme.make_button(String(ch.text), 0, ch == choices[0])
		if String(ch.get("sub", "")) != "":
			b.subtitle = String(ch.sub)
		var cid := String(ch.id)
		b.pressed.connect(func(): _choose(cid))
		button_row([b])


func _choose(choice_id: String) -> void:
	var pend: Array = GameState.campaign.get("pending", [])
	if not pend.is_empty() and pend[0] == _current:
		pend.pop_front()
	var card := _current
	_current = {}
	Campaign.on_choice(GameState, String(card.get("id", "")), choice_id)
	close()
	if String(card.get("kind", "")) == "ending" and choice_id == "menu":
		_unpause()
		SaveSystem.autosave()
		Router.go(Router.MAIN_MENU)
		return
	if GameState.campaign.get("pending", []).is_empty():
		_unpause()
	else:
		get_tree().create_timer(0.3, true).timeout.connect(_pump)


# ---------------------------------------------------------------- bitwa historyczna na mapie

## Okno przy znaczniku bitwy: wybór strony albo wycofanie.
func open_site(id: String) -> void:
	var d := Campaign.site_def(id)
	if d.is_empty() or Campaign.site_state(GameState, id) != "open":
		return
	_site = id
	clear_body()
	header("Wielka bitwa · " + Chronicle.date_text(GameState.day), String(d.name), 54)
	text(String(d.intro), 25, UiTheme.PARCHMENT)
	var cf := Campaign.c()
	var rows: Array = []
	for side in ["korona", "kozacy"]:
		var sd: Dictionary = d.sides[side]
		var sctx := Campaign.battle_ctx(GameState, id, side)
		var ours := 0
		var their := 0
		for uid in sctx.enemy_units:
			their += int(sctx.enemy_units[uid])
		for uid in sctx.ally_units:
			ours += int(sctx.ally_units[uid])
		var b := UiTheme.make_button("Dołącz: %s" % sd.name, 0, side == "korona")
		b.subtitle = "po twojej stronie ok. %d żołnierzy, przeciw ok. %d" % [ours, their]
		var s: String = side
		b.pressed.connect(func(): _join(id, s))
		rows.append(b)
	for b in rows:
		button_row([b])
	var later := UiTheme.make_button("Nie teraz")
	later.pressed.connect(_close_site)
	button_row([later])
	_pause()
	open_anim()


func _close_site() -> void:
	_site = ""
	_unpause()
	close()
	_pump.call_deferred()


func _join(id: String, side: String) -> void:
	var ctx := Campaign.join(GameState, id, side)
	GameState.pending_battle = ctx
	_site = ""
	_unpause()
	SaveSystem.autosave()
	Router.go(Router.BATTLE)
