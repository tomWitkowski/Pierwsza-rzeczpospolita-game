class_name MenuBackdrop
extends Node3D
## Tło menu głównego: mapa w złotej godzinie i powolny przelot kamery nad Dnieprem.

const PATH := [Vector3(44, 0, -1), Vector3(52, 0, 6), Vector3(58, 0, 13), Vector3(64, 0, 17)]
const DURATION := 70.0

var scenery: MapScenery
var camera: Camera3D
var _t := 0.0


func _ready() -> void:
	scenery = MapScenery.new()
	add_child(scenery)
	scenery.build()
	scenery.set_time_of_day(18.3)
	for l in scenery.locations:
		l.label.visible = false
	scenery.environment.fog_density = 0.006
	camera = Camera3D.new()
	camera.fov = 50
	camera.far = 300
	camera.current = true
	add_child(camera)
	_update(0.0)


func _process(delta: float) -> void:
	_t += delta
	_update(_t)


func _update(t: float) -> void:
	# tam i z powrotem, z łagodnym przyspieszaniem
	var u := pingpong(t / DURATION, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	var seg := u * (PATH.size() - 1)
	var i := mini(int(seg), PATH.size() - 2)
	var focus: Vector3 = PATH[i].lerp(PATH[i + 1], seg - i)
	focus.y = scenery.field.height_at(focus.x, focus.z)
	var yaw := deg_to_rad(-25.0 + sin(t * 0.05) * 12.0)
	var dist := 17.0
	var pitch := deg_to_rad(28.0)
	var offset := Vector3(sin(yaw), 0, cos(yaw)) * cos(pitch) * dist + Vector3(0, sin(pitch) * dist, 0)
	camera.position = focus + offset
	camera.look_at(focus + Vector3(0, 1.5, 0), Vector3.UP)
