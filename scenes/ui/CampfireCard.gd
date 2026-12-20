class_name CampfireCard
extends ModalLayer
## Karty towarzyszy na mapie: scena rekrutacji, wieczór przy ognisku (wybory wpływają na lojalność),
## cel osobistego zadania i jego ukończenie. Węzeł pilnuje też kolejki GameState.companion_story.pending
## i wejścia do miast (kroki "jedź do"). Logika w logic/Campfire.gd.

var _timer := 0.0
var _busy := false


func _ready() -> void:
	super._ready()
	layer = 7
	EventBus.location_entered.connect(func(loc: String): GameState.companion_visit(loc))


func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.5 or _busy:
		return
	_timer = 0.0
	var q: Array = GameState.companion_story.pending
	if q.is_empty() or get_tree().paused:
		return
	for m in get_tree().get_nodes_in_group("modal"):
		if m != self and m.visible:
			return
	_busy = true
	_show(q.pop_front())


func _show(p: Dictionary) -> void:
	var cfg: Dictionary = DataDB.campfire
	var id := String(p.get("id", ""))
	var cd: Dictionary = DataDB.companions.get(id, {})
	match String(p.kind):
		"recruit":
			var rc: Dictionary = cd.get("recruit", {})
			_card("Nowy towarzysz", String(rc.get("title", cd.get("name", ""))), String(rc.get("text", "")), rc.get("choices", []),
				func(i: int): _after_recruit(id, cd, i), "")
		"camp":
			var sc := Campfire.scene_by_id(cfg.get("scenes", []), String(p.scene))
			if sc.is_empty() or not _scene_ok(sc):
				_done()
				return
			_card("Przy ognisku" if not sc.get("quarrel", false) else "Zgrzyt w obozie", String(sc.title), String(sc.text), sc.choices,
				func(i: int): _after_camp(sc, i), "")
		"quest_start":
			var st := Campfire.quest_step(GameState.companion_story, id, cd)
			if st.is_empty():
				_done()
				return
			_info("Sprawa towarzysza", String(st.get("title", "")), "%s\n\n%s" % [st.text, Campfire.quest_line(GameState.companion_story, id, cd, DataDB.locations)], "Zapamiętane")
		"quest_done":
			var lines := _reward_lines(p.get("reward", {}))
			var kick := "Sprawa zakończona" if p.get("finished", false) else "Krok ukończony"
			_info(kick, String(p.title), String(p.done) + ("\n\n" + lines if lines != "" else ""), "Dalej")
		_:
			_done()


func _scene_ok(sc: Dictionary) -> bool:
	for id in sc.get("who", []):
		if not GameState.companions.has(id):
			return false
	return true


func _card(kicker: String, title: String, txt: String, choices: Array, on_pick: Callable, who_line: String) -> void:
	clear_body()
	card.accent = Color("c9a24a")
	header(kicker, title, 46)
	if who_line != "":
		text(who_line, 21, UiTheme.GOLD)
	text(txt, 25, UiTheme.PARCHMENT)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	body.add_child(sp)
	for i in choices.size():
		var ch: Dictionary = choices[i]
		var b := UiTheme.make_button(String(ch.text))
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if String(ch.get("hint", "")) != "":
			b.subtitle = String(ch.hint)
		var idx := i
		b.pressed.connect(func(): on_pick.call(idx))
		body.add_child(b)
	open_anim()


func _info(kicker: String, title: String, txt: String, btn: String) -> void:
	clear_body()
	card.accent = Color("8ab86a")
	header(kicker, title, 44)
	text(txt, 25, UiTheme.PARCHMENT)
	var go := UiTheme.make_button(btn, 0, true)
	go.custom_minimum_size = Vector2(0, 64)
	go.pressed.connect(_done)
	button_row([go])
	open_anim()


func _result(title: String, txt: String, lines: String) -> void:
	clear_body()
	card.accent = Color("8ab86a")
	header(title, "Rozstrzygnięcie", 42)
	text(txt, 25, UiTheme.PARCHMENT)
	if lines != "":
		text(lines, 23, Color("f2c15a"))
	var go := UiTheme.make_button("Dalej", 0, true)
	go.custom_minimum_size = Vector2(0, 64)
	go.pressed.connect(_done)
	button_row([go])


func _done() -> void:
	close()
	_busy = false


func _after_recruit(id: String, cd: Dictionary, idx: int) -> void:
	var r := Campfire.apply_recruit_choice(GameState.companion_story, id, cd, idx, DataDB.campfire)
	_apply_gold(int(r.gold))
	_result(String(cd.get("recruit", {}).get("title", "")), String(r.text), _gold_line(int(r.gold)))


func _after_camp(sc: Dictionary, idx: int) -> void:
	var r := Campfire.apply_choice(GameState.companion_story, sc, idx, DataDB.campfire)
	_apply_gold(int(r.gold))
	if int(r.morale) != 0:
		GameState.morale = clampi(GameState.morale + int(r.morale), 0, 100)
		EventBus.morale_changed.emit(GameState.morale)
	var parts := []
	for id in r.changes:
		var d: int = int(r.changes[id])
		if d != 0:
			parts.append("%s %s%d" % [DataDB.companions.get(id, {}).get("name", id), "+" if d > 0 else "−", absi(d)])
	var gl := _gold_line(int(r.gold))
	if gl != "":
		parts.append(gl)
	var left := []
	for id in r.leave:
		var nm := String(DataDB.companions.get(id, {}).get("name", id))
		GameState.companions.erase(id)
		GameState.companion_roles.erase(id)
		left.append(nm)
		Chronicle.add_log(GameState, { "day": GameState.day, "id": "comp_quarrel_%s_%d" % [id, GameState.day], "kind": "personal",
			"title": "%s odchodzi po kłótni" % nm, "text": "Po sprzeczce przy ognisku %s zabrał juki i odjechał w noc." % nm })
	var txt := String(r.text)
	if not left.is_empty():
		txt += "\n\nOdchodzi z pocztu: %s." % ", ".join(PackedStringArray(left))
		EventBus.party_changed.emit()
	_result(String(sc.title), txt, "  ·  ".join(PackedStringArray(parts)) + ("  (lojalność)" if not parts.is_empty() else ""))


func _apply_gold(g: int) -> void:
	if g != 0:
		GameState.gold = maxi(0, GameState.gold + g)
		EventBus.gold_changed.emit(GameState.gold)


func _gold_line(g: int) -> String:
	if g == 0:
		return ""
	return "%s%d zł" % ["+" if g > 0 else "−", absi(g)]


func _reward_lines(rw: Dictionary) -> String:
	var parts := []
	if int(rw.get("gold", 0)) != 0:
		parts.append(_gold_line(int(rw.gold)))
	if int(rw.get("fame", 0)) != 0:
		parts.append("+%d sławy" % int(rw.fame))
	if int(rw.get("loyalty", 0)) != 0:
		parts.append("+%d lojalności" % int(rw.loyalty))
	if rw.has("boost"):
		parts.append("trwałe wzmocnienie towarzysza")
	return "  ·  ".join(PackedStringArray(parts))
