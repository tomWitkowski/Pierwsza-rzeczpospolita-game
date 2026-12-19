class_name TouchScroll
extends ScrollContainer
## Przewijanie palcem dla list pełnych przycisków: większa strefa martwa (drag
## wygrywa z klikiem), brak przewijania poziomego, lekka bezwładność po
## puszczeniu palca. Przyciski (EpicButton) same anulują kliknięcie, gdy palec
## przesunie się dalej niż CANCEL_PX - patrz EpicButton.

const DEADZONE := 14
const FRICTION := 5.0          # im większe, tym szybciej wytraca pęd
const MIN_SPEED := 30.0        # px/s poniżej tego bezwładność kończy się
const MAX_SPEED := 4000.0

var _vel := 0.0
var _drag_y := 0.0
var _last_t := 0.0
var _dragging := false


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = DEADZONE
	follow_focus = true
	set_process(false)


func _ready() -> void:
	# paski przewijania dotykowo zbędne, ale zostawiamy cienki wskaźnik
	get_v_scroll_bar().custom_minimum_size.x = 6


func _input(event: InputEvent) -> void:
	# podgląd ruchu palca (bez konsumowania): liczymy prędkość do bezwładności
	if not is_visible_in_tree():
		return
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0):
		if get_global_rect().has_point(event.position):
			var now := Time.get_ticks_msec() / 1000.0
			var dt := maxf(now - _last_t, 0.001)
			if _dragging:
				var inst := clampf(-(event.position.y - _drag_y) / dt, -MAX_SPEED, MAX_SPEED)
				_vel = lerpf(_vel, inst, 0.5)
			_dragging = true
			_drag_y = event.position.y
			_last_t = now
	elif (event is InputEventScreenTouch and not event.pressed) or (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		if _dragging and absf(_vel) > MIN_SPEED * 4.0 and Time.get_ticks_msec() / 1000.0 - _last_t < 0.08:
			set_process(true)
		else:
			_vel = 0.0
		_dragging = false
	elif (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		_vel = 0.0
		_dragging = false
		set_process(false)


func _process(delta: float) -> void:
	var before := scroll_vertical
	scroll_vertical = int(round(scroll_vertical + _vel * delta))
	_vel *= exp(-FRICTION * delta)
	if absf(_vel) < MIN_SPEED or scroll_vertical == before:
		_vel = 0.0
		set_process(false)
