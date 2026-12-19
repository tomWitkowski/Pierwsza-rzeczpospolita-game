extends Node3D
## Mapa strategiczna: sceneria, oddział gracza, trasa marszu, kamera dotykowa,
## upływ czasu z porą dnia.

const PartyScene := preload("res://scenes/world_map/Party.tscn")
const TAP_MAX_MOVE := 14.0      # px: większy ruch palca to przeciąganie, nie tap
const TAP_MAX_TIME := 0.45      # s
const LOCATION_TAP_PX := 80.0
const ROUTE_SPACING := 0.7

var scenery: MapScenery
var geo: MapGeo
var field: TerrainField
var rig: CameraRig
var party: Node3D
var hud: MapHUD
var town_menu: TownMenu
var party_screen: PartyScreen
var nav_map: RID
var follow_party := true
var locations: Array[Node3D] = []

var _touches := {}
var _tap_start := Vector2.ZERO
var _tap_time := 0.0
var _tap_moved := 0.0
var _pinch_dist := 0.0
var _ring: MeshInstance3D
var _route: MultiMeshInstance3D
var _route_total := 0


func _ready() -> void:
	if not GameState.in_game:
		GameState.new_game()
	scenery = MapScenery.new()
	add_child(scenery)
	scenery.build()
	geo = scenery.geo
	field = scenery.field
	locations = scenery.locations

	var region := NavigationRegion3D.new()
	region.navigation_mesh = NavMeshBuilder.build(geo)
	add_child(region)
	nav_map = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, region.navigation_mesh.cell_size)

	_ring = Decor.target_ring(1.1)
	_ring.visible = false
	add_child(_ring)
	_route = _make_route()
	add_child(_route)

	party = PartyScene.instantiate()
	party.field = field
	add_child(party)
	party.arrived.connect(_on_party_arrived)
	party.started_moving.connect(_on_party_started)

	rig = CameraRig.new()
	rig.bounds = Rect2(geo.min_x, geo.min_z, geo.max_x - geo.min_x, geo.max_z - geo.min_z)
	rig.ground_height = field.height_at
	add_child(rig)
	rig.look_at_point(party.position, true)
	rig.zoom_changed.connect(_on_zoom_changed)
	_on_zoom_changed(rig.distance)

	hud = MapHUD.new()
	add_child(hud)
	hud.menu_pressed.connect(_on_menu)
	hud.center_pressed.connect(func():
		follow_party = true
		rig.look_at_point(party.position))

	town_menu = TownMenu.new()
	add_child(town_menu)
	town_menu.leave_pressed.connect(_on_leave_town)
	town_menu.party_pressed.connect(_open_party)
	party_screen = PartyScreen.new()
	add_child(party_screen)
	party_screen.closed.connect(func():
		get_tree().paused = false
		hud.refresh()
		town_menu.refresh())
	hud.party_pressed.connect(_open_party)
	add_child(Toasts.new())

	EventBus.day_passed.connect(func(_d): hud.refresh())
	for sig in [EventBus.gold_changed, EventBus.food_changed, EventBus.morale_changed]:
		sig.connect(func(_v): hud.refresh())
	EventBus.party_changed.connect(hud.refresh)
	scenery.set_time_of_day(GameState.hours)
	if GameState.current_location != "":
		town_menu.open(GameState.current_location)
	_update_status()


func _process(_delta: float) -> void:
	if party.is_moving():
		hud.refresh()
		scenery.set_time_of_day(GameState.hours)
		_update_route_progress()
		if follow_party:
			rig.look_at_point(party.position)


func _on_zoom_changed(distance: float) -> void:
	for l in locations:
		l.update_label(distance)


# --- trasa marszu ---

func _make_route() -> MultiMeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.12
	disc.bottom_radius = 0.12
	disc.height = 0.04
	disc.radial_segments = 8
	disc.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.5)
	disc.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = disc
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Kropki co ROUTE_SPACING od celu wstecz, więc ubywają od strony oddziału.
func _show_route(path: PackedVector3Array) -> void:
	var pts: Array[Vector3] = []
	var carry := 0.0
	for i in range(path.size() - 1, 0, -1):
		var a := path[i]
		var b := path[i - 1]
		var seg := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		var d := carry
		while d < seg:
			var p := a.lerp(b, d / seg)
			pts.append(Vector3(p.x, maxf(field.height_at(p.x, p.z), TerrainField.WATER_LEVEL) + 0.05, p.z))
			d += ROUTE_SPACING
		carry = d - seg
	var mm := _route.multimesh
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
	_route_total = pts.size()
	mm.visible_instance_count = pts.size()


func _update_route_progress() -> void:
	var left := int(party.remaining_distance() / ROUTE_SPACING)
	_route.multimesh.visible_instance_count = clampi(left, 0, _route_total)


# --- wejście dotykowe ---

func _modal_open() -> bool:
	for m in get_tree().get_nodes_in_group("modal"):
		if m.visible:
			return true
	return false


func _open_party() -> void:
	# mapa staje na czas przeglądania oddziału (UI działa dalej: PROCESS_MODE_ALWAYS)
	get_tree().paused = true
	party_screen.open()


func _unhandled_input(event: InputEvent) -> void:
	if _modal_open():
		_touches.clear()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_tap_start = event.position
				_tap_time = Time.get_ticks_msec() / 1000.0
				_tap_moved = 0.0
			elif _touches.size() == 2:
				_pinch_dist = _two_finger_distance()
				_tap_moved = INF
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and _tap_moved < TAP_MAX_MOVE \
					and Time.get_ticks_msec() / 1000.0 - _tap_time < TAP_MAX_TIME:
				_on_tap(event.position)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_tap_moved += event.relative.length()
			if _tap_moved >= TAP_MAX_MOVE:
				follow_party = false
				rig.pan_pixels(event.relative)
		elif _touches.size() == 2:
			var d := _two_finger_distance()
			if _pinch_dist > 0.0 and d > 0.0:
				rig.zoom_by(d / _pinch_dist)
			_pinch_dist = d
	elif event is InputEventMagnifyGesture:
		rig.zoom_by(event.factor)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom_by(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom_by(1.0 / 1.15)


func _two_finger_distance() -> float:
	var pts := _touches.values()
	return pts[0].distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _on_tap(screen_pos: Vector2) -> void:
	var loc := _location_at(screen_pos)
	var target: Vector3
	if loc:
		target = loc.position
	else:
		var hit = rig.ground_point(screen_pos)
		if hit == null:
			return
		target = hit
	var path := NavigationServer3D.map_get_path(nav_map, Vector3(party.position.x, 0, party.position.z),
		Vector3(target.x, 0, target.z), true)
	if path.is_empty():
		return
	var end := path[path.size() - 1]
	_ring.position = Vector3(end.x, maxf(field.height_at(end.x, end.z), TerrainField.WATER_LEVEL) + 0.08, end.z)
	_ring.visible = true
	_show_route(path)
	party.go(path, loc.location_id if loc else "")
	follow_party = true
	_update_status()


func _location_at(screen_pos: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := LOCATION_TAP_PX
	for l in locations:
		if rig.camera.is_position_behind(l.position):
			continue
		var d := rig.camera.unproject_position(l.position + Vector3(0, 0.8, 0)).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = l
	return best


# --- miasta ---

func _on_party_started() -> void:
	if GameState.current_location != "":
		EventBus.location_left.emit(GameState.current_location)
		GameState.current_location = ""


func _on_party_arrived(location_id: String) -> void:
	_ring.visible = false
	_route.multimesh.visible_instance_count = 0
	hud.refresh()
	if location_id != "":
		GameState.current_location = location_id
		EventBus.location_entered.emit(location_id)
		SaveSystem.autosave()
		town_menu.open(location_id)
	_update_status()


func _on_leave_town() -> void:
	town_menu.close()
	_update_status()


func _update_status() -> void:
	if party.is_moving():
		var name: String = DataDB.get_location(party.target_location).get("name", "")
		hud.set_status("W drodze" + (" do: " + name if name != "" else ""))
	elif GameState.current_location != "":
		hud.set_status("Obóz pod: " + DataDB.get_location(GameState.current_location).get("name", ""))
	else:
		hud.set_status("Dotknij mapę lub miasto, by ruszyć")


func _on_menu() -> void:
	SaveSystem.autosave()
	Router.go(Router.MAIN_MENU)
