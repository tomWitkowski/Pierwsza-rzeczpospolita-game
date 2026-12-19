class_name MonsterFX
extends Node3D
## Efekty potworów w bitwie: zielone pociski jadu (łuk od plwacza do celu),
## kurz przy wynurzeniu drążyciela, bąbelki zatrucia. Dym i kurz rysuje BattleView.puff.

const POOL := 32
const FLIGHT := 0.5

var view: BattleView
var _mm: MultiMesh
var _list: Array = []          # [od, do, wiek, trafił]
var _t := 0.0


func _ready() -> void:
	var m := SphereMesh.new()
	m.radius = 0.16
	m.height = 0.32
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("a6ff3c")
	m.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = m
	_mm.instance_count = POOL
	for i in POOL:
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _h(p: Vector2) -> float:
	return view._h(p)


func on_event(e: Dictionary) -> void:
	match e.type:
		"spit":
			var u = e.unit
			var from := Vector3(e.from.x, _h(e.from) + 1.5, e.from.y)
			var to := Vector3(e.to.x, _h(e.to) + 1.0, e.to.y)
			if _list.size() < POOL:
				_list.append([from, to, 0.0, e.hit])
			view.puff(from + (to - from).normalized() * 0.8, Color(0.55, 0.9, 0.2, 0.7), 0.5, 0.5)
		"emerge":
			var u = e.unit
			for i in 5:
				var p: Vector2 = u.pos + Vector2(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2))
				view.puff(Vector3(p.x, _h(p) + 0.4, p.y), Color(0.45, 0.36, 0.26, 0.7), 1.6, 1.4)
			view.shake = maxf(view.shake, 0.3)
		"poison":
			var u = e.unit
			if randf() < 0.5:
				view.puff(Vector3(u.pos.x, _h(u.pos) + 1.6, u.pos.y), Color(0.5, 0.95, 0.2, 0.6), 0.35, 0.7)


func update(delta: float) -> void:
	_t += delta
	var keep := []
	for s in _list:
		s[2] += delta
		var k: float = s[2] / FLIGHT
		if k >= 1.0:
			view.puff(s[1], Color(0.5, 0.95, 0.2, 0.75), 0.9 if s[3] else 0.6, 0.6)
			continue
		keep.append(s)
	_list = keep
	for i in POOL:
		if i >= _list.size():
			_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var s: Array = _list[i]
		var k: float = s[2] / FLIGHT
		var p: Vector3 = s[0].lerp(s[1], k)
		p.y += sin(k * PI) * 1.8
		var sz := 1.0 + 0.3 * sin(_t * 30.0 + i)
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sz), p))
	# kurz nad ziemią zakopanych potworów (ruch pod ziemią)
	if view.sim != null and fmod(_t, 0.4) < delta:
		for u in view.sim.units:
			if u.state == "burrowed" and randf() < 0.25:
				view.puff(Vector3(u.pos.x, _h(u.pos) + 0.1, u.pos.y), Color(0.45, 0.36, 0.26, 0.35), 0.5, 1.0)
