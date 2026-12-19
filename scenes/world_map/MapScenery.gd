class_name MapScenery
extends Node3D
## Sceneria mapy: środowisko, słońce z porą dnia, teren, woda, lasy i miejsca.
## Używana przez mapę strategiczną i jako tło menu głównego.

const LocationScene := preload("res://scenes/world_map/Location.tscn")

# Klatki kluczowe pory dnia: godzina, kolor słońca, energia, kolor otoczenia, kolor mgły
const DAY_KEYS := [
	[0.0, Color("6f86c8"), 0.35, Color("4a5a86"), Color("1c2438")],
	[4.5, Color("7d8cc0"), 0.38, Color("55628c"), Color("2a3048")],
	[6.0, Color("ffb07a"), 0.75, Color("c09080"), Color("c89a7a")],
	[8.5, Color("fff1d8"), 1.05, Color("b8bcc4"), Color("c9cdd0")],
	[16.5, Color("ffe8c8"), 1.0, Color("bdb8b0"), Color("cfc6b6")],
	[19.0, Color("ff9a5c"), 0.75, Color("b88a78"), Color("c4826a")],
	[21.0, Color("7d8cc0"), 0.4, Color("55628c"), Color("2e3450")],
	[24.0, Color("6f86c8"), 0.35, Color("4a5a86"), Color("1c2438")],
]

var geo: MapGeo
var field: TerrainField
var locations: Array[Node3D] = []
var environment: Environment
var sun: DirectionalLight3D


func _init() -> void:
	name = "Scenery"


func build() -> void:
	geo = MapGeo.new(DataDB.map)
	field = TerrainField.shared(geo, DataDB.locations.values())
	_build_environment()
	var avoid: Array[Vector2] = []
	for l in DataDB.locations.values():
		avoid.append(Vector2(l.x, l.z))
	add_child(TerrainBuilder.build(field, DataDB.map, avoid))
	for l in DataDB.locations.values():
		var node: Node3D = LocationScene.instantiate()
		node.setup(l, field)
		add_child(node)
		locations.append(node)


func _build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("c9cdd0")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_density = 0.0016
	environment.fog_sky_affect = 1.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.12
	environment.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = false
	add_child(sun)
	set_time_of_day(10.0)


## Ustawia światło według godziny (0..24): świt, dzień, zmierzch, noc.
func set_time_of_day(hours: float) -> void:
	var h := fposmod(hours, 24.0)
	var a: Array = DAY_KEYS[0]
	var b: Array = DAY_KEYS[1]
	for i in range(1, DAY_KEYS.size()):
		if h <= DAY_KEYS[i][0]:
			a = DAY_KEYS[i - 1]
			b = DAY_KEYS[i]
			break
	var t: float = (h - a[0]) / maxf(b[0] - a[0], 0.001)
	sun.light_color = a[1].lerp(b[1], t)
	sun.light_energy = lerpf(a[2], b[2], t)
	environment.ambient_light_color = a[3].lerp(b[3], t)
	var fog: Color = a[4].lerp(b[4], t)
	environment.fog_light_color = fog
	environment.background_color = fog
	# słońce wędruje ze wschodu na zachód; nocą "księżyc" świeci z góry
	var day := clampf((h - 5.0) / 15.0, 0.0, 1.0)
	var elev := sin(day * PI)
	sun.rotation_degrees = Vector3(-lerpf(25.0, 62.0, elev) if h > 4.5 and h < 21.0 else -55.0, lerpf(-100.0, 100.0, day), 0)
