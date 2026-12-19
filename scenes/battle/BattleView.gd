class_name BattleView
extends Node3D
## Rysuje stan BattleSim. Żołnierze tego samego wyglądu dzielą jedną MultiMesh
## (ciało) i drugą (broń), więc cała bitwa to kilkanaście wywołań rysowania,
## niezależnie od liczby ludzi. Do tego paski HP, cienie, smugi strzałów i dym.

const SMOKE_POOL := 48
const BAR_W := 0.9
const BAR_H := 0.11

var sim: BattleSim
var show_hp_bars := true
var camera: Camera3D

var _groups := {}        # klucz siatki -> { mm: MultiMesh, units: Array }
var _slots := {}         # unit.id -> [klucz ciała, indeks, klucz broni, indeks]
var _hero_body: MeshInstance3D
var _hero_weapon: MeshInstance3D
var _bars: MultiMesh
var _shadows: MultiMesh
var _tracers: ImmediateMesh
var _tracer_list: Array = []    # [from3, to3, age, color]
var _smoke: MultiMesh
var _smoke_list: Array = []     # [pos, age, life, color, size]
var _smoke_next := 0
var _hero_ring: MeshInstance3D
var _leader_flag: Node3D
var _time := 0.0


func build(p_sim: BattleSim, colors: Array) -> void:
	sim = p_sim
	# colors: [[główny, drugi] gracza, [główny, drugi] wroga]
	for u in sim.units:
		if u.is_hero:
			continue
		var lk := UnitModels.look(u.uid)
		var variant: int = u.id % 5 if u.mounted else 0
		var col: Array = colors[u.side]
		var bkey := "%s|%d|%d" % [u.uid, u.side, variant]
		if not _groups.has(bkey):
			_groups[bkey] = { "mesh": UnitModels.body(u.uid, u.mounted, col[0], col[1], variant), "units": [] }
		var wkind: String = lk[1]
		var wkey := "w|" + wkind
		if not _groups.has(wkey):
			_groups[wkey] = { "mesh": UnitModels.weapon(wkind), "units": [] }
		_slots[u.id] = [bkey, _groups[bkey].units.size(), wkey, _groups[wkey].units.size()]
		_groups[bkey].units.append(u)
		_groups[wkey].units.append(u)
	for key in _groups:
		var g: Dictionary = _groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = g.mesh
		mm.instance_count = g.units.size()
		g["mm"] = mm
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	if sim.hero:
		var hc: Array = colors[0]
		_hero_body = MeshInstance3D.new()
		_hero_body.mesh = UnitModels.hero_body(hc[0], hc[1])
		add_child(_hero_body)
		_hero_weapon = MeshInstance3D.new()
		_hero_weapon.mesh = UnitModels.weapon("sabre")
		add_child(_hero_weapon)
		_hero_ring = Decor.target_ring(1.6)
		add_child(_hero_ring)
	_build_overlays()
	for u in sim.units:
		if u.is_leader:
			_leader_flag = Node3D.new()
			var pole := MeshBuilder.new()
			pole.cylinder(0.03, 2.4, UnitModels.WOOD, Vector3(0, 1.2, 0), -1.0, 5)
			_leader_flag.add_child(pole.instance())
			var fl := Decor.banner(1.0, 0.55, colors[1][1], colors[1][0], 0.25)
			fl.position = Vector3(0.5, 2.1, 0)
			_leader_flag.add_child(fl)
			add_child(_leader_flag)


func _build_overlays() -> void:
	var n := sim.units.size()
	# paski HP: tło i wypełnienie, kwadraty ustawiane przodem do kamery
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var bar_mat := StandardMaterial3D.new()
	bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_mat.vertex_color_use_as_albedo = true
	bar_mat.no_depth_test = true
	bar_mat.render_priority = 2
	quad.material = bar_mat
	_bars = MultiMesh.new()
	_bars.transform_format = MultiMesh.TRANSFORM_3D
	_bars.use_colors = true
	_bars.mesh = quad
	_bars.instance_count = n * 2
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = _bars
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bmi)
	# miękkie cienie pod postaciami
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	_shadows = MultiMesh.new()
	_shadows.transform_format = MultiMesh.TRANSFORM_3D
	_shadows.mesh = plane
	_shadows.instance_count = n
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _shadows
	smi.material_override = Decor.blob_shadow(1.0).material_override
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)
	# smugi strzałów
	_tracers = ImmediateMesh.new()
	var tmi := MeshInstance3D.new()
	tmi.mesh = _tracers
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.vertex_color_use_as_albedo = true
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmi.material_override = tmat
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tmi)
	# dym prochowy i kurz
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = pmat
	_smoke = MultiMesh.new()
	_smoke.transform_format = MultiMesh.TRANSFORM_3D
	_smoke.use_colors = true
	_smoke.mesh = puff
	_smoke.instance_count = SMOKE_POOL
	for i in SMOKE_POOL:
		_smoke.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		_smoke_list.append(null)
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = _smoke
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pmi)


func puff(p: Vector3, color: Color, size: float, life := 1.4) -> void:
	_smoke_list[_smoke_next] = [p, 0.0, life, color, size]
	_smoke_next = (_smoke_next + 1) % SMOKE_POOL


func update(delta: float) -> void:
	_time += delta
	_consume_events()
	for key in _groups:
		var g: Dictionary = _groups[key]
		var is_weapon: bool = key.begins_with("w|")
		var mm: MultiMesh = g.mm
		var list: Array = g.units
		for i in list.size():
			var u: BattleSim.Unit = list[i]
			var body := _body_xform(u)
			if is_weapon:
				mm.set_instance_transform(i, body * _weapon_local(u, UnitModels.look(u.uid)[1]))
			else:
				mm.set_instance_transform(i, body)
			mm.set_instance_color(i, _tint(u))
	if sim.hero:
		var hb := _body_xform(sim.hero)
		_hero_body.transform = hb
		_hero_weapon.transform = hb * _weapon_local(sim.hero, "sabre")
		_hero_ring.visible = sim.hero.alive()
		_hero_ring.position = Vector3(sim.hero.pos.x, 0.05, sim.hero.pos.y)
	if _leader_flag:
		for u in sim.units:
			if u.is_leader:
				_leader_flag.visible = u.alive()
				_leader_flag.transform = _body_xform(u) * Transform3D(Basis(), Vector3(-0.35, 1.4 if u.mounted else 0.6, -0.3))
	_update_bars()
	_update_effects(delta)


func _body_xform(u: BattleSim.Unit) -> Transform3D:
	if u.state == "fled":
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	var basis := Basis(Vector3.UP, u.facing)
	var pos := Vector3(u.pos.x, 0.0, u.pos.y)
	if u.state == "dead":
		var k := clampf(u.died_t / 0.45, 0.0, 1.0)
		var fall := Basis(Vector3.RIGHT, -PI * 0.5 * ease(k, 0.5))
		if u.mounted:
			fall = Basis(Vector3.FORWARD, PI * 0.5 * ease(k, 0.5))
		pos.y -= k * (0.1 if not u.mounted else 0.0)
		return Transform3D(basis * fall, pos)
	var spd := u.vel.length()
	if spd > 0.3:
		var freq := 9.0 if u.mounted else 11.0
		pos.y += absf(sin(_time * freq + u.id)) * (0.12 if u.mounted else 0.07)
		basis = basis * Basis(Vector3.RIGHT, clampf(spd / u.speed, 0.0, 1.0) * 0.08)
	if u.hit_t < 0.18:
		basis = basis * Basis(Vector3.RIGHT, -0.18 * (1.0 - u.hit_t / 0.18))
	return Transform3D(basis, pos)


func _weapon_local(u: BattleSim.Unit, kind: String) -> Transform3D:
	# kąt wokół osi X barku: dodatni pochyla broń do przodu
	var sh := UnitModels.SHOULDER_RIDER if u.mounted else UnitModels.SHOULDER_FOOT
	var aiming := u.state == "fight"
	var ang := 0.35
	var side := 0.0
	match kind:
		"musket":
			ang = 0.0 if aiming else -1.2
			if u.shot_t < 0.25:
				ang -= 0.3 * (1.0 - u.shot_t / 0.25)
		"bow":
			ang = 0.0 if aiming else 0.3
		"lance":
			ang = 0.06 if (u.state == "move" or aiming) else -1.25
		_:
			if u.swing_t < 0.4:
				var k := u.swing_t / 0.4
				if k < 0.25:
					ang = lerpf(0.35, -1.3, k / 0.25)
				else:
					ang = lerpf(-1.3, 1.9, ease((k - 0.25) / 0.75, 0.4))
				side = sin(k * PI) * 0.6
	if u.state == "dead":
		ang = 1.5
	return Transform3D(Basis(Vector3.UP, side) * Basis(Vector3.RIGHT, ang), sh)


func _tint(u: BattleSim.Unit) -> Color:
	if u.state == "dead":
		return Color(0.55, 0.5, 0.48)
	if u.hit_t < 0.12:
		return Color(1.9, 1.3, 1.25)
	if u.state == "flee":
		return Color(0.85, 0.85, 0.9)
	return Color.WHITE


func _update_bars() -> void:
	var cam_basis := camera.global_transform.basis if camera else Basis()
	var right := cam_basis.x
	for i in sim.units.size():
		var u: BattleSim.Unit = sim.units[i]
		if not show_hp_bars or not u.alive():
			_bars.set_instance_transform(i * 2, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_bars.set_instance_transform(i * 2 + 1, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_shadows.set_instance_transform(i, _shadow_xform(u))
			continue
		var top := Vector3(u.pos.x, (2.75 if u.mounted else 2.15) + (0.2 if u.is_hero else 0.0), u.pos.y)
		var ratio := clampf(u.hp / u.max_hp, 0.0, 1.0)
		var w := BAR_W * (1.4 if u.is_hero else 1.0)
		var bg := Transform3D(cam_basis * Basis.from_scale(Vector3(w + 0.08, BAR_H + 0.06, 1.0)), top)
		var fill_pos := top - right * (w * (1.0 - ratio) * 0.5)
		var fg := Transform3D(cam_basis * Basis.from_scale(Vector3(maxf(w * ratio, 0.001), BAR_H, 1.0)), fill_pos + cam_basis.z * 0.01)
		_bars.set_instance_transform(i * 2, bg)
		_bars.set_instance_color(i * 2, Color(0.05, 0.04, 0.03, 1.0))
		_bars.set_instance_transform(i * 2 + 1, fg)
		var col: Color
		if u.is_hero:
			col = UiTheme.GOLD
		elif u.side == BattleSim.PLAYER:
			col = Color("6fcf5a").lerp(Color("e0c040"), 1.0 - ratio)
		else:
			col = Color("e0503c").lerp(Color("8a1a1a"), 1.0 - ratio)
		_bars.set_instance_color(i * 2 + 1, col)
		_shadows.set_instance_transform(i, _shadow_xform(u))


func _shadow_xform(u: BattleSim.Unit) -> Transform3D:
	if u.state == "fled":
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	var s := 2.2 if u.mounted else 1.1
	var b := Basis(Vector3.UP, u.facing).scaled(Vector3(s * (0.7 if u.mounted else 1.0), 1, s * (1.2 if u.mounted else 1.0)))
	return Transform3D(b, Vector3(u.pos.x, 0.04, u.pos.y))


func _consume_events() -> void:
	for e in sim.events:
		match e.type:
			"shot":
				var u: BattleSim.Unit = e.unit
				var h := (2.0 if u.mounted else 1.4)
				var from := Vector3(e.from.x, h, e.from.y)
				var to := Vector3(e.to.x, 1.2, e.to.y)
				var musket := not (u.uid == "lucznik_konny")
				var dir := (to - from).normalized()
				var muzzle := from + dir * 1.1
				_tracer_list.append([muzzle, to, 0.0, Color(1.0, 0.9, 0.6) if musket else Color(0.9, 0.85, 0.7)])
				if musket:
					puff(muzzle, Color(0.92, 0.92, 0.9, 0.85), 0.9, 1.8)
					puff(muzzle + dir * 0.6 + Vector3(0, 0.2, 0), Color(0.85, 0.85, 0.85, 0.7), 0.7, 2.2)
			"death":
				var u: BattleSim.Unit = e.unit
				puff(Vector3(u.pos.x, 0.4, u.pos.y), Color(0.55, 0.45, 0.32, 0.6), 1.1 if u.mounted else 0.7, 1.0)
			"hit":
				if e.get("charge", false):
					var u: BattleSim.Unit = e.unit
					puff(Vector3(u.pos.x, 0.3, u.pos.y), Color(0.6, 0.5, 0.36, 0.55), 1.4, 0.9)
	sim.events.clear()


func _update_effects(delta: float) -> void:
	_tracers.clear_surfaces()
	var keep := []
	for t in _tracer_list:
		t[2] += delta
		if t[2] < 0.14:
			keep.append(t)
	_tracer_list = keep
	if not _tracer_list.is_empty():
		_tracers.surface_begin(Mesh.PRIMITIVE_LINES)
		for t in _tracer_list:
			var c: Color = t[3]
			c.a = 1.0 - t[2] / 0.14
			_tracers.surface_set_color(c)
			_tracers.surface_add_vertex(t[0])
			_tracers.surface_set_color(Color(c, 0.0))
			_tracers.surface_add_vertex(t[1])
		_tracers.surface_end()
	for i in SMOKE_POOL:
		var s = _smoke_list[i]
		if s == null:
			continue
		s[1] += delta
		var k: float = s[1] / s[2]
		if k >= 1.0:
			_smoke_list[i] = null
			_smoke.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var size: float = s[4] * (0.6 + k * 1.8)
		var p: Vector3 = s[0] + Vector3(0, k * 1.2, 0)
		_smoke.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(size, size * 0.8, size)), p))
		var col: Color = s[3]
		_smoke.set_instance_color(i, Color(col, col.a * (1.0 - k)))
