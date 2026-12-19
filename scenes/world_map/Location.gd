extends Node3D
## Znacznik miejsca na mapie: miasto, miasteczko, fort lub wieś, z bryłami w kolorze frakcji.

const STONE := Color("cfc3a8")
const WOOD := Color("7a5634")
const THATCH := Color("c9a64a")

var location_id := ""
var location_name := ""
var location_type := ""
var label: Label3D

## Do jakiej odległości kamery widać podpis (wsie znikają przy oddaleniu).
const LABEL_MAX_DISTANCE := { "city": INF, "town": 55.0, "fort": INF, "village": 32.0 }


func setup(loc: Dictionary) -> void:
	location_id = loc.id
	location_name = loc.name
	location_type = loc.type
	name = "Loc_" + loc.id
	position = Vector3(loc.x, 0, loc.z)
	var color := DataDB.faction_color(loc.faction)
	match loc.type:
		"city":
			_city(color)
		"town":
			_town(color)
		"fort":
			_fort(color)
		_:
			_village(color)
	label = Label3D.new()
	label.text = loc.name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 36 if loc.type == "village" else 44
	label.outline_size = 14
	label.outline_modulate = Color(0.1, 0.06, 0.04, 0.9)
	label.no_depth_test = true
	label.position = Vector3(0, 2.6 if loc.type == "city" else 1.9, 0)
	add_child(label)


func _city(color: Color) -> void:
	add_child(Shapes.cylinder(1.9, 0.12, STONE.darkened(0.25), Vector3(0, 0.06, 0)))
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a), 0, sin(a)) * 1.6
		add_child(Shapes.cylinder(0.28, 1.0, STONE, p + Vector3(0, 0.5, 0)))
		add_child(Shapes.cylinder(0.34, 0.45, color, p + Vector3(0, 1.22, 0), 0.0))
	add_child(Shapes.box(Vector3(1.4, 1.2, 1.0), STONE, Vector3(0, 0.6, 0)))
	add_child(Shapes.roof(Vector3(1.5, 0.7, 1.1), color, Vector3(0, 1.55, 0)))
	add_child(Shapes.cylinder(0.25, 1.9, STONE, Vector3(0.6, 0.95, 0.4)))
	add_child(Shapes.cylinder(0.3, 0.6, color, Vector3(0.6, 2.2, 0.4), 0.0))


func _town(color: Color) -> void:
	add_child(Shapes.cylinder(1.3, 0.1, STONE.darkened(0.3), Vector3(0, 0.05, 0)))
	add_child(Shapes.box(Vector3(0.9, 0.7, 0.7), STONE, Vector3(-0.4, 0.35, 0.2)))
	add_child(Shapes.roof(Vector3(1.0, 0.5, 0.8), color, Vector3(-0.4, 0.95, 0.2)))
	add_child(Shapes.box(Vector3(0.7, 0.6, 0.6), STONE, Vector3(0.6, 0.3, -0.3)))
	add_child(Shapes.roof(Vector3(0.8, 0.45, 0.7), color, Vector3(0.6, 0.82, -0.3)))
	add_child(Shapes.cylinder(0.22, 1.4, STONE, Vector3(0.2, 0.7, 0.6)))
	add_child(Shapes.cylinder(0.28, 0.5, color, Vector3(0.2, 1.65, 0.6), 0.0))


func _fort(color: Color) -> void:
	for i in 14:
		var a := TAU * i / 14.0
		var stake := Shapes.box(Vector3(0.55, 0.7, 0.18), WOOD, Vector3(cos(a), 0, sin(a)) * 1.3 + Vector3(0, 0.35, 0))
		stake.rotation.y = -a + PI / 2
		add_child(stake)
	add_child(Shapes.box(Vector3(0.8, 0.6, 0.8), WOOD.lightened(0.2), Vector3(0, 0.3, 0)))
	add_child(Shapes.roof(Vector3(0.9, 0.5, 0.9), color, Vector3(0, 0.85, 0)))
	add_child(Shapes.cylinder(0.04, 1.8, WOOD, Vector3(0.5, 0.9, -0.5)))
	add_child(Shapes.box(Vector3(0.6, 0.35, 0.03), color, Vector3(0.82, 1.6, -0.5)))


func _village(color: Color) -> void:
	var spots := [Vector3(-0.5, 0, 0.3), Vector3(0.5, 0, 0.1), Vector3(0, 0, -0.5)]
	for p in spots:
		add_child(Shapes.box(Vector3(0.55, 0.38, 0.45), WOOD.lightened(0.35), p + Vector3(0, 0.19, 0)))
		add_child(Shapes.roof(Vector3(0.62, 0.35, 0.5), THATCH, p + Vector3(0, 0.55, 0)))
	add_child(Shapes.cylinder(0.9, 0.04, color.lerp(Color.WHITE, 0.3), Vector3(0, 0.02, 0)))


func update_label(camera_distance: float) -> void:
	label.visible = camera_distance <= LABEL_MAX_DISTANCE.get(location_type, INF)
