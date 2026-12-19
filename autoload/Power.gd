extends Node
## Oszczędzanie baterii: limit klatek zależny od kontekstu (mapa, bitwa, menu, okna),
## tryb niskiego poboru, gdy nic się nie rusza, pauza w tle, skalowanie 3D.
## Systemy mogą wywołać Power.wake(sekundy), gdy potrzebują pełnej płynności.

## Smoke-testy i narzędzia mogą wyłączyć moduł (wtedy limit klatek = brak).
var disabled := false

var _cfg: Dictionary = {}
var _wake_until := 0.0
var _poll := 0.0
var _scene_kind := ""
var _modal := false
var _background := false
var _we_paused := false
var _applied_fps := -1
var _applied_low := false
var _last_scale_key := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open("res://data/power.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_cfg = parsed
	if DisplayServer.get_name() == "headless":
		disabled = true
	OS.low_processor_usage_mode_sleep_usec = int(PowerPolicy.cfg_value(_cfg, "low_proc_sleep_usec"))
	if EventBus:
		EventBus.notify.connect(func(_t, _k): wake(float(PowerPolicy.cfg_value(_cfg, "notify_wake_s"))))
		EventBus.hint_trigger.connect(func(_id): wake(1.0))
		EventBus.time_advanced.connect(func(_dh): wake(0.25))


## Wymusza pełną płynność przez podaną liczbę sekund (np. animacja, toast).
func wake(seconds := 1.0) -> void:
	var t := Time.get_ticks_msec() / 1000.0 + seconds
	if t > _wake_until:
		_wake_until = t
	if _applied_low or _applied_fps != PowerPolicy.pref_fps(_cfg, _smooth()):
		_poll = 1.0   # przelicz od razu w następnej klatce


func _input(_event: InputEvent) -> void:
	wake(float(PowerPolicy.cfg_value(_cfg, "input_wake_s")))


func _smooth() -> bool:
	return int(Settings.get_value("fps_pref", 30)) >= 60


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_enter_background()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_leave_background()


func _enter_background() -> void:
	if disabled or _background:
		return
	_background = true
	var tree := get_tree()
	if tree and not tree.paused:
		tree.paused = true
		_we_paused = true
	_apply({ "fps": int(PowerPolicy.cfg_value(_cfg, "fps_background")), "low_proc": true })


func _leave_background() -> void:
	if not _background:
		return
	_background = false
	var tree := get_tree()
	if tree and _we_paused:
		tree.paused = false
	_we_paused = false
	wake(1.0)
	_poll = 1.0


func _process(delta: float) -> void:
	if disabled:
		return
	if Engine.time_scale > 1.5:    # przyspieszone testy: bez limitów
		_apply({ "fps": 0, "low_proc": false })
		return
	_poll += delta
	var awake := PowerPolicy.is_awake(Time.get_ticks_msec() / 1000.0, _wake_until)
	if _poll < float(PowerPolicy.cfg_value(_cfg, "poll_interval_s")):
		return
	_poll = 0.0
	_scan()
	var busy := awake
	var scene := get_tree().current_scene
	if scene and scene.has_method("power_busy") and scene.power_busy():
		busy = true
	var d := PowerPolicy.decide({ "scene": _scene_kind, "background": _background,
		"modal": _modal, "busy": busy, "smooth": _smooth() }, _cfg)
	_apply(d)


func _scan() -> void:
	var scene := get_tree().current_scene
	var kind := "other"
	if scene:
		var p := scene.scene_file_path
		if p.contains("WorldMap"):
			kind = "map"
		elif p.contains("Battle"):
			kind = "battle"
		elif p.contains("MainMenu"):
			kind = "menu"
	if kind != _scene_kind:
		_scene_kind = kind
		_last_scale_key = ""
		_apply_render_quality()
	_modal = false
	for m in get_tree().get_nodes_in_group("modal"):
		if m is CanvasLayer and m.visible:
			_modal = true
			break


func _apply(d: Dictionary) -> void:
	var fps := int(d.fps)
	if fps != _applied_fps:
		_applied_fps = fps
		Engine.max_fps = fps
	var low := bool(d.low_proc)
	if low != _applied_low:
		_applied_low = low
		OS.low_processor_usage_mode = low


## Skalowanie 3D i MSAA zależne od jakości (bitwa ma własne ustawienia w Battle.gd).
func apply_quality() -> void:
	_last_scale_key = ""
	_apply_render_quality()


func _apply_render_quality() -> void:
	if disabled or _scene_kind == "battle":
		return
	var quality: String = Settings.get_value("quality", "high")
	var key := _scene_kind + quality
	if key == _last_scale_key:
		return
	_last_scale_key = key
	var vp := get_tree().root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = PowerPolicy.scale_3d(_cfg, quality)
	vp.msaa_3d = Viewport.MSAA_DISABLED if quality == "low" else int(PowerPolicy.cfg_value(_cfg, "msaa_high")) as Viewport.MSAA
