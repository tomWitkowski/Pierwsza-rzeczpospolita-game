extends Node3D
## Żeton oddziału gracza: jeździec z chorągwią na wietrze. Idzie po ścieżce
## z NavigationServer3D po wysokości terenu; w ruchu przesuwa zegar gry.

signal arrived(location_id: String)
signal started_moving

var path := PackedVector3Array()
var target_location := ""
var field: TerrainField
var roads: Roads = null
var _bob := 0.0
var _figure: Node3D


func _ready() -> void:
	var color := DataDB.faction_color(GameState.player_faction)
	var faction := DataDB.get_faction(GameState.player_faction)
	var light := Color.from_string(faction.get("secondary_color", "#ffffff"), Color.WHITE)
	add_child(Decor.blob_shadow(0.9))

	var base := MeshBuilder.new()
	base.cylinder(0.62, 0.1, Color("2a1d14"), Vector3(0, 0.05, 0), -1.0, 16)
	base.cylinder(0.55, 0.12, UiTheme.GOLD, Vector3(0, 0.08, 0), -1.0, 16)
	base.cylinder(0.48, 0.14, color, Vector3(0, 0.09, 0), -1.0, 16)
	add_child(base.instance())

	_figure = Node3D.new()
	add_child(_figure)
	var b := MeshBuilder.new()
	var horse := Color("5a3b22")
	# koń: tułów, szyja, głowa, nogi, ogon
	b.box(Vector3(0.26, 0.26, 0.7), horse, Vector3(0, 0.5, 0))
	b.box(Vector3(0.14, 0.32, 0.14), horse, Vector3(0, 0.72, 0.32), 0.0)
	b.box(Vector3(0.13, 0.13, 0.3), horse.darkened(0.1), Vector3(0, 0.86, 0.44))
	for lx in [-0.09, 0.09]:
		for lz in [-0.26, 0.26]:
			b.box(Vector3(0.07, 0.38, 0.07), horse.darkened(0.2), Vector3(lx, 0.2, lz))
	b.box(Vector3(0.05, 0.25, 0.05), Color("2a1a10"), Vector3(0, 0.5, -0.38))
	# jeździec: żupan w barwie frakcji, kołpak, kontusz
	b.cylinder(0.13, 0.42, color, Vector3(0, 0.86, 0.0), 0.1, 8)
	b.sphere(0.09, Color("e0b896"), Vector3(0, 1.15, 0.0), 8)
	b.cylinder(0.1, 0.12, Color("3a2418"), Vector3(0, 1.25, 0.0), 0.08, 8)
	b.box(Vector3(0.36, 0.1, 0.1), color.darkened(0.25), Vector3(0, 0.98, 0.0))
	# drzewce kopii
	b.cylinder(0.025, 2.2, Color("6b4a2b"), Vector3(0.2, 1.35, 0.05), -1.0, 5)
	b.cone(0.05, 0.16, UiTheme.GOLD, Vector3(0.2, 2.52, 0.05), 5)
	_figure.add_child(b.instance())
	var flag := Decor.banner(0.85, 0.42, light, color, 0.28)
	flag.position = Vector3(0.2 + 0.425, 2.2, 0.05)
	_figure.add_child(flag)
	_place(GameState.party_position)


func _place(p: Vector3) -> void:
	position = Vector3(p.x, field.height_at(p.x, p.z) if field else 0.0, p.z)


func is_moving() -> bool:
	return not path.is_empty()


func remaining_distance() -> float:
	var d := 0.0
	var prev := Vector2(position.x, position.z)
	for p in path:
		var q := Vector2(p.x, p.z)
		d += prev.distance_to(q)
		prev = q
	return d


func go(new_path: PackedVector3Array, location_id: String) -> void:
	path = new_path
	target_location = location_id
	while path.size() > 0 and Vector2(path[0].x, path[0].z).distance_to(Vector2(position.x, position.z)) < 0.05:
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
	var hours := delta / float(DataDB.map_setting("real_seconds_per_game_hour", 0.875))
	var step := float(DataDB.map_setting("party_speed_units_per_hour", 3.0)) * GameState.map_speed_mult() * hours
	if roads != null and roads.is_near(Vector2(position.x, position.z)):
		step *= roads.speed_mult
	GameState.advance_time(hours)
	var flat := Vector2(position.x, position.z)
	while step > 0.0 and not path.is_empty():
		var next := Vector2(path[0].x, path[0].z)
		var to := next - flat
		var d := to.length()
		if d <= step:
			flat = next
			step -= d
			path.remove_at(0)
		else:
			flat += to / d * step
			_figure.rotation.y = atan2(to.x, to.y)
			step = 0.0
	_bob += delta * 12.0
	_figure.position.y = absf(sin(_bob)) * 0.07
	_place(Vector3(flat.x, 0, flat.y))
	GameState.party_position = Vector3(flat.x, 0, flat.y)
	if path.is_empty():
		_arrive()


func _arrive() -> void:
	var loc := target_location
	target_location = ""
	arrived.emit(loc)
