class_name BattleHUD
extends CanvasLayer
## Sterowanie bitwą: pływający joystick po lewej, przyciski akcji po prawej,
## pasek rozkazów na dole i licznik sił u góry. Wszystkie dotknięcia obsługujemy
## tu ręcznie po indeksie palca, żeby joystick i przyciski działały naraz
## (emulacja myszy obsługuje tylko pierwszy palec).

signal attack_changed(held: bool)
signal shoot_pressed
signal charge_pressed
signal order_given(group: String, order: String)
signal fire_toggled(on: bool)
signal menu_pressed
signal zoom_by(factor: float)

const GROUPS := ["all", "inf", "cav", "ranged"]
const GROUP_NAMES := { "all": "Wszyscy", "inf": "Piechota", "cav": "Jazda", "ranged": "Strzelcy" }
const JOY_RADIUS := 105.0

var joystick := Vector2.ZERO
var group := "all"
var blocked := false            # gdy otwarte okno (pauza, podsumowanie)

var _root: Control
var _joy_layer: Control
var _joy_index := -1
var _joy_base := Vector2.ZERO
var _joy_knob := Vector2.ZERO
var _attack_index := -1
var _free := {}
var _pinch := 0.0
var _buttons: Array = []        # [Control, Callable]
var _attack: ActionButton
var _shoot: ActionButton
var _charge: ActionButton
var _group_btn: ActionButton
var _order_btns := {}
var _fire_btn: ActionButton
var _ours: Label
var _theirs: Label
var _ours_bar: ColorRect
var _theirs_bar: ColorRect
var _title: Label


func _ready() -> void:
	layer = 3
	var safe := SafeAreaContainer.new()
	safe.theme = UiTheme.shared()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(_root)

	_joy_layer = Control.new()
	_joy_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_joy_layer.draw.connect(_draw_joystick)
	_root.add_child(_joy_layer)

	_build_top()
	_build_actions()
	_build_orders()


func _build_top() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.INK, 0.78)
	sb.border_color = Color(UiTheme.GOLD, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.position.y = 6
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)
	_title = UiTheme.label("", 19, UiTheme.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	_ours = UiTheme.label("", 26)
	_ours.add_theme_font_override("font", UiTheme.bold_font())
	row.add_child(_ours)
	var bars := VBoxContainer.new()
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	bars.add_theme_constant_override("separation", 4)
	row.add_child(bars)
	_ours_bar = _bar(Color("6fcf5a"), bars)
	_theirs_bar = _bar(Color("e0503c"), bars)
	_theirs = UiTheme.label("", 26)
	_theirs.add_theme_font_override("font", UiTheme.bold_font())
	row.add_child(_theirs)

	var menu := IconButton.new()
	menu.icon_name = "menu"
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	menu.position = Vector2(-UiTheme.MIN_TOUCH - 10, 6)
	_root.add_child(menu)
	_buttons.append([menu, func(_i): menu_pressed.emit()])


func _bar(col: Color, parent: Control) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.5)
	bg.custom_minimum_size = Vector2(220, 9)
	parent.add_child(bg)
	var fg := ColorRect.new()
	fg.color = col
	fg.size = Vector2(220, 9)
	bg.add_child(fg)
	return fg


func _build_actions() -> void:
	_attack = ActionButton.new("sword", "ATAK", 84)
	_place_br(_attack, Vector2(-118, -118))
	_buttons.append([_attack, func(i):
		_attack_index = i
		attack_changed.emit(true)])
	_shoot = ActionButton.new("pistol", "STRZAŁ", 60)
	_place_br(_shoot, Vector2(-268, -84))
	_buttons.append([_shoot, func(_i): shoot_pressed.emit()])
	_charge = ActionButton.new("horse", "SZARŻA", 60)
	_place_br(_charge, Vector2(-112, -270))
	_buttons.append([_charge, func(_i): charge_pressed.emit()])


func _place_br(b: Control, center_offset: Vector2) -> void:
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.position = Vector2.ZERO
	_root.add_child(b)
	# pozycję liczymy po zmianie rozmiaru ekranu
	var place := func():
		b.position = _root.size + center_offset - b.size * 0.5
	_root.resized.connect(place)
	place.call_deferred()


func _build_orders() -> void:
	# okrągłe przyciski rozkazów na dole, między joystickiem a przyciskami akcji
	var defs := [["group", "men", "Wszyscy"], ["follow", "follow", "Za mną"], ["hold", "shield", "Trzymaj"],
		["charge", "march", "Szarża!"], ["fire", "target", "Ognia"]]
	var btns := []
	for d in defs:
		var b := ActionButton.new(d[1], d[2], 50)
		_root.add_child(b)
		btns.append(b)
		match d[0]:
			"group":
				_group_btn = b
				_buttons.append([b, func(_i): _cycle_group()])
			"fire":
				_fire_btn = b
				_buttons.append([b, func(_i): fire_toggled.emit(not _fire_btn.active)])
			_:
				_order_btns[d[0]] = b
				var ord: String = d[0]
				_buttons.append([b, func(_i): order_given.emit(group, ord)])
	var place := func():
		var step := 112.0
		var width := step * btns.size()
		var x0 := minf((_root.size.x - width) * 0.5, _root.size.x - 345.0 - width)
		x0 = maxf(x0, 250.0)
		for i in btns.size():
			btns[i].position = Vector2(x0 + i * step + (step - btns[i].size.x) * 0.5, _root.size.y - btns[i].size.y - 10)
	_root.resized.connect(place)
	place.call_deferred()


func _cycle_group() -> void:
	group = GROUPS[(GROUPS.find(group) + 1) % GROUPS.size()]
	_group_btn.set_caption(GROUP_NAMES[group])


## Odświeżenie stanu: siły, odliczania, zaznaczony rozkaz.
func refresh(sim: BattleSim, title: String) -> void:
	_title.text = title
	var ours := sim.counts(BattleSim.PLAYER)
	var theirs := sim.counts(BattleSim.ENEMY)
	_ours.text = "Twoi %d" % ours.x
	_theirs.text = "%d Wróg" % theirs.x
	_ours_bar.size.x = 220.0 * ours.x / maxf(ours.y, 1.0)
	_theirs_bar.size.x = 220.0 * theirs.x / maxf(theirs.y, 1.0)
	var h: Dictionary = sim.cfg.hero
	var alive := sim.hero != null and sim.hero.alive()
	_attack.set_state(0.0, _attack_index >= 0, not alive)
	_shoot.set_state(sim.hero_pistol_cd / float(h.pistol_reload), false, not alive)
	_charge.set_state(sim.hero_charge_cd / float(h.charge_cooldown), sim.hero_charge_t > 0.0, not alive)
	var current := ""
	if group == "all":
		var vals := {}
		for g in sim.orders:
			vals[sim.orders[g]] = true
		if vals.size() == 1:
			current = vals.keys()[0]
	else:
		current = sim.orders.get(group, "")
	for o in _order_btns:
		_order_btns[o].set_active(o == current)
	_fire_btn.set_active(sim.fire_at_will)
	_fire_btn.set_caption("Ognia" if sim.fire_at_will else "Wstrzymaj")


# --- dotyk ---

func _input(event: InputEvent) -> void:
	if blocked:
		_release_all()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			for entry in _buttons:
				var c: Control = entry[0]
				if _hits(c, event.position):
					_flash(c)
					entry[1].call(event.index)
					get_viewport().set_input_as_handled()
					return
			if _joy_index < 0 and event.position.x < _root.size.x * 0.42 and event.position.y > _root.size.y * 0.25:
				_joy_index = event.index
				_joy_base = event.position
				_joy_knob = event.position
				joystick = Vector2.ZERO
				_joy_layer.queue_redraw()
				get_viewport().set_input_as_handled()
				return
			_free[event.index] = event.position
			if _free.size() == 2:
				var p := _free.values()
				_pinch = p[0].distance_to(p[1])
		else:
			if event.index == _joy_index:
				_joy_index = -1
				joystick = Vector2.ZERO
				_joy_layer.queue_redraw()
			if event.index == _attack_index:
				_attack_index = -1
				attack_changed.emit(false)
			_free.erase(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _joy_index:
			var off: Vector2 = event.position - _joy_base
			if off.length() > JOY_RADIUS:
				# baza podąża za palcem, gdy wyjedzie poza zasięg
				_joy_base += off - off.normalized() * JOY_RADIUS
				off = event.position - _joy_base
			_joy_knob = event.position
			joystick = off / JOY_RADIUS
			_joy_layer.queue_redraw()
			get_viewport().set_input_as_handled()
		elif _free.has(event.index):
			_free[event.index] = event.position
			if _free.size() == 2:
				var p := _free.values()
				var d: float = p[0].distance_to(p[1])
				if _pinch > 1.0:
					zoom_by.emit(d / _pinch)
				_pinch = d


func _release_all() -> void:
	if _joy_index >= 0 or _attack_index >= 0:
		_joy_index = -1
		joystick = Vector2.ZERO
		_joy_layer.queue_redraw()
		if _attack_index >= 0:
			_attack_index = -1
			attack_changed.emit(false)
	_free.clear()


func _hits(c: Control, p: Vector2) -> bool:
	if not c.is_visible_in_tree():
		return false
	if c is ActionButton:
		return c.hit(p)
	if c is BaseButton and c.disabled:
		return false
	return c.get_global_rect().grow(4).has_point(p)


func _flash(c: Control) -> void:
	if c is ActionButton:
		c.set_state(c.cooldown, true, c.disabled)
		get_tree().create_timer(0.12).timeout.connect(func(): c.set_state(c.cooldown, false, c.disabled))
	elif c is BaseButton:
		c.button_down.emit()
		get_tree().create_timer(0.12).timeout.connect(func(): c.button_up.emit())


func _draw_joystick() -> void:
	if _joy_index < 0:
		# podpowiedź, gdzie jest joystick
		var hint := Vector2(150, _root.size.y - 150)
		_joy_layer.draw_arc(hint, JOY_RADIUS, 0, TAU, 48, Color(UiTheme.PARCHMENT, 0.18), 2.0, true)
		_joy_layer.draw_circle(hint, 40, Color(UiTheme.PARCHMENT, 0.10))
		return
	_joy_layer.draw_circle(_joy_base, JOY_RADIUS, Color(0, 0, 0, 0.25))
	_joy_layer.draw_arc(_joy_base, JOY_RADIUS, 0, TAU, 48, Color(UiTheme.GOLD, 0.6), 2.5, true)
	var knob := _joy_base + (_joy_knob - _joy_base).limit_length(JOY_RADIUS)
	_joy_layer.draw_circle(knob, 46, Color(UiTheme.CRIMSON, 0.75))
	_joy_layer.draw_arc(knob, 46, 0, TAU, 32, UiTheme.GOLD, 2.5, true)
