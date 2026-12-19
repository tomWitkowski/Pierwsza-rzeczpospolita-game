class_name CameraRig
extends Node3D
## Kamera mapy z góry: przesuwanie palcem, pinch = zoom, płynne dojazdy.
## Im bliżej, tym niższy kąt (bardziej "filmowy" widok); z daleka niemal z góry.
## Pozycja węzła to punkt na ziemi, na który patrzy kamera.

signal zoom_changed(distance: float)

@export var near_pitch_deg := 42.0
@export var far_pitch_deg := 64.0
@export var min_distance := 9.0
@export var max_distance := 75.0
var distance := 26.0
var bounds := Rect2(-62, -88, 162, 158)
var clamp_extra: Callable = Callable()  # (Vector2) -> Vector2: dodatkowe ograniczenie (np. puste morze)
var camera: Camera3D
var ground_height: Callable = func(_x, _z): return 0.0

var _target := Vector3.ZERO
var _target_distance := 26.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 45
	camera.near = 0.3
	camera.far = 500
	add_child(camera)
	_target = position
	_target_distance = distance
	_apply()


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * 9.0)
	var moved := position.distance_to(_target) > 0.001 or absf(distance - _target_distance) > 0.001
	if moved:
		position = position.lerp(_target, k)
		var old := distance
		distance = lerpf(distance, _target_distance, k)
		_apply()
		if absf(old - distance) > 0.0001:
			zoom_changed.emit(distance)


func pitch_deg() -> float:
	var t := inverse_lerp(min_distance, max_distance, distance)
	return lerpf(near_pitch_deg, far_pitch_deg, clampf(t, 0.0, 1.0))


func pan_pixels(delta: Vector2) -> void:
	var vp_h := get_viewport().get_visible_rect().size.y
	var per_px := 2.0 * distance * tan(deg_to_rad(camera.fov * 0.5)) / vp_h
	_target.x -= delta.x * per_px
	_target.z -= delta.y * per_px / sin(deg_to_rad(pitch_deg()))
	_target = _clamp(_target)
	# przesuwanie palcem ma działać od razu, bez opóźnienia
	position = position.lerp(_target, 0.7)
	_apply()


func zoom_by(factor: float) -> void:
	_target_distance = clampf(_target_distance / factor, min_distance, max_distance)


func set_distance(d: float, instant := false) -> void:
	_target_distance = clampf(d, min_distance, max_distance)
	if instant:
		distance = _target_distance
		_apply()
		zoom_changed.emit(distance)


func look_at_point(p: Vector3, instant := false) -> void:
	_target = _clamp(Vector3(p.x, 0, p.z))
	if instant:
		position = _target
		_apply()


## Punkt na terenie pod danym punktem ekranu (albo null); uwzględnia wzgórza.
func ground_point(screen_pos: Vector2) -> Variant:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var h := 0.0
	var hit = null
	for i in 3:
		hit = Plane(Vector3.UP, h).intersects_ray(from, dir)
		if hit == null:
			return null
		h = ground_height.call(hit.x, hit.z)
	return hit


func _clamp(p: Vector3) -> Vector3:
	var c := Vector2(clampf(p.x, bounds.position.x, bounds.end.x), clampf(p.z, bounds.position.y, bounds.end.y))
	if clamp_extra.is_valid():
		c = clamp_extra.call(c)
	return Vector3(c.x, 0, c.y)


func _apply() -> void:
	position = _clamp(position)
	var p := deg_to_rad(pitch_deg())
	var gh: float = ground_height.call(position.x, position.z)
	camera.position = Vector3(0, sin(p) * distance + maxf(gh, 0.0), cos(p) * distance)
	camera.rotation = Vector3(-p, 0, 0)
