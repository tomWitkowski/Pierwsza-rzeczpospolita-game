class_name AngelFX
extends Node3D
## Efekty aniołów w bitwie: słup światła przy zstąpieniu z nieba, złoty pierścień uderzenia
## archanioła i drobne iskry blasku. Dym i kurz rysuje BattleView.puff.

const BEAM_LIFE := 2.2
const RING_LIFE := 0.7

var view: BattleView
var _items: Array = []     # [węzeł, wiek, czas życia, rodzaj]
var _beam_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D


func _ready() -> void:
	_beam_mat = _mat(Color(1.0, 0.92, 0.6, 0.0))
	_ring_mat = _mat(Color(1.0, 0.85, 0.4, 0.0))


func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	return m


func on_event(e: Dictionary) -> void:
	var u = e.unit
	var g := Vector3(u.pos.x, view._h(u.pos), u.pos.y)
	match e.type:
		"angel_descend":
			var m := CylinderMesh.new()
			m.top_radius = 1.6
			m.bottom_radius = 2.6
			m.height = 70.0
			m.radial_segments = 12
			m.rings = 1
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = _beam_mat.duplicate()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = g + Vector3(0, 35.0, 0)
			add_child(mi)
			_items.append([mi, 0.0, BEAM_LIFE, "beam"])
			_ring(g, 7.0)
			for i in 10:
				var p := g + Vector3(randf_range(-2.0, 2.0), randf_range(0.5, 4.0), randf_range(-2.0, 2.0))
				view.puff(p, Color(1.0, 0.92, 0.55, 0.8), 0.7, 1.4)
			view.shake = maxf(view.shake, 0.25)
		"stomp":
			if AngelModels.is_angel(u.uid):
				_ring(g, 9.0 * AngelModels.scale_of(u.uid))


func _ring(g: Vector3, radius: float) -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.92
	t.outer_radius = 1.0
	t.rings = 24
	t.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = _ring_mat.duplicate()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = g + Vector3(0, 0.3, 0)
	add_child(mi)
	_items.append([mi, 0.0, RING_LIFE, "ring", radius])


func update(delta: float) -> void:
	if _items.is_empty():
		return
	var keep := []
	for it in _items:
		it[1] += delta
		var k: float = it[1] / it[2]
		var mi: MeshInstance3D = it[0]
		if k >= 1.0:
			mi.queue_free()
			continue
		var mat := mi.material_override as StandardMaterial3D
		if it[3] == "beam":
			var a := minf(k * 8.0, 1.0) * (1.0 - smoothstep(0.35, 1.0, k))
			mat.albedo_color = Color(1.0, 0.92, 0.6, 0.38 * a)
			mi.scale = Vector3(1.0 - 0.5 * smoothstep(0.5, 1.0, k), 1.0, 1.0 - 0.5 * smoothstep(0.5, 1.0, k))
		else:
			var r: float = it[4] * (0.15 + 0.85 * ease(k, 0.4))
			mi.scale = Vector3(r, r, r)
			mat.albedo_color = Color(1.0, 0.85, 0.4, 0.8 * (1.0 - k))
		keep.append(it)
	_items = keep
