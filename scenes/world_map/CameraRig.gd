class_name CameraRig
extends Node3D

signal zoom_changed(distance: float)
## Kamera mapy: patrzy z góry pod kątem, przesuwanie palcem, pinch = zoom.
## Pozycja węzła to punkt na ziemi, na który patrzy kamera.

@export var pitch_deg := 57.0
@export var min_distance := 10.0
@export var max_distance := 75.0
var distance := 32.0
var bounds := Rect2(-8, -8, 108, 78)
var camera: Camera3D


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 50
	camera.far = 400
	add_child(camera)
	_apply()


func pan_pixels(delta: Vector2) -> void:
	var vp_h := get_viewport().get_visible_rect().size.y
	var per_px := 2.0 * distance * tan(deg_to_rad(camera.fov * 0.5)) / vp_h
	position.x -= delta.x * per_px
	position.z -= delta.y * per_px / sin(deg_to_rad(pitch_deg))
	_apply()


func zoom_by(factor: float) -> void:
	distance = clampf(distance / factor, min_distance, max_distance)
	_apply()
	zoom_changed.emit(distance)


func look_at_point(p: Vector3) -> void:
	position = Vector3(p.x, 0, p.z)
	_apply()


## Punkt na płaszczyźnie y=0 pod danym punktem ekranu (albo null).
func ground_point(screen_pos: Vector2) -> Variant:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


func _apply() -> void:
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	var p := deg_to_rad(pitch_deg)
	camera.position = Vector3(0, sin(p) * distance, cos(p) * distance)
	camera.rotation = Vector3(-p, 0, 0)
