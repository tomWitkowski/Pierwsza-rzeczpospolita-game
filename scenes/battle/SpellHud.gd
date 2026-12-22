class_name SpellHud
extends CanvasLayer
## Czary bohatera w bitwie: pasek many i przycisk CZAR poza widokiem zza ramienia
## (w widoku zza ramienia przycisk i pasek many rysuje AimHud), wybór czaru (jeden przycisk
## + "następny"), celowanie dotknięciem w ziemię oraz efekty SpellFX. Logika czarów jest w
## Spells (sim.spells); tu tylko sterowanie, cel i oprawa. Battle woła setup() i frame().

var battle: Node
var sim: BattleSim
var fx: SpellFX
var _panel: Control
var _root: Control
var _mana_bar: ColorRect
var _mana_back: ColorRect
var _cast: EpicButton
var _change: EpicButton        # zmiana czaru w widoku z góry
var _list: VBoxContainer       # okienko wyboru czaru w widoku z góry
var _catch: Control
var _armed := false
var _ui: Dictionary = {}


## Dołącza obsługę czarów do bitwy. Zwraca null, gdy bohater nie zna żadnego czaru
## (wtedy zdarzenia czarów i tak rysuje SpellFX, bo czarują też wrogowie).
static func attach(b: Node) -> SpellHud:
	var h := SpellHud.new()
	h.battle = b
	h.sim = b.sim
	b.add_child(h)
	h._build()
	return h


func _build() -> void:
	layer = 4
	_ui = Spells.load_data().get("ui", {})
	fx = SpellFX.new()
	fx.height_fn = func(p: Vector2) -> float: return battle.field.height_at(p)
	battle.add_child(fx)
	var hero_data: Dictionary = GameState.hero if battle.ctx.get("source", "") != "test" else {}
	sim.spells.setup_hero(hero_data, DataDB.perks)
	if battle.ctx.get("source", "") == "test":
		# potyczka próbna: pokaż czary do wypróbowania
		sim.spells.known = Spells.load_data().get("hero_spells", {}).keys()
		sim.spells.mana_max = 80.0
		sim.spells.mana = 80.0
	# pełnoekranowy chwytacz dotknięcia (tylko, gdy czar czeka na cel)
	_catch = Control.new()
	_catch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(_on_catch_input)
	add_child(_catch)
	var safe := SafeAreaContainer.new()
	safe.theme = UiTheme.shared()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(root)
	_panel = VBoxContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel)
	_root = root
	var mana_row := Control.new()
	mana_row.custom_minimum_size = Vector2(250, 12)
	mana_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mana_back = ColorRect.new()
	_mana_back.color = Color(0, 0, 0, 0.5)
	_mana_back.size = Vector2(250, 12)
	_mana_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mana_row.add_child(_mana_back)
	_mana_bar = ColorRect.new()
	_mana_bar.color = Color("5a9aff")
	_mana_bar.position = Vector2(2, 2)
	_mana_bar.size = Vector2(246, 8)
	_mana_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mana_row.add_child(_mana_bar)
	_panel.add_child(mana_row)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.visible = false
	_panel.add_child(_list)
	_cast = UiTheme.make_button("CZAR")
	_cast.custom_minimum_size = Vector2(190, 60)
	var th := UiTheme.shared().duplicate()
	th.set_font_size("font_size", "EpicButton", 22)
	_cast.theme = th
	_cast.pressed.connect(_on_cast_pressed)
	row.add_child(_cast)
	_change = UiTheme.make_button("⇅")
	_change.custom_minimum_size = Vector2(56, 60)
	_change.pressed.connect(func(): _toggle_list(not _list.visible))
	row.add_child(_change)
	# widok zza ramienia: przycisk w łuku AimHud
	var ah: AimHud = battle.aim_hud
	if ah != null:
		ah.spell_pressed.connect(_on_third_cast)
		ah.spell_picked.connect(_on_third_picked)
		ah.picker_hint = String(_ui.get("picker_hint", ""))


## Co klatkę: zdarzenia czarów (efekty, dźwięk), stan przycisków i many.
func frame(events: Array) -> void:
	fx.on_events(events)
	for e in events:
		if e.get("type", "") == "spell":
			var snd := "thunder" if String(e.kind) in ["chain"] else ("wings" if String(e.kind) in ["shield", "heal"] else "volley")
			battle.audio.play(snd, e.to, 0.0)
	var sp: Spells = sim.spells
	var has := sp.has_spells()
	var third: bool = battle.cam_mode == "third"
	var alive := sim.hero != null and sim.hero.alive()
	var fighting: bool = sim.phase == "battle" and sim.result == ""
	_panel.visible = has and not third and fighting
	_panel.position = Vector2(_root.size.x - _panel.get_combined_minimum_size().x - 12.0, 150.0)
	if not has or not fighting or not alive:
		_set_armed(false)
	var id := sp.selected_id()
	var info := Spells.hero_spell(id)
	var err := sp.can_cast(id) if has else ""
	var cap := String(info.get("name", "CZAR"))
	var mana_k := sp.mana / maxf(sp.mana_max, 1.0)
	if has:
		_mana_bar.size.x = 246.0 * clampf(mana_k, 0.0, 1.0)
		_cast.text = ("◎ " if _armed else "") + cap + " · %d" % int(info.get("mana", 0))
		_cast.disabled = not alive or (err != "" and not _armed)
		_change.visible = sp.known.size() > 1
		if _list.visible:
			_refresh_list()
	var ah: AimHud = battle.aim_hud
	if ah != null:
		ah.mana_k = mana_k if has and fighting else -1.0
		ah.picker = sp.picker_entries() if has else []
		ah.set_spell(cap, sp.cooldown_k(id) if has else 0.0, not alive or err != "")


## Wybór czaru z okienka (widok zza ramienia): zapamiętaj jako ostatni i rzuć od razu.
func _on_third_picked(id: String) -> void:
	if sim.spells.select_id(id):
		_on_third_cast()


## Okienko wyboru w widoku z góry: lista znanych czarów pod przyciskiem CZAR.
func _toggle_list(on: bool) -> void:
	_list.visible = on
	if on:
		_refresh_list()


func _refresh_list() -> void:
	var entries: Array = sim.spells.picker_entries()
	if _list.get_child_count() != entries.size():
		for c in _list.get_children():
			c.queue_free()
			_list.remove_child(c)
		for e in entries:
			var b := UiTheme.make_button("")
			b.custom_minimum_size = Vector2(250, 60)
			var id := String(e.id)
			b.pressed.connect(func(): _on_list_pick(id))
			_list.add_child(b)
	for i in entries.size():
		var e: Dictionary = entries[i]
		var b: EpicButton = _list.get_child(i)
		var t := "%s · %d" % [String(e.name), int(e.mana)]
		if float(e.cd_s) > 0.0:
			t += " · %.0fs" % float(e.cd_s)
		b.text = ("▶ " if bool(e.selected) else "") + t
		b.modulate = Color.WHITE if bool(e.ready) else Color(1, 1, 1, 0.55)


func _on_list_pick(id: String) -> void:
	_toggle_list(false)
	if not sim.spells.select_id(id):
		return
	_cast_selected()


func _set_armed(on: bool) -> void:
	if on == _armed:
		return
	_armed = on
	_catch.visible = on
	if on:
		EventBus.notify.emit(String(_ui.get("armed", "Dotknij cel czaru")), "info")


## CZAR w widoku z góry: rzuca wybrany czar; listę otwiera osobny przycisk obok.
func _on_cast_pressed() -> void:
	if _armed:
		_set_armed(false)
		return
	_toggle_list(false)
	_cast_selected()


func _cast_selected() -> void:
	var sp: Spells = sim.spells
	var id := sp.selected_id()
	var info := Spells.hero_spell(id)
	var err := sp.can_cast(id)
	if err != "":
		EventBus.notify.emit(err, "info")
		return
	if bool(info.get("aimed", false)):
		_set_armed(true)       # następne dotknięcie ziemi wskaże cel
	else:
		_cast_at(_nearest_enemy_point())


func _on_catch_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	else:
		return
	_catch.accept_event()
	_set_armed(false)
	_cast_at(battle.call("_screen_to_ground", pos))


## Widok zza ramienia: cel to namierzony wróg albo punkt, w który patrzy celownik.
func _on_third_cast() -> void:
	var sp: Spells = sim.spells
	var id := sp.selected_id()
	var err := sp.can_cast(id)
	if err != "":
		EventBus.notify.emit(err, "info")
		return
	var info := Spells.hero_spell(id)
	var target := sim.hero.pos + sim.hero_aim_dir * 12.0
	var pick = battle.call("_assist_target")
	if pick != null:
		target = (pick as BattleSim.Unit).pos
	elif bool(info.get("aimed", false)):
		var vp: Vector2 = battle.get_viewport().get_visible_rect().size * 0.5
		var g: Vector2 = battle.call("_screen_to_ground", vp)
		var reach := float(info.get("range", 30.0))
		if g.distance_to(sim.hero.pos) > reach or (g - sim.hero.pos).normalized().dot(sim.hero_aim_dir) < 0.5:
			g = sim.hero.pos + sim.hero_aim_dir * minf(reach * 0.6, 20.0)
		target = g
	_cast_at(target)
	battle.hero_cam.shake = maxf(battle.hero_cam.shake, 0.18)


func _nearest_enemy_point() -> Vector2:
	var best := sim.hero.pos + sim.hero_aim_dir * 10.0
	var bd := INF
	for u in sim.units:
		if u.side != sim.hero.side and u.alive() and not u.reserve:
			var d: float = u.pos.distance_to(sim.hero.pos)
			if d < bd:
				bd = d
				best = u.pos
	return best


func _cast_at(p: Vector2) -> void:
	var sp: Spells = sim.spells
	var id := sp.selected_id()
	var err := sp.cast_hero(sim, id, p)
	if err != "":
		EventBus.notify.emit(err, "info")
