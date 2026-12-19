extends Node3D
## Żeton oddziału gracza z chorągwią. Idzie po ścieżce z NavigationServer3D;
## w ruchu przesuwa zegar gry.

signal arrived(location_id: String)
signal started_moving

var path := PackedVector3Array()
var target_location := ""
var _bob := 0.0
var _figure: Node3D


func _ready() -> void:
	var color := DataDB.faction_color(GameState.player_faction)
	var faction := DataDB.get_faction(GameState.player_faction)
	var light := Color.from_string(faction.get("secondary_color", "#ffffff"), Color.WHITE)
	add_child(Shapes.cylinder(0.55, 0.12, Color("3a2a1e"), Vector3(0, 0.06, 0), -1.0, 12))
	add_child(Shapes.cylinder(0.48, 0.13, color, Vector3(0, 0.08, 0), -1.0, 12))
	_figure = Node3D.new()
	add_child(_figure)
	# jeździec: koń (box) + postać (kapsuła) + głowa (kula)
	_figure.add_child(Shapes.box(Vector3(0.28, 0.32, 0.75), Color("5a3b22"), Vector3(0, 0.45, 0)))
	var rider := Shapes.cylinder(0.13, 0.45, color, Vector3(0, 0.83, 0.05))
	_figure.add_child(rider)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.2
	sphere.radial_segments = 8
	sphere.rings = 4
	head.mesh = sphere
	head.material_override = Shapes.material(Color("e0b896"))
	head.position = Vector3(0, 1.13, 0.05)
	_figure.add_child(head)
	# drzewce i chorągiew w barwach frakcji
	_figure.add_child(Shapes.cylinder(0.03, 2.0, Color("6b4a2b"), Vector3(0.22, 1.25, 0.05)))
	_figure.add_child(Shapes.box(Vector3(0.7, 0.2, 0.02), light, Vector3(0.58, 2.05, 0.05)))
	_figure.add_child(Shapes.box(Vector3(0.7, 0.2, 0.02), color, Vector3(0.58, 1.85, 0.05)))
	position = GameState.party_position


func is_moving() -> bool:
	return not path.is_empty()


func go(new_path: PackedVector3Array, location_id: String) -> void:
	path = new_path
	target_location = location_id
	# pierwszy punkt to zwykle bieżąca pozycja
	while path.size() > 0 and path[0].distance_to(position) < 0.05:
		path.remove_at(0)
	if path.is_empty():
		_arrive()
		return
	started_moving.emit()


func stop() -> void:
	path = PackedVector3Array()
	target_location = ""


func _process(delta: float) -> void:
	if path.is_empty():
		_figure.position.y = lerpf(_figure.position.y, 0.0, 0.2)
		return
	var hours := delta / float(DataDB.map_setting("real_seconds_per_game_hour", 0.35))
	var step := float(DataDB.map_setting("party_speed_units_per_hour", 1.2)) * hours
	GameState.advance_time(hours)
	while step > 0.0 and not path.is_empty():
		var next := path[0]
		var to := next - position
		to.y = 0
		var d := to.length()
		if d <= step:
			position = Vector3(next.x, 0, next.z)
			step -= d
			path.remove_at(0)
		else:
			position += to / d * step
			_figure.rotation.y = atan2(to.x, to.z)
			step = 0.0
	_bob += delta * 12.0
	_figure.position.y = absf(sin(_bob)) * 0.08
	GameState.party_position = position
	if path.is_empty():
		_arrive()


func _arrive() -> void:
	var loc := target_location
	target_location = ""
	arrived.emit(loc)
