class_name AimHud
extends CanvasLayer
## Nakładka trybu zza ramienia ("third"): celownik z kołem rozrzutu, przyciski
## bohatera: STRZAŁ (trzymaj = celuj, puść = ognia, zawsze pistolet), ATAK (jeden przycisk:
## kopia w szarży albo szabla – wybór automatyczny; machnięcie w lewo / w prawo / w górę
## = kierunek cięcia) i CZAR (dotknij = od razu rzut wybranego czaru; przytrzymaj = zmiana czaru),
## pasek zdrowia bohatera, znacznik trafienia, czerwona winieta przy ranie,
## ZASŁONA (trzymaj = blok, w ostatniej chwili = parowanie i kontra), licznik serii i szału,
## smugi pędu w galopie i strzałki do własnych chorągwi poza ekranem.
## Dotyk: prawa strona ekranu (poza przyciskami) obraca kamerę; lewa strona
## zostaje dla gałki BattleHUD. Kilka palców naraz (śledzenie po indeksie).

signal look(drag: Vector2)
signal aim_started
signal aim_released
signal swing(side: String)
signal guard_changed(on: bool)
signal spell_pressed          # dotknięcie CZAR: rzuć wybrany czar
signal spell_picked(id: String)   # wybrano czar w okienku: rzuć go od razu

const TAP_MOVE := 22.0
const TAP_TIME := 0.3
const SWIPE := 30.0
const HOLD_TIME := 0.32       # przytrzymanie CZAR otwiera listę

var hud: BattleHUD
var active := false
var spread_px := 12.0
var reticle_hot := false        # celownik nad wrogiem
var lock_pos := Vector2(-1, -1)  # namierzony cel na ekranie (pomoc w celowaniu); x < 0 = brak
var hp_k := 1.0
var weapon := "sabre"
var weapon_name := ""
var attack_kind := "sabre"      # co zrobi przycisk ATAK: "lance" | "sabre"
var couched := false
var speed_k := 0.0
var edge_marks: Array = []      # [{ pos: Vector2, ang: float, color: Color }]
var has_combat_api := false     # czy symulacja ma nowe API walki bohatera
var mana_k := -1.0              # mana bohatera 0..1 (< 0 = bohater nie zna czarów, bez przycisku)

var _root: Control
var _layer: Control
var _shoot: ActionButton
var _swing: ActionButton
var _spell: ActionButton
var _guard: ActionButton
var _spell_hold := -1.0         # kiedy wciśnięto CZAR (< 0: nie jest wciśnięty)
var threats: Array = []         # nadchodzące ciosy: [{ ang (0 = przed bohaterem), k 0..1, parry }]
var fury_k := 0.0
var fury_on := false
var riposte := false
var streak := 0
var _word := ""                # krótki napis: PAROWANIE!, KONTRA!…
var _word_t := 9.0
var _word_col := Color.WHITE
var picker: Array = []          # wpisy okienka czarów (Spells.picker_entries), ustawia SpellHud
var picker_open := false
var picker_hint := ""
const ROW_W := 250.0
const ROW_H := 62.0
const ROW_GAP := 6.0
var _look_index := -1
var _look_last := Vector2.ZERO
var _look_start := Vector2.ZERO
var _look_t := 0.0
var _look_moved := false
var _btn_touch := {}            # index -> [nazwa, pozycja startu]
var _hit_t := 9.0
var _kill := false
var _hurt_t := 9.0
var _clock := 0.0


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
	# łuk pod prawy kciuk: STRZAŁ w rogu, reszta wokół niego (promień 150 px)
	_shoot = _btn("pistol", "STRZAŁ", 84, Vector2(-104, -104))
	_swing = _btn("sword", "SZABLA", 64, Vector2(-262, -84))
	_spell = _btn("star", "CZAR", 48, Vector2(-210, -222))
	_spell.visible = false
	_guard = _btn("shield", "ZASŁONA", 54, Vector2(-82, -256))
	set_active(false)


func _btn(icon: String, cap: String, r: float, off: Vector2) -> ActionButton:
	var b := ActionButton.new(icon, cap, r)
	_root.add_child(b)
	var place := func(): b.position = _root.size + off - b.size * 0.5
	_root.resized.connect(place)
	place.call_deferred()
	return b


func set_active(on: bool) -> void:
	active = on
	visible = on
	if not on:
		_release_all()


## Stan przycisków co klatkę (odliczanie 0..1, wyłączenie).
func set_buttons(shoot_cd: float, shoot_off: bool, swing_cd: float, alive: bool) -> void:
	_guard.set_state(0.0, _guard.held, not alive)
	_guard.set_active(_guard.held)
	_shoot.set_state(shoot_cd, _shoot.held, shoot_off or not alive)
	_swing.set_state(swing_cd, _swing.held, not alive)
	_swing.set_active(couched)
	_swing.icon_name = "flag" if attack_kind == "lance" else "sword"
	_swing.set_caption("KONTRA!" if riposte else ("KOPIA" if attack_kind == "lance" else "SZABLA"))
	_shoot.icon_name = "target" if weapon == "bow" else "pistol"


## Przycisk czaru: podpis, odnowienie 0..1, wyłączenie. mana_k < 0 chowa przycisk.
func set_spell(caption: String, cd: float, disabled: bool) -> void:
	_spell.visible = mana_k >= 0.0
	if not _spell.visible:
		picker_open = false
	_spell.set_caption(caption)
	_spell.set_state(cd, _spell.held, disabled)


## Trafienie zadane przez bohatera (kill = zabity).
func flash_hit(kill: bool) -> void:
	_hit_t = 0.0
	_kill = kill


## Duży krótki napis nad celownikiem.
func say(word: String, col: Color) -> void:
	_word = word
	_word_col = col
	_word_t = 0.0


## Bohater ranny: czerwona winieta.
func flash_hurt() -> void:
	_hurt_t = 0.0


func _process(delta: float) -> void:
	if not active:
		return
	_clock += delta
	_hit_t += delta
	_hurt_t += delta
	_word_t += delta
	if _spell_hold >= 0.0 and _clock - _spell_hold > HOLD_TIME:
		_spell_hold = -1.0
		if picker.size() > 1:
			picker_open = true
	_layer.queue_redraw()


# --- dotyk ---

func _input(event: InputEvent) -> void:
	if not active:
		return
	if hud != null and hud.blocked:
		_release_all()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index, event.position)
	elif event is InputEventScreenDrag:
		if event.index == _look_index:
			var d: Vector2 = event.position - _look_last
			_look_last = event.position
			if event.position.distance_to(_look_start) > TAP_MOVE:
				_look_moved = true
			look.emit(d)
			get_viewport().set_input_as_handled()
		elif _btn_touch.has(event.index):
			get_viewport().set_input_as_handled()


func _press(index: int, pos: Vector2) -> void:
	if picker_open:
		var lp: Vector2 = _layer.get_global_transform().affine_inverse() * pos
		var rows := _picker_rects()
		for i in rows.size():
			if (rows[i] as Rect2).grow(4.0).has_point(lp):
				picker_open = false
				spell_picked.emit(String(picker[i].id))
				get_viewport().set_input_as_handled()
				return
		picker_open = false
		get_viewport().set_input_as_handled()
		return
	for pair in [["shoot", _shoot], ["swing", _swing], ["spell", _spell], ["guard", _guard]]:
		var b: ActionButton = pair[1]
		if b.hit(pos):
			_btn_touch[index] = [pair[0], pos]
			b.set_state(b.cooldown, true, b.disabled)
			match pair[0]:
				"shoot": aim_started.emit()
				"guard": guard_changed.emit(true)
				"spell": _spell_hold = _clock
			get_viewport().set_input_as_handled()
			return
	# przyciski i chorągwie BattleHUD mają pierwszeństwo
	if hud != null and hud.claims_touch(pos):
		return
	if pos.x < _root.get_global_rect().size.x * 0.45 + _root.get_global_rect().position.x:
		return     # lewa strona: gałka w BattleHUD
	if _look_index >= 0:
		return
	_look_index = index
	_look_start = pos
	_look_last = pos
	_look_t = _clock
	_look_moved = false
	get_viewport().set_input_as_handled()


func _release(index: int, pos: Vector2) -> void:
	if index == _look_index:
		_look_index = -1
		# krótkie dotknięcie z zaznaczonym oddziałem: marsz w to miejsce
		if not _look_moved and _clock - _look_t < TAP_TIME and hud != null and not hud.selected.is_empty():
			hud.ground_tapped.emit(pos)
		get_viewport().set_input_as_handled()
		return
	if _btn_touch.has(index):
		var e: Array = _btn_touch[index]
		_btn_touch.erase(index)
		match e[0]:
			"shoot":
				_shoot.set_state(_shoot.cooldown, false, _shoot.disabled)
				aim_released.emit()
			"swing":
				_swing.set_state(_swing.cooldown, false, _swing.disabled)
				swing.emit(swipe_side(pos - (e[1] as Vector2)))
			"spell":
				_spell.set_state(_spell.cooldown, false, _spell.disabled)
				if not picker_open:       # przytrzymanie otworzyło listę: samo puszczenie nie rzuca
					spell_pressed.emit()
				_spell_hold = -1.0
			"guard":
				_guard.set_state(0.0, false, _guard.disabled)
				guard_changed.emit(false)


## Kierunek machnięcia z przycisku cięcia: w lewo / w prawo, w górę albo dotknięcie = pchnięcie.
static func swipe_side(d: Vector2) -> String:
	if d.length() < SWIPE or -d.y > absf(d.x):
		return "thrust" if d.length() >= SWIPE else "auto"
	return "left" if d.x < 0.0 else "right"


func _release_all() -> void:
	_look_index = -1
	picker_open = false
	for idx in _btn_touch:
		if _btn_touch[idx][0] == "shoot":
			aim_released.emit()
		elif _btn_touch[idx][0] == "guard":
			guard_changed.emit(false)
	_spell_hold = -1.0
	if _guard != null:
		_guard.set_state(0.0, false, _guard.disabled)
	_btn_touch.clear()


## Czy palec obraca teraz kamerę (do testów i dociągania kamery).
func looking() -> bool:
	return _look_index >= 0


## Prostokąty wierszy okienka (współrzędne warstwy rysowania): od przycisku CZAR w górę.
func _picker_rects() -> Array:
	var out: Array = []
	var inv := _layer.get_global_transform().affine_inverse()
	var c: Vector2 = inv * (_spell.global_position + _spell.size * 0.5)
	var x := c.x + 56.0 - ROW_W
	var y := c.y - _spell.radius - 12.0 - ROW_H
	for i in picker.size():
		out.append(Rect2(Vector2(x, y - float(i) * (ROW_H + ROW_GAP)), Vector2(ROW_W, ROW_H)))
	return out


func _draw_picker() -> void:
	var rows := _picker_rects()
	var f := UiTheme.bold_font()
	for i in rows.size():
		var r: Rect2 = rows[i]
		var e: Dictionary = picker[i]
		var ready: bool = bool(e.ready)
		var col: Color = e.color
		_layer.draw_rect(r, Color(UiTheme.INK, 0.92))
		_layer.draw_rect(r, Color(UiTheme.GOLD, 1.0 if bool(e.selected) else 0.45), false, 3.0 if bool(e.selected) else 1.5)
		var ic := r.position + Vector2(ROW_H * 0.5, ROW_H * 0.5)
		_layer.draw_circle(ic, 22.0, Color(col, 0.35 if ready else 0.15))
		_layer.draw_arc(ic, 22.0, 0, TAU, 32, Color(col, 0.9 if ready else 0.35), 2.0, true)
		if float(e.cd_k) > 0.0:
			_layer.draw_arc(ic, 26.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - float(e.cd_k)), 32, UiTheme.GOLD, 4.0, true)
		Icons.draw(_layer, "star", ic, 32.0, UiTheme.PARCHMENT if ready else Color(UiTheme.PARCHMENT_DIM, 0.6))
		var tc := UiTheme.PARCHMENT if ready else Color(UiTheme.PARCHMENT_DIM, 0.7)
		_layer.draw_string(f, r.position + Vector2(ROW_H + 4.0, 27.0), String(e.name), HORIZONTAL_ALIGNMENT_LEFT, ROW_W - ROW_H - 10.0, 21, tc)
		var sub := "mana %d" % int(e.mana)
		if float(e.cd_s) > 0.0:
			sub += " · %.0f s" % float(e.cd_s)
		elif not ready:
			sub += " · brak many"
		_layer.draw_string(f, r.position + Vector2(ROW_H + 4.0, 51.0), sub, HORIZONTAL_ALIGNMENT_LEFT, ROW_W - ROW_H - 10.0, 16, Color(UiTheme.GOLD, 0.9 if ready else 0.5))
	if picker_hint != "" and not rows.is_empty():
		var top: Rect2 = rows[rows.size() - 1]
		var hw := f.get_string_size(picker_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var hp := Vector2(top.end.x - hw, top.position.y - 8.0)
		_layer.draw_string_outline(f, hp, picker_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.8))
		_layer.draw_string(f, hp, picker_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.PARCHMENT)


# --- rysowanie ---

func _draw_layer() -> void:
	var sz := _layer.size
	var c := sz * 0.5
	var inv := _layer.get_global_transform().affine_inverse()
	c = inv * (get_viewport().get_visible_rect().size * 0.5)
	# smugi pędu w galopie
	if speed_k > 0.75:
		var a := clampf((speed_k - 0.75) / 0.35, 0.0, 1.0) * 0.28
		for i in 22:
			var ang := float(i) / 22.0 * TAU + sin(_clock * 3.0 + i) * 0.05
			var dir := Vector2(cos(ang), sin(ang))
			var r0 := sz.length() * (0.34 + 0.05 * sin(_clock * 17.0 + i * 2.3))
			_layer.draw_line(c + dir * r0, c + dir * (r0 + 70.0), Color(1, 1, 1, a), 2.0, true)
	# winieta rany
	if _hurt_t < 0.6:
		var ha := (1.0 - _hurt_t / 0.6) * 0.45
		for i in 6:
			_layer.draw_rect(Rect2(Vector2(i * 9, i * 9), sz - Vector2(i * 18, i * 18)), Color(0.75, 0.05, 0.05, ha * (1.0 - i / 6.0)), false, 10.0)
	# celownik: koło rozrzutu i cztery kreski na jego obwodzie
	var col := Color("ff5a3c") if reticle_hot else Color(UiTheme.PARCHMENT, 0.9)
	if lock_pos.x >= 0.0:
		# namierzony wróg: czerwony romb, w który trafi STRZAŁ
		var lp := inv * lock_pos
		var k := 16.0
		var pts := PackedVector2Array([lp + Vector2(0, -k), lp + Vector2(k, 0), lp + Vector2(0, k), lp + Vector2(-k, 0), lp + Vector2(0, -k)])
		_layer.draw_polyline(pts, Color(0, 0, 0, 0.45), 5.0, true)
		_layer.draw_polyline(pts, Color("ff5a3c"), 2.5, true)
	var r := clampf(spread_px, 6.0, minf(sz.x, sz.y) * 0.3)
	_layer.draw_arc(c, r, 0, TAU, 40, Color(0, 0, 0, 0.35), 3.5, true)
	_layer.draw_arc(c, r, 0, TAU, 40, Color(col, 0.55), 1.5, true)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_layer.draw_line(c + d * (r + 3.0), c + d * (r + 13.0), Color(0, 0, 0, 0.5), 4.0)
		_layer.draw_line(c + d * (r + 3.0), c + d * (r + 13.0), col, 2.0)
	_layer.draw_circle(c, 2.5, col)
	# nadchodzące ciosy: klin z tej strony, z której wróg się zamierza; złoty = chwila na zasłonę
	for t in threats:
		var ta := float(t.ang) - PI * 0.5
		var tk := clampf(float(t.k), 0.0, 1.0)
		var rr0 := lerpf(150.0, 78.0, tk)
		var tc := UiTheme.GOLD if bool(t.parry) else Color("ff4a30")
		_layer.draw_arc(c, rr0, ta - 0.32, ta + 0.32, 16, Color(0, 0, 0, 0.4), 15.0, true)
		_layer.draw_arc(c, rr0, ta - 0.3, ta + 0.3, 16, Color(tc, 0.45 + 0.5 * tk), 10.0, true)
	# krótki napis i seria
	var wf := UiTheme.bold_font()
	if _word_t < 1.1:
		var wa := clampf((1.1 - _word_t) / 0.35, 0.0, 1.0)
		var ws := 40 + int(18.0 * maxf(0.0, 1.0 - _word_t / 0.12))
		var ww := wf.get_string_size(_word, HORIZONTAL_ALIGNMENT_LEFT, -1, ws).x
		var wp := Vector2(c.x - ww * 0.5, c.y - 128.0)
		_layer.draw_string_outline(wf, wp, _word, HORIZONTAL_ALIGNMENT_LEFT, -1, ws, 10, Color(0, 0, 0, 0.75 * wa))
		_layer.draw_string(wf, wp, _word, HORIZONTAL_ALIGNMENT_LEFT, -1, ws, Color(_word_col, wa))
	if fury_on:
		var pulse := 0.16 + 0.06 * sin(_clock * 9.0)
		for i in 5:
			_layer.draw_rect(Rect2(Vector2(i * 8, i * 8), sz - Vector2(i * 16, i * 16)), Color(1.0, 0.55, 0.12, pulse * (1.0 - i / 5.0)), false, 9.0)
	# znacznik trafienia
	if _hit_t < 0.25:
		var hk := 1.0 - _hit_t / 0.25
		var hc := Color("ff3a28", hk) if _kill else Color(UiTheme.GOLD, hk)
		var s := 10.0 + (8.0 if _kill else 0.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_layer.draw_line(c + d * s * 0.6, c + d * s * 1.6, hc, 3.0 if _kill else 2.0, true)
	# strzałki do własnych chorągwi poza ekranem
	for m in edge_marks:
		var p: Vector2 = inv * (m.pos as Vector2)
		var ang: float = m.ang
		var tip := p + Vector2(cos(ang), sin(ang)) * 14.0
		var l := p + Vector2(cos(ang + 2.4), sin(ang + 2.4)) * 12.0
		var rr := p + Vector2(cos(ang - 2.4), sin(ang - 2.4)) * 12.0
		_layer.draw_colored_polygon(PackedVector2Array([tip, l, rr]), Color(m.color, 0.85))
		_layer.draw_polyline(PackedVector2Array([tip, l, rr, tip]), Color(UiTheme.GOLD, 0.8), 1.5, true)
	if picker_open:
		_draw_picker()
	# zdrowie bohatera i broń (dół, środek)
	var bw := 180.0
	var bp := Vector2((sz.x - bw) * 0.5, sz.y - 24.0)
	_layer.draw_rect(Rect2(bp - Vector2(2, 2), Vector2(bw + 4, 14)), Color(0, 0, 0, 0.45))
	_layer.draw_rect(Rect2(bp, Vector2(bw * clampf(hp_k, 0.0, 1.0), 10)), Color("6fcf5a").lerp(Color("e0503c"), 1.0 - hp_k))
	if mana_k >= 0.0:
		_layer.draw_rect(Rect2(bp + Vector2(-2, 14), Vector2(bw + 4, 8)), Color(0, 0, 0, 0.45))
		_layer.draw_rect(Rect2(bp + Vector2(0, 16), Vector2(bw * clampf(mana_k, 0.0, 1.0), 4)), Color("5a9aff"))
	# pasek szału nad zdrowiem
	if fury_k > 0.01:
		var fy := bp + Vector2(0, -8)
		_layer.draw_rect(Rect2(fy - Vector2(2, 1), Vector2(bw + 4, 7)), Color(0, 0, 0, 0.45))
		_layer.draw_rect(Rect2(fy, Vector2(bw * clampf(fury_k, 0.0, 1.0), 5)), Color("ff9a2a") if not fury_on else Color("ffd25a"))
	if streak >= 2:
		var st := "×%d" % streak
		_layer.draw_string_outline(wf, bp + Vector2(bw + 14, 12), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(0, 0, 0, 0.8))
		_layer.draw_string(wf, bp + Vector2(bw + 14, 12), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiTheme.GOLD)
	if weapon_name != "":
		var f := UiTheme.bold_font()
		var tw := f.get_string_size(weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_layer.draw_string_outline(f, bp + Vector2((bw - tw) * 0.5, -14), weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.8))
		_layer.draw_string(f, bp + Vector2((bw - tw) * 0.5, -14), weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.GOLD)
