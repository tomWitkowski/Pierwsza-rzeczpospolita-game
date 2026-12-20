class_name CampaignMarkers
extends Node3D
## Znaczniki kampanii na mapie: otwarte bitwy historyczne (czerwone, ze skrzyżowanymi mieczami)
## i cel aktywnego zadania od wodza (złoty). Dane z Campaign.marks(). Tapnięcie wybiera znacznik.

const TAP_PX := 90.0
const BASE_SCALE := 1.8

var field: TerrainField
var _sig := ""
var _items: Array = []     # { node, mark }
var _t := 0.0


func refresh() -> void:
	var marks: Array = Campaign.marks(GameState)
	var sig := ""
	for m in marks:
		sig += "%s:%s;" % [m.kind, m.id]
	if sig == _sig:
		return
	_sig = sig
	for it in _items:
		it.node.queue_free()
	_items.clear()
	for m in marks:
		var n := _make(m)
		add_child(n)
		_items.append({ "node": n, "mark": m })


func _make(m: Dictionary) -> Node3D:
	var battle: bool = m.kind == "battle"
	var col := Color("b3261e") if battle else Color("e0b13a")
	var n := Node3D.new()
	var p: Vector2 = m.pos
	var h: float = field.height_at(p.x, p.y) if field else 0.0
	n.position = Vector3(p.x, maxf(h, 0.0), p.y)
	n.scale = Vector3.ONE * BASE_SCALE
	var b := MeshBuilder.new()
	b.cylinder(0.5, 0.1, Color("1c1410"), Vector3(0, 0.05, 0), -1.0, 14)
	b.cylinder(0.06, 2.2, UnitModels.WOOD, Vector3(0, 1.1, 0), -1.0, 6)
	b.box(Vector3(0.9, 0.55, 0.04), col, Vector3(0.45, 1.9, 0))
	if battle:
		# skrzyżowane miecze pod flagą
		b.box(Vector3(0.05, 0.95, 0.05), UnitModels.STEEL, Vector3(-0.2, 0.55, 0.0), 0.0)
		b.box(Vector3(0.05, 0.95, 0.05), UnitModels.STEEL, Vector3(0.2, 0.55, 0.0), 0.0)
	else:
		b.sphere(0.2, col, Vector3(0, 2.4, 0), 8)
	n.add_child(b.instance())
	var l := Label3D.new()
	l.text = String(m.label)
	l.font = UiTheme.bold_font()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 32
	l.outline_size = 14
	l.modulate = Color("ff9a8a") if battle else Color("f2d27a")
	l.outline_modulate = Color(0.08, 0.04, 0.03, 0.92)
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.position = Vector3(0, 3.1, 0)
	n.add_child(l)
	return n


func _process(delta: float) -> void:
	_t += delta
	for it in _items:
		var nd: Node3D = it.node
		nd.scale = Vector3.ONE * BASE_SCALE * (1.0 + 0.05 * sin(_t * 3.0))


## Znacznik pod palcem: { kind, id, pos } albo {}.
func mark_at(camera: Camera3D, screen_pos: Vector2) -> Dictionary:
	var best := {}
	var best_d := TAP_PX
	for it in _items:
		var nd: Node3D = it.node
		if camera.is_position_behind(nd.position):
			continue
		var d := camera.unproject_position(nd.position + Vector3(0, 1.4, 0)).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = it.mark
	return best
