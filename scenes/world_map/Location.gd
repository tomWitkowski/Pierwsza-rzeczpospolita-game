extends Node3D
## Znacznik miejsca na mapie. Model zależy od typu (miasto, miasteczko, twierdza, wieś)
## i stylu frakcji (murowane miasta Rzeczypospolitej, drewniane kozackie z cebulastymi
## kopułami, tatarskie z minaretem). Cały model to jedna siatka = jedno wywołanie rysowania.

const STONE := Color("d8cdb4")
const STONE_DARK := Color("a99f88")
const WOOD := Color("7a5634")
const WOOD_LIGHT := Color("9c7448")
const WHITEWASH := Color("eee6d6")
const THATCH := Color("c9a64a")
const GOLD := Color("e2b863")
const GREEN_DOME := Color("3f7a52")
const FIELD_A := Color("b8a24e")
const FIELD_B := Color("8fa04a")

## Do jakiej odległości kamery widać podpis (wsie znikają przy oddaleniu).
const LABEL_MAX_DISTANCE := { "city": INF, "town": 55.0, "fort": 70.0, "village": 32.0, "nest": INF, "orc_hold": INF }

var location_id := ""
var location_name := ""
var location_type := ""
var label: Label3D
var _style := "rp"
var _color := Color.RED
var _light := Color.WHITE
var _owner := ""
var _sieged := false
var _flag: Node3D
var _flag_at := Vector3.ZERO


func setup(loc: Dictionary, field: TerrainField) -> void:
	location_id = loc.id
	location_name = loc.name
	location_type = loc.type
	name = "Loc_" + loc.id
	position = Vector3(loc.x, field.height_at(loc.x, loc.z), loc.z)
	_owner = GameState.location_faction(loc.id)
	_style = loc.faction
	_color = DataDB.faction_color(_owner)
	var f := DataDB.get_faction(_owner)
	_light = Color.from_string(f.get("secondary_color", "#ffffff"), Color.WHITE)

	var b := MeshBuilder.new()
	var flag_at := Vector3.ZERO
	match loc.type:
		"city":
			flag_at = _city(b)
		"town":
			flag_at = _town(b)
		"fort":
			flag_at = _mountain_fort(b) if Bielsko.is_bielsko(loc.id) else _fort(b)
		"nest":
			flag_at = _nest(b)
		"orc_hold":
			flag_at = _orc_hold(b)
		_:
			flag_at = _village(b)
	var shadow := Decor.blob_shadow(2.6 if loc.type in ["city", "nest", "orc_hold"] else 2.0)
	add_child(shadow)
	if loc.type == "nest":
		var glow := OmniLight3D.new()
		glow.light_color = Color("b05cff")
		glow.light_energy = 1.6
		glow.omni_range = 5.0
		glow.position = Vector3(0, 1.2, 0)
		glow.shadow_enabled = false
		add_child(glow)
	if loc.type == "orc_hold":
		var fire := OmniLight3D.new()
		fire.light_color = Color("9be23a")
		fire.light_energy = 1.4
		fire.omni_range = 4.5
		fire.position = Vector3(0, 1.0, 0)
		fire.shadow_enabled = false
		add_child(fire)
	add_child(b.instance())

	if flag_at != Vector3.ZERO:
		var flag := Decor.banner(0.9, 0.5, _light, _color)
		flag.position = flag_at + Vector3(0.45, -0.25, 0)
		add_child(flag)
		_flag = flag
		_flag_at = flag_at

	label = Label3D.new()
	label.text = loc.name.to_upper() if loc.type == "city" else loc.name
	label.font = UiTheme.title_font() if loc.type in ["city", "fort", "town"] else UiTheme.bold_font()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = {"city": 46, "fort": 40, "town": 38}.get(loc.type, 34)
	label.outline_size = 16
	label.modulate = Color("f6dc9a") if loc.type == "city" else Color("f3e9d2")
	label.outline_modulate = Color(0.08, 0.05, 0.03, 0.92)
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = Vector3(0, 3.4 if loc.type == "city" else 2.4, 0)
	add_child(label)


## Zmiana właściciela (zdobycie miasta) albo oblężenia: barwa flagi i podpis.
func refresh_war() -> void:
	var own := GameState.location_faction(location_id)
	var sieged := GameState.sieges.has(location_id)
	if own != _owner:
		_owner = own
		_color = DataDB.faction_color(own)
		_light = Color.from_string(DataDB.get_faction(own).get("secondary_color", "#ffffff"), Color.WHITE)
		if _flag != null:
			_flag.queue_free()
			_flag = Decor.banner(0.9, 0.5, _light, _color)
			_flag.position = _flag_at + Vector3(0.45, -0.25, 0)
			add_child(_flag)
		_sieged = not sieged
	if sieged != _sieged:
		_sieged = sieged
		var base := location_name.to_upper() if location_type == "city" else location_name
		label.text = base + ("\nOblężenie!" if sieged else "")
		var normal := Color("f6dc9a") if location_type == "city" else Color("f3e9d2")
		label.modulate = Color("f08a7a") if sieged else (normal if _owner == DataDB.get_location(location_id).get("faction", "") else normal.lerp(_color.lightened(0.4), 0.45))


func update_label(camera_distance: float) -> void:
	# Bielsko-Biała to twierdza wyjątkowa: jej nazwa widać zawsze, jak nazwy stolic
	var maxd: float = INF if Bielsko.is_bielsko(location_id) else float(LABEL_MAX_DISTANCE.get(location_type, INF))
	label.visible = camera_distance <= maxd


# --- modele ---

func _roof_color() -> Color:
	return _color.darkened(0.1)


func _house(b: MeshBuilder, p: Vector3, size: Vector3, wall: Color, roof: Color, rot := 0.0) -> void:
	b.box(size, wall, p + Vector3(0, size.y * 0.5, 0), rot)
	b.prism(Vector3(size.x * 1.12, size.y * 0.8, size.z * 1.1), roof, p + Vector3(0, size.y * 1.4, 0), rot)


func _onion(b: MeshBuilder, p: Vector3, r: float, col: Color) -> void:
	b.sphere(r, col, p, 8, 1.1)
	b.cone(r * 0.55, r * 1.3, col, p + Vector3(0, r * 1.2, 0), 8)
	b.cylinder(0.02, r * 0.9, GOLD, p + Vector3(0, r * 2.1, 0), -1.0, 4)


func _wall_ring(b: MeshBuilder, radius: float, height: float, towers: int, col: Color, tower_roof: Color) -> Array[Vector3]:
	var tops: Array[Vector3] = []
	var seg := towers * 2
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var mid := (p0 + p1) * 0.5
		var len := p0.distance_to(p1)
		var rot := -atan2(p1.z - p0.z, p1.x - p0.x)
		b.box(Vector3(len, height, 0.16), col, mid + Vector3(0, height * 0.5, 0), rot)
		# blanki
		for k in 3:
			var t := (k + 0.5) / 3.0
			b.box(Vector3(0.12, 0.1, 0.18), col, p0.lerp(p1, t) + Vector3(0, height + 0.05, 0), rot)
	for i in towers:
		var a := TAU * (i + 0.5) / towers + TAU / seg * 0.5
		var p := Vector3(cos(a), 0, sin(a)) * radius
		b.cylinder(0.26, height * 1.6, col, p + Vector3(0, height * 0.8, 0), -1.0, 8)
		b.cone(0.32, 0.5, tower_roof, p + Vector3(0, height * 1.6 + 0.25, 0), 8)
		tops.append(p + Vector3(0, height * 1.6 + 0.5, 0))
	return tops


func _city(b: MeshBuilder) -> Vector3:
	b.cylinder(2.3, 0.12, STONE_DARK.darkened(0.2), Vector3(0, 0.0, 0), -1.0, 16)
	if _style == "tatarzy":
		_wall_ring(b, 1.9, 0.55, 5, WHITEWASH, WHITEWASH.darkened(0.1))
		# pałac z kopułą i minaret
		b.box(Vector3(1.2, 0.7, 0.9), WHITEWASH, Vector3(-0.2, 0.35, 0.1))
		b.sphere(0.42, _color, Vector3(-0.2, 0.75, 0.1), 10, 0.8)
		b.cylinder(0.12, 2.1, WHITEWASH, Vector3(0.8, 1.05, -0.4), 0.1, 8)
		b.cylinder(0.18, 0.08, STONE_DARK, Vector3(0.8, 1.7, -0.4), -1.0, 8)
		b.cone(0.14, 0.4, _color, Vector3(0.8, 2.3, -0.4), 8)
		for p in [Vector3(0.6, 0, 0.9), Vector3(-1.0, 0, -0.7), Vector3(0.9, 0, 0.5)]:
			_house(b, p, Vector3(0.45, 0.35, 0.4), WHITEWASH.darkened(0.05), Color("b8774a"))
		b.cylinder(0.02, 0.8, WOOD, Vector3(0.8, 2.75, -0.4), -1.0, 4)
		return Vector3(0.8, 3.1, -0.4)
	var tops := _wall_ring(b, 1.9, 0.6, 6, STONE, _roof_color())
	# ratusz z wieżą
	b.box(Vector3(0.9, 0.7, 0.7), STONE, Vector3(0, 0.35, 0.2))
	b.prism(Vector3(1.0, 0.45, 0.8), _roof_color(), Vector3(0, 0.92, 0.2))
	b.box(Vector3(0.32, 1.5, 0.32), STONE, Vector3(0, 0.75, -0.25))
	b.cone(0.26, 0.6, _roof_color().darkened(0.2), Vector3(0, 1.8, -0.25), 4)
	# kościół: nawa + wieża ze strzelistym hełmem
	b.box(Vector3(0.5, 0.6, 1.1), STONE.lightened(0.1), Vector3(-0.85, 0.3, -0.1))
	b.prism(Vector3(0.6, 0.4, 1.15), _roof_color(), Vector3(-0.85, 0.8, -0.1))
	b.box(Vector3(0.3, 1.4, 0.3), STONE.lightened(0.1), Vector3(-0.85, 0.7, -0.75))
	b.cone(0.22, 0.8, Color("4f5f58"), Vector3(-0.85, 1.8, -0.75), 8)
	# kamienice
	for p in [Vector3(0.9, 0, 0.6), Vector3(0.85, 0, -0.5), Vector3(-0.2, 0, 1.15), Vector3(0.4, 0, -1.1)]:
		_house(b, p, Vector3(0.42, 0.42, 0.36), STONE.darkened(0.05), _roof_color(), p.x)
	b.cylinder(0.02, 0.9, WOOD, tops[0] + Vector3(0, 0.35, 0), -1.0, 4)
	return tops[0] + Vector3(0, 0.75, 0)


func _town(b: MeshBuilder) -> Vector3:
	b.cylinder(1.6, 0.1, STONE_DARK.darkened(0.3), Vector3.ZERO, -1.0, 14)
	if _style == "kozacy":
		# wał z palisadą i cerkiew z kopułami
		for i in 18:
			var a := TAU * i / 18.0
			b.box(Vector3(0.58, 0.5, 0.14), WOOD, Vector3(cos(a), 0, sin(a)) * 1.45 + Vector3(0, 0.25, 0), -a + PI / 2)
		b.box(Vector3(0.7, 0.7, 0.7), WOOD_LIGHT, Vector3(0, 0.35, -0.2))
		_onion(b, Vector3(0, 0.95, -0.2), 0.26, GREEN_DOME)
		for d in [Vector3(-0.32, 0.75, -0.2), Vector3(0.32, 0.75, -0.2)]:
			_onion(b, d, 0.14, GREEN_DOME)
		for p in [Vector3(-0.7, 0, 0.6), Vector3(0.7, 0, 0.5), Vector3(0.1, 0, 0.85)]:
			_house(b, p, Vector3(0.48, 0.32, 0.38), WHITEWASH, THATCH, p.x)
		b.cylinder(0.03, 1.4, WOOD, Vector3(-0.9, 0.7, -0.6), -1.0, 4)
		return Vector3(-0.9, 1.35, -0.6)
	_wall_ring(b, 1.4, 0.45, 4, STONE, _roof_color())
	b.box(Vector3(0.4, 0.5, 0.8), STONE.lightened(0.1), Vector3(-0.3, 0.25, 0))
	b.prism(Vector3(0.5, 0.35, 0.85), _roof_color(), Vector3(-0.3, 0.67, 0))
	b.box(Vector3(0.24, 1.1, 0.24), STONE.lightened(0.1), Vector3(-0.3, 0.55, -0.5))
	b.cone(0.18, 0.55, Color("4f5f58"), Vector3(-0.3, 1.38, -0.5), 8)
	b.cylinder(0.02, 0.6, WOOD, Vector3(-0.3, 1.75, -0.5), -1.0, 4)
	for p in [Vector3(0.5, 0, 0.4), Vector3(0.55, 0, -0.45), Vector3(0.0, 0, 0.75)]:
		_house(b, p, Vector3(0.4, 0.36, 0.34), STONE.darkened(0.05), _roof_color(), p.z)
	return Vector3(-0.3, 1.9, -0.5)


func _fort(b: MeshBuilder) -> Vector3:
	# Sicz: wał ziemny, palisada z zaostrzonymi palami, kurenie, cerkiew
	b.cylinder(2.0, 0.22, Color("6e5a3c"), Vector3(0, 0.05, 0), -1.0, 16)
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector3(cos(a), 0, sin(a)) * 1.75
		b.cylinder(0.07, 0.75, WOOD, p + Vector3(0, 0.5, 0), -1.0, 4)
		b.cone(0.07, 0.15, WOOD.darkened(0.2), p + Vector3(0, 0.95, 0), 4)
	for i in 2:
		var a := PI * 0.25 + PI * i
		var p := Vector3(cos(a), 0, sin(a)) * 1.75
		b.box(Vector3(0.45, 1.2, 0.45), WOOD_LIGHT, p + Vector3(0, 0.6, 0))
		b.cone(0.38, 0.45, WOOD.darkened(0.25), p + Vector3(0, 1.42, 0), 4)
	b.box(Vector3(0.6, 0.65, 0.6), WOOD_LIGHT, Vector3(0, 0.33, -0.3))
	_onion(b, Vector3(0, 0.88, -0.3), 0.24, GREEN_DOME)
	for i in 5:
		var a := TAU * i / 5.0 + 0.4
		_house(b, Vector3(cos(a), 0, sin(a)) * 1.05, Vector3(0.55, 0.3, 0.3), WOOD_LIGHT.lightened(0.15), THATCH, -a)
	b.cylinder(0.03, 2.0, WOOD, Vector3(0.4, 1.0, 0.35), -1.0, 4)
	return Vector3(0.4, 1.95, 0.35)


func _mountain_fort(b: MeshBuilder) -> Vector3:
	# Bielsko-Biała: skalne wzgórze, trzy tarasy kamiennych murów, baszty z czerwonymi dachami i wieża główna
	var rock := Color("8a8478")
	b.cone(2.5, 1.5, rock.darkened(0.15), Vector3(0, 0.7, 0), 9)
	b.cone(1.6, 1.0, rock, Vector3(0.9, 0.5, -0.7), 7)
	for ring in 3:
		var r := 1.75 - ring * 0.5
		var y := 0.35 + ring * 0.5
		var n := 12 - ring * 2
		for i in n:
			var a := TAU * i / n
			var p := Vector3(cos(a), 0, sin(a)) * r
			b.box(Vector3(r * TAU / n * 1.05, 0.3, 0.14), STONE, p + Vector3(0, y + 0.15, 0), -a + PI * 0.5)
			if i % 3 == 0:
				b.cylinder(0.13, 0.55, STONE_DARK, p + Vector3(0, y + 0.28, 0), -1.0, 6)
				b.cone(0.17, 0.2, Color("8a3a2a"), p + Vector3(0, y + 0.65, 0), 6)
	b.cylinder(0.3, 1.4, STONE, Vector3(0, 1.9, 0), -1.0, 8)
	b.cone(0.38, 0.5, Color("8a3a2a"), Vector3(0, 2.85, 0), 8)
	b.box(Vector3(0.7, 0.45, 0.5), WOOD_LIGHT, Vector3(-0.1, 1.7, 0.55))
	return Vector3(0.0, 3.1, 0.0)


func _orc_hold(b: MeshBuilder) -> Vector3:
	# Kłowisko: wał z czarnych pni, zaostrzona palisada z czaszkami na palach, kamienny bastion i zielone ognisko
	var dark := Color("2e2a24")
	var bone := Color("d8d0b8")
	var hide := Color("5a4a34")
	b.cylinder(2.2, 0.26, Color("4a4034"), Vector3(0, 0.06, 0), -1.0, 14)
	for i in 30:
		var a := TAU * i / 30.0
		if a > TAU * 0.74 and a < TAU * 0.80:
			continue
		var h := 0.85 + 0.3 * fmod(i * 0.61, 1.0)
		var p := Vector3(cos(a), 0, sin(a)) * 1.9
		b.cylinder(0.08, h, dark, p + Vector3(0, h * 0.5 + 0.1, 0), -1.0, 4)
		b.cone(0.085, 0.22, dark.darkened(0.2), p + Vector3(0, h + 0.2, 0), 4)
	for i in 4:
		var a := TAU * i / 4.0 + 0.3
		var p := Vector3(cos(a), 0, sin(a)) * 2.05
		b.cylinder(0.04, 1.5, WOOD, p + Vector3(0, 0.85, 0), -1.0, 4)
		b.sphere(0.13, bone, p + Vector3(0, 1.62, 0), 6, 0.9)
	b.cylinder(0.62, 1.0, Color("5b5650"), Vector3(0, 0.6, -0.2), 0.5, 7)
	b.cone(0.78, 0.7, dark, Vector3(0, 1.45, -0.2), 7)
	for i in 6:
		var a := TAU * i / 6.0
		b.cone(0.07, 0.4, bone, Vector3(cos(a), 0, sin(a)) * 0.7 + Vector3(0, 1.55, -0.2), 4)
	b.box(Vector3(0.5, 0.36, 0.05), hide, Vector3(0, 0.7, 0.34))
	for i in 3:
		var a := TAU * i / 3.0 + 0.9
		b.cone(0.28, 0.4, hide, Vector3(cos(a), 0, sin(a)) * 1.25 + Vector3(0, 0.25, 0), 5)
	b.sphere(0.2, Color("9be23a"), Vector3(0.0, 0.3, 0.95), 7, 0.7)
	b.cylinder(0.03, 2.4, WOOD, Vector3(0.6, 1.3, -0.5), -1.0, 4)
	return Vector3(0.6, 2.4, -0.5)


func _nest(b: MeshBuilder) -> Vector3:
	# gniazdo Pomiotu: ciemny kopiec, organiczne iglice, jarzące się purpurowe wejście
	var flesh := Color("3b2447")
	var glow := Color("b05cff")
	b.cylinder(2.2, 0.12, Color("2a1a30"), Vector3(0, 0.0, 0), -1.0, 14)
	b.sphere(1.5, flesh, Vector3(0, 0.15, 0), 12, 0.65)
	for i in 9:
		var a := TAU * i / 9.0 + 0.3
		var r := 1.2 + 0.25 * sin(i * 2.7)
		var h := 1.1 + 0.55 * fmod(i * 0.37, 1.0)
		b.cone(0.2, h, Color("4d2c5c").lightened(0.04 * (i % 3)), Vector3(cos(a), 0, sin(a)) * r + Vector3(0, h * 0.5 + 0.1, 0), 5)
	b.cone(0.34, 2.0, Color("5a3368"), Vector3(0, 1.2, 0), 6)
	b.sphere(0.34, glow, Vector3(0, 0.55, 1.2), 8, 0.7)
	for i in 5:
		var a := TAU * i / 5.0 + 0.9
		b.sphere(0.12, Color("9bd13a"), Vector3(cos(a), 0.12, sin(a)) * 1.9, 5, 0.6)
	return Vector3.ZERO


func _village(b: MeshBuilder) -> Vector3:
	# pola uprawne wokół wsi
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var p := Vector3(cos(a), 0, sin(a)) * 1.5
		b.box(Vector3(1.0, 0.04, 0.6), FIELD_A if i % 2 == 0 else FIELD_B, p + Vector3(0, 0.02, 0), -a)
	var wall := WHITEWASH if _style in ["kozacy", "tatarzy"] else WOOD_LIGHT.lightened(0.2)
	for p in [Vector3(-0.5, 0, 0.3), Vector3(0.5, 0, 0.15), Vector3(0, 0, -0.5), Vector3(-0.15, 0, 0.75)]:
		_house(b, p, Vector3(0.5, 0.32, 0.38), wall, THATCH, p.x * 0.6)
	# studnia z żurawiem
	b.cylinder(0.1, 0.16, STONE_DARK, Vector3(0.55, 0.08, -0.45), -1.0, 6)
	b.cylinder(0.025, 0.7, WOOD, Vector3(0.7, 0.35, -0.45), -1.0, 4)
	b.box(Vector3(0.7, 0.03, 0.03), WOOD, Vector3(0.6, 0.72, -0.45), 0.0)
	return Vector3.ZERO
