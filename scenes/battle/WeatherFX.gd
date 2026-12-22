class_name WeatherFX
extends Node3D
## Efekty pogody: deszcz (smugi) albo wiatr (lecące liście i kurz) podążają za
## kamerą. CPUParticles3D, bo renderer zgodności; w jakości "low" mniej cząstek.

var camera: Camera3D
var _p: CPUParticles3D


func setup(kind: String, fx: Dictionary, low: bool) -> void:
	if kind != "rain" and kind != "wind":
		return
	_p = CPUParticles3D.new()
	_p.local_coords = false
	_p.emitting = true
	_p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := QuadMesh.new()
	if kind == "rain":
		_p.amount = int(fx.get("rain_particles_low" if low else "rain_particles", 600))
		_p.lifetime = 0.8
		_p.emission_box_extents = Vector3(30, 1, 30)
		_p.direction = Vector3(0.12, -1, 0.05)
		_p.spread = 3.0
		_p.initial_velocity_min = 38.0
		_p.initial_velocity_max = 46.0
		_p.gravity = Vector3.ZERO
		mesh.size = Vector2(0.03, 1.1)
		m.albedo_color = Color(0.75, 0.82, 0.92, 0.5)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_p.position = Vector3(0, 22, 0)
	else:
		_p.amount = int(fx.get("wind_particles_low" if low else "wind_particles", 120))
		_p.lifetime = 4.0
		_p.emission_box_extents = Vector3(4, 5, 30)
		_p.direction = Vector3(1, 0.05, 0.1)
		_p.spread = 12.0
		_p.initial_velocity_min = 9.0
		_p.initial_velocity_max = 15.0
		_p.gravity = Vector3(0, -0.4, 0)
		_p.angular_velocity_min = -200.0
		_p.angular_velocity_max = 200.0
		mesh.size = Vector2(0.28, 0.18)
		m.albedo_color = Color(0.62, 0.55, 0.3, 0.8)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_p.position = Vector3(-30, 3, 0)
	# krople tuż przed kamerą robiły biały słup przez cały ekran: bliskie znikają
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.5
	m.distance_fade_max_distance = 7.0
	mesh.material = m
	_p.mesh = mesh
	add_child(_p)
	_p.preprocess = _p.lifetime


func _process(_delta: float) -> void:
	if camera == null or _p == null:
		return
	var t := camera.global_position
	t.y = 0.0
	global_position = t
