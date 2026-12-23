class_name MapParty
extends Node3D
## Banda na mapie strategicznej: żeton z kilkoma postaciami w barwach frakcji
## i podpisem. Decyzje podejmuje MapAI; tu jest ruch po siatce nawigacji
## (w tempie upływu czasu gry) i wygląd. Stan siedzi w słowniku z GameState.

const LABEL_MAX_DISTANCE := 45.0

var data: Dictionary
var field: TerrainField
var nav_map: RID
var label: Label3D
var path := PackedVector3Array()
var _goal := Vector2.INF
var _repath_h := 0.0
var _figure: Node3D
var _moved_t := 0.0
var _bob := 0.0
var _hostile := true
var _label_state := ""
var shown_faction := ""      # barwy, w których zbudowano żeton


func setup(d: Dictionary, p_field: TerrainField, p_nav: RID) -> void:
	data = d
	shown_faction = String(d.get("faction", ""))
	field = p_field
	nav_map = p_nav
	var main := DataDB.faction_color(d.get("faction", "bandy"))
	var second := Color.from_string(DataDB.get_faction(d.get("faction", "bandy")).get("secondary_color", "#8c6a3f"), Color.SADDLE_BROWN)
	add_child(Decor.blob_shadow(0.9))
	var base := MeshBuilder.new()
	base.cylinder(0.55, 0.08, Color("1c1410"), Vector3(0, 0.04, 0), -1.0, 14)
	base.cylinder(0.48, 0.1, Color("7a2a22"), Vector3(0, 0.07, 0), -1.0, 14)
	add_child(base.instance())
	_figure = Node3D.new()
	add_child(_figure)
	var b := MeshBuilder.new()
	var spots := [Vector3(0, 0, 0.12), Vector3(-0.24, 0, -0.14), Vector3(0.24, 0, -0.12)]
	for i in spots.size():
		var p: Vector3 = spots[i]
		var s := 0.42 if i == 0 else 0.36
		b.box(Vector3(0.14, 0.4, 0.12) * s / 0.4, Color("2b221c"), p + Vector3(0, 0.2 * s / 0.4, 0))
		b.cylinder(0.11 * s / 0.4, 0.36 * s / 0.4, main if i != 1 else second.darkened(0.2), p + Vector3(0, 0.55 * s / 0.4, 0), 0.08 * s / 0.4, 7)
		b.sphere(0.07 * s / 0.4, Color("d9ad8a"), p + Vector3(0, 0.8 * s / 0.4, 0), 6)
		b.cone(0.09 * s / 0.4, 0.16 * s / 0.4, Color("3d3127"), p + Vector3(0, 0.92 * s / 0.4, 0), 6)
	# topór i włócznia sterczące nad grupą
	b.box(Vector3(0.03, 0.7, 0.03), UnitModels.WOOD, Vector3(0.12, 0.6, 0.2))
	b.box(Vector3(0.03, 0.12, 0.1), UnitModels.STEEL, Vector3(0.12, 0.92, 0.24))
	b.box(Vector3(0.025, 1.0, 0.025), UnitModels.WOOD, Vector3(-0.32, 0.65, -0.1))
	b.cone(0.03, 0.12, UnitModels.STEEL, Vector3(-0.32, 1.2, -0.1), 5)
	_figure.add_child(b.instance())
	label = Label3D.new()
	label.font = UiTheme.bold_font()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 30
	label.outline_size = 14
	label.modulate = Color("f08a7a")
	label.outline_modulate = Color(0.08, 0.04, 0.03, 0.92)
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = Vector3(0, 1.7, 0)
	add_child(label)
	_hostile = GameState.is_hostile(d.get("faction", "bandy"))
	if WarSim.is_army(d):
		_figure.scale = Vector3.ONE * 1.45
		label.position.y = 2.9
	refresh_label()
	_place()


func refresh_label() -> void:
	label.text = "%s · %d" % [data.get("name", "Banda"), MapAI.size_of(data)]
	var lord_name := Lords.label_for(data)
	if lord_name != "":
		label.text = "%s%s\n%s" % ["! " if bool(data.get("nemesis", false)) else "", lord_name, label.text]
		label.position.y = maxf(label.position.y, 2.0)
	if data.has("vassal"):
		label.text += "\n" + String(data.get("order_text", ""))
		_label_state = String(data.get("state", ""))
	elif WarSim.is_army(data):
		label.text += _army_line()
		_label_state = String(data.get("state", ""))
		# pod oblężonym miastem podpis armii idzie wyżej, nad nazwę miasta
		label.position.y = 5.2 if _label_state == "siege" else 2.9
	# wrodzy na czerwono, neutralni na żółto, swoi na zielono
	label.modulate = Color("f08a7a") if _hostile else Color("f2d27a")
	if data.has("vassal") or data.has("escort_until"):
		label.modulate = Color("b9dc8a")


## Druga linia podpisu armii: dokąd idzie albo co oblega.
func _army_line() -> String:
	var goal: String = DataDB.get_location(String(data.get("goal", ""))).get("name", "")
	match String(data.get("state", "")):
		"march":
			return "\n→ " + goal
		"siege":
			return "\nOblężenie: " + goal
		"relief":
			return "\nOdsiecz"
	return ""


## Armia: marsz do celu, bezruch podczas oblężenia, pościg za oblegającymi (odsiecz).
## Zwraca true, gdy ruch został obsłużony (inaczej oddział zachowuje się jak zwykły).
func _advance_army(hours: float, others: Array, cfg: Dictionary) -> bool:
	var state := String(data.get("state", "hold"))
	if state != _label_state:
		refresh_label()
	var mult := float(DataDB.realm.vassal.speed_mult) if data.has("vassal") else float(WarSim.cfg().get("speed_mult", 0.5))
	var speed := float(cfg.get("speed_units_per_hour", 4.6)) * mult
	match state:
		"march":
			var g := DataDB.get_location(String(data.get("goal", "")))
			if g.is_empty():
				return false
			data.mode = "march"
			move_towards(Vector2(float(g.x), float(g.z)), speed, hours)
			return true
		"siege":
			data.mode = "siege"
			return true
		"relief":
			var t := WarSim.find_by_id(others, int(data.get("target_army", -1)))
			if t.is_empty():
				return false
			data.mode = "march"
			move_towards(Vector2(float(t.x), float(t.z)), speed * 1.15, hours)
			return true
	return false


func update_label(camera_distance: float) -> void:
	label.visible = camera_distance <= LABEL_MAX_DISTANCE


func flat_pos() -> Vector2:
	return Vector2(float(data.x), float(data.z))


func _place() -> void:
	var p := flat_pos()
	position = Vector3(p.x, maxf(field.height_at(p.x, p.y), TerrainField.WATER_LEVEL), p.y)


## Ruch o `hours` godzin gry według trybu z MapAI.
func advance(hours: float, player_pos: Vector2, player_strength: float, player_safe: bool,
		cfg: Dictionary, rng: RandomNumberGenerator, hostile := true, others := []) -> void:
	var own := BattleRules.party_strength(data.units, DataDB.units)
	var mode := MapAI.decide(data, player_pos, own, player_strength, player_safe, cfg, hostile)
	if hostile != _hostile:
		_hostile = hostile
		refresh_label()
	# sojusznicza chorągiew i wasal z rozkazem "za mną" trzymają się gracza
	if data.has("escort_until") or (data.has("vassal") and String(data.get("state", "")) == "follow"):
		data.mode = "march"
		if flat_pos().distance_to(player_pos) > 1.2:
			move_towards(player_pos, float(cfg.get("speed_units_per_hour", 2.3)) * 1.3, hours)
		return
	if WarSim.is_army(data) and _advance_army(hours, others, cfg):
		return
	var goal := Vector2.INF
	if mode == "roam" and not others.is_empty():
		var facs: Dictionary = DataDB.factions
		var threat := MapAI.pick_threat(data, others, cfg, facs)
		if not threat.is_empty():
			mode = "flee"
			var away := flat_pos() - Vector2(threat.x, threat.z)
			away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			goal = flat_pos() + away * 6.0
		else:
			var rival := MapAI.pick_rival(data, others, cfg, facs)
			if not rival.is_empty():
				mode = "hunt"
				goal = Vector2(rival.x, rival.z)
	data.mode = mode
	if goal == Vector2.INF:
		goal = MapAI.goal(data, mode, player_pos, cfg, rng)
	if mode == "roam":
		data.tx = goal.x
		data.tz = goal.y
	move_towards(goal, MapAI.speed(mode, cfg), hours, mode == "roam")


## Marsz po siatce nawigacji w stronę celu (tempo w jednostkach na godzinę gry).
func move_towards(goal: Vector2, speed: float, hours: float, roaming := false) -> void:
	_repath_h -= hours
	if path.is_empty() or goal.distance_to(_goal) > 1.0 or _repath_h <= 0.0:
		_goal = goal
		_repath_h = 1.0
		var here := flat_pos()
		var to := NavigationServer3D.map_get_closest_point(nav_map, Vector3(goal.x, 0, goal.y))
		path = NavigationServer3D.map_get_path(nav_map, Vector3(here.x, 0, here.y), to, true)
		if path.is_empty() and roaming:
			# cel poza lądem: wybierz nowy przy następnej okazji
			data.tx = data.x
			data.tz = data.z
	var step := speed * hours
	var flat := flat_pos()
	var start := flat
	while step > 0.0 and not path.is_empty():
		var next := Vector2(path[0].x, path[0].z)
		var d := flat.distance_to(next)
		if d <= step:
			flat = next
			step -= d
			path.remove_at(0)
		else:
			flat += (next - flat) / d * step
			step = 0.0
	if flat.distance_to(start) > 0.001:
		var dir := flat - start
		_figure.rotation.y = atan2(dir.x, dir.y)
		_moved_t = 0.25
	data.x = flat.x
	data.z = flat.y
	_place()


func _process(delta: float) -> void:
	_moved_t -= delta
	if _moved_t > 0.0:
		_bob += delta * 12.0
		_figure.position.y = absf(sin(_bob)) * 0.06
	else:
		_figure.position.y = lerpf(_figure.position.y, 0.0, 0.2)
