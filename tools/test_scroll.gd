extends SceneTree
## Test przewijania dotykiem: długa lista przycisków w TouchScroll. Symuluje dotyk
## (InputEventScreenTouch/Drag, emulacja myszy włączona jak na telefonie):
## przeciągnięcie 300 px przewija o ~300 i nie naciska przycisku, krótkie
## stuknięcie naciska. godot --path . -s tools/test_scroll.gd [-- katalog_na_zrzuty]

var fails := 0
var pressed_idx: Array = []


func _initialize() -> void:
	root.theme = UiTheme.shared()
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _drag(from: Vector2, to: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = to
	e.relative = rel
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _swipe(from: Vector2, dy: float, steps := 12) -> void:
	_touch(from, true)
	await _frames(2)
	var p := from
	for i in steps:
		var np := p + Vector2(0, dy / steps)
		_drag(p, np, np - p)
		p = np
		await _frames(1)
	_touch(p, false)
	await _frames(2)


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("OK   ", msg)
	else:
		fails += 1
		printerr("FAIL ", msg)


func _run() -> void:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var sc := UiTheme.make_scroll(400)
	sc.position = Vector2(100, 100)
	sc.size = Vector2(700, 400)
	holder.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for i in 40:
		var pr := ModalLayer.list_row()
		list.add_child(pr[0])
		var b := UiTheme.make_button("Pozycja %d" % i)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func(): pressed_idx.append(idx))
		pr[1].add_child(b)
	await _frames(5)
	var start := Vector2(400, 400)
	# 1) przeciągnięcie palcem w górę o 300 px, start na przycisku
	await _swipe(start, -300)
	print("scroll_vertical po drag 300: ", sc.scroll_vertical, " naciśnięte: ", pressed_idx)
	_check(sc.scroll_vertical >= 240 and sc.scroll_vertical <= 360, "drag 300 px przewija ~300 (jest %d)" % sc.scroll_vertical)
	_check(pressed_idx.is_empty(), "drag nie naciska przycisków")
	# bezwładność wygasa
	await _frames(60)
	var sv := sc.scroll_vertical
	# 2) krótkie stuknięcie
	pressed_idx.clear()
	_touch(Vector2(400, 150), true)
	await _frames(2)
	_touch(Vector2(400, 150), false)
	await _frames(3)
	_check(pressed_idx.size() == 1, "stuknięcie naciska dokładnie jeden przycisk: %s" % [pressed_idx])
	# 3) drag w dół wraca
	await _swipe(Vector2(400, 200), 250)
	_check(sc.scroll_vertical < sv - 150, "drag w dół cofa listę (%d -> %d)" % [sv, sc.scroll_vertical])
	# 4) stuknięcie z drobnym drżeniem palca (6 px) nadal naciska
	await _frames(30)
	pressed_idx.clear()
	_touch(Vector2(400, 300), true)
	await _frames(1)
	_drag(Vector2(400, 300), Vector2(403, 305), Vector2(3, 5))
	await _frames(1)
	_touch(Vector2(403, 305), false)
	await _frames(3)
	_check(pressed_idx.size() == 1, "stuknięcie z drżeniem 6 px naciska: %s" % [pressed_idx])
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		root.get_texture().get_image().save_png(args[0].path_join("scroll_test.png"))
	print("TEST SCROLL: ", "OK" if fails == 0 else "BŁĘDY %d" % fails)
	quit(1 if fails > 0 else 0)
