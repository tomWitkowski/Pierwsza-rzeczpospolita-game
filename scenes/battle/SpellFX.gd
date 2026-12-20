class_name SpellFX
extends Node3D
## Efekty czarów w bitwie (zdarzenia "spell" z Spells): lecąca kula i wybuch, błyskawica
## łamaną linią, rozświetlony stożek grozy, pierścień osłony i leczenia oraz iskry.
## Wszystko z tanich prymitywów i jednego ImmediateMesh na linie; efekty żyją ułamek sekundy
## i same się sprzątają. Wysokość terenu dostarcza height_fn(Vector2) -> float.

var height_fn: Callable = Callable()
var _fx: Array = []                 # { node, age, life, kind, r0, r1, from, to, color, mat }
var _lines: ImmediateMesh
var _line_list: Array = []          # [PackedVector3Array, age, life, Color]
var _line_node: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_lines = ImmediateMesh.new()
	_line_node = MeshInstance3D.new()
	_line_node.mesh = _lines
	_line_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	_line_node.material_override = m
	_line_node.extra_cull_margin = 200.0
	add_child(_line_node)


func _p(v: Vector2, up := 0.0) -> Vector3:
	var h := float(height_fn.call(v)) if height_fn.is_valid() else 0.0
	return Vector3(v.x, h + up, v.y)


func on_events(events: Array) -> void:
	for e in events:
		if e.get("type", "") == "spell":
			spawn(e)


## Buduje efekt wizualny jednego czaru.
func spawn(e: Dictionary) -> void:
	var col: Color = e.get("color", Color.WHITE)
	var from: Vector2 = e.from
	var to: Vector2 = e.to
	var radius := maxf(float(e.get("radius", 2.0)), 1.0)
	match String(e.get("kind", "fireball")):
		"fireball", "area":
			_orb(_p(from, 1.9), _p(to, 0.8), col, 0.28, radius)
		"chain":
			var path := PackedVector3Array([_p(from, 1.9)])
			for pt in e.get("pts", []):
				path.append(_p(pt, 1.2))
			if path.size() == 1:
				path.append(_p(to, 1.0))
			_bolt(path, col)
			for i in range(1, path.size()):
				_burst(path[i], col, 8, 3.5, 0.4)
		"cone":
			_cone(from, e.get("dir", Vector2(0, -1)), float(e.get("range", 15.0)), deg_to_rad(float(e.get("cone", 70.0))), col)
		"shield", "heal":
			_ring(to, radius, col, 0.7)
			_burst(_p(to, 0.2), col, 26, 2.2, 0.9, true, radius * 0.6)
	_burst(_p(from, 1.9), col, 10, 2.0, 0.35)


func _mat(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _orb(from: Vector3, to: Vector3, col: Color, life: float, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = _mat(col.lightened(0.3), 0.95)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = from
	_fx.append({ "node": mi, "age": 0.0, "life": life, "kind": "orb", "from": from, "to": to, "color": col, "r1": radius })


func _blast(at: Vector3, col: Color, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	var mat := _mat(col, 0.7)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = at
	mi.scale = Vector3.ONE * 0.3
	_fx.append({ "node": mi, "age": 0.0, "life": 0.4, "kind": "blast", "r0": 0.3, "r1": radius, "color": col, "mat": mat })
	_burst(at, col, 22, 5.0, 0.7)


func _ring(center: Vector2, radius: float, col: Color, life: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.12
	cm.radial_segments = 24
	cm.rings = 0
	mi.mesh = cm
	var mat := _mat(col, 0.3)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = _p(center, 0.25)
	mi.scale = Vector3(0.5, 1.0, 0.5)
	_fx.append({ "node": mi, "age": 0.0, "life": life, "kind": "ring", "r0": 0.5, "r1": radius, "color": col, "mat": mat })


func _cone(from: Vector2, dir: Vector2, rng: float, ang: float, col: Color) -> void:
	var im := ImmediateMesh.new()
	var base := dir.angle()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	for i in steps:
		var a0 := base - ang * 0.5 + ang * float(i) / steps
		var a1 := base - ang * 0.5 + ang * float(i + 1) / steps
		var p0 := _p(from, 0.35)
		var p1 := _p(from + Vector2(cos(a0), sin(a0)) * rng, 0.35)
		var p2 := _p(from + Vector2(cos(a1), sin(a1)) * rng, 0.35)
		im.surface_add_vertex(p0)
		im.surface_add_vertex(p1)
		im.surface_add_vertex(p2)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var mat := _mat(col, 0.5)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 100.0
	add_child(mi)
	_fx.append({ "node": mi, "age": 0.0, "life": 0.7, "kind": "fade", "color": col, "mat": mat })


func _bolt(path: PackedVector3Array, col: Color) -> void:
	var pts := PackedVector3Array()
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		var n := 7
		pts.append(a)
		for k in range(1, n):
			var f := float(k) / n
			pts.append(a.lerp(b, f) + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.5, 0.5)))
		pts.append(b)
	_line_list.append([pts, 0.0, 0.4, col])


## Iskry: jednorazowa chmurka cząsteczek (CPUParticles3D), sprząta się sama.
func _burst(at: Vector3, col: Color, amount: int, speed: float, life: float, rising := false, spread := 0.3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread
	p.direction = Vector3.UP
	p.spread = 180.0 if not rising else 25.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 1.5 if rising else -4.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 4
	sm.rings = 2
	p.mesh = sm
	p.material_override = _mat(col.lightened(0.25), 0.9)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = at
	p.emitting = true
	_fx.append({ "node": p, "age": 0.0, "life": life + 0.2, "kind": "particles" })


func _process(delta: float) -> void:
	var keep: Array = []
	for f in _fx:
		f.age += delta
		var k := clampf(float(f.age) / float(f.life), 0.0, 1.0)
		var node = f.node
		match String(f.kind):
			"orb":
				var pos: Vector3 = (f.from as Vector3).lerp(f.to, k)
				pos.y += sin(k * PI) * 1.2
				(node as Node3D).position = pos
				if k >= 1.0:
					_blast(f.to, f.color, float(f.r1))
			"blast":
				var r := lerpf(float(f.r0), float(f.r1), sqrt(k))
				(node as Node3D).scale = Vector3.ONE * r
				(f.mat as StandardMaterial3D).albedo_color = Color(f.color, 0.7 * (1.0 - k))
			"ring":
				var r2 := lerpf(float(f.r0), float(f.r1), sqrt(k))
				(node as Node3D).scale = Vector3(r2, 1.0, r2)
				(f.mat as StandardMaterial3D).albedo_color = Color(f.color, 0.3 * (1.0 - k))
			"fade":
				(f.mat as StandardMaterial3D).albedo_color = Color(f.color, 0.5 * (1.0 - k))
		if k >= 1.0:
			if is_instance_valid(node):
				(node as Node).queue_free()
		else:
			keep.append(f)
	_fx = keep
	_draw_lines(delta)


func _draw_lines(delta: float) -> void:
	_lines.clear_surfaces()
	var live: Array = []
	for l in _line_list:
		l[1] = float(l[1]) + delta
		if float(l[1]) < float(l[2]):
			live.append(l)
	_line_list = live
	if live.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for l in live:
		var pts: PackedVector3Array = l[0]
		var a := 1.0 - float(l[1]) / float(l[2])
		var c: Color = (l[3] as Color).lightened(0.4)
		c.a = a
		for off in [Vector3.ZERO, Vector3(0.05, 0.03, 0.0), Vector3(-0.05, 0.0, 0.05)]:
			for i in range(pts.size() - 1):
				_lines.surface_set_color(c)
				_lines.surface_add_vertex(pts[i] + off)
				_lines.surface_set_color(c)
				_lines.surface_add_vertex(pts[i + 1] + off)
	_lines.surface_end()
