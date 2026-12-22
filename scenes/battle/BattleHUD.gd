class_name BattleHUD
extends CanvasLayer
## Sterowanie bitwą.
## - Lewa połowa ekranu: joystick bohatera (pojawia się tam, gdzie dotkniesz).
## - Prawy dół: cięcie, pistolet, szarża bohatera.
## - Lewa góra: karty oddziałów. Dotknięcie karty (albo chorągwi nad oddziałem)
##   zaznacza go i spowalnia czas; wtedy krótkie dotknięcie ziemi to marsz,
##   a dotknięcie wrogiej chorągwi to atak. U góry pasek szyków i rozkazów.
## - Przed bitwą (rozstawienie): ustawiasz oddziały w swojej strefie i szyki,
##   potem "Do boju!".
## Dotyk obsługujemy ręcznie po indeksie palca, żeby kilka palców działało naraz.

signal attack_changed(held: bool)
signal power_pressed
signal shoot_pressed
signal charge_pressed
signal menu_pressed
signal view_pressed
signal begin_pressed
signal zoom_by(factor: float)
signal selection_changed
signal ally_order(order: String)                  # karta „Sojusznicy”
signal command(name: String, arg: String)          # formation/order/fire
signal ground_tapped(screen_pos: Vector2)
signal enemy_tapped(squad_id: int)
signal deploy_default_pressed        # Deployment: ustaw według domyślnego szablonu
signal deploy_preset(id: String)     # szybki układ: jedno dotknięcie
signal deploy_drag(id: int, pos: Vector2)   # przeciąganie chorągwi palcem w rozstawieniu
signal deploy_save_pressed           # Deployment: zapamiętaj obecny układ jako domyślny
signal deploy_editor_pressed         # otwórz okno „Rozstawienie” (schemat, grupy)

const JOY_RADIUS := 105.0
const TAP_MOVE := 22.0
const JOY_DEAD := 10.0
const TAP_TIME := 0.35
const KIND_ICON := { "inf": "shield", "cav": "horse", "ranged": "target", "hero": "star", "all": "men" }

var joystick := Vector2.ZERO
var slow_left := 0.0            # >0: trwa spowolnienie (plakietka + winieta)
var blocked := false
var deploy := false
var third := false              # widok zza ramienia (AimHud ma przyciski bohatera)
var selected: Array = []        # id oddziałów gracza
var side_colors := [Color("b8202e"), Color("2f5fa8")]
var banners: Array = []         # [{ id, side, pos: Vector2 (ekran), kind, morale, routed, visible }]

var _root: Control
var _layer: Control             # rysowanie: joystick, chorągwie
var _joy_index := -1
var _joy_base := Vector2.ZERO
var _joy_knob := Vector2.ZERO
var _joy_start := 0.0
var _joy_moved := false
var _taps := {}                 # index -> [start pos, time]
var _pinch := 0.0
var _buttons: Array = []        # [Control, Callable]
var _power: ActionButton
var _shoot: ActionButton
var _charge: ActionButton
var _begin: ActionButton
var _view: ActionButton
var _cards: VBoxContainer
var _top_panel: PanelContainer
var _cards_open := false       # widok zza ramienia: czy rozwinięta lista oddziałów
var _cards_toggle: ActionButton
var _card_nodes := {}           # id (int, -1 = wszyscy) -> SquadCard
var _cmd_bar: HBoxContainer
var _cmd_bar2: HBoxContainer
var _flag_drag: Array = [-1, -1, Vector2.ZERO, false]   # [palec, oddział, start, ruszył]
var _more := false          # rozwinięte rozkazy zaawansowane (szyki, podział, dowódca…)
var _grp_bar: HBoxContainer       # SquadGroups: karty grup (jedno dotknięcie = zaznaczenie grupy)
var _grp_nodes: Array = []
var _grp_deploy: Array = []       # przyciski szablonu rozstawienia (tylko w fazie rozstawienia)
var _dep_bar: HBoxContainer       # duże przyciski fazy rozstawienia
var _grp_place: Callable
var _grp_sig := ""
var _groups: Array = []
var _ally_card: HBoxContainer         # osobna mała karta rozkazów dla sojuszników (AllyOrders)
var _cmd := {}                  # nazwa -> ActionButton
var _hint: Label
var _ours: Label
var _theirs: Label
var _ours_bar: ColorRect
var _theirs_bar: ColorRect
var _title: Label
var _sim: BattleSim
var _clock := 0.0


class SquadCard extends Control:
	var title := ""
	var icon := "men"
	var count := ""
	var morale := 1.0
	var selected := false
	var routed := false
	var note := ""

	func _init() -> void:
		custom_minimum_size = Vector2(196, 56)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_data(t: String, i: String, c: String, m: float, sel: bool, r: bool, n := "") -> void:
		if t != title or c != count or absf(m - morale) > 0.01 or sel != selected or r != routed or i != icon or n != note:
			note = n
			title = t
			icon = i
			count = c
			morale = m
			selected = sel
			routed = r
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := UiTheme.CRIMSON.darkened(0.25) if selected else UiTheme.INK
		draw_rect(r, Color(bg, 0.86))
		draw_rect(r, Color(UiTheme.GOLD, 1.0 if selected else 0.4), false, 2.0 if selected else 1.0)
		Icons.draw(self, icon, Vector2(27, size.y * 0.5), 34, UiTheme.GOLD if not routed else UiTheme.PARCHMENT_DIM)
		var f := UiTheme.bold_font()
		var col := UiTheme.PARCHMENT if not routed else Color(UiTheme.PARCHMENT_DIM, 0.7)
		draw_string(f, Vector2(52, 23), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, 18, col)
		draw_string(f, Vector2(size.x - 46, 23), count, HORIZONTAL_ALIGNMENT_RIGHT, 40, 18, UiTheme.GOLD)
		# morale
		var mw := size.x - 62.0
		draw_rect(Rect2(52, 34, mw, 7), Color(0, 0, 0, 0.5))
		var mc := Color("6fcf5a").lerp(Color("e0503c"), 1.0 - morale)
		draw_rect(Rect2(52, 34, mw * clampf(morale, 0.0, 1.0), 7), mc if not routed else Color(0.5, 0.5, 0.5))
		if routed:
			draw_string(f, Vector2(52, 52), "w ucieczce", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("e0503c"))
		elif note != "":
			draw_string(f, Vector2(52, 52), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 56, 13, UiTheme.GOLD)


func _ready() -> void:
	layer = 3
	var safe := SafeAreaContainer.new()
	safe.theme = UiTheme.shared()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(_root)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.draw.connect(_draw_layer)
	_root.add_child(_layer)
	_build_top()
	_build_cards()
	_build_commands()
	_build_ally_card()
	_build_actions()
	_build_groups()


func _build_top() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK, 0.78)
	sb.border_color = Color(UiTheme.GOLD, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.position = Vector2(-(UiTheme.MIN_TOUCH * 2 + 30), 6)
	_root.add_child(panel)
	var place := func(): panel.position = Vector2(_root.size.x - panel.size.x - UiTheme.MIN_TOUCH * 2 - 30, 6)
	panel.resized.connect(place)
	_root.resized.connect(place)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	panel.add_child(col)
	_title = UiTheme.label("", 15, UiTheme.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_ours = UiTheme.label("", 22)
	_ours.add_theme_font_override("font", UiTheme.bold_font())
	row.add_child(_ours)
	var bars := VBoxContainer.new()
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	bars.add_theme_constant_override("separation", 4)
	row.add_child(bars)
	_ours_bar = _bar(Color("6fcf5a"), bars)
	_theirs_bar = _bar(Color("e0503c"), bars)
	_theirs = UiTheme.label("", 22)
	_theirs.add_theme_font_override("font", UiTheme.bold_font())
	row.add_child(_theirs)

	var menu := IconButton.new()
	menu.icon_name = "menu"
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	menu.position = Vector2(-UiTheme.MIN_TOUCH - 10, 6)
	_root.add_child(menu)
	_buttons.append([menu, func(_i): menu_pressed.emit()])
	_view = ActionButton.new("flag", "", 30)
	_view.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_root.add_child(_view)
	var vplace := func(): _view.position = Vector2(_root.size.x - UiTheme.MIN_TOUCH * 2 - 24, 6)
	_root.resized.connect(vplace)
	vplace.call_deferred()
	_buttons.append([_view, func(_i): view_pressed.emit()])
	_top_panel = panel

	_hint = UiTheme.label("", 18, UiTheme.PARCHMENT)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.position.y = -40
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint)


func _bar(col: Color, parent: Control) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.5)
	bg.custom_minimum_size = Vector2(150, 8)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	var fg := ColorRect.new()
	fg.color = col
	fg.size = Vector2(150, 8)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(fg)
	return fg


func _build_cards() -> void:
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 5)
	_cards.position = Vector2(8, 8)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cards)
	# w widoku zza ramienia lista oddziałów jest zwinięta do jednej karty + przycisk
	_cards_toggle = ActionButton.new("men", "", 26)
	_cards_toggle.position = Vector2(8 + 196 + 6, 8)
	_cards_toggle.visible = false
	_root.add_child(_cards_toggle)
	_buttons.append([_cards_toggle, func(_i):
		_cards_open = not _cards_open
		_cards_toggle.set_active(_cards_open)])


## Karty tworzymy po zbudowaniu symulacji (liczba oddziałów zależy od armii).
func setup(sim: BattleSim) -> void:
	_sim = sim
	rebuild_cards()


## Karty od nowa (po podziale oddziału przybywa karta).
func rebuild_cards() -> void:
	var sim := _sim
	for id in _card_nodes:
		var old: Control = _card_nodes[id]
		_buttons = _buttons.filter(func(e): return e[0] != old)
		old.queue_free()
	_card_nodes.clear()
	var ids := [-1]
	for sq in sim.player_squads():
		if sq.kind != "hero":
			ids.append(sq.id)
	for id in ids:
		var card := SquadCard.new()
		_cards.add_child(card)
		_card_nodes[id] = card
		var cid: int = id
		_buttons.append([card, func(_i): _toggle_card(cid)])


func _toggle_card(id: int) -> void:
	var ids := []
	if id == -1:
		for sq in _sim.player_squads():
			if sq.kind != "hero" and sq.is_active():
				ids.append(sq.id)
		selected = [] if selected.size() == ids.size() and selected.size() > 1 else ids
	else:
		selected = [] if selected == [id] else [id]
	selection_changed.emit()


func select(ids: Array) -> void:
	selected = ids
	selection_changed.emit()


func _build_commands() -> void:
	_cmd_bar = HBoxContainer.new()
	_cmd_bar.add_theme_constant_override("separation", 6)
	_cmd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cmd_bar)
	# na wierzchu tylko trzy rozkazy (+ ogień dla strzelców); reszta pod „Więcej”
	var defs := [["order", "hold", "flag", "Stój"], ["order", "advance", "march", "Naprzód"], ["order", "follow", "follow", "Za mną"], ["order", "charge", "sword", "Szarża!"],
		["fire", "", "target", "Ognia"], ["more", "", "men", "Więcej"]]
	for d in defs:
		if d[0] == "sep":
			var s := Control.new()
			s.custom_minimum_size = Vector2(12, 10)
			s.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cmd_bar.add_child(s)
			continue
		var b := ActionButton.new(d[2], d[3], 34)
		_cmd_bar.add_child(b)
		var key: String = d[0] + ":" + d[1]
		_cmd[key] = b
		var kind: String = d[0]
		var arg: String = d[1]
		if kind == "more":
			_buttons.append([b, func(_i):
				_more = not _more
				selection_changed.emit()])
		else:
			_buttons.append([b, func(_i): command.emit(kind, arg)])
	_cmd_bar2 = HBoxContainer.new()
	_cmd_bar2.add_theme_constant_override("separation", 6)
	_cmd_bar2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cmd_bar2)
	for d in [["line", "shield", "Linia"], ["wedge", "march", "Klin"], ["loose", "men", "Luźny"]]:
		var fbt := ActionButton.new(d[1], d[2], 30)
		_cmd_bar2.add_child(fbt)
		_cmd["formation:" + d[0]] = fbt
		var farg: String = d[0]
		_buttons.append([fbt, func(_i): command.emit("formation", farg)])
	for d in [["split", "men", "Podziel"], ["commander", "star", "Dowódca"], ["auto", "flag", "Sam"], ["hill", "sun", "Wzgórze"], ["cover", "shield", "Osłona"]]:
		var b := ActionButton.new(d[1], d[2], 34)
		_cmd_bar2.add_child(b)
		_cmd["squad:" + d[0]] = b
		var arg: String = d[0]
		_buttons.append([b, func(_i): command.emit("squad", arg)])
	var place := func():
		var w := _cmd_bar.get_combined_minimum_size().x
		var left := 270.0
		var right := _root.size.x - 470.0
		_cmd_bar.position = Vector2(clampf((_root.size.x - w) * 0.5, left, maxf(left, right - w)), 6)
		_cmd_bar2.position = _cmd_bar.position + Vector2(0, 76)
	_root.resized.connect(place)
	_cmd_bar.resized.connect(place)
	place.call_deferred()
	_cmd_bar.visible = false
	_cmd_bar2.visible = false


## Mała karta „Sojusznicy”: pięć rozkazów, widoczna tylko gdy w bitwie są chorągwie sojuszników.
func _build_ally_card() -> void:
	_ally_card = HBoxContainer.new()
	_ally_card.add_theme_constant_override("separation", 6)
	_ally_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_ally_card)
	for d in [["hold", "flag", "Stój"], ["charge", "sword", "Szarża"], ["follow", "follow", "Za mną"]]:
		var b := ActionButton.new(d[1], d[2], 30)
		_ally_card.add_child(b)
		var o: String = d[0]
		_buttons.append([b, func(_i): ally_order.emit(o)])
	var place := func():
		var w := _ally_card.get_combined_minimum_size().x
		_ally_card.position = Vector2(_root.size.x - w - 8, 96)
	_root.resized.connect(place)
	_ally_card.resized.connect(place)
	place.call_deferred()
	_ally_card.visible = false


func _ally_present(sim: BattleSim) -> Array:
	return AllyOrders.ally_squads(sim)


func _build_actions() -> void:
	_power = ActionButton.new("sword", "CIĘCIE", 78)
	_place_br(_power, Vector2(-112, -112))
	_buttons.append([_power, func(_i): power_pressed.emit()])
	_shoot = ActionButton.new("pistol", "STRZAŁ", 56)
	_place_br(_shoot, Vector2(-262, -80))
	_buttons.append([_shoot, func(_i): shoot_pressed.emit()])
	_charge = ActionButton.new("horse", "SZARŻA", 56)
	_place_br(_charge, Vector2(-106, -262))
	_buttons.append([_charge, func(_i): charge_pressed.emit()])
	_begin = ActionButton.new("march", "DO BOJU!", 66)
	_root.add_child(_begin)
	var place := func(): _begin.position = Vector2(_root.size.x - _begin.size.x - 30, _root.size.y - _begin.size.y - 30)
	_root.resized.connect(place)
	place.call_deferred()
	_buttons.append([_begin, func(_i): begin_pressed.emit()])
	_begin.visible = false


func _place_br(b: Control, center_offset: Vector2) -> void:
	_root.add_child(b)
	var place := func(): b.position = _root.size + center_offset - b.size * 0.5
	_root.resized.connect(place)
	place.call_deferred()


func set_deploy(on: bool) -> void:
	deploy = on
	_begin.visible = on
	_power.visible = not on and not third
	_shoot.visible = not on and not third
	_charge.visible = not on and not third
	for b in _grp_deploy:
		b.visible = on
	_grp_bar.visible = not on and not third
	if _grp_place.is_valid():
		_grp_place.call()


## Tryb zza ramienia (HeroCam/AimHud): własne przyciski bohatera ma AimHud,
## prawa strona ekranu obraca kamerę. Karty, rozkazy i chorągwie zostają.
func set_third(on: bool) -> void:
	third = on
	_cards_toggle.visible = on
	if _top_panel != null:
		_top_panel.modulate.a = 0.55 if on else 1.0
	set_deploy(deploy)


## Czy dotyk w tym miejscu trafia w przycisk, kartę albo chorągiew HUD
## (AimHud wtedy nie zabiera palca do obracania kamery).
func claims_touch(pos: Vector2) -> bool:
	for entry in _buttons:
		if _hits(entry[0], pos):
			return true
	for b in banners:
		if b.visible and (b.pos as Vector2).distance_to(pos) < 44.0:
			return true
	return false


## Odświeżenie co klatkę.
func refresh(sim: BattleSim, title: String, p_banners: Array) -> void:
	_clock += get_process_delta_time()
	banners = p_banners
	_title.text = title
	var ours := sim.counts(BattleSim.PLAYER)
	var theirs := sim.counts(BattleSim.ENEMY)
	_ours.text = "%d" % ours.x
	_theirs.text = "%d" % theirs.x
	_ours_bar.size.x = 150.0 * ours.x / maxf(ours.y, 1.0)
	_theirs_bar.size.x = 150.0 * theirs.x / maxf(theirs.y, 1.0)
	var h: Dictionary = sim.hero_cfg
	var alive := sim.hero != null and sim.hero.alive()
	_power.set_state(sim.hero_power_cd / 3.5, false, not alive)
	_shoot.set_state(sim.hero_pistol_cd / float(h.pistol_reload), false, not alive or (sim.hero_pistol_cd <= 0.0 and not sim.hero_has_shot_target()))
	_charge.set_state(sim.hero_charge_cd / float(h.charge_cooldown), sim.hero_charge_t > 0.0, not alive)
	# karty
	var total := 0
	var alive_all := 0
	for id in _card_nodes:
		if id == -1:
			continue
		var sq: BattleSim.Squad = sim.squads[id]
		var n := sq.count_alive()
		total += sq.units.size()
		alive_all += n
		var title_s: String = sq.base_name if sq.base_name != "" else sq.name
		if sq.kind == "ranged" and sq.fire_mode != "free":
			title_s += " · " + ("salwa" if sq.fire_mode == "volley" else "cisza")
		var note := ""
		if sq.auto and sq.commander != null:
			note = "dowodzi sam"
		else:
			note = { "follow": "za tobą", "charge": "szarża!", "attack": "atakuje", "move": "w marszu" }.get(sq.order, "")
		if sq.commander != null:
			note = String(sq.commander.name).get_slice(" ", 1) + (" · " + note if note != "" else "")
		_card_nodes[id].set_data(title_s, KIND_ICON[sq.kind], str(n), sq.morale(), selected.has(id), sq.routed, note)
		_card_nodes[id].visible = n > 0 and (not third or _cards_open or selected.has(id))
	var all_sel := selected.size() > 1
	_card_nodes[-1].set_data("Wszyscy", "men", str(alive_all), 1.0, all_sel, false)
	# pasek rozkazów
	_ally_card.visible = not deploy and not _ally_present(sim).is_empty()
	_cmd_bar.visible = not selected.is_empty()
	if _cmd_bar.visible:
		var sqs := selected.map(func(i): return sim.squads[i])
		var form: String = sqs[0].formation
		var order: String = sqs[0].order
		var has_ranged := false
		for sq in sqs:
			if sq.formation != form:
				form = ""
			if sq.order != order:
				order = ""
			if sq.kind == "ranged":
				has_ranged = true
		for f in ["line", "wedge", "loose"]:
			_cmd["formation:" + f].set_active(f == form)
		for o in ["hold", "follow", "charge"]:
			_cmd["order:" + o].set_active(o == order)
		var fb: ActionButton = _cmd["fire:"]
		fb.visible = has_ranged
		if has_ranged:
			var mode := "free"
			for sq in sqs:
				if sq.kind == "ranged":
					mode = sq.fire_mode
			fb.set_caption({ "free": "Ognia", "volley": "Salwa", "hold": "Cisza" }[mode])
			fb.set_active(mode != "free")
	if deploy:
		# w rozstawieniu rozkazy marszu i ognia nic nie dają: zostaje tylko „Więcej” (szyk, podział…)
		for k in ["order:hold", "order:advance", "order:follow", "order:charge", "fire:"]:
			_cmd[k].visible = false
	else:
		for k in ["order:hold", "order:advance", "order:follow", "order:charge"]:
			_cmd[k].visible = true
	_cmd["more:"].set_active(_more)
	_cmd_bar2.visible = _more and not selected.is_empty()
	for k in ["split", "commander", "auto", "hill", "cover"]:
		_cmd["squad:" + k].visible = selected.size() == 1
	if _cmd_bar2.visible and selected.size() == 1:
		var sq1: BattleSim.Squad = sim.squads[selected[0]]
		var men := 0
		for u in sq1.units:
			if u.alive() and not u.is_companion:
				men += 1
		_cmd["squad:split"].set_state(0.0, false, men < 4)
		_cmd["squad:commander"].set_state(0.0, false, sim.player_companions().is_empty())
		_cmd["squad:commander"].set_caption(String(sq1.commander.name).get_slice(" ", 1) if sq1.commander != null else "Dowódca")
		_cmd["squad:auto"].set_state(0.0, false, sq1.commander == null)
		_cmd["squad:auto"].set_active(sq1.auto)
	if deploy:
		_hint.text = "Wojsko już stoi. Wybierz szyk albo przeciągnij chorągiew palcem"
	elif not selected.is_empty():
		_hint.text = "Dotknij ziemi: marsz · wrogiej chorągwi: atak"
	else:
		_hint.text = ""
	_hint.offset_bottom = -128.0 if deploy else -12.0     # w rozstawieniu nad przyciskami szyku
	_hint.offset_top = _hint.offset_bottom - 28.0
	_grp_bar.visible = not deploy and (not third or _cards_open)
	_refresh_groups(sim)
	_layer.queue_redraw()


# --- dotyk ---

func _input(event: InputEvent) -> void:
	if blocked:
		_release_all()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index, event.position)
	elif event is InputEventScreenDrag:
		if event.index == _flag_drag[0]:
			if event.position.distance_to(_flag_drag[2]) > TAP_MOVE:
				_flag_drag[3] = true
			if _flag_drag[3]:
				deploy_drag.emit(int(_flag_drag[1]), event.position)
			get_viewport().set_input_as_handled()
		elif event.index == _joy_index:
			var off: Vector2 = event.position - _joy_base
			if off.length() > JOY_DEAD:
				_joy_moved = true
			if off.length() > JOY_RADIUS:
				_joy_base += off - off.normalized() * JOY_RADIUS
				off = event.position - _joy_base
			_joy_knob = event.position
			joystick = off / JOY_RADIUS if _joy_moved else Vector2.ZERO
			get_viewport().set_input_as_handled()
		elif _taps.has(event.index):
			_taps[event.index][2] = event.position
			if _taps.size() == 2:
				var p := _taps.values()
				var d: float = p[0][2].distance_to(p[1][2])
				if _pinch > 1.0:
					zoom_by.emit(d / _pinch)
				_pinch = d


func _press(index: int, pos: Vector2) -> void:
	for entry in _buttons:
		var c: Control = entry[0]
		if _hits(c, pos):
			_flash(c)
			entry[1].call(index)
			get_viewport().set_input_as_handled()
			return
	# lewa połowa w bitwie: joystick ma pierwszeństwo, chyba że wydajesz rozkazy
	var joy_zone := not deploy and _joy_index < 0 and pos.x < _root.size.x * 0.45
	if joy_zone and selected.is_empty():
		_start_joy(index, pos)
		return
	# chorągwie nad oddziałami
	var best = null
	var bd := 44.0
	for b in banners:
		if not b.visible:
			continue
		var d: float = (b.pos as Vector2).distance_to(pos)
		if d < bd:
			bd = d
			best = b
	if best != null:
		if best.side == BattleSim.PLAYER:
			if not best.routed:
				if deploy:
					_flag_drag = [index, best.id, pos, false]
					select([best.id])
				else:
					select([] if selected == [best.id] else [best.id])
		elif not selected.is_empty():
			enemy_tapped.emit(best.id)
		get_viewport().set_input_as_handled()
		return
	if joy_zone:
		_start_joy(index, pos)
		return
	_taps[index] = [pos, _clock, pos]
	if _taps.size() == 2:
		var p := _taps.values()
		_pinch = p[0][2].distance_to(p[1][2])


func _start_joy(index: int, pos: Vector2) -> void:
	_joy_index = index
	_joy_base = pos
	_joy_knob = pos
	_joy_start = _clock
	_joy_moved = false
	joystick = Vector2.ZERO
	get_viewport().set_input_as_handled()


func _release(index: int, pos: Vector2) -> void:
	if index == _flag_drag[0]:
		if _flag_drag[3]:
			select([])
		_flag_drag = [-1, -1, Vector2.ZERO, false]
		return
	if index == _joy_index:
		_joy_index = -1
		joystick = Vector2.ZERO
		if not _joy_moved and _clock - _joy_start < TAP_TIME and not selected.is_empty():
			ground_tapped.emit(pos)
		return
	if _taps.has(index):
		var t: Array = _taps[index]
		var multi := _taps.size() > 1
		_taps.erase(index)
		if not multi and pos.distance_to(t[0]) < TAP_MOVE and _clock - float(t[1]) < TAP_TIME and not selected.is_empty():
			ground_tapped.emit(pos)


func _release_all() -> void:
	_flag_drag = [-1, -1, Vector2.ZERO, false]
	_joy_index = -1
	joystick = Vector2.ZERO
	_taps.clear()


func _hits(c: Control, p: Vector2) -> bool:
	if not c.is_visible_in_tree():
		return false
	if c is ActionButton:
		return c.hit(p)
	return c.get_global_rect().grow(4).has_point(p)


func _flash(c: Control) -> void:
	if c is ActionButton:
		c.set_state(c.cooldown, true, c.disabled)
		get_tree().create_timer(0.12).timeout.connect(func(): c.set_state(c.cooldown, false, c.disabled))


## Plakietka "Spowolnienie" i złota winieta, gdy czas jest zwolniony rozkazem.
func set_slowmo(on: bool, left: float) -> void:
	var v := left if on else 0.0
	if (v > 0.0) != (slow_left > 0.0) or (v > 0.0 and absf(v - slow_left) > 0.1):
		slow_left = v
		_layer.queue_redraw()


func _draw_layer() -> void:
	if slow_left > 0.0:
		var sz := _layer.size
		for i in 4:
			_layer.draw_rect(Rect2(Vector2(i * 5, i * 5), sz - Vector2(i * 10, i * 10)), Color(UiTheme.GOLD, 0.16 - i * 0.035), false, 5.0)
		var sf := UiTheme.bold_font()
		var txt := "SPOWOLNIENIE  %.0f s" % ceilf(slow_left) if slow_left < 50.0 else "WYBIERZ ROZKAZ · czas płynie wolniej"
		var tw := sf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var br := Rect2(Vector2((sz.x - tw) * 0.5 - 16, sz.y - 120), Vector2(tw + 32, 34))
		_layer.draw_rect(br, Color(UiTheme.INK, 0.8))
		_layer.draw_rect(br, Color(UiTheme.GOLD, 0.8), false, 1.5)
		_layer.draw_string(sf, br.position + Vector2(16, 24), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.GOLD)
	# chorągwie oddziałów
	var f := UiTheme.bold_font()
	var inv := _layer.get_global_transform().affine_inverse()
	for b in banners:
		if not b.visible:
			continue
		var p: Vector2 = inv * (b.pos as Vector2)
		var own: bool = b.side == BattleSim.PLAYER
		var sel: bool = own and selected.has(b.id)
		var base: Color = side_colors[0 if own else 1]
		if base.get_luminance() > 0.6 or base.get_luminance() < 0.08:
			base = Color("6a5a40")
		if b.routed:
			base = Color(0.4, 0.4, 0.4)
		var r := 22.0 if not sel else 26.0
		_layer.draw_circle(p + Vector2(0, 3), r, Color(0, 0, 0, 0.35))
		_layer.draw_circle(p, r, Color(base, 0.88))
		_layer.draw_arc(p, r, 0, TAU, 32, UiTheme.GOLD if sel else Color(UiTheme.PARCHMENT, 0.7), 3.0 if sel else 1.5, true)
		# morale jako łuk
		_layer.draw_arc(p, r + 4, -PI * 0.5, -PI * 0.5 + TAU * clampf(b.morale, 0.0, 1.0), 32, Color("6fcf5a").lerp(Color("e0503c"), 1.0 - b.morale), 3.0, true)
		Icons.draw(_layer, KIND_ICON.get(b.kind, "men"), p, r * 1.15, UiTheme.PARCHMENT)
		if b.has("label"):
			var w := f.get_string_size(b.label, HORIZONTAL_ALIGNMENT_CENTER, -1, 13).x
			_layer.draw_string(f, p + Vector2(-w * 0.5, r + 18), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.PARCHMENT)
	# joystick
	if deploy:
		return
	if _joy_index < 0 or not _joy_moved:
		var hint := Vector2(150, _root.size.y - 150)
		_layer.draw_arc(hint, JOY_RADIUS, 0, TAU, 48, Color(UiTheme.PARCHMENT, 0.18), 2.0, true)
		_layer.draw_circle(hint, 40, Color(UiTheme.PARCHMENT, 0.10))
		if _joy_index < 0:
			return
	var jb := inv * _joy_base
	_layer.draw_circle(jb, JOY_RADIUS, Color(0, 0, 0, 0.25))
	_layer.draw_arc(jb, JOY_RADIUS, 0, TAU, 48, Color(UiTheme.GOLD, 0.6), 2.5, true)
	var knob := jb + (_joy_knob - _joy_base).limit_length(JOY_RADIUS)
	_layer.draw_circle(knob, 46, Color(UiTheme.CRIMSON, 0.75))
	_layer.draw_arc(knob, 46, 0, TAU, 32, UiTheme.GOLD, 2.5, true)


## Pasek grup (SquadGroups) i przyciski domyślnego rozstawienia (Deployment) w lewym dolnym rogu.
func _build_groups() -> void:
	_grp_bar = HBoxContainer.new()
	_grp_bar.add_theme_constant_override("separation", 6)
	_grp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_grp_bar)
	var place := func():
		# na dole, ale na prawo od gałki ruchu (lewy dolny róg należy do niej)
		_grp_bar.position = Vector2(290.0 if not deploy else 30.0, _root.size.y - _grp_bar.size.y - (48.0 if not deploy else 110.0))   # nad paskiem zdrowia bohatera
	_grp_place = place
	_root.resized.connect(place)
	_grp_bar.resized.connect(place)
	place.call_deferred()
	# faza rozstawienia: tylko dwa duże przyciski (obok „Do boju!”), reszta pod „Więcej”
	_dep_bar = HBoxContainer.new()
	_dep_bar.add_theme_constant_override("separation", 12)
	_dep_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dep_bar)
	var dplace := func(): _dep_bar.position = Vector2(30.0, _root.size.y - _dep_bar.size.y - 30.0)
	_root.resized.connect(dplace)
	_dep_bar.resized.connect(dplace)
	dplace.call_deferred()
	var defs := []
	for p in Deployment.cfg().get("presets", []):
		var pid := String(p.id)
		defs.append([String(p.name), func(): deploy_preset.emit(pid), false])
	defs.append(["Własny…", func(): deploy_editor_pressed.emit(), false])
	for d in defs:
		var b := UiTheme.make_button(d[0], 0, d[2])
		b.custom_minimum_size = Vector2(0, 68)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var th := UiTheme.shared().duplicate()
		th.set_font_size("font_size", "EpicButton", 22)
		b.theme = th
		b.visible = false
		_dep_bar.add_child(b)
		_grp_deploy.append(b)
		var act: Callable = d[1]
		_buttons.append([b, func(_i): act.call()])
	_groups = SquadGroups.load_groups()


var _chip_th: Theme


func _chip_theme() -> Theme:
	if _chip_th == null:
		_chip_th = UiTheme.shared().duplicate()
		_chip_th.set_font_size("font_size", "EpicButton", 18)
	return _chip_th


func _group_chip(t: String) -> EpicButton:
	var b := UiTheme.make_button(t)
	b.custom_minimum_size = Vector2(0, 48)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.theme = _chip_theme()
	_grp_bar.add_child(b)
	return b


## Odtwarza karty grup, gdy zmieni się lista grup, skład oddziałów albo zaznaczenie.
func _refresh_groups(sim: BattleSim) -> void:
	var sqs := sim.player_squads().filter(func(s): return s.kind != "hero" and s.count_alive() > 0)
	var sig := str(_groups) + "|" + str(sqs.size()) + "|" + str(selected)
	if sig == _grp_sig:
		return
	_grp_sig = sig
	for n in _grp_nodes:
		_buttons = _buttons.filter(func(e): return e[0] != n)
		n.queue_free()
	_grp_nodes.clear()
	var sel_name := ""
	for g in _groups:
		var ids := SquadGroups.ids_for(g, sqs)
		if ids.is_empty():
			continue
		var is_sel := SquadGroups.same_set(ids, selected)
		if is_sel:
			sel_name = String(g.name)
		var b := _group_chip(("● " if is_sel else "") + String(g.name))
		_grp_nodes.append(b)
		var gids: Array = ids
		_buttons.append([b, func(_i): select([] if SquadGroups.same_set(gids, selected) else gids)])
	if sel_name != "":
		var rm := _group_chip("✕ Rozwiąż")
		_grp_nodes.append(rm)
		_buttons.append([rm, func(_i): _set_groups(SquadGroups.remove(_groups, sel_name))])
	elif not selected.is_empty() and _groups.size() < int(Deployment.cfg().get("max_groups", 6)):
		var add := _group_chip("+ Grupa")
		_grp_nodes.append(add)
		_buttons.append([add, func(_i):
			var cur: Array = selected.map(func(i): return _sim.squads[i])
			_set_groups(SquadGroups.add(_groups, SquadGroups.next_name(_groups), SquadGroups.keys_for(cur, _sim.player_squads())))])


func _set_groups(g: Array) -> void:
	_groups = g
	SquadGroups.save_groups(g)
	_grp_sig = ""
	EventBus.notify.emit("Grupy oddziałów zapisane.", "info")
