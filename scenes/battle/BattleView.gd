class_name BattleView
extends Node3D
## Rysuje stan BattleSim. Żołnierze tego samego wyglądu dzielą jedną MultiMesh
## (ciało) i drugą (broń), więc cała bitwa to kilkanaście wywołań rysowania,
## niezależnie od liczby ludzi. Nogi animuje shader (unit.gdshader) z danych
## instancji. Do tego chorągwie oddziałów, paski HP, cienie, smugi strzałów,
## dym, kurz spod kopyt i liczby obrażeń zadanych przez bohatera.

const SMOKE_POOL := 120
const NUM_POOL := 10
const BAR_W := 0.9
const BAR_H := 0.11
## Floaty na instancję w buforze MultiMesh: transformacja 12 + kolor 4 + dane własne 4.
const FLOATS := 20

var sim: BattleSim
var show_hp_bars := true
var camera: Camera3D
var field: BattleField
var shake := 0.0                  # wstrząs kamery (czyta Battle)
var frame_events: Array = []      # zdarzenia z ostatniej klatki (dźwięk)

var _groups := {}        # klucz siatki -> { mm: MultiMesh, units: Array }
var _slots := {}         # unit.id -> [klucz ciała, indeks, klucz broni, indeks]
var _hero_mm: MultiMesh
var _banners := {}              # squad.id -> Node3D
var _colors: Array = []
var _markers: Array = []        # pierścienie celów marszu
var _target_ring: MeshInstance3D
var _nums: Array = []           # [Label3D, age, vel]
var _num_next := 0
var _dust_t := 0.0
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
var _mfx: MonsterFX
var _afx: AngelFX
var _lod_near := UnitLod.NEAR_DIST   # zasięg siatki bliskiej: im mniej żołnierzy, tym dalej (battle.json lod)
var _lod_t := 0.0
var _near := PackedByteArray()       # unit.id -> 1 gdy jednostka jest w siatce bliskiej (histereza)
var _fade := PackedFloat32Array()    # unit.id -> udział siatki bliskiej 0..1 (przenikanie LOD)
var _vis := PackedByteArray()        # unit.id -> 1 gdy narysowana w tej klatce
var drawn_near := 0                  # statystyki ostatniej klatki (bench)
var drawn_far := 0


func build(p_sim: BattleSim, colors: Array) -> void:
	sim = p_sim
	# colors: [[główny, drugi] gracza, [główny, drugi] wroga]
	for u in sim.units:
		if u.is_hero:
			continue
		if AngelModels.is_angel(u.uid):  # anioły (AngelModels): jedna siatka, własny shader
			var akey: String = "a|" + u.uid
			if not _groups.has(akey):
				_groups[akey] = { "mesh": AngelModels.body(u.uid), "units": [], "mat": AngelModels.material(u.uid) }
			_slots[u.id] = [akey, _groups[akey].units.size(), "", 0]
			_groups[akey].units.append(u)
			continue
		if MonsterModels.is_monster(u.uid):  # potwory (MonsterModels): bez broni, własny shader
			var mkey: String = "m|" + u.uid
			if not _groups.has(mkey):
				_groups[mkey] = { "mesh": MonsterModels.body(u.uid), "units": [], "mat": MonsterModels.material(u.uid) }
			_slots[u.id] = [mkey, _groups[mkey].units.size(), "", 0]
			_groups[mkey].units.append(u)
			continue
		var variant: int = u.id % UnitModels.variant_count(u.uid)
		var col: Array = colors[u.side]
		var bkey := "%s|%d|%d" % [u.uid, u.side, variant]
		if not _groups.has(bkey):
			_groups[bkey] = { "mesh": UnitModels.body(u.uid, u.mounted, col[0], col[1], variant, 0),
				"far_mesh": UnitModels.body(u.uid, u.mounted, col[0], col[1], variant, 1), "units": [] }
		_slots[u.id] = [bkey, _groups[bkey].units.size(), "", 0]
		_groups[bkey].units.append(u)
	var max_id := 0
	for u in sim.units:
		max_id = maxi(max_id, u.id)
	_near = PackedByteArray()
	_near.resize(max_id + 1)
	_near.fill(1)
	_fade.resize(max_id + 1)
	_fade.fill(1.0)
	_vis.resize(max_id + 1)
	_vis.fill(1)
	var field_box := AABB(Vector3(-400, -60, -400), Vector3(800, 160, 800))
	for key in _groups:
		var g: Dictionary = _groups[key]
		g["mm"] = _make_mm(g.mesh, g.units.size(), g.get("mat"), field_box if not g.has("far_mesh") else field_box)
		if g.has("far_mesh"):
			g["mm_far"] = _make_mm(g.far_mesh, g.units.size(), null, field_box)
			g["buf"] = PackedFloat32Array()
			g["buf"].resize(g.units.size() * FLOATS)
			g["buf_far"] = PackedFloat32Array()
			g["buf_far"].resize(g.units.size() * FLOATS)
	if sim.hero:
		var hc: Array = colors[0]
		_hero_mm = _single(UnitModels.hero_body(hc[0], hc[1], sim.hero_weapon_kind))
		_hero_ring = Decor.target_ring(1.6)
		add_child(_hero_ring)
		_target_ring = Decor.target_ring(1.2)
		var red := ShaderMaterial.new()
		red.shader = load("res://shaders/target_ring.gdshader")
		red.set_shader_parameter("color", Color(1.0, 0.25, 0.15, 1.0))
		_target_ring.material_override = red
		add_child(_target_ring)
	_build_overlays()
	_mfx = MonsterFX.new()  # potwory (MonsterFX): pociski jadu, kurz zakopanych
	_mfx.view = self
	add_child(_mfx)
	_afx = AngelFX.new()  # anioły (AngelFX): słup światła, pierścienie
	_afx.view = self
	add_child(_afx)
	_colors = colors
	for sq in sim.squads:
		_make_banner(sq)
	for i in 6:
		var r := Decor.target_ring(1.8)
		r.visible = false
		add_child(r)
		_markers.append(r)
	for i in NUM_POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 56
		l.outline_size = 12
		l.pixel_size = 0.0075
		l.font = UiTheme.bold_font()
		l.visible = false
		add_child(l)
		_nums.append([l, 9.0, Vector3.ZERO])


func _make_banner(sq) -> void:
	if sq.kind == "hero" or _banners.has(sq.id):
		return
	var col: Array = _colors[sq.side]
	if sq.banner_col != null:
		col = [sq.banner_col, col[1]]
	var node := Node3D.new()
	var pole := MeshBuilder.new()
	pole.cylinder(0.04, 3.4, UnitModels.WOOD, Vector3(0, 1.7, 0), -1.0, 5)
	pole.cone(0.07, 0.25, UiTheme.GOLD, Vector3(0, 3.5, 0), 5)
	node.add_child(pole.instance())
	var fl := Decor.banner(1.3, 0.8, col[1] if sq.side == 0 else col[0], col[0] if sq.side == 0 else col[1], 0.25)
	fl.position = Vector3(0.66, 3.0, 0)
	node.add_child(fl)
	if sq.label != "":
		var lb := Label3D.new()
		lb.text = sq.label
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.font_size = 40
		lb.outline_size = 10
		lb.pixel_size = 0.012
		lb.position = Vector3(0.6, 4.2, 0)
		lb.font = UiTheme.bold_font()
		node.add_child(lb)
	add_child(node)
	_banners[sq.id] = node


func _add_mm(mm: MultiMesh, mat: Material = null) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat if mat != null else UnitModels.material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_mm(mesh: Mesh, n: int, mat: Material, box: AABB) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.custom_aabb = box  # własne odrzucanie poza widokiem robi update()
	_add_mm(mm, mat)
	return mm


func _single(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	_add_mm(mm)
	return mm


## Pierścienie celów marszu zaznaczonych oddziałów (pozycje na ziemi).
func set_markers(points: Array) -> void:
	for i in _markers.size():
		var m: MeshInstance3D = _markers[i]
		m.visible = i < points.size()
		if m.visible:
			var p: Vector2 = points[i]
			m.position = Vector3(p.x, _h(p) + 0.08, p.y)


func _h(p: Vector2) -> float:
	return field.height_at(p) if field else 0.0


func float_number(p: Vector3, text: String, col: Color) -> void:
	var e: Array = _nums[_num_next]
	_num_next = (_num_next + 1) % NUM_POOL
	var l: Label3D = e[0]
	l.text = text
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.position = p
	l.visible = true
	e[1] = 0.0
	e[2] = Vector3(randf_range(-0.6, 0.6), 2.6, 0)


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
	_update_units(delta)
	if sim.hero:
		var h := sim.hero
		var hb := _body_xform(h)
		var hp := _weapon_pose(h, sim.hero_weapon_kind)
		_hero_mm.set_instance_transform(0, hb)
		_hero_mm.set_instance_color(0, _tint(h))
		_hero_mm.set_instance_custom_data(0, _custom(h, hp, 1.0, false))
		_hero_ring.visible = h.alive()
		_hero_ring.position = Vector3(h.pos.x, _h(h.pos) + 0.07, h.pos.y)
		var t := sim.hero_target
		_target_ring.visible = h.alive() and t != null and t.alive()
		if _target_ring.visible:
			_target_ring.position = Vector3(t.pos.x, _h(t.pos) + 0.08, t.pos.y)
	for sq in sim.squads:
		if sq.kind == "hero":
			continue
		if not _banners.has(sq.id):
			_make_banner(sq)
		var node: Node3D = _banners[sq.id]
		var bearer = null
		for u in sq.units:
			if u.is_bearer and u.alive():
				bearer = u
				break
		node.visible = bearer != null and not sq.routed
		if node.visible:
			node.transform = _body_xform(bearer) * Transform3D(Basis(), Vector3(-0.35, 0.8 if bearer.mounted else 0.0, -0.25))
	_dust_t += delta
	if _dust_t > 0.12:
		_dust_t = 0.0
		for u in sim.units:
			if u.mounted and u.alive() and u.vel.length() > u.speed * 0.5 and randf() < 0.35:
				var back := Vector2(sin(u.facing), cos(u.facing)) * -0.9
				var q: Vector2 = u.pos + back
				puff(Vector3(q.x, _h(q) + 0.3, q.y), Color(0.62, 0.54, 0.4, 0.4), 0.8, 1.2)
	for e in _nums:
		e[1] += delta
		var l: Label3D = e[0]
		if e[1] > 0.9:
			l.visible = false
			continue
		e[2].y -= 4.0 * delta
		l.position += e[2] * delta
		l.modulate.a = 1.0 - maxf(0.0, (e[1] - 0.5) / 0.4)
	_update_breaths(delta)
	_update_bars()
	_update_effects(delta)
	_mfx.update(delta)
	_afx.update(delta)


func _custom(u: BattleSim.Unit, pose := Vector2.ZERO, cov := 1.0, far := false) -> Color:
	if AngelModels.is_angel(u.uid):  # anioły (AngelModels)
		return AngelModels.custom(u)
	if MonsterModels.is_monster(u.uid):  # potwory (MonsterModels)
		return MonsterModels.custom(u)
	var amp := 0.0
	if u.alive():
		amp = clampf(u.vel.length() / maxf(u.speed, 0.1), 0.0, 1.0) * (0.55 if u.mounted else 0.6)
	var flash := clampf(1.0 - u.hit_t / 0.15, 0.0, 1.0)
	var coat := UnitModels.COAT_WHITE if u.is_hero else UnitModels.coat_index(u.id)
	return UnitLod.custom(u.walk, amp, flash, pose.x, pose.y, coat, cov, far)


## Zapisuje instancję do bufora MultiMesh (transformacja, kolor, dane własne).
func _put(buf: PackedFloat32Array, idx: int, xf: Transform3D, sc: float, tint: Color, cd: Color) -> void:
	var i := idx * FLOATS
	var bs := xf.basis
	var o := xf.origin
	buf[i] = bs.x.x * sc
	buf[i + 1] = bs.y.x * sc
	buf[i + 2] = bs.z.x * sc
	buf[i + 3] = o.x
	buf[i + 4] = bs.x.y * sc
	buf[i + 5] = bs.y.y * sc
	buf[i + 6] = bs.z.y * sc
	buf[i + 7] = o.y
	buf[i + 8] = bs.x.z * sc
	buf[i + 9] = bs.y.z * sc
	buf[i + 10] = bs.z.z * sc
	buf[i + 11] = o.z
	buf[i + 12] = tint.r
	buf[i + 13] = tint.g
	buf[i + 14] = tint.b
	buf[i + 15] = tint.a
	buf[i + 16] = cd.r
	buf[i + 17] = cd.g
	buf[i + 18] = cd.b
	buf[i + 19] = cd.a


## Rysowanie ludzi: dla każdego żołnierza wybór siatki bliskiej / dalekiej z histerezą,
## przenikanie (dither w shaderze) i pomijanie tych poza widokiem (z zapasem 25%).
## LOD liczymy dla wszystkich, więc jednostka wchodząca w kadr ma już właściwą siatkę.
func _update_units(delta: float) -> void:
	var has_cam := camera != null and camera.is_inside_tree()
	var inv := Transform3D.IDENTITY
	var cam_pos := Vector3.ZERO
	var tan_h := 0.5
	var aspect := 1.78
	var far_p := 500.0
	if has_cam:
		inv = camera.global_transform.affine_inverse()
		cam_pos = camera.global_position
		tan_h = tan(deg_to_rad(camera.fov) * 0.5)
		var vs := camera.get_viewport().get_visible_rect().size
		aspect = vs.x / maxf(vs.y, 1.0)
		far_p = camera.far
	drawn_near = 0
	drawn_far = 0
	_lod_t -= delta
	if _lod_t <= 0.0 and sim != null:
		_lod_t = 1.0
		var alive_n := 0
		for u in sim.units:
			if u.alive():
				alive_n += 1
		_lod_near = UnitLod.near_for_count(alive_n, DataDB.battle.get("lod", {}))
	for key in _groups:
		var g: Dictionary = _groups[key]
		var list: Array = g.units
		if not g.has("far_mesh"):
			# potwory: jedna siatka, bez LOD-u
			var mm: MultiMesh = g.mm
			for i in list.size():
				var u: BattleSim.Unit = list[i]
				mm.set_instance_transform(i, _body_xform(u))
				mm.set_instance_color(i, _tint(u))
				mm.set_instance_custom_data(i, _custom(u))
			drawn_near += list.size()
			continue
		if list.is_empty():
			continue
		var wkind: String = UnitModels.look(list[0].uid)[1]
		var buf: PackedFloat32Array = g.buf
		var buf_far: PackedFloat32Array = g.buf_far
		var nn := 0
		var nf := 0
		for u in list:
			var id: int = u.id
			if u.state == "fled":
				_vis[id] = 0
				continue
			var xf := _body_xform(u)
			var p := xf.origin
			var near := true
			var vis := true
			if has_cam:
				near = UnitLod.wants_near((p - cam_pos).length(), _near[id] == 1, _lod_near)
				vis = UnitLod.in_view(inv * (p + Vector3(0, 1.2, 0)), tan_h, aspect, UnitLod.VIEW_MARGIN, UnitLod.UNIT_RADIUS, far_p)
			_near[id] = 1 if near else 0
			var f: float = _fade[id]
			if vis:
				f = UnitLod.step_fade(f, near, delta)
			else:
				f = 1.0 if near else 0.0  # poza widokiem bez przenikania: wraca już ustawiony
			_fade[id] = f
			_vis[id] = 1 if vis else 0
			if not vis:
				continue
			var pose := _weapon_pose(u, wkind)
			var cov := 1.0
			if third and has_cam:
				cov = clampf(((p + Vector3(0, 1.4, 0) - cam_pos).length() - 3.0) / 0.9, 0.0, 1.0)   # tuż przed kamerą: przezroczysty
				if cov <= 0.02:
					continue
			var tint := _tint(u)
			var sc := (0.96 + 0.08 * float((id * 37) % 11) / 10.0) * OrcModels.scale_of(u.uid) * UnitModels.kin_scale(u.uid)
			if f > 0.0:
				_put(buf, nn, xf, sc, tint, _custom(u, pose, f * cov, false))
				nn += 1
			if f < 1.0:
				_put(buf_far, nf, xf, sc, tint, _custom(u, pose, (1.0 - f) * cov, true))
				nf += 1
		var mm_n: MultiMesh = g.mm
		var mm_f: MultiMesh = g.mm_far
		mm_n.buffer = buf
		mm_n.visible_instance_count = nn
		mm_f.buffer = buf_far
		mm_f.visible_instance_count = nf
		drawn_near += nn
		drawn_far += nf


func _body_xform(u: BattleSim.Unit) -> Transform3D:
	if u.state == "fled":
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	if AngelModels.is_angel(u.uid):  # anioły (AngelModels)
		return AngelModels.pose(u, Vector3(u.pos.x, _h(u.pos), u.pos.y))
	if MonsterModels.is_monster(u.uid):  # potwory (MonsterModels)
		return MonsterModels.pose(u, Vector3(u.pos.x, _h(u.pos), u.pos.y))
	var basis := Basis(Vector3.UP, u.facing)
	var pos := Vector3(u.pos.x, _h(u.pos), u.pos.y)
	if u.state == "dead":
		# ciało leży do końca bitwy; kierunek upadku i obrót zależą od numeru jednostki
		var k := clampf(u.died_t / 0.55, 0.0, 1.0)
		var e := ease(k, 0.5)
		var side := 1.0 if u.id % 2 == 0 else -1.0
		if u.kick != Vector2.ZERO and not u.mounted:
			# ciało leci w stronę ciosu, po łuku, i pada na plecy zgodnie z kierunkiem
			var fk := clampf(u.died_t / 0.6, 0.0, 1.0)
			var off := u.kick * ease(fk, 0.45)
			var gp := u.pos + off
			var kl := u.kick.length()
			var ax := Vector3(u.kick.y, 0.0, -u.kick.x).normalized()
			var spin := PI * 0.5 * ease(clampf(u.died_t / 0.5, 0.0, 1.0), 0.6)
			return Transform3D(Basis(ax, spin) * Basis(Vector3.UP, u.facing), Vector3(gp.x, _h(gp) + 0.2 * fk + sin(fk * PI) * 0.35 * minf(kl, 4.0), gp.y))
		var fall: Basis
		if u.mounted:
			fall = Basis(Vector3.FORWARD, side * PI * 0.5 * e)
		else:
			match u.id % 4:
				0: fall = Basis(Vector3.RIGHT, -PI * 0.5 * e)
				1: fall = Basis(Vector3.RIGHT, PI * 0.5 * e)
				_: fall = Basis(Vector3.FORWARD, side * PI * 0.5 * e)
		basis = Basis(Vector3.UP, u.facing + float((u.id * 37) % 100 - 50) * 0.012 * k)
		pos.y += k * (0.3 if u.mounted else 0.2)
		return Transform3D(basis * fall, pos)
	var spd := u.vel.length()
	if spd > 0.3:
		pos.y += absf(sin(u.walk)) * clampf(spd / u.speed, 0.0, 1.0) * (0.12 if u.mounted else 0.06)
		basis = basis * Basis(Vector3.RIGHT, clampf(spd / u.speed, 0.0, 1.0) * 0.08)
	if u.stagger > 0.0:
		if u.stagger > 0.55 and not u.mounted:
			# powalony: leży, a pod koniec ogłuszenia wstaje
			basis = basis * Basis(Vector3.RIGHT, -PI * 0.46 * smoothstep(0.5, 0.85, u.stagger))
			pos.y += 0.15
		else:
			basis = basis * Basis(Vector3.RIGHT, -0.32)
	if u.hit_t < 0.18:
		basis = basis * Basis(Vector3.RIGHT, -0.18 * (1.0 - u.hit_t / 0.18))
	return Transform3D(basis, pos)


## Kąt ramienia z bronią (x) i odchylenie (y) dla shadera; obrót wokół barku.
func _weapon_pose(u: BattleSim.Unit, kind: String) -> Vector2:
	# kąt wokół osi X barku: dodatni pochyla broń do przodu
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
			if u.windup > 0.0:
				ang = -1.7           # uniesiona broń: zaraz spadnie cios na bohatera
				side = 0.35
			elif u.swing_t < 0.4:
				var k := u.swing_t / 0.4
				if k < 0.25:
					ang = lerpf(0.35, -1.3, k / 0.25)
				else:
					ang = lerpf(-1.3, 1.9, ease((k - 0.25) / 0.75, 0.4))
				side = sin(k * PI) * 0.6
	if u.state == "dead":
		ang = 1.5
	return Vector2(ang, side)


func _tint(u: BattleSim.Unit) -> Color:
	if u.state == "dead":
		return Color(0.55, 0.5, 0.48)
	if u.state == "flee":
		return Color(0.85, 0.85, 0.9)
	return Color.WHITE


var third := false           # widok zza ramienia: znaczniki wrogów zamiast pasków, bliscy nie zasłaniają
var _breaths: Array = []     # zionięcia smoka: [zdarzenie, wiek]


## Ogień smoka: przez chwilę leci stożek płomieni i dymu.
func _update_breaths(delta: float) -> void:
	var keep := []
	for b in _breaths:
		b[1] += delta
		var e: Dictionary = b[0]
		var k := clampf(b[1] / 0.7, 0.0, 1.0)
		for i in 3:
			var d := float(e.range) * clampf(k + randf_range(-0.25, 0.1), 0.05, 1.0)
			var dir: Vector2 = (e.dir as Vector2).rotated(randf_range(-1.0, 1.0) * float(e.half))
			var q: Vector2 = e.from + dir * d
			var y := lerpf(4.0, 0.7, clampf(d / float(e.range) * 1.6, 0.0, 1.0))
			puff(Vector3(q.x, _h(q) + y, q.y), Color(1.0, randf_range(0.35, 0.8), 0.12, 0.9), 0.7 + d * 0.11, 0.45)
		if randf() < 0.5:
			var qs: Vector2 = e.from + (e.dir as Vector2) * float(e.range) * k
			puff(Vector3(qs.x, _h(qs) + 1.5, qs.y), Color(0.2, 0.17, 0.15, 0.6), 1.8, 1.6)
		if b[1] < 0.7:
			keep.append(b)
	_breaths = keep


func _update_bars() -> void:
	var cam_basis := camera.global_transform.basis if camera else Basis()
	var right := cam_basis.x
	for i in sim.units.size():
		var u: BattleSim.Unit = sim.units[i]
		if third and u.alive() and u.side != BattleSim.PLAYER and _vis[u.id] == 1 and sim.hero != null and u.pos.distance_to(sim.hero.pos) < 34.0:
			# czerwony romb nad głową wroga: od razu widać, kto jest kim
			var mt := Vector3(u.pos.x, _h(u.pos) + AngelModels.bar_height(u.uid, MonsterModels.bar_height(u.uid, (2.75 if u.mounted else 2.15) * OrcModels.scale_of(u.uid))) + 0.12, u.pos.y)
			var ms := 0.15 if u.windup <= 0.0 else 0.3
			var mr := cam_basis * Basis(Vector3.BACK, PI * 0.25)
			_bars.set_instance_transform(i * 2, Transform3D(mr * Basis.from_scale(Vector3(ms + 0.06, ms + 0.06, 1.0)), mt))
			_bars.set_instance_color(i * 2, Color(0.05, 0.02, 0.02))
			_bars.set_instance_transform(i * 2 + 1, Transform3D(mr * Basis.from_scale(Vector3(ms, ms, 1.0)), mt + cam_basis.z * 0.01))
			_bars.set_instance_color(i * 2 + 1, Color("ff3a24") if u.windup <= 0.0 else Color("ffd040"))
			_shadows.set_instance_transform(i, _shadow_xform(u))
			continue
		if not show_hp_bars or not u.alive() or (u.id < _vis.size() and _vis[u.id] == 0):
			_bars.set_instance_transform(i * 2, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_bars.set_instance_transform(i * 2 + 1, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_shadows.set_instance_transform(i, _shadow_xform(u))
			continue
		var top := Vector3(u.pos.x, _h(u.pos) + AngelModels.bar_height(u.uid, MonsterModels.bar_height(u.uid, (2.75 if u.mounted else 2.15) * OrcModels.scale_of(u.uid))) + (0.2 if u.is_hero else 0.0), u.pos.y)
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
	if u.state == "fled" or u.state == "burrowed":
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	var s := AngelModels.shadow_size(u.uid, MonsterModels.shadow_size(u.uid, (2.2 if u.mounted else 1.1) * OrcModels.scale_of(u.uid)))
	var b := Basis(Vector3.UP, u.facing).scaled(Vector3(s * (0.7 if u.mounted else 1.0), 1, s * (1.2 if u.mounted else 1.0)))
	return Transform3D(b, Vector3(u.pos.x, _h(u.pos) + 0.05, u.pos.y))


func _consume_events() -> void:
	frame_events = sim.events.duplicate()
	for e in sim.events:
		match e.type:
			"spit", "emerge", "poison":  # potwory (MonsterFX)
				_mfx.on_event(e)
			"breath":
				_breaths.append([e, 0.0])
				if sim.hero != null and sim.hero.pos.distance_to(e.unit.pos) < 40.0:
					shake = maxf(shake, 0.4)
			"angel_descend", "stomp":  # anioły (AngelFX)
				_afx.on_event(e)
			"shot":
				var u: BattleSim.Unit = e.unit
				if MonsterModels.is_monster(u.uid):
					continue  # potwory plują jadem (zdarzenie "spit"), bez dymu prochowego
				var h := (2.0 if u.mounted else 1.4)
				var from := Vector3(e.from.x, _h(e.from) + h, e.from.y)
				var to := Vector3(e.to.x, _h(e.to) + 1.2, e.to.y)
				var musket := not (u.uid == "lucznik_konny")
				var dir := (to - from).normalized()
				var muzzle := from + dir * 1.1
				_tracer_list.append([muzzle, to, 0.0, Color(1.0, 0.9, 0.6) if musket else Color(0.9, 0.85, 0.7)])
				if musket:
					puff(muzzle, Color(1.0, 0.78, 0.35, 0.95), 0.5, 0.12)  # błysk wystrzału
					puff(muzzle, Color(0.92, 0.92, 0.9, 0.85), 0.9, 1.8)
					puff(muzzle + dir * 0.6 + Vector3(0, 0.2, 0), Color(0.85, 0.85, 0.85, 0.7), 0.7, 2.2)
			"death":
				var u: BattleSim.Unit = e.unit
				puff(Vector3(u.pos.x, _h(u.pos) + 0.4, u.pos.y), Color(0.55, 0.45, 0.32, 0.6), 1.1 if u.mounted else 0.7, 1.0)
				if u.is_hero or (e.by != null and e.by.is_hero):
					shake = maxf(shake, 0.35)
			"hit":
				var u: BattleSim.Unit = e.unit
				if e.get("charge", false):
					puff(Vector3(u.pos.x, _h(u.pos) + 0.3, u.pos.y), Color(0.6, 0.5, 0.36, 0.55), 1.4, 0.9)
				var by = e.get("by")
				if by != null and by.is_hero:
					var flank: bool = e.get("flank", false)
					if not third or u.hp <= 0.0 or e.damage >= 25.0:
						float_number(Vector3(u.pos.x + randf_range(-0.5, 0.5), _h(u.pos) + 2.4, u.pos.y), str(int(round(e.damage))) + ("!" if flank or e.charge else ""), UiTheme.GOLD if not flank else Color("ff9a3c"))
					if e.charge:
						shake = maxf(shake, 0.25)
				elif u.is_hero and third:
					shake = maxf(shake, 0.15)     # ranę pokazuje czerwona winieta, nie liczby nad głową
				elif u.is_hero:
					float_number(Vector3(u.pos.x, _h(u.pos) + 3.0, u.pos.y), "-" + str(int(round(e.damage))), Color("ff5040"))
					shake = maxf(shake, 0.15)
			"impact", "trample":
				var u: BattleSim.Unit = e.unit
				puff(Vector3(u.pos.x, _h(u.pos) + 0.3, u.pos.y), Color(0.6, 0.5, 0.36, 0.55), 1.2, 0.8)
				shake = maxf(shake, 0.12)
			"volley":
				shake = maxf(shake, 0.1)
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
